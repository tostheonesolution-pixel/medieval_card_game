extends SceneTree  # Headless verification runner for the procedural terrain foundation.

const TEST_DELTA: float = 0.1  # Fixed simulation step used for deterministic camera input checks.
const START_POSITION: Vector2 = TerrainProfile.CAMERA_START_POSITION  # Expected curated starting viewpoint in world coordinates.

var _checks: int = 0  # Number of assertions that have completed.
var _failures: int = 0  # Number of assertions that failed.


# Defers the asynchronous scene-tree test until the main loop is ready.
func _init() -> void:  # SceneTree initialization callback.
	call_deferred("_run_all")  # Run the full suite after root and viewport are available.


# Records one named state check without aborting on the first failure.
func _check(state: int, label: String) -> void:  # Convert an integer pass state into readable test output.
	_checks += 1  # Count every executed assertion.
	if state == 0:  # Zero marks a failed expectation.
		_failures += 1  # Track the failure count for the final exit code.
		print("[FAIL] ", label)  # Print the exact failed expectation.


# Tests the complete world generation, scene composition, rendering resources and camera controls.
func _run_all() -> void:  # Execute all headless terrain foundation checks.
	var world: WorldRoot = WorldRoot.new()  # Allocate the playable world scene root.
	world.name = "TestWorld"  # Give the temporary world a stable diagnostic name.
	get_root().add_child(world)  # Enter the tree and synchronously generate the world.
	await process_frame  # Let deferred camera and canvas setup settle for one frame.
	_check(int(world.get_world_state() == WorldRoot.WORLD_STATE_READY), "world reaches ready state")  # Verify generation completed.
	var report: Dictionary = world.get_generation_report()  # Read the named generation report.
	var profile: TerrainProfile = TerrainProfile.new()  # Create a profile for readable state labels.
	var coverage: Dictionary = report.get("biome_coverage", {})  # O(1) lookup of named biome coverage fractions.
	print("[TEST] generation=", report.get("total_msec", -1), " ms fields=", report.get("fields_msec", -1), " ms hydrology=", report.get("hydrology_msec", -1), " ms raster=", report.get("raster_msec", -1), " ms detail=", report.get("detail_msec", -1), " ms ocean=", report.get("ocean_msec", -1), " ms")  # Show the measured generation costs.
	_check(int(report.get("seed", 0) == TerrainProfile.WORLD_SEED), "world reports the deterministic seed")  # Verify seed propagation.
	_check(int(report.get("world_size", 0.0) == TerrainProfile.WORLD_SIZE), "world reports configured size")  # Verify world dimensions.
	_check(int(report.get("world_extent", 0.0) == TerrainProfile.WORLD_EXTENT), "world reports expanded navigable extent")  # Verify the ocean-extended world bounds.
	_check(int(report.get("island_origin", Vector2.ZERO) == TerrainProfile.ISLAND_ORIGIN), "island is centered inside the expanded world")  # Verify the centered island placement.
	_check(int(report.get("texture_resolution", 0) == TerrainProfile.TEXTURE_RESOLUTION), "world reports baked raster resolution")  # Verify raster dimensions.
	_check(int(TerrainProfile.WORLD_SIZE >= 4000.0 and TerrainProfile.WORLD_SIZE <= 16000.0), "world size obeys the rule bounds")  # Check the configured map size against project rules.
	_check(int(report.get("river_cells", 0) > 0), "drainage accumulation produces river cells")  # Require a real downhill river network.
	_check(int(report.get("river_chains", 0) > 0), "smoothed source-to-outlet river curves are painted")  # Require at least one rendered river chain.
	_check(int(float(report.get("max_accumulation", 0.0)) > TerrainHydrology.RIVER_ACCUMULATION_THRESHOLD), "largest river accumulation exceeds threshold")  # Require substantial drainage flow.
	var seen_states: int = 0  # Count terrain states with non-zero coverage.
	for state_index: int in range(TerrainProfile.STATE_COUNT):  # Visit every required land and water state.
		var label: String = profile.state_name(state_index)  # Resolve the readable biome name.
		var ratio: float = float(coverage.get(label, 0.0))  # Lookup the fraction of map covered by this state.
		if ratio > 0.0:  # Count states that are visibly represented.
			seen_states += 1  # Record one more present terrain type.
		_check(int(ratio > 0.0), "terrain type present: " + label)  # Every grassland, forest, hill, mountain, water and ground state must exist.
	_check(int(seen_states == TerrainProfile.STATE_COUNT), "all defined terrain states are represented")  # Verify no required category is merely a label without pixels.
	var water_ratio: float = float(coverage.get("deep_ocean", 0.0)) + float(coverage.get("ocean", 0.0)) + float(coverage.get("shallow_water", 0.0)) + float(coverage.get("lake", 0.0))  # Total standing water coverage.
	var woodland_ratio: float = float(coverage.get("forest", 0.0)) + float(coverage.get("dense_forest", 0.0))  # Combined mixed and dense woodland coverage.
	var mountain_ratio: float = float(coverage.get("rocky_highland", 0.0)) + float(coverage.get("mountain", 0.0)) + float(coverage.get("snow", 0.0))  # Combined exposed highland and alpine rock coverage.
	_check(int(water_ratio > 0.20 and water_ratio < 0.65), "standing water covers a balanced fraction of the world")  # Avoid all-land or all-ocean maps.
	_check(int(woodland_ratio > 0.03), "forests cover a meaningful part of the land")  # Require visible woodland.
	_check(int(mountain_ratio > 0.02), "mountains and rocky highlands cover a meaningful part of the world")  # Require visible upland relief.
	_check(int(float(coverage.get("river", 0.0)) > 0.002), "river channels are visibly wide enough to read on the map")  # Require visible rivers, not just a few isolated pixels.
	print("[TEST] coverage water=", snappedf(water_ratio * 100.0, 0.01), "% woodland=", snappedf(woodland_ratio * 100.0, 0.01), "% mountains=", snappedf(mountain_ratio * 100.0, 0.01), "%")  # Summarize key coverage ratios.
	var view: TerrainView = world.get_terrain_view()  # Read the terrain presentation node.
	_check(int(view != null), "terrain view is installed")  # Verify the view exists.
	var presentation: Dictionary = view.get_presentation_state() if view != null else {}  # Safely read presentation diagnostics.
	_check(int(presentation.get("has_base_texture", 0) == 1), "baked terrain texture is assigned")  # Verify the base image exists.
	_check(int(presentation.get("has_ocean_texture", 0) == 1), "seamless outer-ocean texture is assigned")  # Verify the surrounding ocean backdrop exists.
	_check(int(presentation.get("has_detail_texture", 0) == 1), "seamless grain texture is assigned")  # Verify the detail tile exists.
	_check(int(presentation.get("has_detail_overlay", 0) == 1), "tiled 2D grain overlay child exists")  # Verify the extra crisp detail layer is attached.
	_check(int(presentation.get("texture_resolution", 0) == TerrainProfile.TEXTURE_RESOLUTION), "terrain view receives full raster resolution")  # Verify configuration reached the view.
	_check(int(presentation.get("island_size", 0.0) == TerrainProfile.WORLD_SIZE), "terrain view draws the full generated island")  # Verify the island uses its generated extent.
	_check(int(presentation.get("island_origin", Vector2.ZERO) == TerrainProfile.ISLAND_ORIGIN), "terrain view places the island at its centered origin")  # Verify island placement inside the outer ocean.
	_check(int(presentation.get("world_extent", 0.0) == TerrainProfile.WORLD_EXTENT), "terrain view spans the full expanded navigable world")  # Verify outer ocean and grain cover the complete world.
	var forbidden_3d: Array[Node] = world.find_children("*", "Node3D", 1, 0)  # Search runtime-created descendants for any 3D node type.
	_check(int(forbidden_3d.is_empty()), "world contains zero Node3D-derived nodes")  # Enforce the strictly 2D rule at runtime.
	var camera: WorldCamera = world.get_world_camera()  # Read the active top-down camera.
	_check(int(camera != null and camera is Camera2D), "world camera is a Camera2D")  # Confirm the camera is strictly 2D.
	_check(int(world.get_viewport().get_camera_2d() == camera), "world camera is the active 2D camera")  # Verify it renders the world.
	var initial_state: Dictionary = camera.get_view_state()  # Snapshot initial camera navigation state.
	var initial_position: Vector2 = initial_state["position"]  # Initial world-space camera center.
	_check(int(initial_position.distance_to(START_POSITION) < 0.01), "camera begins at the curated scenic viewpoint")  # Verify default framing.
	_check(int(initial_position.x >= 0.0 and initial_position.y >= 0.0 and initial_position.x <= TerrainProfile.WORLD_EXTENT and initial_position.y <= TerrainProfile.WORLD_EXTENT), "starting viewpoint lies inside the navigable world")  # Verify the curated position is valid.
	_check(int(absf(float(initial_state["zoom"]) - TerrainProfile.CAMERA_START_ZOOM) < 0.0001), "camera begins at the configured zoom")  # Verify initial magnification.
	_test_keyboard(camera)  # Exercise physical WASD movement in all cardinal directions.
	_test_zoom(camera)  # Exercise wheel zoom in, zoom out and clamp limits.
	_test_drag(camera)  # Exercise middle mouse drag movement and release state.
	_test_world_clamp(camera)  # Verify navigation cannot leave the generated world.
	world.queue_free()  # Release the generated textures and canvas nodes.
	await process_frame  # Allow queued node cleanup to finish.
	print("[TEST] checks=", _checks, " failures=", _failures)  # Report final assertion totals.
	quit(1 if _failures > 0 else 0)  # Return a failing process exit code when any expectation fails.


