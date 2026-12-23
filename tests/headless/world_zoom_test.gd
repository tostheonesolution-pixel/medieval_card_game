extends SceneTree  # Headless regression runner for seamless ocean coverage and smooth bounded zoom.

const TEST_DELTA: float = 0.02  # Small deterministic frame step so zoom easing spans many observable frames.
const EPSILON: float = 0.02  # Pixel tolerance for floating-point geometry checks.

var _checks: int = 0  # Number of completed assertions.
var _failures: int = 0  # Number of failed assertions.


# Defers the test until the SceneTree root viewport is available.
func _init() -> void:  # SceneTree initialization callback.
	call_deferred("_run_all")  # Start the asynchronous suite after engine startup.


# Records one named assertion without aborting the remaining checks.
func _check(state: int, label: String) -> void:  # Track a pass or failure using integer state.
	_checks += 1  # Count every assertion executed.
	if state == 0:  # Zero represents a failed expectation.
		_failures += 1  # Track the final failure count.
		print("[FAIL] ", label)  # Print the failed expectation.


# Verifies the island is layered naturally inside a fully covered world and never exposes an empty background.
func _run_all() -> void:  # Execute all zoom, bounds and ocean-seam checks.
	var world: WorldRoot = WorldRoot.new()  # Allocate the real playable world scene.
	get_root().add_child(world)  # Enter the scene tree and generate the world synchronously.
	await process_frame  # Allow the camera and canvas layers to settle for one frame.
	var report: Dictionary = world.get_generation_report()  # Read generated geometry and timing metrics.
	var view: TerrainView = world.get_terrain_view()  # Read the layered terrain presentation node.
	var camera: WorldCamera = world.get_world_camera()  # Read the active 2D camera controller.
	var extent: float = TerrainProfile.WORLD_EXTENT  # Full navigable world side length including outer ocean.
	var island_size: float = TerrainProfile.WORLD_SIZE  # Generated island side length.
	var origin: Vector2 = TerrainProfile.ISLAND_ORIGIN  # Top-left world coordinate of the island raster.
	_check(int(extent > island_size), "navigable world extends beyond the generated island")  # Require real ocean margins rather than a map-sized camera cage.
	_check(int(float(report.get("world_extent", 0.0)) == extent), "generation report exposes full world extent")  # Verify report geometry.
	_check(int(Vector2(float(report.get("island_origin", Vector2.ZERO).x), float(report.get("island_origin", Vector2.ZERO).y)).distance_to(origin) < EPSILON), "generation report exposes centered island origin")  # Verify island placement data.
	var presentation: Dictionary = view.get_presentation_state()  # Read layered rendering configuration.
	_check(int(presentation.get("has_ocean_texture", 0) == 1), "seamless ocean backdrop texture is installed")  # Verify outer ocean exists.
	_check(int(presentation.get("has_base_texture", 0) == 1), "alpha-masked island texture is installed")  # Verify island overlay exists.
	_check(int(presentation.get("has_detail_overlay", 0) == 1), "fine grain overlay covers the layered world")  # Verify shared detail layer exists.
	_check(int(float(presentation.get("world_extent", 0.0)) == extent), "terrain view covers the full navigable extent")  # Verify view geometry spans all navigable water.
	_check(int(float(presentation.get("island_size", 0.0)) == island_size), "terrain view reports generated island size")  # Verify island drawing size.
	_check(int((presentation.get("island_origin", Vector2.ZERO) as Vector2).distance_to(origin) < EPSILON), "terrain view reports centered island placement")  # Verify island drawing origin.
	_check(int(origin.x >= 0.0 and origin.y >= 0.0 and origin.x + island_size <= extent + EPSILON and origin.y + island_size <= extent + EPSILON), "island sits completely inside the outer ocean world")  # Require ocean on every side.
	_check(int(absf(origin.x * 2.0 + island_size - extent) < EPSILON and absf(origin.y * 2.0 + island_size - extent) < EPSILON), "ocean margins are symmetric around the island")  # Verify centered margins.
	var ocean_texture: Texture2D = view._ocean_texture  # Access the generated seamless tile for pixel checks.
	var island_texture: Texture2D = view._base_texture  # Access the generated island raster for alpha checks.
	var ocean_tile_world_size: float = float(ocean_texture.get_width()) * TerrainOceanBaker.WORLD_TEXEL_SIZE  # World units covered by one ocean tile.
	var ocean_tile_count: int = int(ceil(extent / ocean_tile_world_size))  # Number of repeated tiles along each world axis.
	_check(int(ocean_tile_count * ocean_tile_world_size >= extent - EPSILON), "repeated ocean tiles cover the complete navigable world")  # Verify tiling cannot leave an uncovered strip.
	_check(int(ocean_texture.get_width() == TerrainOceanBaker.TILE_SIZE and ocean_texture.get_height() == TerrainOceanBaker.TILE_SIZE), "ocean backdrop uses the full seamless tile resolution")  # Verify expected generated tile dimensions.
	var ocean_image: Image = ocean_texture.get_image()  # Read back the uploaded ocean tile for inspection.
	var ocean_opaque: int = 1  # Assume every sampled ocean pixel is opaque.
	var sample_points: Array[Vector2i] = [Vector2i(0, 0), Vector2i(511, 511), Vector2i(1023, 1023), Vector2i(173, 881), Vector2i(900, 37)]  # Corners, center and interior samples.
	for sample_point: Vector2i in sample_points:  # Check opacity at representative positions.
		if ocean_image.get_pixelv(sample_point).a8 != 255:  # A transparent ocean pixel would reveal the grey engine clear colour.
			ocean_opaque = 0  # Mark the backdrop as unsafe.
	_check(ocean_opaque == 1, "outer ocean tile is fully opaque at corners and interior")  # Verify backdrop cannot reveal background through holes.
	var ocean_pixel: Color = ocean_image.get_pixel(512, 512)  # Sample the middle of the tile for palette sanity.
	_check(int(ocean_pixel.b > ocean_pixel.r and ocean_pixel.b > ocean_pixel.g * 0.8 and ocean_pixel.v < 0.55 and ocean_pixel.v > 0.05), "outer ocean uses a natural dark sea-blue palette")  # Ensure backdrop is water-coloured rather than grey or empty.
	var island_image: Image = island_texture.get_image()  # Read back the uploaded island raster for alpha checks.
	var resolution: int = island_image.get_width()  # Raster side length in texels.
	var borders_clear: int = 1  # Assume all four island raster borders are transparent.
	for sample_index: int in range(0, resolution, 16):  # Sample along every border without checking millions of pixels individually.
		if island_image.get_pixel(sample_index, 0).a8 != 0 or island_image.get_pixel(sample_index, resolution - 1).a8 != 0:  # Top and bottom borders must reveal outer ocean.
			borders_clear = 0  # Record a visible hard horizontal edge.
		if island_image.get_pixel(0, sample_index).a8 != 0 or island_image.get_pixel(resolution - 1, sample_index).a8 != 0:  # Left and right borders must reveal outer ocean.
			borders_clear = 0  # Record a visible hard vertical edge.
	_check(borders_clear == 1, "all island raster borders are fully transparent over the outer ocean")  # This removes the rectangular map boundary at every zoom.
	var opaque_samples: int = 0  # Count opaque interior land or coastal water samples.
	var transparent_samples: int = 0  # Count transparent deep-ocean samples inside the island raster.
	for sample_y: int in range(0, resolution, 32):  # Sample a coarse grid across the island raster.
		for sample_x: int in range(0, resolution, 32):  # Cover both axes with a sparse grid.
			var alpha_byte: int = island_image.get_pixel(sample_x, sample_y).a8  # Read the opacity of this sample.
			if alpha_byte == 255:  # Fully opaque samples belong to land or shallow coastal water.
				opaque_samples += 1  # Count one opaque sample.
			elif alpha_byte == 0:  # Fully transparent samples belong to open ocean showing the backdrop.
				transparent_samples += 1  # Count one transparent sample.
	_check(opaque_samples > 100, "island land and shallow margins remain opaque over the ocean backdrop")  # Ensure the island is solid where intended.
	_check(transparent_samples > 100, "deep open-ocean areas inside the island raster reveal the seamless backdrop")  # Ensure deep water is not boxed into the island raster.
	_check(int(island_image.get_pixel(resolution / 2, resolution / 2).a8 == 255), "island interior terrain remains fully opaque")  # Ensure the continent centre is solid.
	var initial_state: Dictionary = camera.get_view_state()  # Snapshot camera geometry and zoom limits.
	var viewport_size: Vector2 = camera.get_viewport_rect().size  # Current viewport in canvas units.
	var initial_rect: Rect2 = _visible_world_rect(camera)  # Rectangle of world space visible at startup.
	_check(_rect_inside_world(initial_rect, extent) == 1, "initial camera view lies fully inside the navigable world")  # Verify startup cannot show outside background.
	var expected_minimum: float = maxf(TerrainProfile.CAMERA_MIN_ZOOM, maxf(viewport_size.x, viewport_size.y) / extent)  # Minimum zoom that keeps the viewport fully covered.
	_check(int(absf(float(initial_state["min_zoom"]) - expected_minimum) < 0.0001), "minimum zoom is derived from viewport coverage and authored floor")  # Verify dynamic zoom floor.
	_test_cursor_anchored_zoom(camera)  # Verify wheel zoom-in keeps the world point under the mouse cursor stationary.
	_test_smooth_zoom_out(camera, extent, expected_minimum)  # Push maximum zoom-out and inspect every eased frame.
	_test_bounds_at_minimum_zoom(camera, extent)  # Verify every extreme pan remains covered by the actual world.
	_test_smooth_zoom_in(camera, expected_minimum)  # Verify zooming back in also eases smoothly and stays valid.
	world.queue_free()  # Release generated textures and camera state.
	await process_frame  # Allow queued frees to finish before exiting.
	print("[ZOOM TEST] checks=", _checks, " failures=", _failures)  # Report total assertions and failures.
	quit(1 if _failures > 0 else 0)  # Return non-zero when any expectation fails.


