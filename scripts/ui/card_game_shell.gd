extends Control  # Whole-game presentation shell: parchment card frame plus clipped, responsive gameplay viewport.
class_name CardGameShell  # Global class name for the card-container entry scene.

const FRAME_PATH: String = "res://assets/cards/world_card_frame.png"  # Supplied parchment frame with annotations cleared only inside the black content region.
const SOURCE_SIZE: Vector2 = Vector2(664.0, 1001.0)  # Native pixel dimensions of the supplied card artwork.
const SOURCE_CONTENT_RECT: Rect2 = Rect2(48.0, 126.0, 578.0, 368.0)  # Safe rectangular gameplay window fully inside the black inner area.
const RENDER_SIZE: Vector2i = Vector2i(1920, 1222)  # Internal game canvas aspect matches the inner card window and scales to any outer screen.
const OUTER_BACKGROUND: Color = Color("0e0c0a")  # Neutral non-game surround that keeps the parchment silhouette visible.

var _frame_texture: Texture2D = null  # Supplied card artwork displayed intact.
var _world_viewport: SubViewport = null  # Clipping container that renders the complete existing game at internal resolution.
var _world_root: WorldRoot = null  # Existing generated terrain world living only inside the clipped viewport.
var _card_rect: Rect2 = Rect2()  # Aspect-correct outer card rectangle in current logical screen coordinates.
var _content_rect: Rect2 = Rect2()  # Inner black content window in current logical screen coordinates.
var _pointer_active: int = 0  # Integer one while a mouse button pressed inside the card may continue dragging outside.
var _ready_state: int = 0  # Integer one after frame and nested world have been created.


# Builds the card presentation first, then mounts the unchanged existing world inside its clipped viewport.
func _ready() -> void:  # Card shell initialization trace steps 1–3.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # Fill the complete outer window at any resolution.
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # Do not stop forwarded input at the outer control.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # Smoothly scale frame and game texture to the available card size.
	_frame_texture = load(FRAME_PATH) as Texture2D  # Load the supplied card artwork from project assets.
	if _frame_texture == null:  # Fail visibly if the supplied asset is missing.
		push_error("Missing card frame asset: %s" % FRAME_PATH)  # Report asset problem without hiding it.
	_update_layout()  # Resolve aspect-correct card and inner rectangles before creating the game.
	_world_viewport = SubViewport.new()  # Create the clipping container for every game element.
	_world_viewport.name = "GameContentViewport"  # Stable tree name for diagnostics and live verification.
	_world_viewport.size = RENDER_SIZE  # Fixed internal canvas fitted to the inner card window.
	_world_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS  # Keep rendering the live world inside the card.
	_world_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS  # Clear each content frame before world drawing.
	add_child(_world_viewport)  # Attach clipping viewport to this card shell only.
	_world_root = WorldRoot.new()  # Reuse the existing world implementation without changing its scene or generated map.
	_world_root.name = "WorldRoot"  # Autoload construction discovery locates this nested world by name and class.
	_world_viewport.add_child(_world_root)  # Generate and render all existing terrain strictly inside the card.
	_ready_state = 1  # Mark the card presentation live after the nested world is ready.
	queue_redraw()  # Draw frame and first viewport texture.


# Recomputes aspect-correct outer card and inner content rectangles for the current screen size.
func _update_layout() -> void:  # Fit the complete portrait card while keeping the parchment frame visible.
	var margin: float = minf(size.x, size.y) * 0.012  # Responsive breathing room so the full card silhouette stays on screen.
	var available: Vector2 = Vector2(maxf(1.0, size.x - margin * 2.0), maxf(1.0, size.y - margin * 2.0))  # Remaining outer window after margins.
	var frame_aspect: float = SOURCE_SIZE.x / SOURCE_SIZE.y  # Preserve supplied portrait proportions without stretching parchment.
	var card_size: Vector2 = Vector2(available.y * frame_aspect, available.y) if available.x / available.y > frame_aspect else Vector2(available.x, available.x / frame_aspect)  # Contain the card inside the available rectangle.
	_card_rect = Rect2((size - card_size) * 0.5, card_size)  # Center the uncropped card in the outer window.
	var scale_x: float = card_size.x / SOURCE_SIZE.x  # Uniform horizontal card art scale.
	var scale_y: float = card_size.y / SOURCE_SIZE.y  # Uniform vertical card art scale.
	_content_rect = Rect2(_card_rect.position + Vector2(SOURCE_CONTENT_RECT.position.x * scale_x, SOURCE_CONTENT_RECT.position.y * scale_y), Vector2(SOURCE_CONTENT_RECT.size.x * scale_x, SOURCE_CONTENT_RECT.size.y * scale_y))  # Inset game texture inside the measured black area.


# Updates the card rectangle and redraws when the outer window changes size.
func _notification(what: int) -> void:  # Godot Control lifecycle notifications.
	if what == NOTIFICATION_RESIZED and _ready_state == 1:  # Only react after initialization completed.
		_update_layout()  # Recompute responsive card placement.
		queue_redraw()  # Repaint at new outer size.


