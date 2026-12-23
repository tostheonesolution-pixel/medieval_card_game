extends Camera2D  # Strictly 2D top-down camera that acts as the player controller.
class_name WorldCamera  # Global class name for the world camera and navigation state machine.

var _world_extent: float = TerrainProfile.WORLD_EXTENT  # Side length of the full navigable world including outer ocean.
var _preferred_min_zoom: float = TerrainProfile.CAMERA_MIN_ZOOM  # Authored zoom-out floor before viewport coverage is considered.
var _min_zoom: float = TerrainProfile.CAMERA_MIN_ZOOM  # Effective zoom-out limit raised whenever needed to cover the viewport.
var _max_zoom: float = TerrainProfile.CAMERA_MAX_ZOOM  # Closest allowed zoom-in level.
var _target_zoom: float = TerrainProfile.CAMERA_START_ZOOM  # Zoom level the smooth controller is moving toward.
var _current_zoom: float = TerrainProfile.CAMERA_START_ZOOM  # Zoom level currently applied to the camera.
var _zoom_anchor_state: int = 0  # Integer one while zooming around the stored mouse anchor, zero for center zoom.
var _zoom_anchor_screen: Vector2 = Vector2.ZERO  # Viewport-space mouse position that must stay over the same world point.
var _zoom_anchor_world: Vector2 = Vector2.ZERO  # World-space point captured under the mouse when the wheel zoom began.
var _move_state: Dictionary = {  # Integer one or zero state for each WASD direction, in O(1) storage.
	"west": 0,  # A key held state.
	"east": 0,  # D key held state.
	"north": 0,  # W key held state.
	"south": 0,  # S key held state.
}  # End of the movement-state dictionary.
var _velocity: Vector2 = Vector2.ZERO  # Smoothed pan velocity in world units per second.
var _drag_state: int = TerrainProfile.CAMERA_BUTTON_STATE_OFF  # Middle mouse drag state, zero for idle and one for held.
var _active_state: int = 0  # Integer one once the camera has been configured and activated.
var _viewport_scale: float = 1.0  # Width ratio from the original 4K canvas to the viewport hosting the camera.


# Stores immutable navigation settings before the camera enters the scene tree.
func configure(world_extent: float, start_zoom: float, min_zoom: float, max_zoom: float) -> void:  # Set the navigation bounds and zoom limits.
	_world_extent = world_extent  # Keep the camera inside the full world including outer ocean.
	_preferred_min_zoom = min_zoom  # Store the authored zoom-out floor.
	_min_zoom = min_zoom  # Start with the authored floor; the ready callback raises it to cover the viewport.
	_max_zoom = max_zoom  # Store the closest zoom-in value.
	_target_zoom = clampf(start_zoom, _min_zoom, _max_zoom)  # Clamp the initial zoom target to valid limits.
	_current_zoom = _target_zoom  # Start at the requested zoom without an initial zoom animation.
	_active_state = 1  # Mark configuration as complete.


# Initializes camera limits, applies viewport-aware zoom limits and makes this the active 2D camera.
func _ready() -> void:  # Godot lifecycle callback after the camera enters the tree.
	limit_left = 0  # Keep the left screen edge at or beyond the west world boundary.
	limit_top = 0  # Keep the top screen edge at or beyond the north world boundary.
	limit_right = int(_world_extent)  # Keep the right screen edge at or before the east world boundary.
	limit_bottom = int(_world_extent)  # Keep the bottom screen edge at or before the south world boundary.
	position = TerrainProfile.CAMERA_START_POSITION  # Begin at the curated scenic viewpoint in expanded world coordinates.
	_viewport_scale = clampf(get_viewport_rect().size.x / 3840.0, 0.05, 4.0)  # Adapt framing and zoom range to the available card content width.
	if absf(_viewport_scale - 1.0) > 0.0001:  # Keep original behavior on the full-width 4K canvas.
		_max_zoom *= _viewport_scale  # Preserve relative zoom-in depth inside a smaller content viewport.
		_target_zoom = clampf(_target_zoom * _viewport_scale, _preferred_min_zoom, _max_zoom)  # Preserve the opening world framing.
		_current_zoom = _target_zoom  # Apply adapted opening zoom without animation.
	_refresh_zoom_limits()  # Raise the zoom-out floor if the viewport would otherwise reveal space outside the world.
	_apply_zoom()  # Copy the current zoom into Camera2D.zoom.
	_clamp_to_world()  # Ensure the viewport fits cleanly inside the world limits.
	make_current()  # Activate this as the camera that renders the 2D canvas.


