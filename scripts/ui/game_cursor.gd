extends Control  # Topmost UI-only custom mouse pointer; never receives or blocks gameplay input.
class_name GameCursor  # Global medieval cursor renderer with eight context states and focus-safe system hiding.

const STATE_NORMAL: String = "normal"  # Default dagger pointer.
const STATE_HOVER: String = "hover"  # Interactive gauntlet pointer.
const STATE_ATTACK: String = "attack"  # Combat units and military objects.
const STATE_TALK: String = "talk"  # Residents, dialogue and quests.
const STATE_GRAB: String = "grab"  # Map dragging and resource/loot interaction.
const STATE_CAST: String = "cast"  # Healing magic and spell-related objects.
const STATE_WAIT: String = "wait"  # Unfinished construction or busy object.
const STATE_BLOCKED: String = "blocked"  # Locked, unaffordable or invalid placement.
const BASE_DRAW_SIZE: float = 76.0  # Logical arrow size at 1920x1080 HUD scale.
const MIN_SCALE: float = 0.65  # Keep pointer usable in compact windows.
const MAX_SCALE: float = 2.0  # Keep pointer proportionate on 4K displays.
const CURSOR_DEFINITIONS: Array[Dictionary] = [{"id": STATE_NORMAL, "label": "Normal / Default", "texture_path": "res://assets/cursors/icons/normal.png", "hotspot": Vector2(0.174, 0.174)}, {"id": STATE_HOVER, "label": "Hover / Interact", "texture_path": "res://assets/cursors/icons/hover.png", "hotspot": Vector2(0.132, 0.226)}, {"id": STATE_ATTACK, "label": "Attack / Combat", "texture_path": "res://assets/cursors/icons/attack.png", "hotspot": Vector2(0.174, 0.174)}, {"id": STATE_TALK, "label": "Talk / Quest", "texture_path": "res://assets/cursors/icons/talk.png", "hotspot": Vector2(0.098, 0.129)}, {"id": STATE_GRAB, "label": "Grab / Loot", "texture_path": "res://assets/cursors/icons/grab.png", "hotspot": Vector2(0.42, 0.42)}, {"id": STATE_CAST, "label": "Cast / Magic", "texture_path": "res://assets/cursors/icons/cast.png", "hotspot": Vector2(0.174, 0.174)}, {"id": STATE_WAIT, "label": "Wait / Busy", "texture_path": "res://assets/cursors/icons/wait.png", "hotspot": Vector2(0.5, 0.5)}, {"id": STATE_BLOCKED, "label": "Unavailable / Blocked", "texture_path": "res://assets/cursors/icons/blocked.png", "hotspot": Vector2(0.174, 0.174)}]  # Exactly eight authored cursor states and their functional hot spots.

var _textures: Dictionary = {}  # State id to preloaded transparent texture.
var _state_id: String = STATE_NORMAL  # Active context-specific cursor.
var _state_index: int = 0  # Zero-based index into shared definitions and textures.
var _pointer_active: int = 0  # Integer one while the custom pointer should be visible.
var _system_cursor_hidden: int = 0  # Tracks whether this node currently owns hidden system-pointer mode.
var _cached_scale: float = 1.0  # Redraw only when viewport scale/state changes.


# Activates the custom pointer and caches all eight cursor textures after entering tree.
func _ready() -> void:  # Control lifecycle callback.
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # All clicks, drags and hovers pass through unchanged.
	focus_mode = Control.FOCUS_NONE  # Never steal keyboard focus from existing controls.
	_cached_scale = _cursor_scale()  # Cache current viewport-relative cursor size.
	for definition: Dictionary in CURSOR_DEFINITIONS:  # Load each shipped transparent icon once.
		var texture: Texture2D = load(str(definition["texture_path"])) as Texture2D  # Imported crisp PNG cursor art.
		_textures[str(definition["id"])] = texture  # Cache for context switching without allocations.
	_state_id = STATE_NORMAL  # Start with default dagger.
	_state_index = 0  # Match normal index in definitions.
	_pointer_active = 0  # Start inactive before explicit activation.
	_system_cursor_hidden = 0  # No pointer mode owned yet.
	position = get_viewport().get_mouse_position()  # Start at exact current pointer position.
	set_pointer_active(1)  # Hide system arrow and show default custom cursor while active.


# Removes the custom pointer and always gives the normal system cursor back on teardown.
func _exit_tree() -> void:  # Leaving running game or detaching UI.
	_pointer_active = 0  # Stop drawing custom art.
	_set_system_cursor_hidden(0)  # Restore normal Windows pointer.


