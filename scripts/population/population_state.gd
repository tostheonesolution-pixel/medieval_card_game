extends RefCounted  # Persistent population simulation: timed arrivals, families, needs and unique residents.
class_name PopulationState  # Global class name for kingdom residents.

const FIRST_NAMES: Array[String] = ["Aldric", "Mira", "Tomas", "Bryn", "Elara", "Rowan", "Cedric", "Isolde", "Garrick", "Maeve", "Darian", "Willa", "Oswin", "Freya", "Lucan", "Tessa", "Baldwin", "Maren", "Ansel", "Edith", "Corin", "Sera", "Harlan", "Nessa", "Orrin", "Yvaine", "Doran", "Petra", "Leif", "Maud", "Anselm", "Rhea", "Torin", "Sabine", "Edric", "Liora", "Gareth", "Nora", "Crispin", "Alina"]  # Names pooled for unique residents.
const FAMILY_NAMES: Array[String] = ["Ashford", "Briarwood", "Caldwell", "Dunmore", "Eastwick", "Fairbrook", "Greymoor", "Hartley", "Ironwood", "Kendrick", "Larkspur", "Marlowe", "Northgate", "Oakenshield", "Pendragon", "Quill", "Ravenscroft", "Stonewell", "Thornbury", "Underhill", "Vale", "Westerly", "Yarrow", "Bramwell"]  # Surnames for alone arrivals and families.
const VISITOR_UNIT_IDS: Array[String] = ["spearman", "archer", "knight"]  # Visitor-gifted unit types cycle over time.

var people: Dictionary = {}  # O(1) uid to Person.
var order: Array[String] = []  # Arrival order for roster cards.
var next_person_id: int = 1  # Monotonic personal identifier.
var family_serial: int = 1  # Monotonic family identifier.
var arrival_group_index: int = 0  # Alternates alone and family arrivals.
var time_until_next_arrival: float = 3.0  # Seconds until next group arrives; first arrival after three seconds.
var _rng_state: int = 987654321  # Deterministic 31-bit LCG state saved with the population.
var last_event: String = ""  # Latest arrival notice for HUD feedback.
var event_serial: int = 0  # Increments whenever a new group arrives.
var _used_names: Dictionary = {}  # O(1) uniqueness guard for full names.
var visitor_units: Array[Dictionary] = []  # Unit cards granted by visiting people, waiting to deploy for free.
var unit_serial: int = 0  # Monotonic visitor-gift identifier.


# Initializes a fresh settlement with no automatic housing or jobs.
func _init() -> void:  # Create fresh timed-arrival state.
	_reset_defaults()  # Populate deterministic arrival defaults.


# Resets all state before a fresh game starts.
func _reset_defaults() -> void:  # Provide deterministic new-save behavior.
	people.clear()  # Clear any previous residents.
	order.clear()  # Clear roster order.
	_used_names.clear()  # Clear uniqueness index.
	next_person_id = 1  # Start first personal id.
	family_serial = 1  # Start first family id.
	arrival_group_index = 0  # First arrival is alone, next family.
	time_until_next_arrival = 3.0  # Fast onboarding, then slower intervals.
	_rng_state = 987654321  # Stable initial entropy state.
	last_event = ""  # No arrival yet.
	event_serial = 0  # No events yet.
	visitor_units.clear()  # No unit gifts before visitors arrive.
	unit_serial = 0  # Reset gift ids.


# Records one free unit card brought by a specific visiting person.
func _grant_visitor_unit(visitor: Person) -> Dictionary:  # Units are gifts from visitors, never purchases.
	unit_serial += 1  # Advance unique gift id.
	var unit_id: String = VISITOR_UNIT_IDS[(unit_serial - 1) % VISITOR_UNIT_IDS.size()]  # Cycle available visitor unit kinds.
	var grant: Dictionary = {"uid": "visitor_unit_%04d" % unit_serial, "unit_id": unit_id, "visitor_uid": visitor.uid, "visitor_name": visitor.person_name, "cost": {}}  # No purchase cost is ever attached.
	visitor_units.append(grant)  # Queue card for player's Units menu.
	return grant  # Return newly recorded visitor gift.


# Removes one visitor-gifted unit card when successfully deployed.
func consume_visitor_unit(uid: String) -> Dictionary:  # Claim the specific gift selected by the player.
	for index: int in range(visitor_units.size()):  # Locate stable gift uid.
		if str(visitor_units[index]["uid"]) == uid:  # Exact visitor unit.
			var grant: Dictionary = visitor_units[index]  # Keep details for deployment.
			visitor_units.remove_at(index)  # Remove from available inventory.
			return grant  # Return consumed visitor gift.
	return {}  # Missing or already consumed.