# Advances keyboard panning, smooth zooming and drag-state cleanup every frame.
func _process(delta: float) -> void:  # Called by the scene tree for every rendered frame.
	if _active_state == 0:  # Do nothing until configuration has completed.
		return  # Skip an unconfigured camera safely.
	_refresh_zoom_limits()  # Recompute coverage limits in case the window or viewport size changed.
	_release_drag_if_needed()  # Recover if the middle button was released outside the window.
	_poll_movement_state()  # Read WASD keys into integer held states.
	_update_pan(delta)  # Move the camera with smoothed screen-relative panning.
	_update_zoom(delta)  # Ease the zoom toward its target and keep the view inside the world.


# Keeps the zoom-out limit high enough that the visible viewport always fits inside the actual world.
func _refresh_zoom_limits() -> void:  # Couple minimum zoom to the current viewport and navigable world size.
	var viewport_size: Vector2 = get_viewport_rect().size  # Current viewport dimensions in canvas units.
	var horizontal_cover_zoom: float = viewport_size.x / _world_extent  # Smallest zoom where world width fills the viewport.
	var vertical_cover_zoom: float = viewport_size.y / _world_extent  # Smallest zoom where world height fills the viewport.
	_min_zoom = maxf(_preferred_min_zoom, maxf(horizontal_cover_zoom, vertical_cover_zoom))  # Choose the stronger coverage limit so no outside background can appear.
	if _max_zoom < _min_zoom:  # Handle an unusually large viewport where coverage exceeds the normal closest zoom.
		_max_zoom = _min_zoom  # Never let the zoom-in ceiling sit below the zoom-out floor.
	_target_zoom = clampf(_target_zoom, _min_zoom, _max_zoom)  # Pull any now-illegal zoom request back inside the legal range.
	if _current_zoom < _min_zoom:  # Raise the active zoom immediately when coverage requires it.
		_current_zoom = _min_zoom  # Prevent a temporarily too-wide frame after a viewport growth.
		_apply_zoom()  # Push the corrected zoom into the engine camera.
	elif _current_zoom > _max_zoom:  # Clamp an unexpectedly high active zoom after a viewport change.
		_current_zoom = _max_zoom  # Cap active zoom at the legal ceiling.
		_apply_zoom()  # Push the corrected zoom into the engine camera.


# Converts physical WASD key queries into integer one-or-zero movement states.
func _poll_movement_state() -> void:  # Refresh the four directional held states.
	_move_state["west"] = int(Input.is_physical_key_pressed(KEY_A))  # Integer one while A is held.
	_move_state["east"] = int(Input.is_physical_key_pressed(KEY_D))  # Integer one while D is held.
	_move_state["north"] = int(Input.is_physical_key_pressed(KEY_W))  # Integer one while W is held.
	_move_state["south"] = int(Input.is_physical_key_pressed(KEY_S))  # Integer one while S is held.


# Updates the pan velocity and position from the current directional state dictionary.
func _update_pan(delta: float) -> void:  # Integrate smoothed WASD movement into the camera position.
	if _drag_state == TerrainProfile.CAMERA_BUTTON_STATE_HELD:  # Direct dragging takes priority over keyboard inertia.
		_velocity = Vector2.ZERO  # Stop any residual pan while the user drags the map.
		return  # The mouse motion handler performs the actual drag movement.
	var horizontal_state: int = int(_move_state["east"]) - int(_move_state["west"])  # Net east-west input in the range minus one to one.
	var vertical_state: int = int(_move_state["south"]) - int(_move_state["north"])  # Net north-south input in the range minus one to one.
	var direction: Vector2 = Vector2(float(horizontal_state), float(vertical_state))  # Build a directional vector from integer states.
	if direction.length_squared() > 0.0:  # Normalize only when at least one movement key is held.
		direction = direction.normalized()  # Prevent faster diagonal movement.
	var world_speed: float = TerrainProfile.CAMERA_PAN_SPEED * _viewport_scale / _current_zoom  # Keep perceived pan speed stable across card sizes and zoom levels.
	var target_velocity: Vector2 = direction * world_speed  # Desired world-space velocity for this frame.
	var response: float = clampf(1.0 - exp(-TerrainProfile.CAMERA_ACCELERATION * delta), 0.0, 1.0)  # Frame-rate independent velocity easing.
	_velocity = _velocity.lerp(target_velocity, response)  # Smoothly accelerate or brake the camera.
	if _velocity.length_squared() < 0.01 and direction.length_squared() == 0.0:  # Stop tiny residual drift when no key is held.
		_velocity = Vector2.ZERO  # Snap residual near-zero speed to rest.
	position += _velocity * delta  # Apply the smoothed pan to the camera position.
	_clamp_to_world()  # Never let panning expose space outside the world.