# Returns the world-space rectangle currently visible through the camera.
func _visible_world_rect(camera: WorldCamera) -> Rect2:  # Compute exact visible bounds from viewport size, zoom and position.
	var viewport_size: Vector2 = camera.get_viewport_rect().size  # Viewport size in canvas units.
	var zoom_value: float = float(camera.get_view_state()["zoom"])  # Current active scalar zoom.
	var half_view: Vector2 = viewport_size * 0.5 / zoom_value  # Half visible extents in world units.
	return Rect2(camera.position - half_view, half_view * 2.0)  # Visible world rectangle.


# Returns integer one when the supplied rectangle is fully inside the world bounds.
func _rect_inside_world(rect: Rect2, extent: float) -> int:  # Check rectangle containment with a small floating-point tolerance.
	var inside: int = int(rect.position.x >= -EPSILON and rect.position.y >= -EPSILON and rect.end.x <= extent + EPSILON and rect.end.y <= extent + EPSILON)  # Verify all four edges stay within the actual world.
	return inside  # Return integer one for a fully contained view.


# Verifies wheel zoom-in keeps the world point beneath an off-center mouse cursor fixed on screen.
func _test_cursor_anchored_zoom(camera: WorldCamera) -> void:  # Exercise cursor-centred magnification and camera movement toward the cursor.
	camera.position = TerrainProfile.CAMERA_START_POSITION  # Restore the curated starting viewpoint.
	camera._current_zoom = TerrainProfile.CAMERA_START_ZOOM  # Start from the configured active zoom.
	camera._target_zoom = TerrainProfile.CAMERA_START_ZOOM  # Start from the configured target zoom.
	camera._zoom_anchor_state = 0  # Clear any previous anchor before the isolated cursor-zoom test.
	camera._apply_zoom()  # Push the starting zoom into Camera2D.
	camera._clamp_to_world()  # Ensure the baseline view is legal.
	var viewport_size: Vector2 = camera.get_viewport_rect().size  # Viewport dimensions in canvas coordinates.
	var screen_center: Vector2 = viewport_size * 0.5  # Screen position corresponding to the camera center.
	var cursor: Vector2 = viewport_size * Vector2(0.72, 0.30)  # Deliberately off-center upper-right mouse position.
	var start_zoom: float = float(camera.get_view_state()["zoom"])  # Baseline active zoom before wheel input.
	var start_position: Vector2 = camera.position  # Baseline camera center before zooming.
	var start_world_under_cursor: Vector2 = start_position + (cursor - screen_center) / start_zoom  # World point visible beneath the cursor before zooming.
	for notch: int in range(3):  # Simulate three upward wheel notches at the same cursor position.
		var wheel_up: InputEventMouseButton = InputEventMouseButton.new()  # Allocate a synthetic wheel-in event.
		wheel_up.button_index = MOUSE_BUTTON_WHEEL_UP  # Select upward wheel scrolling.
		wheel_up.pressed = 1 == 1  # Mark the wheel event active.
		wheel_up.position = cursor  # Place the mouse cursor at the chosen off-center screen position.
		camera._unhandled_input(wheel_up)  # Feed the event through the real camera input handler.
	for frame: int in range(140):  # Allow the smooth zoom animation to converge completely.
		camera._process(TEST_DELTA)  # Step the camera with the real process callback.
	var final_state: Dictionary = camera.get_view_state()  # Read the settled zoom and position.
	var final_zoom: float = float(final_state["zoom"])  # Active zoom after the three wheel notches.
	var final_position: Vector2 = Vector2(final_state["position"])  # Camera center after anchored zooming.
	var final_world_under_cursor: Vector2 = final_position + (cursor - screen_center) / final_zoom  # World point visible beneath the cursor after zooming.
	_check(int(final_zoom > start_zoom + 0.2), "wheel zoom-in around the mouse visibly magnifies the view")  # Verify zoom-in actually occurred.
	_check(int(final_world_under_cursor.distance_to(start_world_under_cursor) < 0.05), "world point beneath the mouse stays fixed throughout smooth zoom-in")  # Core cursor-anchor requirement.
	_check(int(final_position.distance_to(start_position) > 1.0), "cursor zoom moves the camera center toward the mouse anchor instead of remaining fixed")  # Verify position shifts toward the cursor world point.


