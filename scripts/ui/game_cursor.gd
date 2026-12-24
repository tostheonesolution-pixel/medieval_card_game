extends Control  # Topmost UI-only custom mouse pointer; never receives or blocks gameplay input.
class_name GameCursor  # Global custom arrow cursor that owns system-pointer visibility safely.

const ARROW_POINTS: Array[Vector2] = [Vector2(0, 0), Vector2(0, 29), Vector2(7, 22), Vector2(12, 34), Vector2(18, 31.5), Vector2(13, 20), Vector2(23, 20)]  # Arrow polygon with exact hot spot at local zero.
const POINTER_COLOR: Color = Color("f3e4c4")  # Parchment fill matches the existing game palette.
const OUTLINE_COLOR: Color = Color("21160f")  # Dark wood outline stays readable over bright terrain.
const SHADOW_COLOR: Color = Color(0.02, 0.014, 0.01, 0.48)  # Soft dark silhouette separates pointer from cards.
const MIN_SCALE: float = 0.65  # Keep pointer usable in compact windows.
const MAX_SCALE: float = 2.0  # Keep pointer proportionate on 4K displays.

var _pointer_active: int = 0  # Integer one while the custom arrow should be visible.
var _system_cursor_hidden: int = 0  # Tracks whether this node currently owns hidden system-pointer mode.
var _cached_scale: float = 1.0  # Redraw only when viewport scale changes.


# Activates the custom pointer after this UI node enters the live tree.
func _ready() -> void:  # Control lifecycle callback.
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # All clicks, drags and hovers pass through unchanged.
	focus_mode = Control.FOCUS_NONE  # Never steal keyboard focus from existing controls.
	_cached_scale = _cursor_scale()  # Cache current viewport-relative arrow size.
	_pointer_active = 0  # Start inactive before explicit activation.
	_system_cursor_hidden = 0  # No pointer mode owned yet.
	position = get_viewport().get_mouse_position()  # Start at the exact current pointer position.
	set_pointer_active(1)  # Hide system arrow and show custom arrow while game is active.


# Removes the custom pointer and always gives the normal system cursor back on teardown.
func _exit_tree() -> void:  # Leaving the running game or detaching UI.
	_pointer_active = 0  # Stop drawing the custom pointer.
	_set_system_cursor_hidden(0)  # Restore normal Windows pointer.


# Updates arrow position directly from viewport mouse coordinates every rendered frame.
func _process(_delta: float) -> void:  # Real-time pointer following without consuming input.
	if _pointer_active == 0:  # Do not draw or track while game is unfocused or shutting down.
		return  # System cursor is restored outside active play.
	position = get_viewport().get_mouse_position()  # Use exact UI-space mouse location for the arrow hot spot.
	var next_scale: float = _cursor_scale()  # Read current viewport-responsive arrow scale.
	if not is_equal_approx(next_scale, _cached_scale):  # Viewport resized.
		_cached_scale = next_scale  # Remember new visual size.
		queue_redraw()  # Rebuild arrow polygons at new scale.


# Shows or suspends the custom arrow and owns system cursor restoration.
func set_pointer_active(active_state: int) -> void:  # Called on startup, focus transitions and teardown.
	_pointer_active = active_state  # Switch custom drawing state.
	if _pointer_active == 1:  # Entering active gameplay.
		_set_system_cursor_hidden(1)  # Hide default system pointer while our arrow is visible.
		position = get_viewport().get_mouse_position()  # Eliminate stale position after focus return.
	else:  # Leaving game/focus or detaching.
		_set_system_cursor_hidden(0)  # Restore normal system pointer immediately.
	queue_redraw()  # Show or clear custom arrow in next paint.


# Reports integer state for tests and live diagnostics.
func is_pointer_active() -> int:  # Read custom arrow visibility state.
	return _pointer_active  # One means arrow is active while game is focused.


# Reports whether this UI pointer currently owns hidden system-cursor mode.
func is_system_cursor_hidden() -> int:  # Read system visibility guard state.
	return _system_cursor_hidden  # One means normal system cursor is hidden by this node.


# Applies guarded system-pointer visibility without touching gameplay input.
func _set_system_cursor_hidden(hidden_state: int) -> void:  # Idempotent system cursor ownership.
	if hidden_state == 1:  # Hide while active.
		if _system_cursor_hidden == 1:  # Already hidden by this node.
			return  # No transition needed.
		_system_cursor_hidden = 1  # Record ownership before/after applying mode.
		if DisplayServer.get_name() != "headless":  # Headless logic runs have no real mouse mode.
			Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)  # Hide Windows arrow without capturing or locking mouse.
	else:  # Restore normal pointer.
		if _system_cursor_hidden == 0:  # Nothing owned by this node.
			return  # Do not overwrite another system cursor state.
		_system_cursor_hidden = 0  # Release ownership before restoring.
		if DisplayServer.get_name() != "headless":  # Headless tests have no OS cursor.
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)  # Restore normal Windows arrow on leave/focus loss.


# Computes display scale matching existing responsive UI proportions.
func _cursor_scale() -> float:  # Keep pointer crisp and proportionate.
	var viewport_size: Vector2 = get_viewport_rect().size  # Canvas-item logical viewport size.
	return clampf(minf(viewport_size.x / 1920.0, viewport_size.y / 1080.0), MIN_SCALE, MAX_SCALE)  # Scale between compact and 4K sizes.


# Paints a sharp arrow with parchment fill, dark outline and grounding shadow at the hot spot.
func _draw() -> void:  # Custom arrow is rendered entirely by game UI.
	if _pointer_active == 0:  # Nothing to draw while suspended.
		return  # Normal system cursor is restored instead.
	var draw_scale: float = _cached_scale  # Use cached scale for consistent polygon.
	var points: PackedVector2Array = PackedVector2Array()  # Arrow shape in local pointer coordinates.
	var shadow: PackedVector2Array = PackedVector2Array()  # Offset silhouette for contrast.
	for point: Vector2 in ARROW_POINTS:  # Build scaled arrow vertices.
		points.append(point * draw_scale)  # Tip stays exactly at local zero.
		shadow.append(point * draw_scale + Vector2(2.0, 2.5) * draw_scale)  # Down-right shadow keeps hit point crisp.
	draw_colored_polygon(shadow, SHADOW_COLOR)  # Soft dark grounding silhouette.
	draw_colored_polygon(points, POINTER_COLOR)  # Bright parchment arrow fill.
	var outline: PackedVector2Array = PackedVector2Array(points)  # Closed outline follows fill boundary.
	outline.append(points[0])  # Close polygon for uniform outline.
	draw_polyline(outline, OUTLINE_COLOR, 2.4 * draw_scale, 1 == 1)  # Crisp dark contour with antialiasing.
	draw_circle(Vector2.ZERO, 1.35 * draw_scale, Color("d9ad56"))  # Tiny gold tip accents exact hot spot.
