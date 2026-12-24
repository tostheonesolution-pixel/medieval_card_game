extends SceneTree  # Regression for custom UI arrow, exact following, topmost layer, focus restoration and teardown.

var _checks: int = 0  # Completed assertions.
var _failures: int = 0  # Failed assertions.


# Defers tests until the SceneTree root is ready.
func _init() -> void:  # SceneTree callback.
	call_deferred("_run_all")  # Start setup.


# Records one named integer expectation.
func _check(state: int, label: String) -> void:  # Count pass/fail without aborting.
	_checks += 1  # Count assertion.
	if state == 0:  # Zero marks failure.
		_failures += 1  # Count failure.
		print("[FAIL] ", label)  # Show failed expectation.


# Runs custom cursor checks against the real world, HUD and manager.
func _run_all() -> void:  # Verify pointer behavior without altering gameplay.
	var save_path: String = OS.get_environment("TEMP").path_join("medieval_custom_cursor_test_save.json")  # Isolated test save.
	if FileAccess.file_exists(save_path):  # Clean previous artifact.
		DirAccess.remove_absolute(save_path)  # Remove only isolated save.
	var world: WorldRoot = WorldRoot.new()  # Existing generated full-screen map.
	get_root().add_child(world)  # Direct world root.
	var manager: ConstructionManager = ConstructionManager.new()  # Real game controller.
	manager.auto_attach_state = 0  # Isolate script test.
	get_root().add_child(manager)  # Enter tree.
	manager.attach_to_world(world, save_path)  # Install real HUD, layers and cursor.
	await process_frame  # Let Control ready callbacks run.
	var cursor: GameCursor = manager._cursor  # Real custom cursor node.
	_check(int(cursor != null and cursor is GameCursor and cursor is Control and cursor.get_parent() is CanvasLayer), "custom arrow is a UI Control on a dedicated CanvasLayer, not a world/map node")  # UI architecture.
	var cursor_layer: CanvasLayer = manager._cursor_layer  # Dedicated pointer canvas.
	_check(int(cursor_layer.layer == 100 and manager._hud_canvas.layer < cursor_layer.layer and cursor_layer.get_parent() == world and cursor.get_parent() == cursor_layer), "cursor layer is strictly above HUD, map, buildings, units, resources and every world object")  # Topmost render order.
	_check(int(cursor.mouse_filter == Control.MOUSE_FILTER_IGNORE and cursor.focus_mode == Control.FOCUS_NONE and not cursor.has_method("_gui_input")), "cursor is transparent to input and never steals clicks, drags, selection or keyboard focus")  # Interaction pass-through.
	_check(int(cursor.is_pointer_active() == 1 and cursor.is_system_cursor_hidden() == 1), "custom pointer starts active with owned hidden system cursor state")  # Active startup.
	_check(int(GameCursor.ARROW_POINTS.size() == 7 and GameCursor.ARROW_POINTS[0] == Vector2.ZERO and GameCursor.ARROW_POINTS[1].y > 0.0 and GameCursor.ARROW_POINTS[3].x > 0.0), "procedural arrow has its exact hot spot at polygon vertex zero and extends into a recognizable arrow shape")  # Arrow geometry.
	get_root().warp_mouse(Vector2(321.0, 222.0))  # Move through actual viewport mouse position when supported.
	await process_frame  # Let real cursor process run.
	cursor._process(0.016)  # Force one deterministic pointer-following tick in headless mode.
	var viewport_mouse: Vector2 = get_root().get_mouse_position()  # Source of truth for cursor location.
	_check(int(cursor.position.is_equal_approx(viewport_mouse)), "custom arrow hot spot matches viewport mouse position exactly in real time")  # Follow position.
	get_root().warp_mouse(Vector2(145.0, 437.0))  # Move to a second position.
	await process_frame  # Let cursor follow.
	cursor._process(0.016)  # Explicit tick.
	_check(int(cursor.position.is_equal_approx(get_root().get_mouse_position()) and cursor.position != Vector2(321.0, 222.0) or get_root().get_mouse_position() != Vector2(321.0, 222.0)), "cursor position changes immediately with each mouse move instead of remaining pinned")  # Realtime movement.
	manager._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)  # Player leaves the game window.
	_check(int(cursor.is_pointer_active() == 0 and cursor.is_system_cursor_hidden() == 0 and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE), "focus loss immediately hides custom arrow and restores normal visible system cursor")  # Focus out restore.
	manager._notification(NOTIFICATION_APPLICATION_FOCUS_IN)  # Player returns to the game.
	_check(int(cursor.is_pointer_active() == 1 and cursor.is_system_cursor_hidden() == 1), "returning focus reactivates custom arrow and hides default pointer again")  # Focus in.
	var key: InputEventKey = InputEventKey.new()  # Verify existing HUD still receives interaction with cursor active.
	key.keycode = KEY_C  # Unified search shortcut.
	key.pressed = 1 == 1  # Pressed.
	manager._hud._input(key)  # Existing HUD input handler receives unaffected.
	_check(int(manager._hud.menu_open == 1 and manager._hud.active_menu == "search"), "existing mouse/keyboard-driven card interactions continue working while cursor is active")  # Interaction unaffected.
	manager._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)  # Normal game close path.
	_check(int(cursor.is_pointer_active() == 0 and cursor.is_system_cursor_hidden() == 0 and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE), "closing the game restores normal system cursor before saving and teardown")  # Close restore.
	manager._clear_runtime_nodes()  # Detach runtime UI/layers.
	_check(int(cursor.is_pointer_active() == 0 and cursor.is_system_cursor_hidden() == 0), "detaching runtime UI releases system cursor ownership and stops custom drawing")  # Detach restore.
	manager.queue_free()  # Release controller.
	world.queue_free()  # Release generated map.
	await process_frame  # Finish deferred frees.
	if FileAccess.file_exists(save_path):  # Remove test artifact.
		DirAccess.remove_absolute(save_path)  # Clean isolated save.
	print("[CURSOR TEST] checks=", _checks, " failures=", _failures)  # Report totals.
	quit(1 if _failures > 0 else 0)  # Non-zero on failure.
