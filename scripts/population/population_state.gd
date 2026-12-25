extends RefCounted  # Persistent population simulation: timed arrivals, families, needs and unique residents.
class_name PopulationState  # Global class name for kingdom residents.

const WEATHER_SUNNY: String = WorldSimulation.WEATHER_SUNNY  # Shared sunny condition alias.
const WEATHER_CLOUDY: String = WorldSimulation.WEATHER_CLOUDY  # Shared cloudy condition alias.
const WEATHER_RAIN: String = WorldSimulation.WEATHER_RAIN  # Shared heavy rain condition alias.
const WEATHER_STORM: String = WorldSimulation.WEATHER_STORM  # Shared storm condition alias.
const WEATHER_SNOW: String = WorldSimulation.WEATHER_SNOW  # Shared snowfall condition alias.
const WEATHER_HEAT: String = WorldSimulation.WEATHER_HEAT  # Shared heatwave condition alias.

const FIRST_NAMES: Array[String] = ["Aldric", "Mira", "Tomas", "Bryn", "Elara", "Rowan", "Cedric", "Isolde", "Garrick", "Maeve", "Darian", "Willa", "Oswin", "Freya", "Lucan", "Tessa", "Baldwin", "Maren", "Ansel", "Edith", "Corin", "Sera", "Harlan", "Nessa", "Orrin", "Yvaine", "Doran", "Petra", "Leif", "Maud", "Anselm", "Rhea", "Torin", "Sabine", "Edric", "Liora", "Gareth", "Nora", "Crispin", "Alina"]  # Names pooled for unique residents.
const FAMILY_NAMES: Array[String] = ["Ashford", "Briarwood", "Caldwell", "Dunmore", "Eastwick", "Fairbrook", "Greymoor", "Hartley", "Ironwood", "Kendrick", "Larkspur", "Marlowe", "Northgate", "Oakenshield", "Pendragon", "Quill", "Ravenscroft", "Stonewell", "Thornbury", "Underhill", "Vale", "Westerly", "Yarrow", "Bramwell"]  # Surnames for alone arrivals and families.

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
	person.gender = Person.gender_for_name(person.person_name)  # Derive persistent gender from chosen given name.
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
	last_event = "%s arrived alone and joined the kingdom." % person.person_name  # Clearly announce single arrival.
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
	last_event = "New arrivals: the %s family (%d) joined the kingdom." % [surname, size]  # Announce family arrival.
	event_serial += 1  # Notify UI.


# Recomputes one person's purposeful routine and current weather reaction.
func _update_person_routine(person: Person, environment: WorldSimulation) -> int:  # Automatic personalized schedule.
	if environment == null:  # No clock supplied.
		return 0  # Keep existing state.
	var hour: float = environment.get_hour()  # Current clock hour.
	var home: String = "Assigned home" if not person.housing_id.is_empty() else "Makeshift camp"  # Housed or temporary unhoused routine.
	var workplace: String = JobCatalog.workplace_for(person.job)  # Purposeful profession destination.
	var activity: String = "Eating breakfast"  # Scheduled activity.
	var location: String = home  # Scheduled location.
	var sleeping: int = 0  # Only housed residents sleep at home.
	var sheltered: int = 0  # Whether weather exposure is avoided now.
	if hour >= 5.0 and hour < 6.5:  # Morning breakfast.
		activity = "Eating breakfast"  # Wake up and eat.
		location = home  # At assigned home or camp.
		sheltered = int(not person.housing_id.is_empty())  # Assigned home provides shelter.
	elif hour >= 6.5 and hour < 8.0:  # Morning travel.
		activity = "Travelling to work" if not person.job.is_empty() else "Travelling to community duties"  # Purposeful commute.
		location = "Road to " + workplace  # Named destination route.
	elif hour >= 8.0 and hour < 17.0:  # Daytime assigned work.
		activity = JobCatalog.task_for(person.job)  # Trade-specific task or community chores.
		location = workplace  # Assigned workplace.
	elif hour >= 17.0 and hour < 18.5:  # Evening return.
		activity = "Returning home"  # Finish work and head home.
		location = "Road to " + home  # Named route.
	elif hour >= 18.5 and hour < 20.0:  # Evening meal.
		activity = "Evening meal and rest"  # Supper.
		location = home  # At home or makeshift camp.
		sheltered = int(not person.housing_id.is_empty())  # Housed residents sheltered.
	elif hour >= 20.0 and hour < 21.0:  # Rest before bed.
		activity = "Resting at home" if not person.housing_id.is_empty() else "Resting at makeshift camp"  # Different unhoused routine.
		location = home  # Current effective home.
		sheltered = int(not person.housing_id.is_empty())  # Only assigned home shelters.
	else:  # Night sleep.
		if not person.housing_id.is_empty():  # Assigned home.
			activity = "Sleeping at home"  # Protected sleep.
			sleeping = 1  # Recovery enabled.
			sheltered = 1  # Indoors.
		else:  # No assigned home.
			activity = "Sleeping rough at makeshift camp"  # Distinct unhoused routine.
			sheltered = 0  # Exposed to weather.
		location = home  # Assigned home or makeshift camp.
	var reaction: String = _weather_reaction(environment, sheltered)  # Weather/temperature reaction.
	var changed: int = int(person.routine_phase != environment.get_time_period() or person.routine_activity != activity or person.routine_location != location or person.routine_home != home or person.routine_workplace != workplace or person.routine_sleeping != sleeping or person.routine_weather_reaction != reaction)  # Detect state update.
	person.routine_phase = environment.get_time_period()  # Persist current phase.
	person.routine_activity = activity  # Persist activity.
	person.routine_location = location  # Persist destination.
	person.routine_home = home  # Persist effective home assignment.
	person.routine_workplace = workplace  # Persist effective workplace assignment.
	person.routine_sleeping = sleeping  # Persist sleep state.
	person.routine_weather_reaction = reaction  # Persist reaction text.
	return changed  # Caller marks dirty when routine changed.