# Sends one synthetic physical key transition to the engine input state.
func _send_key(keycode: int, held: int) -> void:  # Update the engine's physical key table without a real keyboard.
	var event: InputEventKey = InputEventKey.new()  # Allocate a synthetic key event.
	event.keycode = keycode  # Populate the logical key code for completeness.
	event.physical_keycode = keycode  # Populate the physical key code queried by the camera.
	event.pressed = held == 1  # Convert the integer held state to the engine event field.
	Input.parse_input_event(event)  # Feed the key transition into Godot's input state.
	Input.flush_buffered_events()  # Apply buffered input before the next camera step.


# Resets the camera to a known neutral position and velocity between isolated input checks.
func _reset_camera(camera: WorldCamera) -> void:  # Restore center position, starting zoom and zero momentum.
	camera.position = START_POSITION  # Return to the curated starting viewpoint.
	camera._current_zoom = TerrainProfile.CAMERA_START_ZOOM  # Reset scalar zoom to the starting value.
	camera._target_zoom = TerrainProfile.CAMERA_START_ZOOM  # Reset zoom target to the starting value.
	camera._velocity = Vector2.ZERO  # Clear accumulated pan momentum.
	camera._drag_state = TerrainProfile.CAMERA_BUTTON_STATE_OFF  # Release any synthetic drag state.
	camera._zoom_anchor_state = 0  # Disable any leftover cursor-anchored zoom between isolated tests.
	camera._apply_zoom()  # Push reset zoom into Camera2D.