# Eases the camera zoom toward its target and keeps the visible rectangle inside the world.
func _update_zoom(delta: float) -> void:  # Apply smooth mouse-wheel scaling.
	var zoom_difference: float = _target_zoom - _current_zoom  # Remaining distance to the requested zoom.
	if absf(zoom_difference) > 0.0001:  # Only update while the zoom is still changing.
		var response: float = clampf(1.0 - exp(-TerrainProfile.CAMERA_ZOOM_RESPONSE * delta), 0.0, 1.0)  # Frame-rate independent zoom easing.
		_current_zoom = lerpf(_current_zoom, _target_zoom, response)  # Move smoothly toward the wheel target.
		if absf(_target_zoom - _current_zoom) < 0.0005:  # Snap when the remaining change is imperceptible.
			_current_zoom = _target_zoom  # Finish exactly on the requested zoom.
		if _zoom_anchor_state == 1:  # Keep the world point under the mouse cursor fixed while magnification eases.
			position = _zoom_anchor_world - (_zoom_anchor_screen - get_viewport_rect().size * 0.5) / _current_zoom  # Solve camera center so the anchor projects to the same screen position.
		_apply_zoom()  # Push the current zoom into the 2D camera.
		_clamp_to_world()  # Keep viewport edges inside the world after scaling.
		if _current_zoom == _target_zoom:  # Release the anchor once smooth zooming has fully settled.
			_zoom_anchor_state = 0  # Return to the idle integer anchor state.


# Writes the scalar zoom to Camera2D's two-dimensional zoom vector.
func _apply_zoom() -> void:  # Synchronize the controller with the engine camera.
	zoom = Vector2(_current_zoom, _current_zoom)  # Use equal horizontal and vertical magnification for distortion-free 2D.


# Restricts the camera center so the visible world rectangle never extends outside the world rectangle.
func _clamp_to_world() -> void:  # Keep the view inside the full navigable world bounds.
	var viewport_size: Vector2 = get_viewport_rect().size  # Current viewport dimensions in canvas units.
	var half_view: Vector2 = viewport_size * 0.5 / _current_zoom  # Half of the visible world width and height.
	var center: float = _world_extent * 0.5  # World center coordinate on either axis.
	var min_x: float = minf(half_view.x, center)  # Leftmost legal camera center, collapsing to center when the world fits.
	var max_x: float = maxf(_world_extent - half_view.x, center)  # Rightmost legal camera center.
	var min_y: float = minf(half_view.y, center)  # Topmost legal camera center.
	var max_y: float = maxf(_world_extent - half_view.y, center)  # Bottommost legal camera center.
	position.x = clampf(position.x, min_x, max_x)  # Clamp horizontal position inside the view limits.
	position.y = clampf(position.y, min_y, max_y)  # Clamp vertical position inside the view limits.


