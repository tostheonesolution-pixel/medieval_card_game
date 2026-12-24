extends Control  # Separate parchment UI overlay; hosts only interface content and never the independent map world.
class_name CardInterface  # Global class name for the card-framed information panel.

const FRAME_PATH: String = "res://assets/cards/world_card_frame.png"  # Supplied parchment frame with a clean black content background.
const SOURCE_SIZE: Vector2 = Vector2(664.0, 1001.0)  # Native dimensions of the supplied artwork.
const SOURCE_CONTENT_RECT: Rect2 = Rect2(48.0, 126.0, 578.0, 368.0)  # Safe rectangle fully inside the black content area.
const HUD_SIZE: Vector2i = Vector2i(1920, 1222)  # Internal interface canvas aspect matches the black card window.
const CARD_HEIGHT_FRACTION: float = 0.86  # Portrait card fills most screen height without covering the whole map.
const SIDE_MARGIN_FRACTION: float = 0.025  # Responsive margin keeps the entire parchment outline visible.

var hud: BuildingHud = null  # Screen-space information interface rendered into the transparent card viewport.
var _manager: ConstructionManager = null  # Owning construction controller for layout and state.
var _ui_viewport: SubViewport = null  # Clipping container for HUD graphics only; no world nodes live here.
var _frame_texture: Texture2D = null  # Supplied card artwork painted above the map as a separate UI element.
var _card_rect: Rect2 = Rect2()  # Outer card rectangle on the right side of the full-screen map.
var _content_rect: Rect2 = Rect2()  # Black inner rectangle where all interface content is displayed.
var _ready_state: int = 0  # Integer one after overlay layout is initialized.


# Creates the HUD-only SubViewport and loads the separate card artwork.
func configure(manager: ConstructionManager) -> void:  # Called before the overlay enters the scene tree.
	_manager = manager  # Keep manager reference for layout refresh.
	_frame_texture = load(FRAME_PATH) as Texture2D  # Load the supplied parchment UI frame.
	if _frame_texture == null:  # Surface missing artwork clearly.
		push_error("Missing card frame asset: %s" % FRAME_PATH)  # Report asset problem.
	_ui_viewport = SubViewport.new()  # Create clipping viewport for interface pixels only.
	_ui_viewport.name = "CardHudViewport"  # Stable name confirms world nodes cannot be mistaken for UI children.
	_ui_viewport.size = HUD_SIZE  # Fixed high-resolution internal interface canvas.
	_ui_viewport.transparent_bg = 1  # Transparent pixels leave the cleaned black card interior visible.
	_ui_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS  # Repaint HUD when resources, preview or hover change.
	_ui_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS  # Clear HUD texture each frame before drawing.
	add_child(_ui_viewport)  # Own only the interface viewport.
	hud = BuildingHud.new()  # Existing custom-drawn building cards and information panel.
	hud.name = "BuildingHud"  # Stable name used by tests and diagnostics.
	hud.configure(manager)  # Connect HUD to catalog, bank and placement state.
	_ui_viewport.add_child(hud)  # Render HUD inside its own clipped canvas.
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # Fill the HUD viewport for responsive internal layout.


# Completes overlay initialization after it enters the scene tree.
func _ready() -> void:  # Overlay initialization trace step 4.
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # Input is handled explicitly in _input, not by Control GUI hit testing.
	set_process_input(1)  # Receive pointer and shortcut events before map unhandled input.
	_update_layout()  # Compute right-side card and inner black content rectangles.
	_ready_state = 1  # Mark overlay layout ready.
	queue_redraw()  # Await viewport texture updates and paint the card.


# Recomputes the separate side-card geometry for the current full-screen map viewport.
func _update_layout() -> void:  # Keep the card fully visible and outside all world coordinates.
	if size.x <= 0.0 or size.y <= 0.0:  # Guard initial zero-size layout.
		return  # No rectangles yet.
	var aspect: float = SOURCE_SIZE.x / SOURCE_SIZE.y  # Supplied portrait card aspect.
	var side_margin: float = size.x * SIDE_MARGIN_FRACTION  # Outer horizontal breathing room.
	var width_limited_height: float = maxf(1.0, size.x - side_margin * 2.0) / aspect  # Maximum height fitting in narrow windows.
	var card_height: float = minf(size.y * CARD_HEIGHT_FRACTION, width_limited_height)  # Preferred tall card contained in available width.
	var card_width: float = card_height * aspect  # Preserve supplied artwork proportions.
	_card_rect = Rect2(size.x - side_margin - card_width, (size.y - card_height) * 0.5, card_width, card_height)  # Dock card on right side over the map.
	var scale_x: float = card_width / SOURCE_SIZE.x  # Artwork horizontal scale.
	var scale_y: float = card_height / SOURCE_SIZE.y  # Artwork vertical scale.
	_content_rect = Rect2(_card_rect.position + Vector2(SOURCE_CONTENT_RECT.position.x * scale_x, SOURCE_CONTENT_RECT.position.y * scale_y), Vector2(SOURCE_CONTENT_RECT.size.x * scale_x, SOURCE_CONTENT_RECT.size.y * scale_y))  # Measured black rectangle clipped to interface only.