# Verifies each physical WASD key moves the camera in the expected cardinal direction.
func _test_keyboard(camera: WorldCamera) -> void:  # Exercise the top-down keyboard navigation.
	camera._process(TEST_DELTA)  # Refresh the movement-state dictionary once before injecting keys.
	var expected: Dictionary = {  # Key code to expected movement vector and label mapping.
		KEY_W: {"x": 0.0, "y": -1.0, "label": "W pans north"},  # W must reduce the world y coordinate.
		KEY_S: {"x": 0.0, "y": 1.0, "label": "S pans south"},  # S must increase the world y coordinate.
		KEY_A: {"x": -1.0, "y": 0.0, "label": "A pans west"},  # A must reduce the world x coordinate.
		KEY_D: {"x": 1.0, "y": 0.0, "label": "D pans east"},  # D must increase the world x coordinate.
	}  # End of expected-movement lookup.
	for keycode: int in expected:  # Check every supported direction independently.
		_reset_camera(camera)  # Isolate this direction from previous momentum.
		_send_key(keycode, 1)  # Hold the physical key down.
		for step: int in range(4):  # Advance four deterministic frames.
			camera._process(TEST_DELTA)  # Read held state and integrate smoothed movement.
		var moved: Vector2 = camera.position - START_POSITION  # Displacement from the curated start.
		var expectation: Dictionary = expected[keycode]  # Read this key's expected displacement direction.
		var direction_ok: int = int(moved.x * float(expectation["x"]) + moved.y * float(expectation["y"]) > 0.5)  # Require movement in the target direction.
		_check(direction_ok, str(expectation["label"]))  # Record whether the camera moved the right way.
		_send_key(keycode, 0)  # Release the physical key.
		for settle_step: int in range(20):  # Let residual pan velocity decay after release.
			camera._process(TEST_DELTA)  # Advance with no keys held.
		var released_state: Dictionary = camera.get_view_state()  # Read integer held flags after release.
		var held_total: int = 0  # Sum all four directional held states to catch any stuck key.
		for held_value: Variant in (released_state["move_state"] as Dictionary).values():  # Inspect every polled direction flag.
			held_total += int(held_value)  # Add this direction's integer state.
		_check(int(held_total == 0), "keyboard state clears after release for key " + str(keycode))  # Confirm every direction returned to idle.
	_reset_camera(camera)  # Leave the camera neutral for the next test group.


