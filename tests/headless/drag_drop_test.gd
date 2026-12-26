extends SceneTree  # Regression for unified mouse drag/drop placement and existing map-card relocation.

var _checks: int = 0  # Completed assertions.
var _failures: int = 0  # Failed assertions.
var _world: WorldRoot = null  # Independent generated world.
var _manager: ConstructionManager = null  # Real controller.
var _hud: BuildingHud = null  # Actual card/drag input interface.
var _cursor: GameCursor = null  # Custom contextual pointer.


# Defers checks until SceneTree root exists.
func _init() -> void:  # SceneTree callback.
	call_deferred("_run_all")  # Start after setup.


# Records one named integer expectation.
func _check(state: int, label: String) -> void:  # Count pass/fail without aborting.
	_checks += 1  # Count assertion.
	if state == 0:  # Zero marks failure.
		_failures += 1  # Count failure.
		print("[FAIL] ", label)  # Show failed expectation.


# Sends one real HUD-space mouse button event directly to the HUD input route.
func _button(pos: Vector2, pressed_state: int, button_index: int = MOUSE_BUTTON_LEFT) -> void:  # Press/release helper.
	var event: InputEventMouseButton = InputEventMouseButton.new()  # Allocate event.
	event.position = pos  # Viewport coordinates.
	event.global_position = pos  # Match global.
	event.button_index = button_index  # Left/right.
	event.pressed = pressed_state == 1  # Integer flag to pressed event state.
	_hud._input(event)  # Actual HUD input handler.


# Sends one real HUD-space pointer motion event.
func _move(pos: Vector2) -> void:  # Motion helper.
	var event: InputEventMouseMotion = InputEventMouseMotion.new()  # Allocate motion.
	event.position = pos  # Viewport coordinates.
	event.global_position = pos  # Match global.
	_hud._input(event)  # Actual HUD input handler.


# Converts a world point to viewport coordinates under the current 2D camera.
func _screen_of(world_pos: Vector2) -> Vector2:  # Inverse camera transform.
	return (world_pos - _manager.camera.position) * _manager.camera.zoom.x + _manager.camera.get_viewport_rect().size * 0.5  # Screen coordinate.


# Finds nearest legal unoccupied terrain for a footprint in isolated test world.
func _find_site(cells: Vector2i, anchor: Vector2i = Vector2i(78, 78), exclude: Rect2i = Rect2i()) -> Vector2i:  # Real terrain/occupancy validation.
	for radius: int in range(0, 42):  # Expand search.
		for oy: int in range(-radius, radius + 1):  # Rows.
			for ox: int in range(-radius, radius + 1):  # Columns.
				var candidate: Vector2i = Vector2i(anchor.x + ox, anchor.y + oy)  # Candidate top-left cell.
				if exclude.size.x > 0 and Rect2i(candidate, cells).intersects(exclude):  # Exclude source being relocated.
					continue  # Choose a genuinely different destination.
				if _manager.evaluate_site_cells(cells, candidate.x, candidate.y) == "":  # Legal unoccupied tile.
					return Vector2i(anchor.x + ox, anchor.y + oy)  # Nearest site.
	return Vector2i(-999, -999)  # Failure sentinel.


# Converts a footprint site into its exact screen center.
func _site_screen(site: Vector2i, cells: Vector2i) -> Vector2:  # Pointer target that snaps to chosen site.
	var world_center: Vector2 = TerrainProfile.ISLAND_ORIGIN + (Vector2(site) + Vector2(cells) * 0.5) * BuildingCatalog.GRID_SIZE  # Footprint world center.
	return _screen_of(world_center)  # Viewport center.


# Starts dragging a visible HUD card with real press + pointer threshold motion.
func _start_card_drag(card: Dictionary) -> Vector2:  # From menu inventory toward map.
	var press_pos: Vector2 = (card["rect"] as Rect2).get_center()  # Card center.
	_button(press_pos, 1)  # Mouse press deferred until release/drag threshold.
	var drag_pos: Vector2 = press_pos + Vector2(42.0, 20.0)  # Clear drag intent.
	_move(drag_pos)  # HUD starts manager card drag and closes drawer.
	return press_pos  # Return original press for diagnostics.