# Handles mouse wheel zoom and middle-button drag events for the top-down camera.
func _unhandled_input(event: InputEvent) -> void:  # Receive mouse input not consumed by interface controls.
	if event is InputEventMouseButton:  # Mouse buttons include the scroll wheel on desktop platforms.
		var button_event: InputEventMouseButton = event as InputEventMouseButton  # Typed view of the button event.
		if button_event.button_index == MOUSE_BUTTON_MIDDLE:  # Middle button starts and ends camera dragging.
			_drag_state = TerrainProfile.CAMERA_BUTTON_STATE_HELD if button_event.pressed else TerrainProfile.CAMERA_BUTTON_STATE_OFF  # Store integer drag state instead of a boolean flag.
			if _drag_state == TerrainProfile.CAMERA_BUTTON_STATE_HELD:  # Starting a fresh drag.
				_velocity = Vector2.ZERO  # Cancel keyboard momentum while dragging.
			get_viewport().set_input_as_handled()  # Consume the middle-button event.
		elif button_event.pressed and button_event.button_index == MOUSE_BUTTON_WHEEL_UP:  # Each upward wheel notch zooms in.
			_request_zoom_step(TerrainProfile.CAMERA_ZOOM_STEP, button_event.position)  # Zoom in around the mouse cursor at the wheel event position.
			get_viewport().set_input_as_handled()  # Consume the zoom-in wheel event.
		elif button_event.pressed and button_event.button_index == MOUSE_BUTTON_WHEEL_DOWN:  # Each downward wheel notch zooms out.
			_request_zoom_step(1.0 / TerrainProfile.CAMERA_ZOOM_STEP, button_event.position)  # Zoom out around the mouse cursor at the wheel event position.
			get_viewport().set_input_as_handled()  # Consume the zoom-out wheel event.
	elif event is InputEventMouseMotion and _drag_state == TerrainProfile.CAMERA_BUTTON_STATE_HELD:  # Dragging only responds while the middle button state is held.
		var motion_event: InputEventMouseMotion = event as InputEventMouseMotion  # Typed view of the pointer motion event.
		position -= motion_event.relative / _current_zoom  # Move the map with the pointer by shifting the camera in the opposite direction.
		_clamp_to_world()  # Keep dragged views inside the world.


# Multiplies the target zoom by a step factor and clamps it to the effective viewport-safe limits.
func _request_zoom_step(multiplier: float, anchor_screen: Vector2 = Vector2(-1.0, -1.0)) -> void:  # Change requested zoom, optionally anchoring it to the mouse position.
	_refresh_zoom_limits()  # Ensure the minimum zoom reflects the latest viewport coverage before clamping.
	var previous_target_zoom: float = _target_zoom  # Remember the old target so an already-clamped wheel notch does not retarget the anchor.
	_target_zoom = clampf(_target_zoom * multiplier, _min_zoom, _max_zoom)  # Clamp the new target to legal magnification.
	if anchor_screen.x >= 0.0 and absf(_target_zoom - previous_target_zoom) > 0.000001:  # Establish a fresh anchor only when a real mouse-anchored zoom change occurs.
		_zoom_anchor_screen = anchor_screen  # Store the cursor position in viewport coordinates.
		_zoom_anchor_world = position + (anchor_screen - get_viewport_rect().size * 0.5) / _current_zoom  # Record the world point currently under the cursor before zoom changes.
		_zoom_anchor_state = 1  # Enable anchor-preserving camera positioning for the zoom animation.


# Clears a held drag state when the operating system reports that the middle button is no longer down.
func _release_drag_if_needed() -> void:  # Recover from missed button-release events.
	if _drag_state == TerrainProfile.CAMERA_BUTTON_STATE_HELD and int(Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)) == 0:  # Button state query detects releases that happened outside the window.
		_drag_state = TerrainProfile.CAMERA_BUTTON_STATE_OFF  # Return to the idle integer state.


# Exposes read-only navigation state for headless tests and diagnostics.
func get_view_state() -> Dictionary:  # Return a snapshot without exposing mutable internals.
	return {  # Named values make camera assertions readable.
		"position": position,  # Current camera center in world coordinates.
		"zoom": _current_zoom,  # Current scalar zoom.
		"target_zoom": _target_zoom,  # Requested target zoom.
		"min_zoom": _min_zoom,  # Effective zoom-out limit that keeps the viewport covered.
		"max_zoom": _max_zoom,  # Effective zoom-in ceiling.
		"preferred_min_zoom": _preferred_min_zoom,  # Authored zoom-out floor before viewport coverage.
		"drag_state": _drag_state,  # Integer middle-button drag state.
		"velocity": _velocity,  # Current smoothed pan velocity.
		"world_extent": _world_extent,  # Configured navigable world extent including ocean.
		"move_state": _move_state.duplicate(),  # Copy of the four integer direction states.
	}  # End of navigation state dictionary.
