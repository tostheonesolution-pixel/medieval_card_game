extends SceneTree  # Regression for explicit confirm/cancel placement controls, map clicks, Esc and cursor restoration.

var _checks: int = 0  # Completed assertions.
var _failures: int = 0  # Failed assertions.
var _manager: ConstructionManager = null  # Real construction controller.
var _hud: BuildingHud = null  # Actual HUD with placement controls.
var _world: WorldRoot = null  # Existing generated map.


# Defers tests until SceneTree root is ready.
func _init() -> void:  # SceneTree callback.
	call_deferred("_run_all")  # Start after initialization.


# Records one named integer expectation.
func _check(state: int, label: String) -> void:  # Count pass/fail without aborting.
	_checks += 1  # Count assertion.
	if state == 0:  # Zero marks failure.
		_failures += 1  # Count failure.
		print("[FAIL] ", label)  # Show failed expectation.


# Sends a real pressed HUD-space mouse button event.
func _hud_click(position: Vector2, mouse_button: int = MOUSE_BUTTON_LEFT) -> void:  # Drive explicit placement controls.
	var event: InputEventMouseButton = InputEventMouseButton.new()  # Allocate button event.
	event.position = position  # HUD coordinates.
	event.global_position = position  # Match global position.
	event.button_index = mouse_button  # Left or right.
	event.pressed = 1 == 1  # Press.
	_hud._input(event)  # Actual HUD input route.


# Sends a real pressed keyboard event through the HUD.
func _hud_key(code: Key) -> void:  # Test Escape cancellation.
	var event: InputEventKey = InputEventKey.new()  # Allocate key.
	event.keycode = code  # Logical key.
	event.pressed = 1 == 1  # Pressed.
	_hud._input(event)  # Actual HUD input route.


# Finds one legal site for a definition using production validation.
func _find_site(definition: BuildingDefinition) -> Vector2i:  # Scan existing terrain around center.
	for radius: int in range(0, 48):  # Expanding search.
		for oy: int in range(-radius, radius + 1):  # Rows.
			for ox: int in range(-radius, radius + 1):  # Columns.
				if _manager.evaluate_site(definition, 64 + ox, 64 + oy, 0) == "":  # Legal unoccupied land.
					return Vector2i(64 + ox, 64 + oy)  # Return site.
	return Vector2i(-999, -999)  # Failure sentinel.


# Converts a site's footprint center to world coordinates.
func _center_world(definition: BuildingDefinition, site: Vector2i) -> Vector2:  # Center placement preview.
	return TerrainProfile.ISLAND_ORIGIN + (Vector2(site) + Vector2(definition.size) * 0.5) * BuildingCatalog.GRID_SIZE  # World footprint center.


# Converts a world point to viewport coordinates for real map-click delivery.
func _screen_from_world(point: Vector2) -> Vector2:  # Camera inverse for click positions.
	return (point - _manager.camera.position) * _manager.camera.zoom.x + _manager.camera.get_viewport_rect().size * 0.5  # Screen coordinates under active 2D camera.


# Starts a placement at a legal map position.
func _arm_building(id: String) -> Dictionary:  # Select card, locate site and position preview.
	var definition: BuildingDefinition = _manager.catalog.get_by_id(id)  # Building template.
	_manager.select_building(id)  # Enter placement mode.
	var site: Vector2i = _find_site(definition)  # Valid empty site.
	var center: Vector2 = _center_world(definition, site)  # World footprint center.
	_manager.update_preview_at_world(center)  # Snap preview.
	_manager._update_cursor_state()  # Resolve placement cursor.
	return {"definition": definition, "site": site, "center": center}  # Prepared placement data.