# Builds a concise reaction to current weather and temperature for sheltered or exposed people.
func _weather_reaction(environment: WorldSimulation, sheltered: int) -> String:  # Human weather reaction.
	var weather: String = environment.weather_id  # Active condition.
	var temperature: float = environment.get_temperature_c()  # Felt temperature.
	if sheltered == 1:  # Inside assigned home.
		if weather == WEATHER_HEAT or weather == WEATHER_SUNNY:  # Warm weather.
			return "Comfortable indoors at %d°C" % int(round(temperature))  # Sheltered comfort.
		return "Sheltered indoors from the %s" % str(WorldSimulation.WEATHER_LABELS.get(weather, "weather")).to_lower()  # Protected from bad weather.
	if weather == WEATHER_HEAT:  # Exposed heat.
		return "Slowing in the extreme heat (%d°C)" % int(round(temperature))  # Heat reaction.
	if weather == WEATHER_STORM:  # Exposed storm.
		return "Bracing against the storm"  # Storm reaction.
	if weather == WEATHER_RAIN:  # Exposed rain.
		return "Soaked by the heavy rain"  # Rain reaction.
	if weather == WEATHER_SNOW:  # Exposed snow.
		return "Shivering in the snowfall"  # Snow reaction.
	if weather == WEATHER_CLOUDY:  # Overcast.
		return "Cool under grey skies"  # Cloudy reaction.
	return "Enjoying clear weather" if temperature >= 8.0 else "Chilly in the clear air"  # Sunny reaction with temperature.


# Applies weather exposure and routine recovery to one person's needs.
func _apply_routine_weather(person: Person, delta: float, environment: WorldSimulation, energy_change: float, hunger_change: float) -> Array[float]:  # Returns adjusted energy and hunger deltas.
	var activity: String = person.routine_activity  # Scheduled activity.
	if person.routine_sleeping == 1:  # Housed night sleep.
		energy_change += delta * 0.095  # Rest restores energy.
	elif activity == "Eating breakfast":  # Breakfast.
		energy_change += delta * 0.050  # Morning meal restores energy above resting metabolism.
	elif activity == "Evening meal and rest":  # Supper and rest.
		energy_change += delta * 0.030  # Recover after work.
	elif activity == "Resting at home" or activity == "Resting at makeshift camp":  # Evening rest.
		energy_change += delta * 0.035  # Restore energy.
	if activity == "Eating breakfast":  # Breakfast satisfies hunger.
		hunger_change -= delta * 0.060  # Meal lowers hunger.
	elif activity == "Evening meal and rest":  # Evening meal.
		hunger_change -= delta * 0.035  # Supper reduces hunger.
	elif person.routine_sleeping == 1:  # Sleep slows appetite.
		hunger_change *= 0.45  # Overnight metabolism.
	var housed: int = int(not person.housing_id.is_empty())  # Assigned home available.
	var sheltered: int = int(housed == 1 and (person.routine_sleeping == 1 or activity == "Eating breakfast" or activity == "Evening meal and rest" or activity == "Resting at home"))  # Indoors in assigned home.
	if sheltered == 0:  # Exposed while commuting, working, or unhoused at night.
		if environment.weather_id == WEATHER_HEAT:  # Heatwave.
			energy_change -= delta * 0.015  # Heat drains energy.
			hunger_change += delta * 0.012  # Heat increases thirst/hunger.
		elif environment.weather_id == WEATHER_STORM:  # Storm exposure.
			energy_change -= delta * 0.018  # Fighting wind/rain drains energy.
			hunger_change += delta * 0.008  # Cold wet exposure increases appetite.
		elif environment.weather_id == WEATHER_RAIN:  # Rain exposure.
			energy_change -= delta * 0.009  # Wet clothing costs energy.
			hunger_change += delta * 0.006  # Cooler weather increases hunger.
		elif environment.weather_id == WEATHER_SNOW:  # Snow exposure.
			energy_change -= delta * 0.014  # Cold drains energy.
			hunger_change += delta * 0.010  # Keeping warm burns fuel.
		elif environment.weather_id == WEATHER_CLOUDY:  # Cool cloud cover.
			energy_change -= delta * 0.002  # Slightly less comfortable.
		if environment.get_temperature_c() < 5.0:  # General cold exposure.
			energy_change -= delta * 0.006  # Shivering uses energy.
	var target_comfort: float = 92.0  # Sheltered target.
	if sheltered == 0:  # Outdoor target depends on weather and temperature.
		if environment.weather_id == WEATHER_STORM:  # Storm.
			target_comfort = 24.0  # Uncomfortable.
		elif environment.weather_id == WEATHER_SNOW:  # Snow.
			target_comfort = 30.0  # Cold discomfort.
		elif environment.weather_id == WEATHER_HEAT:  # Heat.
			target_comfort = 32.0  # Overheated.
		elif environment.weather_id == WEATHER_RAIN:  # Rain.
			target_comfort = 42.0  # Wet and chilly.
		elif environment.weather_id == WEATHER_CLOUDY:  # Cloudy.
			target_comfort = 70.0  # Mild.
		else:  # Sunny.
			target_comfort = 82.0  # Pleasant.
		if environment.get_temperature_c() < 5.0:  # Cold ambient.
			target_comfort -= 10.0  # Colder.
		elif environment.get_temperature_c() > 30.0:  # Hot ambient.
			target_comfort -= 10.0  # Hotter.
	person.comfort = clampf(lerpf(person.comfort, maxf(0.0, target_comfort), clampf(delta * 0.015, 0.0, 1.0)), 0.0, 100.0)  # Smooth comfort change.
	return [energy_change, hunger_change]  # Return adjusted deltas.