# Simulates wheel zoom-out to the floor and checks smooth monotonic easing plus full viewport coverage.
func _test_smooth_zoom_out(camera: WorldCamera, extent: float, expected_minimum: float) -> void:  # Verify zoom-out cannot expose empty background.
	var previous_zoom: float = float(camera.get_view_state()["zoom"])  # Record startup zoom before scrolling.
	for notch: int in range(90):  # Request far more zoom-out steps than needed to reach the floor.
		var wheel_down: InputEventMouseButton = InputEventMouseButton.new()  # Allocate a synthetic wheel event.
		wheel_down.button_index = MOUSE_BUTTON_WHEEL_DOWN  # Select downward scrolling, which zooms out.
		wheel_down.pressed = 1 == 1  # Mark the wheel event active.
		wheel_down.position = camera.get_viewport_rect().size * 0.5  # Keep zoom-out coverage checks centered on the cursor.
		camera._unhandled_input(wheel_down)  # Feed the wheel event through the real camera input path.
	var requested_state: Dictionary = camera.get_view_state()  # Read the clamped target zoom.
	_check(int(absf(float(requested_state["target_zoom"]) - expected_minimum) < 0.0001), "repeated wheel-out stops exactly at the viewport-safe minimum zoom")  # Verify target clamps before reaching an outside-visible zoom.
	_check(int(absf(float(requested_state["min_zoom"]) - expected_minimum) < 0.0001), "camera reports the effective viewport-safe minimum zoom")  # Verify exposed zoom limit.
	_check(int(previous_zoom > expected_minimum), "zoom-out starts above the floor so easing can be observed")  # Ensure the test exercises actual zoom travel.
	var starting_gap: float = previous_zoom - expected_minimum  # Total zoom distance the smooth controller must travel to reach the floor.
	var decreasing_frames: int = 0  # Count frames where active zoom strictly decreased.
	var monotonic: int = 1  # Assume zoom never rebounds during a pure zoom-out.
	var largest_single_step: float = 0.0  # Track the largest one-frame change to reject an instant snap.
	for frame: int in range(140):  # Advance enough frames for the exponential easing to settle.
		camera._process(TEST_DELTA)  # Step the real camera process callback.
		var current_zoom: float = float(camera.get_view_state()["zoom"])  # Read the zoom after this frame.
		var step_delta: float = previous_zoom - current_zoom  # Zoom-out should make this value positive or zero.
		if step_delta < -0.00005:  # Reject rebound during pure zoom-out.
			monotonic = 0  # Record a monotonicity failure.
		if step_delta > 0.00005:  # Count frames that still visibly ease toward the target.
			decreasing_frames += 1  # Track smooth multi-frame travel.
		largest_single_step = maxf(largest_single_step, absf(step_delta))  # Track the largest one-frame jump.
		previous_zoom = current_zoom  # Use this frame's zoom as the next baseline.
	_check(monotonic == 1, "zoom-out changes smoothly in one direction without snapping or rebounding")  # Verify smooth monotonic scaling.
	_check(decreasing_frames >= 8, "zoom-out eases across many frames rather than jumping instantly")  # Verify smooth interpolation is active.
	_check(largest_single_step < starting_gap * 0.5, "largest single-frame zoom-out step stays gentle relative to total travel")  # Guard against abrupt scale-independent jumps.
	var settled_state: Dictionary = camera.get_view_state()  # Read the converged zoom and position.
	_check(int(absf(float(settled_state["zoom"]) - expected_minimum) < 0.0007), "smooth zoom-out settles at the viewport-safe minimum")  # Verify easing reaches the floor.
	var settled_rect: Rect2 = _visible_world_rect(camera)  # Compute visible world bounds at full zoom-out.
	_check(_rect_inside_world(settled_rect, extent) == 1, "maximum zoom-out stays entirely inside the actual game world")  # Core requirement: no outside world visible.
	_check(int(settled_rect.size.x <= extent + EPSILON and settled_rect.size.y <= extent + EPSILON), "zoom-out floor keeps the visible rectangle no larger than the navigable world")  # Verify viewport never exceeds world dimensions.
	_check(int(absf(settled_rect.size.x - extent) < 0.1 or absf(settled_rect.size.y - extent) < 0.1), "one world axis exactly fills the viewport at full zoom-out")  # Verify coverage is tight rather than leaving uncovered borders.
	print("[ZOOM TEST] min_zoom=", snappedf(expected_minimum, 0.000001), " visible=", settled_rect.size.x, "x", settled_rect.size.y, " world=", extent, "x", extent)  # Print the verified coverage geometry.