# Returns one deterministic random unit value while updating persistent generator state.
func _rand_unit() -> float:  # Portable LCG keeps deterministic unique generation across platforms.
	_rng_state = int((_rng_state * 1103515245 + 12345) & 0x7fffffff)  # 31-bit modulus stays exact in JSON integers.
	return float(_rng_state) / 2147483648.0  # Normalize to zero through below one.


# Returns one deterministic integer in the inclusive range.
func _rand_int(low: int, high: int) -> int:  # Job, age and name helper.
	return low + int(floor(_rand_unit() * float(high - low + 1)))  # Inclusive integer range.


# Returns a unique full personal name with the supplied surname.
func _unique_name(surname: String) -> String:  # Guarantee that every person has a unique name.
	var chosen_first: String = FIRST_NAMES[_rand_int(0, FIRST_NAMES.size() - 1)]  # Initial first name.
	var candidate: String = chosen_first + " " + surname  # Initial full name.
	var tries: int = 0  # Prevent endless retries on huge populations.
	while _used_names.has(candidate) and tries < 64:  # Try other first names for same surname.
		chosen_first = FIRST_NAMES[_rand_int(0, FIRST_NAMES.size() - 1)]  # Pick another first name.
		candidate = chosen_first + " " + surname  # Build alternate full name.
		tries += 1  # Count uniqueness attempt.
	if _used_names.has(candidate):  # Exhausted clean combinations for this surname.
		candidate = chosen_first + " " + surname + " " + str(next_person_id)  # Deterministic unique suffix.
	return candidate  # Caller registers the used name when person is committed.


# Generates individual skills, passion and a naturally strongest talent.
func _make_skills(person: Person) -> void:  # Build varied strengths and weaknesses.
	var job_count: int = JobCatalog.JOB_IDS.size()  # Number of known callings.
	person.talent = JobCatalog.JOB_IDS[_rand_int(0, job_count - 1)]  # Natural talent is strongest skill.
	person.passion = JobCatalog.JOB_IDS[_rand_int(0, job_count - 1)]  # Loved calling can equal or differ from talent.
	for job_id: String in JobCatalog.JOB_IDS:  # Seed every skill with a moderate varied baseline.
		person.skills[job_id] = _rand_int(20, 58)  # Ordinary proficiency.
	person.skills[person.talent] = _rand_int(84, 98)  # Talent always stands above other skills.
	if person.passion != person.talent:  # Passion differs: grant strong but lower secondary affinity.
		person.skills[person.passion] = _rand_int(62, 81)  # Enjoyable skill is strong, not above talent.
	var weak_pool: Array[String] = []  # Candidate skills for natural weaknesses.
	for job_id: String in JobCatalog.JOB_IDS:  # Exclude strongest affinity lines.
		if job_id != person.talent and job_id != person.passion:  # Keep talent highest and passion secondary.
			weak_pool.append(job_id)  # Eligible weakness.
	if weak_pool.size() >= 2:  # Always give distinct weak areas.
		var weak_one: String = weak_pool.pop_at(_rand_int(0, weak_pool.size() - 1))  # First weakness.
		var weak_two: String = weak_pool.pop_at(_rand_int(0, weak_pool.size() - 1))  # Second weakness.
		person.skills[weak_one] = _rand_int(6, 20)  # Clearly weakest skill.
		person.skills[weak_two] = _rand_int(15, 32)  # Second weak skill.
		person.energy = float(_rand_int(86, 100))  # Start with strong energy.
		person.hunger = float(_rand_int(14, 38))  # Start with mild hunger.


# Creates and stores one resident; housing and job intentionally stay empty for player choice.
func _create_person(first_hint: String, surname: String, age: int, family_id: String, family_name: String, with_family: int, family_size: int) -> Person:  # Add one unique person to the kingdom.
	var person: Person = Person.new()  # Allocate persistent record.
	person.uid = "person_%04d" % next_person_id  # Stable unique identifier.
	next_person_id += 1  # Advance id allocator.
	person.person_name = _unique_name(surname)  # Build unique full name.
	if not first_hint.is_empty() and not _used_names.has(first_hint + " " + surname):  # Use requested family first name when available.
		person.person_name = first_hint + " " + surname  # Realistic family first name.
	person.age = age  # Store unique individual age.
	person.family_id = family_id  # Empty means alone.
	person.family_name = family_name  # Shared surname for family.
	person.arrived_with_family = with_family  # Record how they arrived.
	person.family_size = family_size  # Record group size.
	person.job = ""  # Player chooses work, never automatic.
	person.housing_id = ""  # Player chooses housing, never automatic.
	_make_skills(person)  # Assign talent, passion, strengths and weaknesses.
	_used_names[person.person_name] = 1  # Enforce uniqueness.
	people[person.uid] = person  # O(1) lookup.
	order.append(person.uid)  # Preserve arrival order.
	return person  # Return created resident.