# Updates cursor position directly from viewport mouse coordinates every rendered frame.
func _process(_delta: float) -> void:  # Real-time following without consuming input.
	if _pointer_active == 0:  # Do not track while unfocused or shutting down.
		return  # System pointer is restored outside active play.
	position = get_viewport().get_mouse_position()  # Align exact selected hot spot with live mouse position.
	var next_scale: float = _cursor_scale()  # Read current viewport-responsive icon size.
	if not is_equal_approx(next_scale, _cached_scale):  # Viewport resized.
		_cached_scale = next_scale  # Remember new visual size.
		queue_redraw()  # Redraw texture at new size.


# Switches context cursor, falling back to normal for unknown future state names.
func set_cursor_state(state_id: String) -> void:  # Called as gameplay context changes.
	var next_index: int = -1  # Find requested authored state.
	for index: int in range(CURSOR_DEFINITIONS.size()):  # Scan shared frozen definitions.
		if str(CURSOR_DEFINITIONS[index]["id"]) == state_id:  # Exact state id.
			next_index = index  # Remember state.
			break  # Found.
	if next_index < 0:  # Unknown contexts safely use default pointer.
		next_index = 0  # Normal dagger.
	if next_index == _state_index:  # Same context as current frame.
		return  # Avoid needless texture redraw.
	_state_index = next_index  # Store resolved index.
	_state_id = str(CURSOR_DEFINITIONS[next_index]["id"])  # Store canonical state id.
	queue_redraw()  # Switch visible sprite immediately.


# Returns active cursor context for diagnostics and tests.
func get_cursor_state() -> String:  # Current context id.
	return _state_id  # One of the eight state constants.


# Returns the active sprite texture for verification.
func get_state_texture() -> Texture2D:  # Current texture resource.
	return _textures.get(_state_id, null) as Texture2D  # Loaded PNG or null in malformed setup.


# Returns normalized hot-spot coordinates for the active state.
func get_hotspot_fraction() -> Vector2:  # Fraction of rendered icon at interaction point.
	return CURSOR_DEFINITIONS[_state_index]["hotspot"] as Vector2  # Pointing cursors use top-left tips; wait/grab use functional centers.


# Exposes all authored cursor labels for asset/state verification.
func get_cursor_catalog() -> Array[String]:  # Ordered label names including unavailable state.
	var labels: Array[String] = []  # Result list.
	for definition: Dictionary in CURSOR_DEFINITIONS:  # Walk eight definitions.
		labels.append(str(definition["label"]))  # Collect readable role.
	return labels  # Exactly Normal, Hover, Attack, Talk, Grab, Cast, Wait, Unavailable.


# Shows or suspends the custom icon and owns system cursor restoration.
func set_pointer_active(active_state: int) -> void:  # Called on startup, focus transitions and teardown.
	_pointer_active = active_state  # Switch custom drawing state.
	if _pointer_active == 1:  # Entering active gameplay.
		_set_system_cursor_hidden(1)  # Hide default system pointer while our custom cursor is visible.
		position = get_viewport().get_mouse_position()  # Eliminate stale position after focus return.
	else:  # Leaving game/focus or detaching.
		_set_system_cursor_hidden(0)  # Restore normal system pointer immediately.
	queue_redraw()  # Show or clear custom cursor in next paint.


# Reports integer state for tests and live diagnostics.
func is_pointer_active() -> int:  # Read custom cursor visibility state.
	return _pointer_active  # One means active while game is focused.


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


# Draws the active transparent cursor sprite so its authored hot spot lands exactly at local zero.
func _draw() -> void:  # Custom sprite is rendered entirely by game UI.
	if _pointer_active == 0:  # Nothing to draw while suspended.
		return  # Normal system cursor is restored instead.
	var texture: Texture2D = _textures.get(_state_id, null) as Texture2D  # Current context texture.
	if texture == null:  # Missing art guard.
		return  # No invalid draw.
	var draw_size: float = BASE_DRAW_SIZE * _cached_scale  # Logical size of transparent 256px source.
	var hot_spot: Vector2 = get_hotspot_fraction() * draw_size  # Pixel offset from top-left of texture to functional point.
	draw_texture_rect(texture, Rect2(-hot_spot, Vector2(draw_size, draw_size)), 1 == 0, Color.WHITE)  # Draw above all layers without tiling or modulation.