# Pans to every extreme at minimum zoom and confirms the camera clamp still leaves no outside gap.
func _test_bounds_at_minimum_zoom(camera: WorldCamera, extent: float) -> void:  # Stress-test camera bounds at the widest legal view.
	var corners: Array[Vector2] = [Vector2(-99999.0, -99999.0), Vector2(99999.0, -99999.0), Vector2(-99999.0, 99999.0), Vector2(99999.0, 99999.0)]  # Four extreme pan requests beyond the world.
	var corner_labels: Array[String] = ["north-west", "north-east", "south-west", "south-east"]  # Readable labels for each extreme direction.
	for corner_index: int in range(corners.size()):  # Test each extreme independently.
		camera.position = corners[corner_index]  # Push the camera far outside the chosen corner.
		camera._clamp_to_world()  # Apply the same clamping used during real panning and dragging.
		var rect: Rect2 = _visible_world_rect(camera)  # Compute the visible world rectangle after clamping.
		_check(_rect_inside_world(rect, extent) == 1, "minimum-zoom view stays inside world at " + corner_labels[corner_index] + " extreme")  # Confirm no corner can expose empty background.
	camera.position = TerrainProfile.WORLD_CENTER  # Return to the world center after boundary stress checks.
	camera._clamp_to_world()  # Reapply normal bounds after centering.


