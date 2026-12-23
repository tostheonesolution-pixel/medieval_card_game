extends SceneTree  # Headless regression for the parchment card container, clipping, responsive layout and input routing.

var _checks: int = 0  # Completed assertions.
var _failures: int = 0  # Failed assertions.
var _shell: CardGameShell = null  # Card shell under test.
var _manager: ConstructionManager = null  # Isolated construction controller attached inside the nested viewport.


# Defers the asynchronous test until the SceneTree root viewport exists.
func _init() -> void:  # SceneTree entry callback.
	call_deferred("_run_all")  # Start after engine initialization.


# Records one named integer assertion.
func _check(state: int, label: String) -> void:  # Track pass/fail without aborting the suite.
	_checks += 1  # Count assertion.
	if state == 0:  # Zero means failure.
		_failures += 1  # Count failure.
		print("[FAIL] ", label)  # Report exact failed expectation.


# Reports whether a rectangle is contained in another with floating tolerance.
func _inside(inner: Rect2, outer: Rect2) -> int:  # Geometry containment helper.
	return int(inner.position.x >= outer.position.x - 0.01 and inner.position.y >= outer.position.y - 0.01 and inner.end.x <= outer.end.x + 0.01 and inner.end.y <= outer.end.y + 0.01)  # Compare all four inner edges.


# Builds one temporary key event in pressed state.
func _key(code: Key) -> InputEventKey:  # Create keyboard input for forwarding checks.
	var event: InputEventKey = InputEventKey.new()  # Allocate key event.
	event.keycode = code  # Set logical key code.
	event.pressed = 1 == 1  # Mark active press.
	return event  # Return event ready for shell input.