# Generates one adult who arrived without family.
func _arrive_alone() -> void:  # Single-person arrival.
	var first: String = FIRST_NAMES[_rand_int(0, FIRST_NAMES.size() - 1)]  # Choose given name.
	var surname: String = FAMILY_NAMES[_rand_int(0, FAMILY_NAMES.size() - 1)]  # Choose surname.
	var age: int = _rand_int(19, 58)  # Adult working age.
	var person: Person = _create_person(first, surname, age, "", "", 0, 1)  # No family id and family status alone.
	_grant_visitor_unit(person)  # Solo visitor brings one free unit card.
	last_event = "%s arrived alone and joined the kingdom. Their visit brought a unit card for the Units menu." % person.person_name  # Clearly announce single arrival and visitor gift.
	event_serial += 1  # Notify UI of new residency.


# Generates one family with two adults and one or two children.
func _arrive_family() -> void:  # Family-group arrival with shared surname.
	var surname: String = FAMILY_NAMES[_rand_int(0, FAMILY_NAMES.size() - 1)]  # Shared family name.
	var family_id: String = "family_%04d" % family_serial  # Stable shared group id.
	family_serial += 1  # Advance family id.
	var size: int = _rand_int(3, 4)  # Two adults plus one or two children.
	var first_head: String = FIRST_NAMES[_rand_int(0, FIRST_NAMES.size() - 1)]  # First adult given name.
	var head: Person = _create_person(first_head, surname, _rand_int(26, 56), family_id, surname, 1, size)  # First parent.
	var second_first: String = FIRST_NAMES[_rand_int(0, FIRST_NAMES.size() - 1)]  # Second adult given name.
	var second: Person = _create_person(second_first, surname, _rand_int(24, 54), family_id, surname, 1, size)  # Second parent.
	if second.person_name == head.person_name:  # Extremely unlikely after uniqueness guard but keep names distinct.
		second.person_name = _unique_name(surname)  # Regenerate alternate unique name.
		_used_names[second.person_name] = 1  # Register corrected name.
	for child_index: int in range(size - 2):  # Remaining members are children.
		var child_first: String = FIRST_NAMES[_rand_int(0, FIRST_NAMES.size() - 1)]  # Child given name.
		_create_person(child_first, surname, _rand_int(3, 16), family_id, surname, 1, size)  # Child shares family identity.
	_grant_visitor_unit(head)  # First visiting parent brings one free unit card with the family.
	last_event = "New arrivals: the %s family (%d) joined the kingdom. Their visit brought a unit card for the Units menu." % [surname, size]  # Announce family arrival and visitor gift.
	event_serial += 1  # Notify UI.


# Advances needs and arrival timing by real elapsed seconds.
func advance(delta: float) -> int:  # Update population simulation without auto-assigning jobs or homes.
	if delta <= 0.0:  # No time elapsed.
		return 0  # No changes.
	var changed: int = 0  # Integer one if values changed.
	for item: Variant in people.values():  # Simulate every person independently.
		var person: Person = item as Person  # Typed resident.
		var before_energy: float = person.energy  # Record previous energy.
		var before_hunger: float = person.hunger  # Record previous hunger.
		var drain: float = 0.03 if person.job.is_empty() else 0.042  # Working residents use a little more energy.
		person.energy = clampf(person.energy - delta * drain, 4.0, 100.0)  # Slow real-time energy drain.
		person.hunger = clampf(person.hunger + delta * 0.024, 0.0, 100.0)  # Slow increasing hunger.
		if person.energy != before_energy or person.hunger != before_hunger:  # Detect meaningful need changes.
			changed = 1  # Mark dirty for UI/save cadence.
	time_until_next_arrival -= delta  # Count down to next group.
	var arrivals: int = 0  # Bound catch-up loops after long frames.
	while time_until_next_arrival <= 0.0 and arrivals < 16:  # Arrive on schedule; alternate alone and family.
		if arrival_group_index % 2 == 0:  # Even group indices are solo arrivals.
			_arrive_alone()  # Generate one individual.
		else:  # Odd groups arrive as families.
			_arrive_family()  # Generate parents and children.
		arrival_group_index += 1  # Advance alternation.
		time_until_next_arrival += 24.0 + _rand_unit() * 24.0  # Space later arrivals slowly, twenty-four to forty-eight seconds apart.
		arrivals += 1  # Count generated group.
		changed = 1  # Tell caller to redraw and persist.
	if time_until_next_arrival < 0.0:  # Huge elapsed time left leftover negative timer.
		time_until_next_arrival = 1.0  # Resume normally without unbounded instant crowds.
	return changed  # Return population dirty state.