# Resets to the zoom floor, wheels in, and verifies smooth monotonic zoom-in with legal view bounds.
func _test_smooth_zoom_in(camera: WorldCamera, minimum_zoom: float) -> void:  # Verify the reverse zoom direction is equally smooth.
	camera._current_zoom = minimum_zoom  # Start active zoom at the verified minimum.
	camera._target_zoom = minimum_zoom  # Start target zoom at the verified minimum.
	camera.position = TerrainProfile.WORLD_CENTER  # Begin centered over the world.
	camera._apply_zoom()  # Push the starting zoom into Camera2D.
	camera._clamp_to_world()  # Clamp the centered view.
	for notch: int in range(4):  # Request four zoom-in wheel notches.
		var wheel_up: InputEventMouseButton = InputEventMouseButton.new()  # Allocate a synthetic wheel event.
		wheel_up.button_index = MOUSE_BUTTON_WHEEL_UP  # Select upward scrolling, which zooms in.
		wheel_up.pressed = 1 == 1  # Mark the wheel event active.
		wheel_up.position = camera.get_viewport_rect().size * 0.5  # Keep zoom-in coverage checks centered on the cursor.
		camera._unhandled_input(wheel_up)  # Feed the wheel event through the real camera input path.
	var target_zoom: float = float(camera.get_view_state()["target_zoom"])  # Read the requested zoom after scrolling in.
	_check(int(target_zoom > minimum_zoom + 0.01), "wheel-up requests a closer zoom above the minimum")  # Verify zoom-in target changed.
	var previous_zoom: float = minimum_zoom  # Track the starting active zoom.
	var increasing_frames: int = 0  # Count frames where active zoom strictly increased.
	var monotonic: int = 1  # Assume zoom never rebounds during pure zoom-in.
	for frame: int in range(90):  # Advance enough frames for smooth zoom-in to settle.
		camera._process(TEST_DELTA)  # Step the camera process callback.
		var current_zoom: float = float(camera.get_view_state()["zoom"])  # Read current active zoom.
		var step_delta: float = current_zoom - previous_zoom  # Zoom-in should make this value positive or zero.
		if step_delta < -0.00005:  # Reject rebound during pure zoom-in.
			monotonic = 0  # Record a monotonicity failure.
		if step_delta > 0.00005:  # Count frames with visible easing.
			increasing_frames += 1  # Track multi-frame travel.
		previous_zoom = current_zoom  # Use this frame's zoom as the next baseline.
	_check(monotonic == 1, "zoom-in changes smoothly in one direction without snapping or rebounding")  # Verify smooth monotonic zoom-in.
	_check(increasing_frames >= 6, "zoom-in eases across multiple frames rather than jumping instantly")  # Verify smooth interpolation is active.
	_check(int(absf(float(camera.get_view_state()["zoom"]) - target_zoom) < 0.0007), "smooth zoom-in settles at the requested closer zoom")  # Verify easing reaches its target.
	var rect: Rect2 = _visible_world_rect(camera)  # Compute visible bounds after zooming in.
	_check(_rect_inside_world(rect, TerrainProfile.WORLD_EXTENT) == 1, "zoomed-in centered view remains fully inside the actual world")  # Verify coverage at closer zoom.