# Opens an inventory drawer if it is not already the active visible menu.
func _show_menu(menu_id: String) -> void:  # Supports drawer staying open through cancelled drags.
	if _hud.menu_open == 1 and _hud.active_menu == menu_id:  # Already visible.
		return  # Keep current drawer and cards.
	_hud.toggle_menu(menu_id)  # Open or switch to requested catalog.


# Starts an existing placed card relocation with real map press and motion events.
func _start_map_drag(screen_pos: Vector2) -> void:  # Pointer must be over placed card.
	var press: InputEventMouseButton = InputEventMouseButton.new()  # Map card press.
	press.position = screen_pos  # Viewport point.
	press.global_position = screen_pos  # Global point.
	press.button_index = MOUSE_BUTTON_LEFT  # Primary.
	press.pressed = 1 == 1  # Pressed.
	_manager.handle_placement_input(press)  # Layer bridge receives unhandled map press.
	_move(screen_pos + Vector2(32.0, 12.0))  # Cross threshold; HUD manages active drag.


# Finds one named building card in the open Buildings drawer.
func _building_card(id: String) -> Dictionary:  # Card data for real HUD drag.
	for item: Variant in _hud._layout()["cards"] as Array:  # Visible cards.
		var card: Dictionary = item as Dictionary  # Layout record.
		if card.has("definition") and (card["definition"] as BuildingDefinition).id == id:  # Matching building.
			return card  # Found.
	return {}  # Missing.