# Returns the saved resident order as Person objects.
func get_people() -> Array[Person]:  # UI cards in arrival order.
	var result: Array[Person] = []  # Typed result buffer.
	for uid: String in order:  # Preserve chronological arrival.
		if people.has(uid):  # Guard corrupt entries.
			result.append(people[uid] as Person)  # Append resident pointer.
	return result  # Return ordered people.


# Returns one person by uid or null.
func get_person(uid: String) -> Person:  # O(1) detailed-panel lookup.
	return people.get(uid, null) as Person  # Return stored pointer safely.


# Counts residents sharing one family id.
func get_family_members(family_id: String) -> Array[Person]:  # Family assignments and status summaries.
	var members: Array[Person] = []  # Matching residents.
	if family_id.is_empty():  # Solo arrivals form a group of one.
		return members  # Empty means no relatives.
	for uid: String in order:  # Search residents.
		var person: Person = people.get(uid, null) as Person  # Resident record.
		if person != null and person.family_id == family_id:  # Shared family identity.
			members.append(person)  # Include relative.
	return members  # Return all known relatives.


# Serializes every resident, arrival timer and deterministic generator state.
func save_data() -> Dictionary:  # Export population into the existing game save dictionary.
	var rows: Array = []  # Person data rows.
	for uid: String in order:  # Persist arrival order.
		if people.has(uid):  # Skip corrupt references.
			rows.append((people[uid] as Person).to_save_data())  # Append persistent person.
	return {"version": 1, "people": rows, "next_person_id": next_person_id, "family_serial": family_serial, "arrival_group_index": arrival_group_index, "time_until_next_arrival": time_until_next_arrival, "rng_state": _rng_state, "last_event": last_event, "event_serial": event_serial, "visitor_units": visitor_units.duplicate(), "unit_serial": unit_serial}  # Plain JSON-compatible state.


# Restores population from save data while keeping backward-compatible defaults.
func load_data(data: Dictionary) -> void:  # Rebuild persistent population.
	_reset_defaults()  # Clear old state first.
	if data.is_empty():  # No saved population yet.
		return  # Keep fresh arrival schedule.
	people.clear()  # Clear defaults before loading rows.
	order.clear()  # Clear roster order.
	_used_names.clear()  # Clear name index before rebuilding.
	for row: Variant in data.get("people", []) as Array:  # Restore saved residents.
		if not (row is Dictionary):  # Skip corrupt row.
			continue  # Continue with valid people.
		var person: Person = Person.new(row as Dictionary)  # Hydrate individual.
		if person.uid.is_empty():  # Invalid identifier.
			continue  # Skip malformed person.
		people[person.uid] = person  # Index by uid.
		order.append(person.uid)  # Preserve order.
		_used_names[person.person_name] = 1  # Rebuild uniqueness index.
	next_person_id = maxi(1, int(data.get("next_person_id", order.size() + 1)))  # Restore id allocator.
	family_serial = maxi(1, int(data.get("family_serial", 1)))  # Restore family allocator.
	arrival_group_index = maxi(0, int(data.get("arrival_group_index", 0)))  # Restore group alternation.
	time_until_next_arrival = maxf(0.1, float(data.get("time_until_next_arrival", 3.0)))  # Restore countdown safely.
	_rng_state = int(data.get("rng_state", 987654321)) & 0x7fffffff  # Restore deterministic generator.
	last_event = str(data.get("last_event", ""))  # Restore latest notice.
	event_serial = int(data.get("event_serial", 0))  # Restore notice serial.
	visitor_units.clear()  # Start gift inventory empty before restoring.
	unit_serial = maxi(0, int(data.get("unit_serial", 0)))  # Restore unique gift allocator.
	if data.has("visitor_units"):  # New saves persist unspent visitor-gifted units.
		for entry: Variant in data.get("visitor_units", []) as Array:  # Restore each available unit card.
			if not (entry is Dictionary):  # Skip malformed row.
				continue  # Keep other gifts.
			var grant: Dictionary = entry as Dictionary  # Read saved grant.
			if str(grant.get("uid", "")).is_empty() or not VISITOR_UNIT_IDS.has(str(grant.get("unit_id", ""))):  # Validate unit template.
				continue  # Ignore unknown templates.
			var restored: Dictionary = grant.duplicate()  # Detached plain dictionary.
			restored["cost"] = {}  # Visitor units never carry a purchase cost.
			visitor_units.append(restored)  # Restore inventory gift.
			unit_serial = maxi(unit_serial, int(str(grant.get("uid", "visitor_unit_0000")).get_slice("_", 2)))  # Never reuse consumed ids.
	elif not order.is_empty():  # Old population saves predate visitor gifts.
		var recent_visitor: Person = people.get(order[order.size() - 1], null) as Person  # Most recent arrival becomes credit for one pending visitor unit.
		if recent_visitor != null:  # Valid visiting resident.
			_grant_visitor_unit(recent_visitor)  # Backward-compatible one-time unit gift for existing save.