# Keeps card layout responsive when the independent map viewport is resized.
func _notification(what: int) -> void:  # Godot Control lifecycle callback.
	if what == NOTIFICATION_RESIZED and _ready_state == 1:  # React only after initialization.
		_update_layout()  # Fit card to new viewport.
		queue_redraw()  # Repaint overlay at new position.


# Paints the parchment card above the map and the transparent HUD texture only inside its black window.
func _draw() -> void:  # No background rectangle means the map remains visible everywhere outside the opaque card.
	if _frame_texture == null:  # Wait for loaded artwork.
		return  # Nothing to draw.
	draw_texture_rect(_frame_texture, _card_rect, 0)  # Opaque parchment UI covers map pixels beneath this card rectangle only.
	if _ui_viewport != null:  # Draw interface content after frame.
		draw_texture_rect(_ui_viewport.get_texture(), _content_rect, 0)  # HUD pixels are strictly bounded by the black content window.


# Routes card UI shortcuts and pointer events without interfering with map controls outside the card.
func _input(event: InputEvent) -> void:  # Host full-screen map remains independently interactive.
	if _ready_state == 0 or _ui_viewport == null:  # Ignore events before initialization.
		return  # Not ready to route UI input.
	if event is InputEventKey:  # Only card shortcuts belong to the HUD.
		var key: InputEventKey = event as InputEventKey  # Typed keyboard event.
		if key.keycode == KEY_B or key.keycode == KEY_ESCAPE:  # Menu open/close and cancellation shortcuts.
			_ui_viewport.push_input(key.duplicate(), 1)  # Forward shortcut to HUD inside its UI viewport.
			get_viewport().set_input_as_handled()  # Keep outer map from handling the same shortcut.
		return  # R, WASD and all other keys continue to the map.
	if not (event is InputEventMouse):  # Only mouse events need coordinate mapping.
		return  # Ignore other devices.
	var mouse: InputEventMouse = event as InputEventMouse  # Typed pointer event.
	var inside_card: int = int(_card_rect.has_point(mouse.position))  # Opaque card area includes parchment frame.
	var inside_content: int = int(_content_rect.has_point(mouse.position))  # Interactive black content window.
	if event is InputEventMouseMotion:  # Hover moves inside black content only.
		if inside_content == 1:  # Keep HUD hover styles current.
			_push_ui_mouse(mouse)  # Deliver mapped motion to HUD viewport.
		return  # Motion outside UI continues normally to map drag controls.
	if event is InputEventMouseButton and inside_card == 1:  # Mouse buttons on the card belong to UI, never the map beneath.
		get_viewport().set_input_as_handled()  # Block map placement, pan or zoom under the opaque card.
		if inside_content == 1:  # Only the black content area is interactive UI.
			_push_ui_mouse(mouse)  # Deliver mapped click, wheel or release to HUD viewport.


# Maps outer screen pointer coordinates into the HUD-only viewport and pushes a duplicate event.
func _push_ui_mouse(event: InputEventMouse) -> void:  # Keep card UI responsive without giving it world input.
	var local: InputEventMouse = event.duplicate() as InputEventMouse  # Preserve buttons, wheel factor and modifiers.
	var factor: Vector2 = Vector2(HUD_SIZE) / _content_rect.size  # Interface pixels per outer viewport pixel.
	var mapped: Vector2 = (event.position - _content_rect.position) * factor  # Cursor position inside the HUD canvas.
	local.position = mapped  # Set UI-viewport-local position.
	local.global_position = mapped  # Match HUD canvas origin.
	if local is InputEventMouseMotion:  # Scale hover/drag delta for internal HUD hit testing.
		(local as InputEventMouseMotion).relative *= factor  # Preserve proportional motion.
	_ui_viewport.push_input(local, 1)  # Deliver event only to BuildingHud inside the card.