# Exercises all drag/drop requirements on the real generated world and HUD.
func _run_all() -> void:  # Full regression.
	var save_path: String = OS.get_environment("TEMP").path_join("medieval_drag_drop_test_save.json")  # Isolated save.
	if FileAccess.file_exists(save_path):  # Clean artifact.
		DirAccess.remove_absolute(save_path)  # Remove only test save.
	_world = WorldRoot.new()  # Existing full-screen world.
	get_root().add_child(_world)  # Direct root, never nested in UI.
	_manager = ConstructionManager.new()  # Real controller.
	_manager.auto_attach_state = 0  # Isolate test.
	get_root().add_child(_manager)  # Enter tree.
	_manager.attach_to_world(_world, save_path)  # Install actual HUD/layer/catalogs.
	_hud = _manager._hud  # Actual UI.
	_cursor = _manager._cursor  # Actual contextual cursor.
	await process_frame  # Let layout settle.
	_hud.size = Vector2(3840.0, 2160.0)  # Explicit two-times UI scale.
	for resource_name: String in BankState.RESOURCE_ORDER:  # Isolated economy for new building drag.
		_manager.bank.resources[resource_name] = 1000  # Rich test economy.
	_manager.bank.level = 3  # Unlock test buildings.
	_manager.performance.tier = PerformanceGovernor.TIER_CRITICAL  # Prove drag has no throttled preview delay.
	_manager.performance._evaluation_elapsed = -100.0  # Hold critical tier during synchronous test.
	var cottage: BuildingDefinition = _manager.catalog.get_by_id("cottage")  # New drag building.
	_show_menu("buildings")  # Existing card inventory.
	var cottage_card: Dictionary = _building_card("cottage")  # Actual visible card.
	var card_press: Vector2 = (cottage_card["rect"] as Rect2).get_center()  # Press point.
	_button(card_press, 1)  # Press without moving yet.
	_check(int(_hud.menu_open == 1 and _manager.placement_active == 0 and _manager.drag_active == 0 and not _hud._menu_press_card.is_empty() and _hud._highlighted_card_key() == "definition:cottage"), "pressing a menu card defers its click while mouse is still, paints a subtle warm source highlight and begins no premature placement")  # Press pending.
	_move(card_press + Vector2(42.0, 20.0))  # Cross card drag threshold.
	_manager._update_cursor_state()  # Refresh contextual pointer for drag state.
	_check(int(_manager.drag_active == 1 and _manager.drag_mode == "new_building" and _manager.placement_active == 1 and _manager.selected_definition == cottage and _hud.menu_open == 1 and _hud._highlighted_card_key() == "definition:cottage" and _hud._drag_source_key == "definition:cottage" and _cursor.get_cursor_state() == "grab"), "dragging Timber Cottage keeps inventory visible with warm selected-card halo active while grab ghost preview starts")  # New drag active.
	var site_a: Vector2i = _find_site(Vector2i(2, 2))  # Legal drop site A.
	var drop_a: Vector2 = _site_screen(site_a, Vector2i(2, 2))  # Pointer screen target.
	_move(drop_a)  # Move while held.
	var pointer_world_a: Vector2 = _manager.world_from_screen(drop_a)  # Exact expected pointer world.
	_check(int(_manager._cursor_world.is_equal_approx(pointer_world_a) and _manager.preview_grid == site_a and _manager.preview_valid == 1 and _manager.status_message.begins_with("Dragging")), "new building preview follows the held pointer immediately, snaps to valid drop site and highlights green even at critical repaint tier")  # Smooth valid preview.
	var frame_point: Vector2 = Vector2(1600.0, 1000.0)  # In-window pointer position for real frame update.
	get_root().warp_mouse(frame_point)  # Align actual viewport pointer with frame update.
	await process_frame  # Real rendered frame while drag remains held.
	await process_frame  # Let viewport pointer coordinate settle into camera mouse position.
	var frame_world: Vector2 = _manager.camera.get_global_mouse_position()  # Camera already returns world coordinates under pointer.
	var frame_ok: int = int(_manager.drag_active == 1 and _manager._cursor_world.is_equal_approx(frame_world) and _manager.preview_grid == _manager.snap_to_grid(frame_world, Vector2i(2, 2)))  # Check.
	_check(int(frame_ok == 1), "active dragged preview also stays synchronized on every rendered game frame in held pointer position")  # Frame sync.
	_move(drop_a)  # Return held pointer to valid synthetic drop target.
	var before_build: Dictionary = _manager.bank.resources.duplicate()  # Resource snapshot.
	_button(drop_a, 0)  # Release left mouse drops.
	var first_plot: PlacedBuilding = _manager.placed.values()[0] as PlacedBuilding if _manager.placed.size() == 1 else null  # Result.
	_check(int(first_plot != null and first_plot.definition_id == "cottage" and first_plot.grid_x == site_a.x and first_plot.grid_y == site_a.y and _manager.drag_active == 0 and _manager.placement_active == 0 and _manager.preview_valid == 0 and _manager.occupancy.size() == 4 and _hud.menu_open == 0 and _hud._highlighted_card_key().is_empty()), "releasing on valid map terrain places a persistent building, reserves footprint, closes drawer and clears source halo/drag/preview state")  # Drop valid.
	_check(int(int(_manager.bank.resources["gold"]) == int(before_build["gold"]) - int(cottage.cost["gold"]) and int(_manager.bank.resources["wood"]) == int(before_build["wood"]) - int(cottage.cost["wood"]) and int(_manager.bank.resources["stone"]) == int(before_build["stone"]) - int(cottage.cost["stone"]) and int(_manager.bank.resources["food"]) == int(before_build["food"])), "drag drop charges each new building cost exactly once on successful release")  # Cost once.
	_check(int(_cursor.get_cursor_state() == "normal"), "successful drop returns immediately to normal cursor mode")  # Cursor.
	var first_uid: String = first_plot.uid if first_plot != null else ""  # Stable id.
	# Escape cancels a new card drag without charging, consuming IDs or placing.
	_show_menu("buildings")  # Reopen inventory.
	var cancel_card: Dictionary = _building_card("farm")  # Different affordable building.
	_start_card_drag(cancel_card)  # New drag transaction.
	var cancel_site: Vector2i = _find_site(Vector2i(3, 2))  # Legal but must never place.
	_move(_site_screen(cancel_site, Vector2i(3, 2)))  # Move to valid map position.
	var bank_before_escape: Dictionary = _manager.bank.resources.duplicate()  # Snapshot.
	var next_before_escape: int = _manager._next_uid  # Id allocator snapshot.
	var esc: InputEventKey = InputEventKey.new()  # Escape event.
	esc.keycode = KEY_ESCAPE  # Cancel key.
	esc.pressed = 1 == 1  # Pressed.
	_hud._input(esc)  # Actual HUD route cancels active drag.
	_check(int(_manager.drag_active == 0 and _manager.placement_active == 0 and _manager.selected_definition == null and _manager.placed.size() == 1 and _manager.occupancy.size() == 4 and str(_manager.bank.resources) == str(bank_before_escape) and _manager._next_uid == next_before_escape and _cursor.get_cursor_state() == "normal" and _hud.menu_open == 1 and _hud._highlighted_card_key().is_empty()), "Escape cancels new-card drag, removes preview/source halo and restores cursor and inventory with no object, charge or id consumed")  # Escape cancel new.
	# Right-click cancels a new drag.
	_show_menu("buildings")  # Drawer already open after cancel; keep same tab.
	_start_card_drag(_building_card("farm"))  # Start new farm drag.
	var farm_cancel_site: Vector2i = _find_site(Vector2i(3, 2))  # Valid site.
	_move(_site_screen(farm_cancel_site, Vector2i(3, 2)))  # Hover valid.
	_button(_hud._mouse_pos, 1, MOUSE_BUTTON_RIGHT)  # Right click.
	_check(int(_manager.drag_active == 0 and _manager.placement_active == 0 and _manager.placed.size() == 1 and _manager.occupancy.size() == 4 and str(_manager.bank.resources) == str(bank_before_escape) and _cursor.get_cursor_state() == "normal" and _hud.menu_open == 1 and _hud._highlighted_card_key().is_empty()), "right-click cancels held new-card drag safely without spending resources or placing, clears halo and keeps inventory open")  # Right cancel.
	# Invalid new building drop overlapping the cottage cancels with red invalid preview.
	_show_menu("buildings")  # Keep/open inventory.
	_start_card_drag(_building_card("farm"))  # New farm drag.
	var occupied_screen: Vector2 = _site_screen(site_a, Vector2i(2, 2))  # Over existing cottage.
	_move(occupied_screen)  # Invalid overlap.
	_check(int(_manager.preview_valid == 0 and not _manager.preview_reason.is_empty() and _manager.drag_active == 1), "overlapping building preview highlights invalid with a concrete reason while pointer remains held")  # Invalid preview.
	_button(occupied_screen, 0)  # Release on invalid target.
	_check(int(_manager.drag_active == 0 and _manager.placement_active == 0 and _manager.preview_valid == 0 and _manager.placed.size() == 1 and _manager._next_uid == next_before_escape and str(_manager.bank.resources) == str(bank_before_escape) and _manager.status_message.begins_with("Cannot drop:" ) and _cursor.get_cursor_state() == "normal" and _hud.menu_open == 1 and _hud._highlighted_card_key().is_empty()), "releasing new building on invalid overlap cancels cleanly, clears halo and keeps inventory for retry with no placement, spending or id consumption")  # Invalid drop new.
	# Register temporary placeable cards for humans, animals, food and resources in shared inventory/search.
	var generic_specs: Array[Dictionary] = [{"id": "drag_human", "menu": "people", "name": "Drag Human", "icon": "farmer", "category": CardCategory.PEOPLE}, {"id": "drag_animal", "menu": "animals", "name": "Drag Animal", "icon": "grain", "category": CardCategory.ANIMALS}, {"id": "drag_food", "menu": "food", "name": "Drag Food", "icon": "bread", "category": CardCategory.FOOD}, {"id": "drag_resource", "menu": "resources", "name": "Drag Resource", "icon": "gold", "category": CardCategory.RESOURCES}]  # Every requested generic object type.
	var generic_bank: String = str(_manager.bank.resources)  # No generic card charges.
	var generic_created: Array[Dictionary] = []  # Created entity records/specs for move checks.
	for spec: Dictionary in generic_specs:  # Each generic type uses same drag/drop pipeline.
		_manager.menu_catalog._add(str(spec["id"]), str(spec["menu"]), str(spec["name"]), "Temporary drag-drop regression placeable.", str(spec["icon"]), Color("c7a35a"), "Place", "", "", "Drag test", "Temporary drag-drop card.", 1, {})  # Runtime inventory card.
		_show_menu("search")  # Unified card browser shows all categories.
		_hud.search_query = str(spec["name"])  # Unique name.
		_hud.search_category = str(spec["category"])  # Category filter.
		_hud.scroll_row = 0  # First result.
		var result_cards: Array = _hud._layout()["cards"] as Array  # Visible result card.
		_check(int(result_cards.size() == 1 and (result_cards[0] as Dictionary).has("entry")), "existing search/inventory exposes placeable %s card for dragging" % str(spec["category"]))  # Inventory integration.
		_start_card_drag(result_cards[0] as Dictionary)  # Drag from card search.
		_check(int(_hud.menu_open == 1 and _hud._highlighted_card_key() == "entry:" + str(spec["id"]) and _manager.drag_active == 1), "%s inventory source stays visible with a subtle warm halo while its map ghost is dragged" % str(spec["category"]))  # Generic source visual.
		var site: Vector2i = _find_site(Vector2i(2, 2))  # Legal unique site.
		var target_screen: Vector2 = _site_screen(site, Vector2i(2, 2))  # Pointer target.
		_move(target_screen)  # Follow pointer immediately.
		var immediate_world_ok: int = int(_manager._cursor_world.is_equal_approx(_manager.world_from_screen(target_screen)) and _manager.preview_valid == 1 and _manager.preview_grid == site and _manager.drag_mode == "new_entry")  # Immediate preview.
		var before_count: int = _manager.deployed.size()  # Count before drop.
		_button(target_screen, 0)  # Drop valid.
		var newest: PlacedEntity = _manager.deployed.values()[_manager.deployed.size() - 1] as PlacedEntity if _manager.deployed.size() == before_count + 1 else null  # Result.
		_check(int(immediate_world_ok == 1 and newest != null and newest.entry_id == str(spec["id"]) and newest.category == str(spec["menu"]) and newest.grid_x == site.x and newest.grid_y == site.y and _manager.drag_active == 0 and _manager.placement_active == 0 and _hud.menu_open == 0 and _hud._highlighted_card_key().is_empty()), "%s card tracks pointer, keeps selected-card highlight while held and drops into a permanent placed card through shared entry pipeline" % str(spec["category"]))  # Dropped generic.
		if newest != null:  # Preserve for relocation checks.
			generic_created.append({"entity": newest, "spec": spec, "original": site})  # Keep record.
	_check(int(str(_manager.bank.resources) == generic_bank and _manager.placed.size() == 1 and _manager.deployed.size() == 4 and _manager.occupancy.size() == 4 + 16), "dragging and dropping humans, animals, food and resources integrates with inventory without double-charging buildings or charging temporary entry cards")  # Counts/resources.
	# Relocate every created generic map entity using actual mouse press/motion/release.
	for item: Dictionary in generic_created:  # Move each category.
		var entity: PlacedEntity = item["entity"] as PlacedEntity  # Persistent record.
		var old_site: Vector2i = Vector2i(entity.grid_x, entity.grid_y)  # Original.
		var old_uid: String = entity.uid  # Persistent identity.
		var start_center: Vector2 = _manager.get_entity_world_center(entity)  # Grab point at card center.
		_start_map_drag(_screen_of(start_center))  # Press + threshold.
		_check(int(_manager.drag_active == 1 and _manager.drag_mode == "move_entry" and _manager.drag_source_uid == old_uid and _manager.selected_entry.id == str((item["spec"] as Dictionary)["id"])), "existing %s map card lifts from its footprint into entry preview" % str((item["spec"] as Dictionary)["category"]))  # Entry lifted.
		var new_site: Vector2i = _find_site(Vector2i(2, 2), Vector2i(78, 78), Rect2i(old_site, Vector2i(2, 2)))  # New legal free location different from source.
		var target_pos: Vector2 = _site_screen(new_site, Vector2i(2, 2))  # Screen target.
		_move(target_pos)  # Follow pointer.
		_check(int(_manager._cursor_world.is_equal_approx(_manager.world_from_screen(target_pos)) and _manager.preview_grid == new_site and _manager.preview_valid == 1), "dragged %s follows pointer precisely and previews destination footprint" % str((item["spec"] as Dictionary)["category"]))  # Follow.
		var resources_before_move: Dictionary = _manager.bank.resources.duplicate()  # Must not charge on move.
		_button(target_pos, 0)  # Drop relocation.
		var old_owner: String = str(_manager.occupancy.get(old_site, ""))  # Original top-left cell must no longer belong to entity.
		var new_owner: String = str(_manager.occupancy.get(new_site, ""))  # New top-left owner.
		_check(int(_manager.deployed.get(old_uid, null) == entity and entity.grid_x == new_site.x and entity.grid_y == new_site.y and old_owner != old_uid and new_owner == old_uid and _manager.deployed.size() == 4 and str(_manager.bank.resources) == str(resources_before_move) and _manager.drag_active == 0 and _manager.placement_active == 0), "dropping moved %s preserves uid/category, updates occupancy and spends no resources" % str((item["spec"] as Dictionary)["category"]))  # Entry moved.
	# Relocate existing building and preserve construction state/id.
	first_plot.construction_progress = 0.35  # In-progress stage must survive move.
	var building_start_center: Vector2 = _manager.get_plot_world_center(first_plot)  # Grab at center.
	var bank_before_moves: Dictionary = _manager.bank.resources.duplicate()  # Move is free.
	_start_map_drag(_screen_of(building_start_center))  # Lift existing building.
	_check(int(_manager.drag_active == 1 and _manager.drag_mode == "move_building" and _manager.drag_source_uid == first_uid and _manager.occupancy.size() == 16), "existing building lifts off its own footprint without self-overlap and frees its four cells for relocation")  # Building lifted.
	var building_target: Vector2i = _find_site(Vector2i(2, 2), Vector2i(78, 78), Rect2i(site_a, Vector2i(2, 2)))  # New legal building destination different from lifted source.
	var building_target_screen: Vector2 = _site_screen(building_target, Vector2i(2, 2))  # Screen.
	_move(building_target_screen)  # Follow pointer.
	_manager._update_cursor_state()  # Resolve contextual cursor.
	_check(int(_manager._cursor_world.is_equal_approx(_manager.world_from_screen(building_target_screen)) and _manager.preview_grid == building_target and _manager.preview_valid == 1 and _cursor.get_cursor_state() == GameCursor.STATE_GRAB), "existing building ghost follows pointer immediately, highlights valid target and uses grab cursor")  # Follow building.
	_button(building_target_screen, 0)  # Drop.
	_check(int(_manager.placed.get(first_uid, null) == first_plot and first_plot.grid_x == building_target.x and first_plot.grid_y == building_target.y and is_equal_approx(first_plot.construction_progress, 0.35) and first_plot.construction_duration == cottage.build_seconds and str(_manager.occupancy.get(building_target, "")) == first_uid and str(_manager.occupancy.get(site_a, "")) != first_uid and str(_manager.bank.resources) == str(bank_before_moves) and _manager.status_message == "Moved Timber Cottage"), "dropping relocated building preserves uid, construction progress/duration, updates grid occupancy and spends no resources")  # Building moved.
	# Right-click cancels relocation and restores original footprint.
	var cancel_center: Vector2 = _manager.get_plot_world_center(first_plot)  # Current center.
	_start_map_drag(_screen_of(cancel_center))  # Lift again.
	var cancel_target: Vector2i = _find_site(Vector2i(2, 2), Vector2i(78, 78), Rect2i(building_target, Vector2i(2, 2)))  # Alternative valid destination.
	_move(_site_screen(cancel_target, Vector2i(2, 2)))  # Valid hover.
	_button(_hud._mouse_pos, 1, MOUSE_BUTTON_RIGHT)  # Right click cancel.
	_check(int(_manager.drag_active == 0 and _manager.placement_active == 0 and first_plot.grid_x == building_target.x and first_plot.grid_y == building_target.y and str(_manager.occupancy.get(building_target, "")) == first_uid and _manager.occupancy.size() == 4 + 16 and _cursor.get_cursor_state() == "normal"), "right-click cancels building relocation, restore original occupancy and normal cursor")  # Right cancel move.
	# Invalid overlap relocation cancels and restores original cells.
	var occupied_entity: PlacedEntity = (generic_created[0] as Dictionary)["entity"] as PlacedEntity  # Human card footprint.
	_start_map_drag(_screen_of(_manager.get_plot_world_center(first_plot)))  # Lift building.
	var overlap_screen: Vector2 = _site_screen(Vector2i(occupied_entity.grid_x, occupied_entity.grid_y), Vector2i(2, 2))  # Over entity.
	_move(overlap_screen)  # Invalid overlap.
	_check(int(_manager.preview_valid == 0 and _manager.preview_reason.contains("Blocked by another building") and _manager.drag_active == 1), "overlapping relocated building preview highlights invalid red state with blocked-by-building reason")  # Overlap invalid.
	_button(overlap_screen, 0)  # Invalid release cancels.
	_check(int(_manager.drag_active == 0 and _manager.placement_active == 0 and first_plot.grid_x == building_target.x and first_plot.grid_y == building_target.y and str(_manager.occupancy.get(building_target, "")) == first_uid and _manager.occupancy.size() == 4 + 16 and _manager.status_message.begins_with("Cannot drop:") and str(_manager.bank.resources) == str(bank_before_moves)), "invalid building drop cancels automatically, restores original footprint and changes no resources")  # Invalid move restore.
	# Outside-map relocation cancels and restores.
	_start_map_drag(_screen_of(_manager.get_plot_world_center(first_plot)))  # Lift.
	var outside_world: Vector2 = TerrainProfile.ISLAND_ORIGIN - Vector2(250.0, 250.0)  # Far beyond world bounds.
	_move(_screen_of(outside_world))  # Outside target.
	_check(int(_manager.preview_valid == 0 and _manager.preview_reason == "Outside the map" and _manager.drag_active == 1), "dragging outside map bounds highlights invalid with Outside the map reason")  # Outside.
	_button(_hud._mouse_pos, 0)  # Drop invalid outside.
	_check(int(_manager.drag_active == 0 and first_plot.grid_x == building_target.x and first_plot.grid_y == building_target.y and str(_manager.occupancy.get(building_target, "")) == first_uid and _manager.occupancy.size() == 4 + 16), "outside-map building drop cancels and restores original position")  # Outside cancel.
	# Persistence after building and all category relocations.
	var expected_entities: String = str(_manager.deployed.keys())  # Stable entities.
	_manager.save_state()  # Persist all moved coordinates.
	_manager.reload_from_disk()  # Actual restore.
	var restored_plot: PlacedBuilding = _manager.placed.get(first_uid, null) as PlacedBuilding  # Reloaded building.
	var entities_ok: int = 1  # All moved entities restored exactly.
	for item: Dictionary in generic_created:  # Check each moved entity.
		var expected_entity: PlacedEntity = item["entity"] as PlacedEntity  # Original mutable reference still at destination.
		var restored_entity: PlacedEntity = _manager.deployed.get(expected_entity.uid, null) as PlacedEntity  # Reloaded.
		if restored_entity == null or restored_entity.grid_x != expected_entity.grid_x or restored_entity.grid_y != expected_entity.grid_y or restored_entity.category != expected_entity.category:  # Compare.
			entities_ok = 0  # Failure.
	_check(int(restored_plot != null and restored_plot.grid_x == building_target.x and restored_plot.grid_y == building_target.y and is_equal_approx(restored_plot.construction_progress, 0.35) and _manager.deployed.size() == 4 and str(_manager.deployed.keys()) == expected_entities and entities_ok == 1 and _manager.occupancy.size() == 4 + 16 and _manager.drag_active == 0 and _manager.placement_active == 0), "relocated building and human/animal/food/resource cards persist with ids, positions, progress and occupancy after save reload")  # Persistence.
	_manager._clear_runtime_nodes()  # Release UI/layers.
	_manager.queue_free()  # Release controller.
	_world.queue_free()  # Release map.
	await process_frame  # Complete deferred frees.
	if FileAccess.file_exists(save_path):  # Clean isolated artifact.
		DirAccess.remove_absolute(save_path)  # Remove only test save.
	print("[DRAG DROP TEST] checks=", _checks, " failures=", _failures)  # Report totals.
	quit(1 if _failures > 0 else 0)  # Exit status.