# Runs all card container verification on the real existing world generation.
func _run_all() -> void:  # Verify the whole game lives and responds inside its card window.
	var save_path: String = OS.get_environment("TEMP").path_join("medieval_card_container_test_save.json")  # Isolated temp save; real player save is never touched.
	if FileAccess.file_exists(save_path):  # Remove an old isolated artifact.
		DirAccess.remove_absolute(save_path)  # Clean previous test output.
	_shell = CardGameShell.new()  # Instantiate new card host.
	get_root().add_child(_shell)  # Enter tree and generate the existing world inside its SubViewport.
	await process_frame  # Allow initial layout and viewport texture setup.
	_shell.size = Vector2(3840.0, 2160.0)  # Test the authored 4K outer viewport.
	_shell._update_layout()  # Recompute card geometry for explicit test size.
	_check(int(_shell.get_child_count() == 1 and _shell.get_child(0) == _shell._world_viewport), "only the clipping game viewport is attached to the outer card shell")  # No game nodes drawn directly outside card.
	_check(int(_shell._world_root.get_parent() == _shell._world_viewport and _shell._world_root.get_viewport() == _shell._world_viewport), "existing world root and camera live wholly inside the card SubViewport")  # Nested rendering context.
	_check(int(_shell._world_viewport.size == CardGameShell.RENDER_SIZE and CardGameShell.RENDER_SIZE == Vector2i(1920, 1222)), "internal game canvas uses the measured inner card aspect")  # Fixed internal resolution.
	_check(int(_shell._frame_texture != null and _shell._frame_texture.get_size() == CardGameShell.SOURCE_SIZE), "supplied 664 by 1001 parchment frame is the rendered card artwork")  # Original card asset.
	var frame_image: Image = Image.load_from_file(ProjectSettings.globalize_path(CardGameShell.FRAME_PATH))  # Load frame pixels for safe-window verification.
	_check(int(frame_image != null and frame_image.get_width() == 664 and frame_image.get_height() == 1001), "cleaned frame keeps the full supplied dimensions")  # No cropping or regenerating.
	var interior_clean: int = 1  # Assume safe content background is uniform black.
	for sample_y: int in range(126, 494, 23):  # Sample across the retained content rectangle.
		for sample_x: int in range(48, 626, 29):  # Sample across the content width.
			var pixel: Color = frame_image.get_pixel(sample_x, sample_y)  # Inspect frame background pixel.
			if pixel.r8 > 2 or pixel.g8 > 2 or pixel.b8 > 2:  # Any annotation remnant would be brighter than background.
				interior_clean = 0  # Mark dirty interior.
	_check(interior_clean == 1, "black content background is clean while parchment surround remains supplied artwork")  # Source annotation text is not visible behind game content.
	_check(_inside(_shell._card_rect, Rect2(Vector2.ZERO, _shell.size)) == 1, "complete portrait card fits inside outer window")  # Outer containment.
	_check(absf(_shell._card_rect.size.x / _shell._card_rect.size.y - 664.0 / 1001.0) < 0.0001, "card keeps exact supplied aspect ratio at 4K")  # No parchment stretching.
	_check(_inside(_shell._content_rect, _shell._card_rect) == 1, "game content window lies fully inside the card and never covers parchment")  # Inner containment.
	_check(absf(_shell._content_rect.size.x / _shell._content_rect.size.y - 1920.0 / 1222.0) < 0.002, "game content adapts to the available inner aspect")  # Fit without overflow.
	var camera: WorldCamera = _shell._world_root.get_world_camera()  # Inspect nested existing camera.
	_check(int(_shell._world_root.get_world_state() == WorldRoot.WORLD_STATE_READY), "existing generated world is ready inside the card")  # Map unchanged and generated.
	_check(absf(camera._current_zoom - TerrainProfile.CAMERA_START_ZOOM * 0.5) < 0.001 and absf(camera._max_zoom - TerrainProfile.CAMERA_MAX_ZOOM * 0.5) < 0.001, "camera framing and zoom range adapt to the nested content viewport")  # Existing map feel preserved inside smaller viewport.
	_check(absf(camera._min_zoom - 0.234375) < 0.001, "viewport-aware minimum zoom prevents background overflow inside card")  # Clipped world also stays covered.
	_manager = ConstructionManager.new()  # Create isolated manager rather than relying on autoload discovery in a script test.
	_manager.auto_attach_state = 0  # Disable autoload scene discovery.
	get_root().add_child(_manager)  # Enter tree for process and helper methods.
	_manager.attach_to_world(_shell._world_root, save_path)  # Install construction inside nested viewport with fresh test economy.
	await process_frame  # Let subviewport input state and HUD layout settle.
	_check(int(_manager._hud.get_viewport() == _shell._world_viewport and _manager._layer.get_viewport() == _shell._world_viewport), "HUD and building layer are children of the clipped game viewport")  # All construction visuals also inside.
	var internal_center: Vector2 = Vector2(CardGameShell.RENDER_SIZE) * 0.5  # Target internal pointer coordinate.
	var outer_center: Vector2 = _shell._content_rect.position + internal_center * _shell._content_rect.size / Vector2(CardGameShell.RENDER_SIZE)  # Corresponding outer logical coordinate.
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()  # Synthetic outer mouse motion.
	motion.position = outer_center  # Move pointer to card content center.
	_shell._input(motion)  # Exercise real host routing path.
	await process_frame  # Let subviewport update mouse coordinates.
	var mapped_mouse: Vector2 = _shell._world_viewport.get_mouse_position()  # Read nested viewport pointer.
	_check(int(mapped_mouse.distance_to(internal_center) < 1.0), "outer mouse coordinates map accurately into the card viewport")  # Input adaptation.
	_shell._input(_key(KEY_B))  # B forwarded to nested HUD.
	_check(int(_manager._hud.menu_open == 1), "keyboard menu toggle reaches HUD inside the card viewport")  # Key routing.
	_shell._input(_key(KEY_B))  # Close menu again.
	_check(int(_manager._hud.menu_open == 0), "menu closes through the same forwarded keyboard path")  # Key routing close.
	_check(int(_manager.select_building("cottage") == 1 and _manager.placement_active == 1), "available building enters placement inside the card")  # Setup placement.
	_shell._input(_key(KEY_R))  # Rotate through outer-to-inner bridge.
	_check(int(_manager.rotation == 1), "rotation key reaches the world-space placement input bridge")  # Placement input routing.
	var outside_click: InputEventMouseButton = InputEventMouseButton.new()  # Click outside card must not reach game.
	outside_click.button_index = MOUSE_BUTTON_LEFT  # Left click outside the card.
	outside_click.pressed = 1 == 1  # Pressed state.
	outside_click.position = Vector2(4.0, 4.0)  # Outer dark surround far outside content.
	_shell._input(outside_click)  # Swallowed by host.
	_check(int(_manager.placement_active == 1 and _manager.placed.size() == 0 and _manager.bank.resources["gold"] == 500), "clicks outside the inner card cannot build, spend resources or cancel placement")  # Clipping includes interaction.
	var right_click: InputEventMouseButton = InputEventMouseButton.new()  # Right click inside content cancels.
	right_click.button_index = MOUSE_BUTTON_RIGHT  # Right button.
	right_click.pressed = 1 == 1  # Pressed state.
	right_click.position = outer_center  # Inside content rectangle.
	_shell._input(right_click)  # Forward mapped click.
	_check(int(_manager.placement_active == 0), "right-click inside the card cancels placement through the bridged input handler")  # Cancel routing.
	for target_size: Vector2 in [Vector2(3840.0, 2160.0), Vector2(2560.0, 1440.0), Vector2(1920.0, 1080.0), Vector2(1152.0, 648.0), Vector2(2560.0, 1080.0), Vector2(800.0, 800.0), Vector2(100.0, 100.0)]:  # Cover ultrawide, 4K, laptop and squish sizes.
		_shell.size = target_size  # Simulate outer viewport resize.
		_shell._update_layout()  # Recompute only geometry, world map unchanged.
		var fits: int = int(_inside(_shell._card_rect, Rect2(Vector2.ZERO, target_size)) == 1 and _inside(_shell._content_rect, _shell._card_rect) == 1)  # Everything remains nested.
		var aspect_ok: int = int(absf(_shell._card_rect.size.x / _shell._card_rect.size.y - 664.0 / 1001.0) < 0.005 and absf(_shell._content_rect.size.x / _shell._content_rect.size.y - 1920.0 / 1222.0) < 0.01)  # Aspect preserved at every size.
		_check(int(fits == 1 and aspect_ok == 1 and _shell._card_rect.size.x > 1.0 and _shell._content_rect.size.x > 1.0), "card and inner content remain contained and proportional at %s" % str(target_size))  # Responsive containment.
	_check(int(_manager.placed.size() == 0 and not FileAccess.file_exists(save_path)), "non-placing input checks never wrote a save or placed a building")  # Test made no persistent changes.
	_manager._clear_runtime_nodes()  # Clean construction-owned nodes from nested world.
	_manager.queue_free()  # Release isolated manager.
	_shell.queue_free()  # Release generated world and card viewport.
	await process_frame  # Let deferred frees finish.
	print("[CARD TEST] checks=", _checks, " failures=", _failures)  # Report totals.
	quit(1 if _failures > 0 else 0)  # Exit non-zero when any expectation fails.