# Verifies explicit controls, left click placement, right click/Escape/button cancellation and persistence.
func _run_all() -> void:  # Full placement workflow verification.
	var save_path: String = OS.get_environment("TEMP").path_join("medieval_placement_confirmation_test_save.json")  # Isolated save.
	if FileAccess.file_exists(save_path):  # Clean previous artifact.
		DirAccess.remove_absolute(save_path)  # Remove only isolated save.
	_world = WorldRoot.new()  # Full-screen existing world.
	get_root().add_child(_world)  # Direct root.
	_manager = ConstructionManager.new()  # Real controller.
	_manager.auto_attach_state = 0  # Isolated test.
	get_root().add_child(_manager)  # Enter tree.
	_manager.attach_to_world(_world, save_path)  # Install real HUD/layer/map.
	_hud = _manager._hud  # Actual HUD.
	await process_frame  # Let responsive Controls settle.
	_hud.size = Vector2(3840.0, 2160.0)  # Deterministic HUD scale.
	for resource_name: String in BankState.RESOURCE_ORDER:  # Fund isolated building tests.
		_manager.bank.resources[resource_name] = 1000  # Enough for every candidate.
	_manager.bank.level = 3  # Unlock expansion buildings.
	var cursor: GameCursor = _manager._cursor  # Real custom cursor.
	var scale: float = clampf(minf(_hud.size.x / 1920.0, _hud.size.y / 1080.0), 0.30, 4.0)  # Actual HUD scale.
	var controls: Dictionary = _hud._placement_hint_layout(scale)  # Explicit action button geometry.
	var hint: Rect2 = controls["hint"] as Rect2  # Placement HUD card.
	var confirm_rect: Rect2 = controls["confirm"] as Rect2  # Confirm button.
	var cancel_rect: Rect2 = controls["cancel"] as Rect2  # Cancel button.
	_check(int(confirm_rect.size.x > 0.0 and cancel_rect.size.x > 0.0 and hint.encloses(confirm_rect) and hint.encloses(cancel_rect) and Rect2(Vector2.ZERO, _hud.size).encloses(hint) and confirm_rect.end.x <= cancel_rect.position.x), "placement HUD exposes separate Confirm and Cancel buttons inside the on-screen hint card")  # Button layout.
	var first: Dictionary = _arm_building("cottage")  # Prepare first permanent building.
	_check(int(_manager.placement_active == 1 and _manager.preview_valid == 1 and _manager.placed.is_empty() and cursor.get_cursor_state() == GameCursor.STATE_HOVER), "selecting an available building shows valid preview and placement cursor before confirmation")  # Armed.
	var resources_before: Dictionary = _manager.bank.resources.duplicate()  # Snapshot economy.
	_hud._mouse_pos = confirm_rect.get_center()  # Pointer travels onto explicit Confirm control.
	_manager._process(0.016)  # Real frame update while hovering UI button.
	_check(int(_manager.preview_valid == 1 and _manager.preview_grid == first["site"] and _hud.is_over_placement_control() == 1), "hovering Confirm keeps the preview and selected map position unchanged instead of moving onto ocean under the HUD")  # Stable button confirmation.
	_hud_click(confirm_rect.get_center())  # Click explicit Confirm action.
	var first_plot: PlacedBuilding = _manager.placed.values()[0] as PlacedBuilding if _manager.placed.size() == 1 else null  # Result.
	_check(int(first_plot != null and first_plot.definition_id == "cottage" and first_plot.grid_x == int(first["site"].x) and first_plot.grid_y == int(first["site"].y) and first_plot.construction_progress == 0.0), "Confirm commits the object at the currently selected map position as a real placed building")  # Confirm permanent.
	_check(int(_manager.placement_active == 0 and _manager.selected_definition == null and _manager.preview_valid == 0 and _manager.occupancy.size() == 4 and cursor.get_cursor_state() == GameCursor.STATE_NORMAL), "successful confirmation exits placement, clears the preview and restores normal cursor mode immediately")  # Confirm closure.
	_check(int(int(_manager.bank.resources["gold"]) == int(resources_before["gold"]) - int((first["definition"] as BuildingDefinition).cost["gold"]) and int(_manager.bank.resources["wood"]) == int(resources_before["wood"]) - int((first["definition"] as BuildingDefinition).cost["wood"]) and int(_manager.bank.resources["stone"]) == int(resources_before["stone"]) - int((first["definition"] as BuildingDefinition).cost["stone"])), "confirmation deducts each construction resource exactly once")  # Payment.
	var saved_uid: String = first_plot.uid if first_plot != null else ""  # Persistent identity.
	_manager.reload_from_disk()  # Actual save roundtrip.
	var restored: PlacedBuilding = _manager.placed.get(saved_uid, null) as PlacedBuilding  # Restored building.
	_check(int(restored != null and restored.definition_id == "cottage" and restored.grid_x == int(first["site"].x) and restored.grid_y == int(first["site"].y)), "confirmed building is written to the game save and survives reload as a permanent world object")  # Permanent.
	var cancel_arm: Dictionary = _arm_building("farm")  # Arm second placement for explicit Cancel.
	var farm_definition: BuildingDefinition = cancel_arm["definition"] as BuildingDefinition  # Building template.
	var placed_before_cancel: Dictionary = _manager.placed.duplicate()  # Snapshot placed records.
	var occupancy_before_cancel: int = _manager.occupancy.size()  # Snapshot footprint.
	var bank_before_cancel: Dictionary = _manager.bank.resources.duplicate()  # Snapshot resources.
	var next_uid_before: int = _manager._next_uid  # No id consumed on cancellation.
	_check(int(_manager.placement_active == 1 and _manager.preview_valid == 1), "second building has a live valid preview before pressing Cancel")  # Armed cancel.
	_hud._mouse_pos = cancel_rect.get_center()  # Pointer travels onto explicit Cancel control.
	_manager._process(0.016)  # Real frame update while hovering UI button.
	_check(int(_manager.preview_valid == 1 and _manager.preview_grid == cancel_arm["site"]), "hovering Cancel also leaves selected map preview intact for cancellation")  # Stable cancellation.
	_hud_click(cancel_rect.get_center())  # Click explicit Cancel action.
	_check(int(_manager.placement_active == 0 and _manager.selected_definition == null and _manager.selected_entry == null and _manager.preview_valid == 0 and _manager.preview_reason.is_empty() and cursor.get_cursor_state() == GameCursor.STATE_NORMAL), "Cancel removes the placement preview immediately and returns to normal cursor mode")  # Explicit cancel.
	_check(int(_manager.placed.size() == placed_before_cancel.size() and _manager.occupancy.size() == occupancy_before_cancel and str(_manager.placed) == str(placed_before_cancel) and str(_manager.bank.resources) == str(bank_before_cancel) and _manager._next_uid == next_uid_before), "Cancel creates no object, reserves no cells, consumes no id and spends no resources")  # No state change.
	var right_arm: Dictionary = _arm_building("stonecutter")  # Arm third placement for right-click.
	var right_before: Dictionary = _manager.placed.duplicate()  # Snapshot before right click.
	var right_bank: Dictionary = _manager.bank.resources.duplicate()  # Snapshot economy.
	var right_event: InputEventMouseButton = InputEventMouseButton.new()  # Actual right-click event.
	right_event.button_index = MOUSE_BUTTON_RIGHT  # Right mouse.
	right_event.pressed = 1 == 1  # Pressed.
	right_event.position = _screen_from_world(right_arm["center"] as Vector2)  # Click over map.
	_manager.handle_placement_input(right_event)  # Production world input bridge.
	_check(int(_manager.placement_active == 0 and _manager.selected_definition == null and _manager.preview_valid == 0 and cursor.get_cursor_state() == GameCursor.STATE_NORMAL and str(_manager.placed) == str(right_before) and str(_manager.bank.resources) == str(right_bank)), "right-click cancels live placement without placing anything, spending resources or keeping the preview")  # Right cancel.
	var esc_arm: Dictionary = _arm_building("healer")  # Arm fourth placement for Escape.
	var esc_before: Dictionary = _manager.placed.duplicate()  # Snapshot before Escape.
	var esc_bank: Dictionary = _manager.bank.resources.duplicate()  # Snapshot economy.
	_check(int(_manager.placement_active == 1 and _manager.preview_valid == 1 and cursor.get_cursor_state() == GameCursor.STATE_CAST), "Healer placement is active with its contextual cursor before Escape")  # Armed ESC.
	_hud_key(KEY_ESCAPE)  # Actual Escape input.
	_check(int(_manager.placement_active == 0 and _manager.preview_valid == 0 and _manager.selected_definition == null and cursor.get_cursor_state() == GameCursor.STATE_NORMAL and str(_manager.placed) == str(esc_before) and str(_manager.bank.resources) == str(esc_bank)), "Escape cancels placement immediately, preserves world/economy and restores normal cursor")  # Escape cancel.
	var invalid_arm: Dictionary = _arm_building("farm")  # Arm placement to verify invalid confirmation feedback.
	_manager.update_preview_at_world(TerrainProfile.ISLAND_ORIGIN + Vector2(48.0, 48.0))  # Invalid ocean position.
	_manager._update_cursor_state()  # Blocked placement context.
	var invalid_placed_before: int = _manager.placed.size()  # Count before invalid click.
	_hud_click(confirm_rect.get_center())  # Confirm invalid preview.
	_check(int(_manager.placement_active == 1 and _manager.preview_valid == 0 and _manager.placed.size() == invalid_placed_before and _manager.status_message.begins_with("Cannot build:") and cursor.get_cursor_state() == GameCursor.STATE_BLOCKED), "Confirm refuses an invalid preview, explains why and leaves placement active without creating an object")  # Invalid blocked.
	_hud_click(cancel_rect.get_center())  # Cleanly leave blocked placement.
	var left_arm: Dictionary = _arm_building("farm")  # Arm valid final placement for direct left-click map confirmation.
	var farm_site: Vector2i = left_arm["site"] as Vector2i  # Selected valid site.
	var left_before_count: int = _manager.placed.size()  # Count before click.
	var left_gold_before: int = int(_manager.bank.resources["gold"])  # Gold before click.
	var left_click: InputEventMouseButton = InputEventMouseButton.new()  # Actual left-click event.
	left_click.button_index = MOUSE_BUTTON_LEFT  # Left mouse confirms.
	left_click.pressed = 1 == 1  # Pressed.
	left_click.position = _screen_from_world(left_arm["center"] as Vector2)  # Exact selected world position.
	_manager.handle_placement_input(left_click)  # Production world click path.
	var placed_farm: PlacedBuilding = null  # Locate confirmed farm.
	for item: Variant in _manager.placed.values():  # Search placed records.
		if (item as PlacedBuilding).definition_id == "farm":  # Newly placed farm.
			placed_farm = item as PlacedBuilding  # Keep result.
	_check(int(_manager.placed.size() == left_before_count + 1 and placed_farm != null and placed_farm.grid_x == farm_site.x and placed_farm.grid_y == farm_site.y and int(_manager.bank.resources["gold"]) == left_gold_before - int(farm_definition.cost["gold"])), "left-click confirms current placement at the selected map position and creates the permanent world object")  # Left confirm.
	_check(int(_manager.placement_active == 0 and _manager.selected_definition == null and _manager.preview_valid == 0 and cursor.get_cursor_state() == GameCursor.STATE_NORMAL), "left-click confirmation also clears preview state and returns to normal cursor")  # Left closure.
	var final_uid: String = placed_farm.uid if placed_farm != null else ""  # Identity to reload.
	_manager.reload_from_disk()  # Save roundtrip after click.
	var final_plot: PlacedBuilding = _manager.placed.get(final_uid, null) as PlacedBuilding  # Restored clicked building.
	_check(int(_manager.placed.size() == 2 and final_plot != null and final_plot.definition_id == "farm" and final_plot.grid_x == farm_site.x and final_plot.grid_y == farm_site.y), "left-click-confirmed building persists with exact position after save reload")  # Click permanent.
	_manager._clear_runtime_nodes()  # Remove HUD/layers.
	_manager.queue_free()  # Release controller.
	_world.queue_free()  # Release map.
	await process_frame  # Finish deferred frees.
	if FileAccess.file_exists(save_path):  # Clean isolated save.
		DirAccess.remove_absolute(save_path)  # Remove artifact.
	print("[PLACEMENT CONFIRM TEST] checks=", _checks, " failures=", _failures)  # Report totals.
	quit(1 if _failures > 0 else 0)  # Non-zero on failure.
