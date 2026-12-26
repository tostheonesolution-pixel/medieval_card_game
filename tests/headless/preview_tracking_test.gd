extends SceneTree  # Regression for immediate zero-delay placement preview tracking across every placeable card type.

var _checks: int = 0  # Completed assertions.
var _failures: int = 0  # Failed assertions.
var _manager: ConstructionManager = null  # Real construction/placement controller.
var _hud: BuildingHud = null  # Actual HUD and placement hint controls.
var _world: WorldRoot = null  # Independent generated map.
var _camera: WorldCamera = null  # Existing full-screen 2D camera.


# Defers checks until the SceneTree root is ready.
func _init() -> void:  # SceneTree callback.
	call_deferred("_run_all")  # Start after initialization.


# Records one named integer expectation.
func _check(state: int, label: String) -> void:  # Count pass/fail without aborting.
	_checks += 1  # Count assertion.
	if state == 0:  # Zero marks failure.
		_failures += 1  # Count failure.
		print("[FAIL] ", label)  # Show failed expectation.


# Sends pointer motion through the actual world input bridge without any waiting.
func _motion(screen_pos: Vector2) -> void:  # Immediate event-time preview path.
	var event: InputEventMouseMotion = InputEventMouseMotion.new()  # Motion event.
	event.position = screen_pos  # Viewport coordinates.
	event.global_position = screen_pos  # Match global.
	_manager._layer._unhandled_input(event)  # Same bridge used by real pointer input.


# Finds one legal building site.
func _find_site(definition: BuildingDefinition) -> Vector2i:  # Production site validation.
	for radius: int in range(0, 48):  # Expand around island center.
		for oy: int in range(-radius, radius + 1):  # Rows.
			for ox: int in range(-radius, radius + 1):  # Columns.
				if _manager.evaluate_site(definition, 64 + ox, 64 + oy, 0) == "":  # Free legal land.
					return Vector2i(64 + ox, 64 + oy)  # Site.
	return Vector2i(-999, -999)  # Failure sentinel.


