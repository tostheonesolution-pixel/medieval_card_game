extends SceneTree  # Regression for timed arrivals, unique people, skills, player-only jobs/housing and detail panel.

var _checks: int = 0  # Completed assertions.
var _failures: int = 0  # Failed assertions.
var _world: WorldRoot = null  # Independent map for real world integration.
var _manager: ConstructionManager = null  # Isolated construction and population controller.
var _hud: BuildingHud = null  # HUD used for person cards and detailed panel.


# Defers asynchronous suite until root viewport exists.
func _init() -> void:  # SceneTree callback.
	call_deferred("_run_all")  # Start after engine setup.


# Records one named integer expectation.
func _check(state: int, label: String) -> void:  # Count pass or failure.
	_checks += 1  # Count assertion.
	if state == 0:  # Zero marks failure.
		_failures += 1  # Count failure.
		print("[FAIL] ", label)  # Print failure label.


# Finds a valid building site for the specified definition and rotation.
func _find_site(definition: BuildingDefinition, turns: int) -> Vector2i:  # Search existing island outward from center.
	for radius: int in range(0, 48):  # Expanding search radius.
		for oy: int in range(-radius, radius + 1):  # Candidate rows.
			for ox: int in range(-radius, radius + 1):  # Candidate columns.
				if int(_manager.evaluate_placement(definition, 64 + ox, 64 + oy, turns)["valid"]) == 1:  # Reuse production validation.
					return Vector2i(64 + ox, 64 + oy)  # First legal site.
	return Vector2i(-999, -999)  # Sentinel for failure.


# Finds a legal zero-cost deployment site for a visitor unit template.
func _find_visitor_unit_site(entry: MenuEntry) -> Vector2i:  # Scan existing terrain with real entry validation.
	for radius: int in range(0, 48):  # Expanding search.
		for oy: int in range(-radius, radius + 1):  # Rows.
			for ox: int in range(-radius, radius + 1):  # Columns.
				if int(_manager.evaluate_entry_placement(entry, 64 + ox, 64 + oy)["valid"]) == 1:  # Valid unused land.
					return Vector2i(64 + ox, 64 + oy)  # Return site.
	return Vector2i(-999, -999)  # Failure sentinel.


# Clicks one point through the HUD input callback.
func _click(position: Vector2) -> void:  # Simulate actual menu hit testing.
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()  # Hover first.
	motion.position = position  # Same coordinates.
	_hud._input(motion)  # Update hover.
	for step: int in range(2):  # Press and release.
		var button: InputEventMouseButton = InputEventMouseButton.new()  # Pointer button.
		button.position = position  # Same coordinates.
		button.button_index = MOUSE_BUTTON_LEFT  # Primary click.
		button.pressed = step == 0  # First presses, second releases.
		_hud._input(button)  # Actual HUD handler.


# Finds the first resident belonging to a family arrival.
func _first_family_person(people: Array[Person]) -> Person:  # Locate a family member for collective housing tests.
	for person: Person in people:  # Search roster.
		if not person.family_id.is_empty():  # Family member.
			return person  # Return first found.
	return null  # No family present.


