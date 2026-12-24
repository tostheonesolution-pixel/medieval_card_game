extends SceneTree  # Regression proving the map stays full-screen and only UI content lives inside the card.

var _checks: int = 0  # Completed assertions.
var _failures: int = 0  # Failed assertions.
var _world: WorldRoot = null  # Independent full-screen generated map.
var _manager: ConstructionManager = null  # Construction controller with isolated save.
var _interface: CardInterface = null  # Separate parchment UI overlay.


# Defers the asynchronous test until the root viewport exists.
func _init() -> void:  # SceneTree entry callback.
	call_deferred("_run_all")  # Run after engine setup.


# Records one named integer assertion.
func _check(state: int, label: String) -> void:  # Track pass/fail without stopping the suite.
	_checks += 1  # Count assertion.
	if state == 0:  # Zero marks failure.
		_failures += 1  # Count failure.
		print("[FAIL] ", label)  # Print failed expectation.


# Returns whether an inner rectangle fits inside an outer rectangle.
func _inside(inner: Rect2, outer: Rect2) -> int:  # Floating-tolerant rectangle containment.
	return int(inner.position.x >= outer.position.x - 0.01 and inner.position.y >= outer.position.y - 0.01 and inner.end.x <= outer.end.x + 0.01 and inner.end.y <= outer.end.y + 0.01)  # Compare all edges.


# Converts a HUD-space point to outer viewport coordinates.
func _outer_point(internal: Vector2) -> Vector2:  # Inverse of CardInterface pointer mapping.
	return _interface._content_rect.position + internal * _interface._content_rect.size / Vector2(CardInterface.HUD_SIZE)  # Map interface pixel to overlay point.


# Dispatches one full pointer click through the separate card overlay.
func _click_internal(internal: Vector2, button_index: MouseButton = MOUSE_BUTTON_LEFT) -> void:  # Drive real HUD hit testing via host forwarding.
	var outer: Vector2 = _outer_point(internal)  # Corresponding outer pointer position.
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()  # Hover first for real UI state.
	motion.position = outer  # Move inside black content window.
	_interface._input(motion)  # Forward mapped motion to HUD-only viewport.
	for pressed_state: int in range(2):  # Send one press followed by one release.
		var click: InputEventMouseButton = InputEventMouseButton.new()  # Allocate pointer click.
		click.position = outer  # Same outer position as hover.
		click.button_index = button_index  # Requested mouse button.
		click.pressed = pressed_state == 0  # First event presses, second releases.
		_interface._input(click)  # Route through the real card input host.