# Verifies pointer movement and frame updates are always immediate even under critical performance tier.
func _run_all() -> void:  # No preview throttle, delay or interpolation is permitted.
	var save_path: String = OS.get_environment("TEMP").path_join("medieval_preview_tracking_test_save.json")  # Isolated save.
	if FileAccess.file_exists(save_path):  # Clean previous artifact.
		DirAccess.remove_absolute(save_path)  # Remove only isolated save.
	_world = WorldRoot.new()  # Real full-screen world.
	get_root().add_child(_world)  # Direct root.
	_manager = ConstructionManager.new()  # Real controller.
	_manager.auto_attach_state = 0  # Isolate script test.
	get_root().add_child(_manager)  # Enter tree.
	_manager.attach_to_world(_world, save_path)  # Install real map/HUD/layers.
	_hud = _manager._hud  # Actual interface.
	_camera = _manager.camera  # Existing 2D camera.
	await process_frame  # Let setup settle.
	_hud.size = Vector2(3840.0, 2160.0)  # Explicit HUD scale.
	for resource_name: String in BankState.RESOURCE_ORDER:  # Fund isolated test.
		_manager.bank.resources[resource_name] = 1000  # Ample building resources.
	_manager.bank.level = 3  # Unlock all definitions.
	_manager.performance.tier = PerformanceGovernor.TIER_CRITICAL  # Worst-case adaptive performance tier.
	_manager.performance._evaluation_elapsed = -100.0  # Keep critical tier while verifying preview immunity.
	_check(int(is_zero_approx(_manager.performance.get_animation_interval()) and not _manager.performance.has_method("get_preview_interval")), "visible animation stays frame-synchronized and placement preview has no throttled interval API")  # Preview unthrottled.
	var viewport_center: Vector2 = _camera.get_viewport_rect().size * 0.5  # Screen center.
	var screen_a: Vector2 = viewport_center + Vector2(-360.0, -220.0)  # Pointer point A.
	var screen_b: Vector2 = viewport_center + Vector2(170.0, 150.0)  # Pointer point B across grid cells.
	var screen_c: Vector2 = viewport_center + Vector2(-120.0, 260.0)  # Frame-update pointer point C.
	var cottage: BuildingDefinition = _manager.catalog.get_by_id("cottage")  # Placeable building.
	_manager.select_building("cottage")  # Shared building preview path.
	var cells: Vector2i = _manager.get_active_cells()  # Two-by-two cottage footprint.
	_motion(screen_a)  # Pointer movement must resolve immediately inside this call.
	var world_a: Vector2 = _manager.world_from_screen(screen_a)  # Exact current pointer world point.
	_check(int(_manager.placement_active == 1 and _manager._cursor_world.is_equal_approx(world_a) and _manager.preview_grid == _manager.snap_to_grid(world_a, cells)), "building preview updates synchronously on the mouse-motion event at the exact cursor world point")  # Event immediate.
	_motion(screen_b)  # Second movement with no process frame in between.
	var world_b: Vector2 = _manager.world_from_screen(screen_b)  # Pointer world point B.
	_check(int(_manager._cursor_world.is_equal_approx(world_b) and _manager.preview_grid == _manager.snap_to_grid(world_b, cells) and _manager.preview_grid != _manager.snap_to_grid(world_a, cells)), "moving the pointer to another cell updates building preview immediately without waiting for a frame, timer or animation")  # No delay.
	_manager.cancel_placement()  # Return to normal context.
	_manager.set_process(0)  # Pause automatic tick so frame-path can be proven synchronously.
	get_root().warp_mouse(screen_c)  # Move real viewport pointer.
	await process_frame  # Allow viewport pointer coordinate to settle while manager process is paused.
	_manager._process(0.001)  # One rendered-frame update under critical animation tier.
	var world_c: Vector2 = _manager.world_from_screen(screen_c)  # Pointer world point C.
	_manager.select_building("cottage")  # Initial position was evaluated by selection.
	get_root().warp_mouse(screen_c)  # Ensure camera-relative pointer at C.
	_manager._process(0.001)  # Single tiny frame delta must be enough for immediate preview movement.
	var expected_c: Vector2 = _camera.get_global_mouse_position()  # Exact world position seen by camera.
	_check(int(_manager._cursor_world.is_equal_approx(expected_c) and _manager.preview_grid == _manager.snap_to_grid(expected_c, cells)), "one game-frame update moves building preview immediately even at a tiny delta and critical animation throttling")  # Frame immediate.
	_manager.cancel_placement()  # Leave building mode.
	_manager.set_process(1)  # Restore process for cleanup.
	# Register temporary future placeable templates to exercise the one shared entry-preview path for every requested card type.
	var requested_types: Array[Dictionary] = [{"id": "preview_human", "menu": "people", "name": "Preview Human", "icon": "farmer"}, {"id": "preview_animal", "menu": "animals", "name": "Preview Animal", "icon": "grain"}, {"id": "preview_food", "menu": "food", "name": "Preview Food", "icon": "bread"}, {"id": "preview_resource", "menu": "resources", "name": "Preview Resource", "icon": "gold"}]  # Humans, animals, food and resources.
	for item: Dictionary in requested_types:  # Add isolated test definitions to the existing catalog.
		_manager.menu_catalog._add(str(item["id"]), str(item["menu"]), str(item["name"]), "Temporary preview-tracking regression card.", str(item["icon"]), Color("c7a35a"), "Place", "", "", "Preview test", "Preview test", 1, {})  # No gameplay/save changes.
	for item: Dictionary in requested_types:  # Every placeable type uses identical event/frame path.
		var entry_id: String = str(item["id"])  # Template id.
		_check(int(_manager.select_entry(entry_id) == 1 and _manager.selected_entry != null and _manager.selected_entry.id == entry_id), "shared preview accepts placeable %s card type" % str(item["menu"]))  # All requested types.
		var entry_cells: Vector2i = _manager.get_active_cells()  # Entry footprint.
		_motion(screen_a)  # Immediate first point.
		var entry_world_a: Vector2 = _manager.world_from_screen(screen_a)  # Exact world point A.
		var first_ok: int = int(_manager._cursor_world.is_equal_approx(entry_world_a) and _manager.preview_grid == _manager.snap_to_grid(entry_world_a, entry_cells))  # Immediate A.
		_motion(screen_b)  # Immediate second point with no delay.
		var entry_world_b: Vector2 = _manager.world_from_screen(screen_b)  # Exact world point B.
		_check(int(first_ok == 1 and _manager._cursor_world.is_equal_approx(entry_world_b) and _manager.preview_grid == _manager.snap_to_grid(entry_world_b, entry_cells)), "%s preview tracks cursor instantly through the same zero-delay shared placement path" % str(item["menu"]))  # Shared all-types tracking.
		_manager.cancel_placement()  # Return normal mode.
	var confirm_center: Vector2 = (_hud._placement_hint_layout(2.0)["confirm"] as Rect2).get_center()  # Placement action control.
	_manager.select_building("farm")  # Active preview for UI-control stability check.
	_check(int(_hud._placement_hint_layout(2.0).has("confirm") and _hud._placement_hint_layout(2.0).has("cancel")), "placement controls remain available while preview tracking is immediate")  # Explicit controls retained.
	_hud._mouse_pos = confirm_center  # Real HUD pointer field over button.
	_motion(confirm_center)  # Hover motion over Confirm must not move preview to ocean under UI.
	var first_cells: Vector2i = _manager.get_active_cells()  # Farm footprint.
	_hud._mouse_pos = screen_a  # HUD pointer field corresponds to map location A.
	_motion(screen_a)  # Set known map position.
	var held_world: Vector2 = _manager.world_from_screen(screen_a)  # Known world point.
	_hud._mouse_pos = confirm_center  # Pointer now over explicit control.
	_motion(confirm_center)  # Should be ignored for map preview.
	_check(int(_manager._cursor_world.is_equal_approx(held_world) and _manager.preview_grid == _manager.snap_to_grid(held_world, first_cells)), "pointer travel over Confirm/Cancel preserves selected map preview while button confirmation remains stable")  # UI pause only.
	_manager.cancel_placement()  # Done.
	_manager._clear_runtime_nodes()  # Release HUD/layers.
	_manager.queue_free()  # Release controller.
	_world.queue_free()  # Release map.
	await process_frame  # Complete deferred frees.
	if FileAccess.file_exists(save_path):  # Remove isolated test save.
		DirAccess.remove_absolute(save_path)  # Clean artifact.
	print("[PREVIEW TRACKING TEST] checks=", _checks, " failures=", _failures)  # Report totals.
	quit(1 if _failures > 0 else 0)  # Non-zero on failure.