# Runs pure population checks, then real manager/HUD integration and persistence.
func _run_all() -> void:  # Complete people and population regression.
	var save_path: String = OS.get_environment("TEMP").path_join("medieval_population_test_save.json")  # Isolated persistence path.
	if FileAccess.file_exists(save_path):  # Remove previous test artifact.
		DirAccess.remove_absolute(save_path)  # Clean.
	var state: PopulationState = PopulationState.new()  # Pure state for deterministic simulation.
	_check(int(state.people.is_empty() and state.time_until_next_arrival > 0.0), "new population starts empty with a real-time arrival countdown")  # Fresh state.
	_check(int(state.advance(4.0) == 1 and state.people.size() == 1), "first person arrives alone after elapsed kingdom time")  # First arrival.
	var solo: Person = state.get_people()[0]  # First person.
	_check(int(solo.arrived_with_family == 0 and solo.family_id.is_empty() and solo.family_size == 1 and solo.get_family_status() == "Alone"), "first arrival is explicitly recorded and displayed as alone")  # Alone status.
	_check(int(not solo.person_name.is_empty() and solo.age > 0), "new person has a unique generated name and age")  # Identity.
	_check(int(solo.job.is_empty() and solo.housing_id.is_empty()), "resident has no automatic job or housing")  # Player control.
	_check(int(state.last_event.contains(solo.person_name) and state.last_event.contains("alone")), "arrival notice tells the player who arrived alone")  # Arrival feedback.
	var first_gift: Dictionary = state.visitor_units[0] if state.visitor_units.size() == 1 else {}  # Visitor unit inventory after first visit.
	_check(int(first_gift.get("unit_id", "") == "spearman" and str(first_gift.get("visitor_name", "")) == solo.person_name and (first_gift.get("cost", {}) as Dictionary).is_empty()), "visiting person grants a free visitor-sourced unit card with no purchase cost")  # Visitor gift grant.
	var ranked: Array[String] = solo.get_ranked_jobs()  # Strength ordering.
	_check(int(ranked[0] == solo.talent and int(solo.skills[solo.talent]) >= 84 and int(solo.skills[ranked[ranked.size() - 1]]) <= 32), "talent matches the strongest skill and each person has clear weaknesses")  # Strengths and weaknesses.
	_check(int(not solo.passion.is_empty() and solo.skills.has(solo.passion) and solo.skills.size() == JobCatalog.JOB_IDS.size()), "passion is a valid calling and every person has a full varied skill profile")  # Passion and skill breadth.
	_check(int(solo.energy > 0.0 and solo.energy <= 100.0 and solo.hunger >= 0.0 and solo.hunger <= 100.0), "new resident starts with valid energy and hunger levels")  # Needs.
	var second_delay: float = state.time_until_next_arrival + 0.02  # Exact countdown needed for second group.
	state.advance(second_delay)  # Second arrival is a family by authored alternation.
	var roster: Array[Person] = state.get_people()  # All arrivals.
	var family_person: Person = _first_family_person(roster)  # Locate family member.
	_check(int(family_person != null and family_person.arrived_with_family == 1 and family_person.family_size >= 3 and family_person.get_family_status().contains("family")), "next arrival can be a family and is explicitly shown as arriving with family")  # Family status.
	var family_members: Array[Person] = state.get_family_members(family_person.family_id) if family_person != null else []  # Relatives.
	_check(int(family_members.size() == family_person.family_size and family_members.size() >= 3), "family arrival creates the announced number of related residents")  # Family group.
	_check(int(state.visitor_units.size() == 2 and state.visitor_units[1].get("unit_id", "") == "archer" and str(state.visitor_units[1].get("visitor_name", "")) == family_person.person_name and (state.visitor_units[1].get("cost", {}) as Dictionary).is_empty()), "family visit adds another free unit gift credited to the visiting person")  # Second visitor gift.
	_check(int(state.last_event.contains("family") and state.last_event.contains(str(family_person.family_size))), "family arrival notice announces the family and group size")  # Family feedback.
	var unique_names: Dictionary = {}  # Name uniqueness set.
	var unique_strength_profiles: Dictionary = {}  # Skill-profile variety.
	var valid_ages: int = 1  # Ages positive.
	for person: Person in roster:  # Verify every individual in both groups.
		unique_names[person.person_name] = 1  # Names must differ.
		unique_strength_profiles[str(person.get_ranked_jobs())] = 1  # Talent/passion/weakness combinations should vary.
		if person.age <= 0:  # Invalid age.
			valid_ages = 0  # Mark failure.
		if not person.job.is_empty() or not person.housing_id.is_empty():  # No automatic choices ever.
			valid_ages = 0  # Reuse aggregate validity flag.
	_check(int(unique_names.size() == roster.size() and valid_ages == 1), "every resident has their own unique name, age and unassigned starting status")  # Identity uniqueness.
	_check(int(unique_strength_profiles.size() > 1), "different residents have different strengths and weaknesses")  # Diversity.
	var old_energy: float = solo.energy  # Before time drains needs.
	var old_hunger: float = solo.hunger  # Before time raises hunger.
	state.advance(2.0)  # Simulate two seconds.
	_check(int(solo.energy < old_energy and solo.hunger > old_hunger and solo.job.is_empty() and solo.housing_id.is_empty()), "energy falls, hunger rises, and needs simulation never chooses work or housing for people")  # Needs plus player ownership.
	var saved_population: Dictionary = state.save_data()  # Save pure state.
	var restored_population: PopulationState = PopulationState.new()  # Fresh restore target.
	restored_population.load_data(saved_population)  # Rebuild from saved data.
	_check(int(restored_population.people.size() == state.people.size() and restored_population.get_people()[0].person_name == solo.person_name and restored_population.time_until_next_arrival == state.time_until_next_arrival and restored_population.visitor_units.size() == 2 and restored_population.unit_serial == state.unit_serial), "population arrivals, identities, timers and visitor unit gifts survive serialization")  # Save load pure.

	_world = WorldRoot.new()  # Real existing map for integration.
	get_root().add_child(_world)  # Generate once.
	_manager = ConstructionManager.new()  # Isolated manager.
	_manager.auto_attach_state = 0  # Disable autoload.
	get_root().add_child(_manager)  # Enter tree.
	_manager.attach_to_world(_world, save_path)  # Fresh persistent population/construction.
	_hud = _manager._hud  # HUD to inspect.
	await process_frame  # Allow layout to settle.
	_hud.size = Vector2(3840.0, 2160.0)  # Explicit 4K checks.
	_manager.population.advance(4.0)  # First solo resident in live manager.
	var first_person: Person = _manager.population.get_people()[0]  # First real resident.
	var cottage: BuildingDefinition = _manager.catalog.get_by_id("cottage")  # Finished house source.
	var site: Vector2i = _find_site(cottage, 0)  # Legal island location.
	_check(int(_manager.select_building("cottage") == 1), "player can select a real house for residents")  # Setup.
	_manager.update_preview_at_world(TerrainProfile.ISLAND_ORIGIN + (Vector2(site) + Vector2(1.0, 1.0)) * BuildingCatalog.GRID_SIZE)  # Snap preview.
	_check(int(_manager.confirm_placement() == 1), "house placed before population assignments")  # Place house.
	var house: PlacedBuilding = _manager.placed.values()[0] as PlacedBuilding  # Under-construction house.
	_check(int(_manager.get_housing_options().is_empty() and _manager.assign_person_housing(first_person.uid, house.uid, 0) == 0 and first_person.housing_id.is_empty()), "unfinished residential building cannot be assigned as housing")  # Construction gate.
	_check(int(_manager.population.visitor_units.size() == 1 and _manager.menu_catalog.get_by_id("spearman").placeable == 0 and _manager.menu_catalog.get_by_id("spearman").cost.is_empty()), "first visitor brings one free unit card and unit catalog templates are not purchasable")  # Visitor unit inventory.
	var visitor_gift_uid: String = str(_manager.population.visitor_units[0]["uid"])  # Remember which visitor gift will be deployed.
	var unit_template: MenuEntry = _manager.menu_catalog.get_by_id("spearman")  # Spearman template for zero-cost placement.
	var gold_before_unit: int = int(_manager.bank.resources["gold"])  # Treasury before free deployment.
	var wood_before_unit: int = int(_manager.bank.resources["wood"])  # Timber before free deployment.
	_check(int(_manager.select_entry("spearman") == 0 and _manager.placement_active == 0), "unit cannot be bought or placed directly through ordinary catalog selection")  # No shop bypass.
	_check(int(_manager.select_unit_grant(visitor_gift_uid) == 1 and _manager.placement_active == 1 and _manager.selected_entry == unit_template), "player can select the visitor-provided unit card for deployment")  # Visitor unit selected.
	_manager.update_preview_at_world(TerrainProfile.ISLAND_ORIGIN + Vector2(48.0, 48.0))  # Invalid ocean target.
	_check(int(_manager.preview_valid == 0 and _manager.confirm_placement() == 0 and _manager.population.visitor_units.size() == 1 and _manager.deployed.is_empty()), "invalid unit placement spends neither the visitor gift nor resources")  # Validation keeps gift.
	var unit_site: Vector2i = _find_visitor_unit_site(unit_template)  # Find legal unit card footprint.
	_manager.update_preview_at_world(TerrainProfile.ISLAND_ORIGIN + (Vector2(unit_site) + Vector2(1.0, 1.0)) * BuildingCatalog.GRID_SIZE)  # Center 2x2 unit preview.
	_check(int(_manager.preview_valid == 1 and _manager.confirm_placement() == 1), "valid visitor unit card deploys successfully onto the map")  # Unit deployment.
	_check(int(_manager.deployed.size() == 1 and _manager.population.visitor_units.is_empty() and int(_manager.bank.resources["gold"]) == gold_before_unit and int(_manager.bank.resources["wood"]) == wood_before_unit and _manager.status_message.begins_with("Deployed")), "visitor unit deployment consumes the gift card at zero resource cost and appears on the map")  # Free unit.
	_manager._process(cottage.build_seconds)  # Advance real simulation through construction and arrivals.
	_check(int(house.construction_progress >= 1.0 and _manager.get_housing_options().size() == 1), "finished residential building becomes a player-selectable home")  # Completed housing.
	_check(int(first_person.housing_id.is_empty() and first_person.job.is_empty()), "finished housing is available but people still do not choose it themselves")  # No auto housing.
	var advancement: int = 0  # Ensure a family arrives for collective housing test.
	while _first_family_person(_manager.population.get_people()) == null and advancement < 8:  # Advance deterministic real-time ticks.
		_manager.population.advance(12.0)  # Add arrivals.
		advancement += 1  # Bound loop.
	_manager.population.advance(2.0)  # Let all current family groups exist.
	var family_resident: Person = _first_family_person(_manager.population.get_people())  # A person with relatives.
	_check(int(family_resident != null), "live population contains a family for collective assignment")  # Family present.
	var chosen_cook: int = _manager.assign_person_job(first_person.uid, "cook")  # Assign a valid calling explicitly.
	_check(int(chosen_cook == 1 and first_person.job == "cook"), "player can assign any chosen job and the job sticks")  # Cook assignment.
	_check(int(_manager.assign_person_job(first_person.uid, "invalid_job") == 0 and first_person.job == "cook"), "invalid jobs are rejected without changing player choice")  # Validation.
	_check(int(_manager.assign_person_housing(first_person.uid, house.uid, 0) == 1 and first_person.housing_id == house.uid), "player can choose a specific house for one individual")  # Individual home.
	var family_before: Array[Person] = _manager.population.get_family_members(family_resident.family_id)  # Relatives before collective assignment.
	_check(int(_manager.assign_person_housing(family_resident.uid, house.uid, 1) == 1), "player can assign a house to an entire family")  # Family assignment action.
	var family_all_assigned: int = 1  # Assume all relatives updated.
	for relative: Person in family_before:  # Verify each member.
		if relative.housing_id != house.uid:  # Not assigned.
			family_all_assigned = 0  # Failure.
	_check(int(family_all_assigned == 1 and _manager.get_household_size(house.uid) >= family_before.size()), "whole family receives the player's chosen home and household occupancy updates")  # Family housing.
	var people_before_rest: int = _manager.population.people.size()  # Resident count before further arrival.
	var wait_for_new: int = 0  # Guard.
	while _manager.population.people.size() == people_before_rest and wait_for_new < 8:  # Wait for a brand-new person.
		_manager.population.advance(15.0)  # Advance arrival timer.
		wait_for_new += 1  # Bound.
	var newest: Person = _manager.population.get_people()[_manager.population.get_people().size() - 1]  # Most recent arrival.
	_check(int(newest.uid != first_person.uid and newest.job.is_empty() and newest.housing_id.is_empty()), "future arrivals still join without automatic jobs or homes even when houses exist")  # Ongoing arrival player control.
	_manager.save_state()  # Persist population assignments.
	var job_before: String = first_person.job  # Remember job before reload.
	var housing_before: String = first_person.housing_id  # Remember home before reload.
	var people_before_reload: int = _manager.population.people.size()  # Count before reload.
	_manager.reload_from_disk()  # Restore through actual game save.
	var reloaded_first: Person = _manager.population.get_person(first_person.uid)  # Same person by stable uid.
	_check(int(reloaded_first != null and reloaded_first.job == job_before and reloaded_first.housing_id == housing_before), "player-assigned job and housing persist for each resident")  # Assignments loaded.
	var unit_deployed_ok: int = 0  # Check deployed visitor unit restored without returning gift.
	var consumed_gift_returned: int = 0  # Ensure consumed unit earned no duplicate inventory after reload.
	for entity: Variant in _manager.deployed.values():  # Inspect persistent deployed cards.
		if (entity as PlacedEntity).entry_id == "spearman" and (entity as PlacedEntity).category == "units":  # Visitor-deployed spearman.
			unit_deployed_ok = 1  # Found on map.
	for gift: Variant in _manager.population.visitor_units:  # Inspect restored unspent inventory.
		if str((gift as Dictionary).get("uid", "")) == visitor_gift_uid:  # Spent gift reappeared.
			consumed_gift_returned = 1  # Failure.
	_check(int(unit_deployed_ok == 1 and consumed_gift_returned == 0), "deployed visitor unit persists on the map and consumed gift is not restored")  # Unit persistence.
	var reloaded_family_same: int = 1  # Verify family assignments restored.
	for relative: Person in family_before:  # All relatives should still share home.
		var restored_relative: Person = _manager.population.get_person(relative.uid)  # Locate relative by uid.
		if restored_relative == null or restored_relative.housing_id != house.uid:  # Missing or wrong home.
			reloaded_family_same = 0  # Failure.
	_check(int(_manager.population.people.size() == people_before_reload and reloaded_family_same == 1), "family members, skills and assignments survive save and load")  # Population persistence.
	_hud.toggle_menu("buildmenu", "people")  # Open real population roster.
	await process_frame  # Allow cards to be drawn.
	var cards: Array = _hud._layout()["cards"] as Array  # Visible resident cards.
	_check(int(cards.size() > 0 and cards[0].has("person")), "People category renders real persistent residents as individual cards")  # Roster cards.
	if cards.size() > 0:  # Interact with first visible resident.
		_click((cards[0] as Dictionary)["rect"].get_center())  # Click card.
		await process_frame  # Let detail panel paint and register controls.
		var selected_person: Person = _manager.population.get_person(_hud.selected_person_id)  # Opened person.
		_check(int(selected_person != null and _hud.menu_open == 1 and _hud._person_detail_rect.size.x > 0.0), "clicking a person card opens a detailed information panel")  # Detail opens.
		_check(int(_inside(_hud._person_detail_rect) == 1), "detailed person panel stays inside the game screen")  # Panel fits.
		var button_ids: Dictionary = {}  # Registered controls.
		for item: Variant in _hud._person_detail_buttons:  # Collect button ids.
			button_ids[str((item as Dictionary)["id"])] = 1  # Mark.
		_check(int(button_ids.has("job_prev") and button_ids.has("job_next") and button_ids.has("home_prev") and button_ids.has("home_next")), "detail panel exposes player-controlled job and housing buttons")  # Assignment controls.
		if selected_person != null and button_ids.has("job_next"):  # Exercise player button if paint registered it.
			var previous_job: String = selected_person.job  # Old job.
			for item: Variant in _hud._person_detail_buttons:  # Locate job_next button.
				var button_record: Dictionary = item as Dictionary  # Button record.
				if str(button_record["id"]) == "job_next":  # Next job.
					_hud._handle_person_detail_click((button_record["rect"] as Rect2).get_center())  # Simulate click.
					break  # Done.
			_check(int(selected_person.job != previous_job), "clicking Next Job in the person panel changes that person's job")  # Button action.
		if selected_person != null and button_ids.has("home_next"):  # Exercise player housing control.
			var previous_home: String = selected_person.housing_id  # Remember home before click.
			for item: Variant in _hud._person_detail_buttons:  # Locate home_next.
				var home_button: Dictionary = item as Dictionary  # Button record.
				if str(home_button["id"]) == "home_next":  # Next completed house or Unassigned.
					_hud._handle_person_detail_click((home_button["rect"] as Rect2).get_center())  # Simulate button click.
					break  # Done.
			_check(int(selected_person.housing_id != previous_home), "clicking Next Home in the person panel changes that person's assigned house")  # Housing button action.
		var family_card: Dictionary = {}  # Find visible family member card for collective controls.
		for visible_card: Variant in _hud._layout()["cards"] as Array:  # Search visible resident cards.
			var candidate: Dictionary = visible_card as Dictionary  # Card layout record.
			if candidate.has("person") and not (candidate["person"] as Person).family_id.is_empty():  # Family arrival member.
				family_card = candidate  # Use first available.
				break  # Done.
		if not family_card.is_empty():  # Exercise whole-family assignment button.
			_click((family_card["rect"] as Rect2).get_center())  # Open family member details.
			await process_frame  # Register family buttons.
			var family_target: Person = family_card["person"] as Person  # Selected relative.
			var family_buttons: Dictionary = {}  # Available controls for family member.
			for item: Variant in _hud._person_detail_buttons:  # Collect registered button ids.
				family_buttons[str((item as Dictionary)["id"])] = 1  # Mark button.
			if family_buttons.has("family_next"):  # Collective housing control exists.
				var family_home_before: String = family_target.housing_id  # Previous shared or selected home.
				for item: Variant in _hud._person_detail_buttons:  # Locate House Family button.
					var family_button: Dictionary = item as Dictionary  # Button record.
					if str(family_button["id"]) == "family_next":  # House Family action.
						_hud._handle_person_detail_click((family_button["rect"] as Rect2).get_center())  # Simulate click.
						break  # Done.
				var collective_ok: int = int(family_target.housing_id != family_home_before)  # Family moved or cleared.
				for relative: Person in _manager.population.get_family_members(family_target.family_id):  # Every member should share chosen option.
					if relative.housing_id != family_target.housing_id:  # Split households after collective click.
						collective_ok = 0  # Failure.
				_check(int(collective_ok == 1), "clicking House Family applies the player's next housing option to the whole family")  # Family UI action.
	_check(int(FileAccess.file_exists(save_path)), "population test uses isolated explicit save path")  # Safety assumption.
	_manager._clear_runtime_nodes()  # Remove HUD/layer.
	_manager.queue_free()  # Release controller.
	_world.queue_free()  # Release world.
	await process_frame  # Complete deferred frees.
	if FileAccess.file_exists(save_path):  # Clean only temp save.
		DirAccess.remove_absolute(save_path)  # Remove test artifact.
	print("[POPULATION TEST] checks=", _checks, " failures=", _failures)  # Report totals.
	quit(1 if _failures > 0 else 0)  # Non-zero on any failure.


# Checks rectangle containment within the HUD viewport.
func _inside(rect: Rect2) -> int:  # Small geometry helper.
	return int(rect.position.x >= -0.1 and rect.position.y >= -0.1 and rect.end.x <= _hud.size.x + 0.1 and rect.end.y <= _hud.size.y + 0.1)  # All edges on screen.
