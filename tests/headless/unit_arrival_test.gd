extends SceneTree  # Regression for independent random unit arrivals with no Build Menu purchases or gifts.

var _checks: int = 0  # Completed assertions.
var _failures: int = 0  # Failed assertions.
var _world: WorldRoot = null  # Independent full-screen world.
var _manager: ConstructionManager = null  # Isolated running system.
var _hud: BuildingHud = null  # HUD checked for absence of Units category.


# Defers asynchronous checks until SceneTree root exists.
func _init() -> void:  # SceneTree callback.
	call_deferred("_run_all")  # Start after engine setup.


# Records one named integer expectation.
func _check(state: int, label: String) -> void:  # Count assertion result.
	_checks += 1  # Count check.
	if state == 0:  # Zero marks failure.
		_failures += 1  # Count failure.
		print("[FAIL] ", label)  # Print expectation.


# Creates pressed keyboard events for checking Units shortcut removal.
func _key(code: Key) -> InputEventKey:  # Shortcut test helper.
	var event: InputEventKey = InputEventKey.new()  # Allocate key.
	event.keycode = code  # Set key code.
	event.pressed = 1 == 1  # Active press.
	return event  # Return key event.


# Runs pure scheduler tests and live manager/map persistence checks.
func _run_all() -> void:  # Verify random timing, type, position, free map spawning and no menu purchase.
	var save_path: String = OS.get_environment("TEMP").path_join("medieval_unit_arrival_test_save.json")  # Isolated test path.
	if FileAccess.file_exists(save_path):  # Clean prior test artifact.
		DirAccess.remove_absolute(save_path)  # Remove old artifact.
	var scheduler: UnitArrivalState = UnitArrivalState.new()  # Fresh persistent scheduler.
	_check(int(scheduler.time_until_next_unit >= UnitArrivalState.UNIT_SPAWN_INTERVAL_MIN and scheduler.time_until_next_unit <= UnitArrivalState.UNIT_SPAWN_INTERVAL_MIN + UnitArrivalState.UNIT_SPAWN_INTERVAL_SPAN and scheduler.units_arrived == 0), "new random unit timer starts within the irregular arrival window with no inventory")  # Fresh scheduler.
	var early: Array[String] = scheduler.advance(scheduler.time_until_next_unit - 0.1)  # Just before arrival deadline.
	_check(int(early.is_empty()), "no unit appears before its randomized deadline")  # Deadline.
	var first_batch: Array[String] = scheduler.advance(0.2)  # Cross first deadline.
	_check(int(first_batch.size() == 1 and UnitArrivalState.UNIT_TYPE_IDS.has(first_batch[0]) and scheduler.units_arrived == 1 and scheduler.time_until_next_unit > 0.0), "one random known unit kind arrives and next irregular timer begins")  # First arrival.
	var types_seen: Dictionary = {first_batch[0]: 1}  # Track random type variety.
	var positions_seen: Dictionary = {}  # Track random location variety.
	for arrival_index: int in range(12):  # Draw several independent scheduled units.
		var until_next: float = scheduler.time_until_next_unit + 0.01  # Exact next arrival wait.
		var types_now: Array[String] = scheduler.advance(until_next)  # Advance to next event.
		for unit_type: String in types_now:  # Record types produced.
			types_seen[unit_type] = 1  # Mark random kind.
			positions_seen[str(scheduler.random_grid_position(Vector2i(2, 2)))] = 1  # Draw random footprint location.
	_check(int(types_seen.size() >= 2 and positions_seen.size() >= 2 and scheduler.units_arrived >= 7), "unit kinds and grid positions vary randomly instead of following a fixed gift cycle")  # Random variety.
	var restored_scheduler: UnitArrivalState = UnitArrivalState.new()  # Restore target.
	restored_scheduler.load_data(scheduler.save_data())  # Serialize and reload RNG, timer and lifetime count.
	var deterministic: int = 1  # Compare identical future schedules.
	for sequence_index: int in range(3):  # Multiple subsequent events.
		var wait_time: float = scheduler.time_until_next_unit + 0.01  # Shared countdown.
		var left: Array[String] = scheduler.advance(wait_time)  # Original scheduler advance.
		var right: Array[String] = restored_scheduler.advance(wait_time)  # Restored scheduler advance.
		if left != right or absf(scheduler.time_until_next_unit - restored_scheduler.time_until_next_unit) > 0.0001:  # Compare event types and next timer.
			deterministic = 0  # Failure.
		if scheduler.random_grid_position(Vector2i(2, 2)) != restored_scheduler.random_grid_position(Vector2i(2, 2)):  # Compare random location sequence.
			deterministic = 0  # Failure.
	_check(int(deterministic == 1 and restored_scheduler.units_arrived == scheduler.units_arrived), "random unit schedule, RNG and map positions persist through serialization")  # Scheduler persistence.

	_world = WorldRoot.new()  # Real generated map for integration.
	get_root().add_child(_world)  # Add root map.
	_manager = ConstructionManager.new()  # Isolated controller.
	_manager.auto_attach_state = 0  # Disable autoload discovery in script test.
	get_root().add_child(_manager)  # Enter tree.
	_manager.attach_to_world(_world, save_path)  # Attach real terrain, population and random unit scheduler.
	_hud = _manager._hud  # Inspect menu category data.
	await process_frame  # Let HUD settle.
	_hud.size = Vector2(3840.0, 2160.0)  # Explicit screen size.
	_check(int(BuildingHud.MENUS.size() == 4 and str(BuildingHud.MENUS[0]["id"]) == "buildings" and str(BuildingHud.MENUS[1]["id"]) == "people" and str(BuildingHud.MENUS[2]["id"]) == "resources" and str(BuildingHud.MENUS[3]["id"]) == "search"), "top navigation separates Buildings, People, Resources and unified Card Search menus")  # Separate menus.
	_hud._input(_key(KEY_U))  # Removed Units shortcut must do nothing.
	_check(int(_hud.menu_open == 0), "pressing U no longer opens a Units menu")  # Shortcut removal.
	_hud.toggle_menu("buildings")  # Open Buildings-only menu.
	var buildings_only: Dictionary = _hud._layout()  # Layout from Buildings menu.
	_check(int(buildings_only["tabs"].is_empty() and buildings_only["cards"].size() > 0 and buildings_only["cards"].all(func(card): return card.has("definition"))), "Buildings menu has no category tabs and renders only building cards with no food, people, or unit cards")  # Buildings-only UI.
	_hud.close_menu()  # Close before map validation.
	for template_id: String in UnitArrivalState.UNIT_TYPE_IDS:  # Unit templates remain internal for world rendering only.
		var template: MenuEntry = _manager.menu_catalog.get_by_id(template_id)  # Internal unit template.
		_check(int(template.menu_id == "units" and template.placeable == 0 and template.cost.is_empty() and _manager.select_entry(template_id) == 0), "unit template cannot be bought or selected through Build Menu catalog path: " + template_id)  # No selection purchase path.
	var gold_before: int = int(_manager.bank.resources["gold"])  # Treasury before free random arrivals.
	var wood_before: int = int(_manager.bank.resources["wood"])  # Timber before arrivals.
	var stone_before: int = int(_manager.bank.resources["stone"])  # Stone before arrivals.
	var food_before: int = int(_manager.bank.resources["food"])  # Food before arrivals.
	for arrival_step: int in range(4):  # Schedule four independent random map arrivals.
		var wait_seconds: float = _manager.unit_arrivals.time_until_next_unit + 0.01  # Cross current deadline only.
		_manager._advance_unit_arrivals(wait_seconds)  # Spawn unit(s) through production driver.
	_check(int(_manager.deployed.size() >= 3), "random wandering units appear on the independent map without player purchase or menu selection")  # Map arrivals.
	var spawned_types: Dictionary = {}  # Verify types varied.
	var spawned_positions: Dictionary = {}  # Verify positions varied.
	var valid_unit_cards: int = 1  # Verify each deployed unit is complete.
	for item: Variant in _manager.deployed.values():  # Inspect automatically arrived units.
		var entity: PlacedEntity = item as PlacedEntity  # Map card record.
		var template: MenuEntry = _manager.menu_catalog.get_by_id(entity.entry_id)  # Rendering template.
		if entity.category != "units" or template == null or template.menu_id != "units":  # Wrong category/template.
			valid_unit_cards = 0  # Failure.
		spawned_types[entity.entry_id] = 1  # Record type.
		spawned_positions["%d:%d" % [entity.grid_x, entity.grid_y]] = 1  # Record location.
	_check(int(valid_unit_cards == 1 and spawned_types.size() >= 2 and spawned_positions.size() == _manager.deployed.size()), "random units use varied unit cards at distinct random positions")  # Random world variety.
	_check(int(_manager.occupancy.size() == _manager.deployed.size() * 4), "each random unit reserves its own two-by-two grid footprint")  # Map occupation.
	_check(int(int(_manager.bank.resources["gold"]) == gold_before and int(_manager.bank.resources["wood"]) == wood_before and int(_manager.bank.resources["stone"]) == stone_before and int(_manager.bank.resources["food"]) == food_before), "random unit arrivals deduct no resources because they are not bought or gifted")  # No economy change.
	_check(int(_manager.status_message.begins_with("A wandering") and not _manager.status_message.to_lower().contains("gift") and not _manager.status_message.to_lower().contains("visitor")), "random unit arrival notice uses no visitor or gift wording")  # Neutral arrival feedback.
	var original_units: Array[Dictionary] = []  # Snapshot persistent records.
	for item: Variant in _manager.deployed.values():  # Copy ids, types and sites.
		var entity: PlacedEntity = item as PlacedEntity  # Record.
		original_units.append(entity.to_save_data())  # Snapshot.
	var saved_timer: float = _manager.unit_arrivals.time_until_next_unit  # Snapshot random countdown.
	var saved_count: int = _manager.unit_arrivals.units_arrived  # Snapshot lifetime total.
	_manager.save_state()  # Persist random schedule and spawned unit map cards.
	_manager.reload_from_disk()  # Restore actual save.
	var restored_units: Array[Dictionary] = []  # Snapshot reloaded records.
	for item: Variant in _manager.deployed.values():  # Recollect restored units.
		restored_units.append((item as PlacedEntity).to_save_data())  # Snapshot.
	_check(int(str(restored_units) == str(original_units) and absf(_manager.unit_arrivals.time_until_next_unit - saved_timer) < 0.0001 and _manager.unit_arrivals.units_arrived == saved_count), "random unit map cards, next arrival timer and RNG lifetime persist across reload")  # Persistence.
	var saved_json: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(save_path)) as Dictionary  # Inspect JSON.
	_check(int((saved_json.get("unit_arrivals", {}) as Dictionary).has("time_until_next_unit") and not (saved_json.get("population", {}) as Dictionary).has("visitor_units")), "save stores independent random unit schedule and no visitor unit gifts")  # Save schema.
	var population_events: PopulationState = PopulationState.new()  # Verify resident arrivals remain independent.
	population_events.advance(4.0)  # First resident arrival.
	_check(int(population_events.people.size() == 1 and not population_events.last_event.to_lower().contains("unit") and not population_events.last_event.to_lower().contains("gift") and not population_events.save_data().has("visitor_units")), "resident arrivals mention neither unit gifts nor a Units menu, and population state holds no unit inventory")  # Independence.
	_manager._clear_runtime_nodes()  # Remove HUD/layer.
	_manager.queue_free()  # Release controller.
	_world.queue_free()  # Release generated world.
	await process_frame  # Complete deferred frees.
	if FileAccess.file_exists(save_path):  # Remove only isolated test save.
		DirAccess.remove_absolute(save_path)  # Clean artifact.
	print("[UNIT ARRIVAL TEST] checks=", _checks, " failures=", _failures)  # Report totals.
	quit(1 if _failures > 0 else 0)  # Non-zero on failure.