# Verifies mouse wheel zooming changes the target smoothly and respects configured limits.
func _test_zoom(camera: WorldCamera) -> void:  # Exercise zoom in, zoom out and both clamp limits.
	_reset_camera(camera)  # Start from the configured zoom.
	var initial_zoom: float = camera._current_zoom  # Save the starting zoom.
	var wheel_up: InputEventMouseButton = InputEventMouseButton.new()  # Allocate a wheel-up event.
	wheel_up.button_index = MOUSE_BUTTON_WHEEL_UP  # Select the upward wheel notch.
	wheel_up.pressed = 1 == 1  # Mark the wheel event as an active press.
	wheel_up.position = camera.get_viewport_rect().size * 0.5  # Use the viewport center for baseline center-zoom checks.
	camera._unhandled_input(wheel_up)  # Let the camera handle the wheel notch.
	_check(int(camera._target_zoom > initial_zoom), "wheel up requests a closer zoom")  # Verify target changed in the right direction.
	for step: int in range(12):  # Advance enough frames for the smooth zoom to converge.
		camera._process(TEST_DELTA)  # Ease the active zoom toward its target.
	_check(int(camera._current_zoom > initial_zoom + 0.01), "wheel up increases active zoom")  # Verify actual zoom changed.
	var wheel_down: InputEventMouseButton = InputEventMouseButton.new()  # Allocate a wheel-down event.
	wheel_down.button_index = MOUSE_BUTTON_WHEEL_DOWN  # Select the downward wheel notch.
	wheel_down.pressed = 1 == 1  # Mark the wheel event as an active press.
	wheel_down.position = camera.get_viewport_rect().size * 0.5  # Keep zoom-out checks centered for deterministic expectations.
	camera._unhandled_input(wheel_down)  # Let the camera handle the zoom-out notch.
	camera._unhandled_input(wheel_down)  # Request a second zoom-out notch for a clear change of direction.
	for step: int in range(20):  # Allow the smooth zoom to respond.
		camera._process(TEST_DELTA)  # Ease toward the new lower target.
	_check(int(camera._current_zoom < initial_zoom + 0.02), "wheel down reverses and reduces zoom")  # Confirm zoom-out responds.
	for step: int in range(80):  # Push repeatedly toward maximum magnification.
		camera._request_zoom_step(TerrainProfile.CAMERA_ZOOM_STEP)  # Request another zoom-in step.
	_check(int(absf(camera._target_zoom - TerrainProfile.CAMERA_MAX_ZOOM) < 0.0001), "zoom in clamps at maximum")  # Verify upper zoom bound.
	for step: int in range(160):  # Push repeatedly toward the widest overview.
		camera._request_zoom_step(1.0 / TerrainProfile.CAMERA_ZOOM_STEP)  # Request another zoom-out step.
	var effective_minimum: float = float(camera.get_view_state()["min_zoom"])  # Read the viewport-aware minimum zoom.
	_check(int(effective_minimum >= TerrainProfile.CAMERA_MIN_ZOOM), "effective minimum zoom respects the authored floor")  # Verify the floor is never undercut.
	_check(int(absf(camera._target_zoom - effective_minimum) < 0.0001), "zoom out clamps at the viewport-safe minimum")  # Verify lower zoom bound includes coverage.
	_reset_camera(camera)  # Restore neutral zoom for later checks.