# Runs card separation, responsive clipping and independent-world checks.
func _run_all() -> void:  # Verify corrected architecture on real existing terrain generation.
	var save_path: String = OS.get_environment("TEMP").path_join("medieval_card_interface_test_save.json")  # Isolated path outside player Documents.
	if FileAccess.file_exists(save_path):  # Clean only previous test artifact.
		DirAccess.remove_absolute(save_path)  # Remove old isolated file.
	_world = WorldRoot.new()  # Instantiate original map as the direct main world.
	get_root().add_child(_world)  # Map renders directly in the full-screen root viewport.
	_manager = ConstructionManager.new()  # Isolated controller for assertion.
	_manager.auto_attach_state = 0  # Disable automatic discovery during script test.
	get_root().add_child(_manager)  # Enter tree for frame processing and input bridge.
	_manager.attach_to_world(_world, save_path)  # Attach placement layer and card overlay separately.
	_interface = _manager._interface  # Examine the separate UI overlay.
	await process_frame  # Let full-rect UI sizing settle.
	_interface.size = Vector2(3840.0, 2160.0)  # Explicit 4K outer viewport for geometry checks.
	_interface._update_layout()  # Recompute card layout for explicit test size.
	var camera: WorldCamera = _world.get_world_camera()  # Existing full-screen map camera.
	_check(int(_world.get_viewport() == get_root() and not _world.get_viewport() is SubViewport), "existing map world renders directly in the full-screen root viewport")  # Map is not card-contained.
	_check(int(camera.get_viewport() == get_root() and camera._current_zoom == TerrainProfile.CAMERA_START_ZOOM and camera._max_zoom == TerrainProfile.CAMERA_MAX_ZOOM), "map camera retains original full-screen opening zoom and zoom ceiling")  # Original map scale restored.
	_check(int(_manager._layer.get_viewport() == get_root() and _manager._layer.get_parent() == _world), "placed buildings and placement previews belong to the independent world map")  # Actual buildings stay in world space.
	_check(int(_interface.get_viewport() == get_root() and _manager._layer.get_viewport() != _manager._hud.get_viewport()), "card HUD and world placement layer use separate viewports")  # UI and map separation.
	var ui_children: Array[Node] = _interface._ui_viewport.get_children()  # Everything rendered inside the card UI viewport.
	_check(int(ui_children.size() == 1 and ui_children[0] == _manager._hud), "card clipping viewport contains only the interface HUD and no terrain, buildings, people or map nodes")  # Card is UI-only.
	_check(int(_interface._ui_viewport.transparent_bg and _interface._manager == _manager), "card HUD viewport is transparent so only interface graphics draw over the card interior")  # No opaque game backdrop replaces map or frame.
	_check(int(_interface._frame_texture != null and _interface._frame_texture.get_size() == CardInterface.SOURCE_SIZE), "supplied 664 by 1001 parchment artwork renders as the separate UI card")  # Frame asset used intact.
	_check(_inside(_interface._card_rect, Rect2(Vector2.ZERO, _interface.size)) == 1, "parchment card fits fully inside the outer screen")  # No card cropping.
	_check(_inside(_interface._content_rect, _interface._card_rect) == 1, "all interactive HUD pixels are clipped inside the black card area")  # Nothing spills onto parchment.
	_check(int(absf(_interface._card_rect.size.x / _interface._card_rect.size.y - 664.0 / 1001.0) < 0.0001 and absf(_interface._content_rect.size.x / _interface._content_rect.size.y - 1920.0 / 1222.0) < 0.002), "card and HUD preserve supplied and internal proportions")  # Aspect correctness.
	var visible_map_area: float = 1.0 - _interface._card_rect.get_area() / _interface.size.x / _interface.size.y  # Fraction of screen not covered by opaque UI card.
	_check(int(visible_map_area > 0.65 and _interface._card_rect.position.x > _interface.size.x * 0.55), "large independent map remains visible around the right-side card overlay")  # Card is a UI panel, not map frame.
	var map_viewport_size: Vector2 = camera.get_viewport_rect().size  # Existing map's active viewport dimensions.
	var root_viewport_size: Vector2 = get_root().get_visible_rect().size  # Full headless render target dimensions.
	_check(int(map_viewport_size == root_viewport_size and map_viewport_size.x > _interface._content_rect.size.x * 1.5), "existing map retains the full root viewport and expansion space instead of card dimensions")  # No shrink to card interior.
	var key_b: InputEventKey = InputEventKey.new()  # Menu shortcut event.
	key_b.keycode = KEY_B  # Toggle building browser.
	key_b.pressed = 1 == 1  # Active press.
	_interface._input(key_b)  # Route through card input host.
	await process_frame  # Let HUD viewport reflect menu state.
	_check(int(_manager._hud.menu_open == 1), "B opens the building menu inside the card interface")  # Keyboard routing to UI.
	var layout: Dictionary = _manager._hud._layout()  # HUD layout inside its internal viewport.
	var tabs: Array[Rect2] = layout["tabs"] as Array[Rect2]  # Category hit rectangles.
	_click_internal((tabs[1] as Rect2).get_center())  # Click Agriculture through real card coordinate mapping.
	var cards: Array[Dictionary] = (_manager._hud._layout()["cards"] as Array) as Array[Dictionary]  # Visible category cards.
	_check(int(_manager._hud.selected_category == 1 and cards.size() == 1 and (cards[0]["definition"] as BuildingDefinition).id == "farm"), "pointer mapping selects Agriculture and displays its individual farm card inside the card")  # Browsing inside UI only.
	var card_rect: Rect2 = cards[0]["rect"] as Rect2  # Farm card hit rectangle in HUD pixels.
	_click_internal(card_rect.get_center())  # Select farm card through forwarded mouse click.
	_check(int(_manager.placement_active == 1 and _manager.selected_definition != null and _manager.selected_definition.id == "farm" and _manager._hud.menu_open == 0), "clicking an available building card starts map placement while closing card menu")  # UI controls world placement.
	_interface._input(key_b)  # B again opens menu.
	_check(int(_manager._hud.menu_open == 1 and _manager.placement_active == 0), "opening the building library cancels any active map preview before browsing")  # Avoid map click while menu open.
	_interface._input(key_b)  # Close menu.
	_check(int(_manager._hud.menu_open == 0), "building menu closes inside the card interface")  # Toggle close.
	var map_motion: InputEventMouseMotion = InputEventMouseMotion.new()  # Pointer outside card belongs to map.
	map_motion.position = Vector2(400.0, 600.0)  # Large visible map region left of card.
	var before_mouse: Vector2 = _interface._ui_viewport.get_mouse_position()  # HUD pointer before outside motion.
	_interface._input(map_motion)  # Must not forward outside the black area.
	await process_frame  # Allow any forwarded motion to register.
	_check(int(_interface._ui_viewport.get_mouse_position() == before_mouse), "mouse motion outside the card is never forwarded into HUD")  # Map retains its own pointer.
	_check(int(_manager._layer.get_parent() == _world and _manager._interface == _interface), "construction overlay remains attached to existing full-screen world without replacing map")  # Existing architecture reused.
	for target_size: Vector2 in [Vector2(3840.0, 2160.0), Vector2(2560.0, 1440.0), Vector2(1920.0, 1080.0), Vector2(1152.0, 648.0), Vector2(2560.0, 1080.0), Vector2(800.0, 800.0), Vector2(300.0, 1200.0), Vector2(100.0, 100.0)]:  # Include wide, narrow and squish windows.
		_interface.size = target_size  # Simulate independent map viewport resize.
		_interface._update_layout()  # Fit separate card UI to viewport.
		var fits: int = int(_inside(_interface._card_rect, Rect2(Vector2.ZERO, target_size)) == 1 and _inside(_interface._content_rect, _interface._card_rect) == 1)  # Overlay never exits screen or inner area.
		var aspect_ok: int = int(absf(_interface._card_rect.size.x / _interface._card_rect.size.y - 664.0 / 1001.0) < 0.005 and absf(_interface._content_rect.size.x / _interface._content_rect.size.y - 1920.0 / 1222.0) < 0.01)  # Both aspects preserved.
		_check(int(fits == 1 and aspect_ok == 1 and _interface._card_rect.size.x > 1.0 and _interface._content_rect.size.x > 1.0), "separate card overlay stays contained and proportional at %s" % str(target_size))  # Responsive separation.
	_check(int(not FileAccess.file_exists(save_path)), "interface-only verification writes no save data")  # No persistent side effects.
	_manager._clear_runtime_nodes()  # Remove map placement layer and card UI.
	_manager.queue_free()  # Release isolated manager.
	_world.queue_free()  # Release generated world.
	await process_frame  # Let deferred frees complete.
	print("[CARD INTERFACE TEST] checks=", _checks, " failures=", _failures)  # Report totals.
	quit(1 if _failures > 0 else 0)  # Exit non-zero on failure.