# Paints neutral surround, the intact card artwork, then only the clipped game window.
func _draw() -> void:  # Entire visible game is emitted inside this card container.
	draw_rect(Rect2(Vector2.ZERO, size), OUTER_BACKGROUND, 1)  # Neutral backdrop outside the card contains no game information or objects.
	if _frame_texture == null:  # Wait for valid supplied card artwork.
		return  # Nothing meaningful to draw.
	draw_texture_rect(_frame_texture, _card_rect, 0)  # Draw supplied parchment frame with original aspect and texture.
	if _world_viewport != null:  # Draw game texture after the frame so it fills the black content area.
		draw_texture_rect(_world_viewport.get_texture(), _content_rect, 0)  # The viewport texture is bounded exactly by the inner card rectangle.


# Routes keyboard shortcuts and pointer events to the nested world after mapping coordinates into the card.
func _input(event: InputEvent) -> void:  # Outer host is the only place OS input enters the card.
	if _ready_state == 0 or _world_viewport == null:  # Ignore events during startup.
		return  # Not ready to route input.
	if event is InputEventKey:  # Keyboard shortcuts reach HUD and map controllers inside the viewport.
		_world_viewport.push_input((event as InputEventKey).duplicate(), 1)  # Forward key event in viewport-local context.
		get_viewport().set_input_as_handled()  # Keep outer-viewport autoloads from receiving a second copy.
		return  # Keyboard handled independently from pointer position.
	if not (event is InputEventMouse):  # Pointer routing handles mouse events only.
		return  # Other devices stay untouched.
	_forward_mouse_event(event as InputEventMouse)  # Translate and conditionally push a pointer event.
	if event is InputEventMouseButton:  # All button activity belongs to this card while the shell is active.
		get_viewport().set_input_as_handled()  # Swallow outer clicks even outside the card so no duplicate world input occurs.


# Maps outer mouse coordinates to internal pixels and blocks interaction outside the inner card.
func _forward_mouse_event(event: InputEventMouse) -> void:  # Enforce card clipping for every pointer action.
	var inside: int = int(_content_rect.has_point(event.position))  # Only points inside the black content window may interact.
	if event is InputEventMouseButton:  # Presses, releases and wheel notches.
		var button: InputEventMouseButton = event as InputEventMouseButton  # Typed pointer button.
		var is_wheel: int = int(button.button_index == MOUSE_BUTTON_WHEEL_UP or button.button_index == MOUSE_BUTTON_WHEEL_DOWN or button.button_index == MOUSE_BUTTON_WHEEL_LEFT or button.button_index == MOUSE_BUTTON_WHEEL_RIGHT)  # Wheel events are transient notches.
		if is_wheel == 1:  # Forward wheel only when cursor is inside the card.
			if inside == 1 and button.pressed:  # Active wheel notch inside content bounds.
				_push_mouse(button)  # Send mapped wheel event to nested game.
			return  # Never capture wheel outside card.
		if button.pressed:  # Press begins a new possible drag or click.
			if inside == 1:  # Only presses inside the content window activate game controls.
				_pointer_active = 1  # Remember capture so drags/releases outside still reach the game.
				_push_mouse(button)  # Deliver mapped press.
		else:  # Button release may finish a drag outside the card.
			if inside == 1 or _pointer_active == 1:  # Deliver release only for captured pointer activity.
				_push_mouse(button)  # Deliver mapped release.
			_pointer_active = 0  # End pointer capture.
	elif event is InputEventMouseMotion:  # Hover and drag movement.
		if inside == 1 or _pointer_active == 1:  # Cursor outside may only move while held from inside.
			_push_mouse(event)  # Send mapped motion to nested game.


# Duplicates a mouse event, maps its coordinates and pushes it into the game viewport.
func _push_mouse(event: InputEventMouse) -> void:  # Convert outer window coordinates to internal canvas coordinates.
	var local: InputEventMouse = event.duplicate() as InputEventMouse  # Avoid mutating the outer viewport event.
	var factor: Vector2 = Vector2(_world_viewport.size) / _content_rect.size  # Internal pixels per outer logical pixel.
	var mapped: Vector2 = (event.position - _content_rect.position) * factor  # Pointer location inside the clipped game viewport.
	local.position = mapped  # Set viewport-local pointer position.
	local.global_position = mapped  # SubViewport-local global position matches its canvas coordinates.
	if local is InputEventMouseMotion:  # Scale movement delta for drags and hover velocity.
		var motion: InputEventMouseMotion = local as InputEventMouseMotion  # Typed mapped motion.
		motion.relative *= factor  # Keep drag deltas proportional to internal canvas.
	_world_viewport.push_input(local, 1)  # Deliver event in local coordinates to camera/HUD/placement handlers.