# Verifies middle mouse press, motion and release move the map naturally and clear drag state.
func _test_drag(camera: WorldCamera) -> void:  # Exercise grab-and-drag camera panning.
	_reset_camera(camera)  # Start centered with known zoom.
	var press_event: InputEventMouseButton = InputEventMouseButton.new()  # Allocate a middle-button press.
	press_event.button_index = MOUSE_BUTTON_MIDDLE  # Select the middle mouse button.
	press_event.pressed = 1 == 1  # Press the button down.
	camera._unhandled_input(press_event)  # Begin a drag through the camera input handler.
	_check(int(camera._drag_state == TerrainProfile.CAMERA_BUTTON_STATE_HELD), "middle mouse press enters drag state")  # Verify integer held state.
	var motion_event: InputEventMouseMotion = InputEventMouseMotion.new()  # Allocate pointer motion while dragging.
	motion_event.relative = Vector2(80.0, 40.0)  # Simulate dragging the pointer right and down.
	camera._unhandled_input(motion_event)  # Apply drag motion to the camera.
	var expected_shift: Vector2 = Vector2(-80.0, -40.0) / TerrainProfile.CAMERA_START_ZOOM  # Map motion moves opposite pointer motion at current zoom.
	_check(int(camera.position.distance_to(START_POSITION + expected_shift) < 0.02), "middle mouse drag pans map with the pointer at current zoom")  # Verify scaled drag displacement.
	var release_event: InputEventMouseButton = InputEventMouseButton.new()  # Allocate a middle-button release.
	release_event.button_index = MOUSE_BUTTON_MIDDLE  # Select the middle mouse button.
	release_event.pressed = 0 == 1  # Release the button.
	camera._unhandled_input(release_event)  # End the drag through the camera input handler.
	_check(int(camera._drag_state == TerrainProfile.CAMERA_BUTTON_STATE_OFF), "middle mouse release leaves drag state")  # Verify idle integer state.
	_reset_camera(camera)  # Leave the camera neutral after drag checks.


# Verifies manual bounds clamping keeps the camera center inside the generated world.
func _test_world_clamp(camera: WorldCamera) -> void:  # Exercise edge clamping used after panning and zooming.
	_reset_camera(camera)  # Start at known zoom and center.
	camera.position = Vector2(-5000.0, -5000.0)  # Push the camera far outside the north-west corner.
	camera._clamp_to_world()  # Run the same bounds clamp used every frame.
	_check(int(camera.position.x >= 0.0 and camera.position.y >= 0.0), "camera cannot move north-west beyond the world")  # Verify lower-bound clamp.
	camera.position = Vector2(9000.0, 9000.0)  # Push the camera far outside the south-east corner.
	camera._clamp_to_world()  # Run the same bounds clamp used every frame.
	_check(int(camera.position.x <= TerrainProfile.WORLD_EXTENT and camera.position.y <= TerrainProfile.WORLD_EXTENT), "camera cannot move south-east beyond the world")  # Verify upper-bound clamp.
	_reset_camera(camera)  # Restore center framing before shutdown.