# Recomputes every resident's schedule and weather reaction without advancing time.
func update_routines(environment: WorldSimulation) -> int:  # Used after assignments or world loads.
	if environment == null:  # No clock.
		return 0  # Nothing to update.
	var changed: int = 0  # Routine change marker.
	for item: Variant in people.values():  # Every individual has their own routine.
		changed = maxi(changed, _update_person_routine(item as Person, environment))  # Recompute from assignments and hour.
	return changed  # Report changed.


# Advances routines, needs and arrival timing by real elapsed seconds.
func advance(delta: float, environment: WorldSimulation = null) -> int:  # Optional synchronized clock/weather driver.
	if delta <= 0.0:  # No time elapsed.
		return 0  # No changes.
	var changed: int = 0  # Integer one if values changed.
	for item: Variant in people.values():  # Simulate every person independently.
		var person: Person = item as Person  # Typed resident.
		var before_energy: float = person.energy  # Record previous energy.
		var before_hunger: float = person.hunger  # Record previous hunger.
		var before_comfort: float = person.comfort  # Record previous comfort.
		var drain: float = 0.03 if person.job.is_empty() else 0.042  # Unassigned and working base metabolism.
		var energy_change: float = -delta * drain  # Base energy delta.
		var hunger_change: float = delta * 0.024  # Base hunger delta.
		var routine_changed: int = 0  # Routine state changed marker.
		if environment != null:  # World clock and weather are active.
			routine_changed = _update_person_routine(person, environment)  # Automatic personalized schedule.
			var adjusted: Array[float] = _apply_routine_weather(person, delta, environment, energy_change, hunger_change)  # Routine recovery and weather reactions.
			energy_change = adjusted[0]  # Adjusted energy delta.
			hunger_change = adjusted[1]  # Adjusted hunger delta.
		person.energy = clampf(person.energy + energy_change, 4.0, 100.0)  # Apply energy change.
		person.hunger = clampf(person.hunger + hunger_change, 0.0, 100.0)  # Apply hunger change.
		if person.energy != before_energy or person.hunger != before_hunger or person.comfort != before_comfort or routine_changed == 1:  # Detect any meaningful change.
			changed = 1  # Mark dirty for UI/save cadence.
	time_until_next_arrival -= delta  # Count down to next group.
	var arrivals: int = 0  # Bound catch-up loops after long frames.
	while time_until_next_arrival <= 0.0 and arrivals < 16:  # Arrive on schedule; alternate alone and family without discarding residents.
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
	if environment != null and changed == 1:  # New residents need a routine at current time too.
		update_routines(environment)  # Keep every resident's schedule synchronized.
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
	return {"version": 1, "people": rows, "next_person_id": next_person_id, "family_serial": family_serial, "arrival_group_index": arrival_group_index, "time_until_next_arrival": time_until_next_arrival, "rng_state": _rng_state, "last_event": last_event, "event_serial": event_serial}  # Plain JSON-compatible state.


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
