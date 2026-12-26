extends Control  # Custom-drawn responsive building cards, category browser, resource bar and placement hints.
class_name BuildingHud  # Global class name for the construction interface.

const MENUS: Array[Dictionary] = [{"id": "buildings", "label": "Buildings", "shortcut": KEY_B}, {"id": "people", "label": "People", "shortcut": KEY_P}, {"id": "resources", "label": "Resources", "shortcut": KEY_E}, {"id": "search", "label": "Card Search", "shortcut": KEY_C}]  # Separate top-level menus; the unified search menu is the only cross-category browser.
const SEARCH_QUERY_MAX_LENGTH: int = 64  # Bound typed query size without limiting card names.
const CARD_HEIGHT: float = 236.0  # Base card height in interface scale units.
var FONT: Font = ThemeDB.fallback_font  # Default Godot font used for all custom-drawn text.
const CREAM: Color = Color("f2e4c8")  # Warm parchment primary text.
const MUTED: Color = Color("b9a98f")  # Muted secondary text.
const GOLD: Color = Color("d9ad56")  # Accent for selected controls and available highlights.
const PANEL: Color = Color("17120f")  # Deep brown-black card panel base.
const CARD_BG: Color = Color("2c251e")  # Available building card background.
const CARD_DISABLED: Color = Color("241f1e")  # Locked or unaffordable card background.
const GREEN: Color = Color("78d58a")  # Valid placement and unlocked status.
const RED: Color = Color("f07068")  # Invalid placement and unavailable status.
const RESOURCE_COLORS: Dictionary = {"gold": Color("e2b64f"), "wood": Color("bd8050"), "stone": Color("a9b3b8"), "food": Color("98c96b")}  # O(1) resource colour lookup.

var menu_open: int = 0  # Integer one while one of the separate navigation menus is open.
var active_menu: String = "buildings"  # Active top-level menu: buildings, people, or resources.
var selected_entry_id: String = ""  # Last inspected food, person or resource card.
var search_query: String = ""  # Name text shared by every category in the single search menu.
var search_category: String = CardCategory.ALL  # Active unified category filter.
var scroll_row: int = 0  # First visible card row for future library expansion.
var _manager: ConstructionManager = null  # Owning construction state controller.
var _mouse_pos: Vector2 = Vector2.ZERO  # Latest viewport-space mouse location for hover feedback.
var _toolbar_hover_state: int = 0  # Cached top-bar hover state avoids repainting idle map-pointer motion.
var _world_hover: Dictionary = {}  # Placed map card data currently under the real mouse cursor.
var _world_hover_key: String = ""  # Stable type and id used to repaint only on hover change.
var selected_person_id: String = ""  # Resident whose detailed information and assignment controls are open.
var _person_detail_rect: Rect2 = Rect2()  # Last painted resident detail panel rectangle for hit testing.
var _person_detail_buttons: Array[Dictionary] = []  # Clickable assignment controls inside resident detail panel.
var _tooltip_rect: Rect2 = Rect2()  # Last painted card tooltip bounds for containment verification.
var _tooltip_content: Dictionary = {}  # Last painted tooltip content for type-specific verification.
var _menu_press_card: Dictionary = {}  # Card pressed by left mouse awaiting release or drag threshold.
var _menu_press_screen: Vector2 = Vector2.ZERO  # Viewport press location for card drag threshold.
var _drag_source_key: String = ""  # Stable identity of the inventory card currently held as a drag source.


# Stores the manager pointer and keeps the HUD transparent to map input when closed.
func configure(manager: ConstructionManager) -> void:  # Connect UI to catalog, bank and placement state.
	_manager = manager  # Keep the construction controller reference.
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # Let map input reach placement when HUD is not interactive.
	set_process_input(1)  # Receive global keyboard and mouse events for menu interaction.
	queue_redraw()  # Draw the initial resource bar and button.


# Requests a redraw after construction state, resources or preview validity changes.
func refresh() -> void:  # Called by manager after state mutations.
	queue_redraw()  # Schedule the custom interface to repaint.


# Resolves the context cursor from the current UI, world hover and gameplay availability.
func get_cursor_state_hint() -> String:  # Pure read-only mapping used by the single custom cursor.
	if _manager == null:  # Not configured yet.
		return GameCursor.STATE_NORMAL  # Safe pointer.
	if menu_open == 1:  # Contexts inside existing menus.
		var layout: Dictionary = _layout()  # Shared hit layout; manager caches calls while context is unchanged.
		for item: Variant in layout["nav"] as Array:  # Top navigation buttons.
			if ((item as Dictionary)["rect"] as Rect2).has_point(_mouse_pos):  # Pointer over interactive button.
				return GameCursor.STATE_HOVER  # Gauntlet interaction cursor.
		if not selected_person_id.is_empty() and _person_detail_rect.has_point(_mouse_pos):  # Resident detail controls.
			return GameCursor.STATE_TALK  # Dialogue cursor.
		if active_menu == "search":  # Unified card browser contextual controls.
			if (layout["search_field"] as Rect2).has_point(_mouse_pos):  # Name input.
				return GameCursor.STATE_HOVER  # Interactive text field.
			for filter_item: Variant in layout["filters"] as Array:  # Category chips.
				if ((filter_item as Dictionary)["rect"] as Rect2).has_point(_mouse_pos):  # Pointer over filter.
					return GameCursor.STATE_HOVER  # Interactive category button.
		var hovered: Dictionary = _hovered_menu_card(layout)  # Actual card under pointer.
		if not hovered.is_empty():  # Card context.
			return _menu_card_cursor_state(hovered)  # Map item type/availability to one of eight states.
		return GameCursor.STATE_NORMAL  # Bare drawer space uses default dagger.
	var s: float = clampf(minf(size.x / 1920.0, size.y / 1080.0), 0.30, 4.0)  # Compact top-bar scale.
	var top: Dictionary = _top_bar_layout(s)  # Already-optimized compact header geometry.
	for item: Variant in top["buttons"] as Array:  # Always-available menu buttons.
		if ((item as Dictionary)["rect"] as Rect2).has_point(_mouse_pos):  # Pointer over navigation.
			return GameCursor.STATE_HOVER  # Interactive hover cursor.
	for item: Variant in top["pills"] as Array:  # Live resource balances.
		if ((item as Dictionary)["rect"] as Rect2).has_point(_mouse_pos):  # Pointer over resources.
			return GameCursor.STATE_GRAB  # Resource/loot cursor.
	if not _world_hover.is_empty():  # Pointer over an individual placed map card.
		return _world_hover_cursor_state(_world_hover)  # Map building, unit, resource or busy state.
	return GameCursor.STATE_NORMAL  # Bare map uses default dagger.


# Maps a visible menu card to its context cursor including unavailable/locked status.
func _menu_card_cursor_state(card: Dictionary) -> String:  # Building, person and entry contexts.
	if card.has("definition"):  # Building card.
		var definition: BuildingDefinition = card["definition"] as BuildingDefinition  # Card type.
		if _manager.bank.level < definition.unlock_level or _manager.bank.can_afford(definition.cost) == 0:  # Locked/unaffordable action unavailable.
			return GameCursor.STATE_BLOCKED  # Rusted chained sword cursor.
		return _building_cursor_state(definition)  # Healer magic, military combat or generic interact.
	if card.has("person"):  # Resident card.
		return GameCursor.STATE_TALK  # Speech scroll and quill.
	if card.has("entry"):  # Food, unit or resource entry template.
		return _entry_cursor_state(card["entry"] as MenuEntry)  # Entry type context.
	return GameCursor.STATE_NORMAL  # Unknown card safely uses default.


# Maps a hovered world-space card to its context cursor.
func _world_hover_cursor_state(card: Dictionary) -> String:  # Individual placed object context.
	if card.has("definition"):  # Placed building.
		var plot: PlacedBuilding = card.get("plot", null) as PlacedBuilding  # Live construction record.
		if plot != null and plot.construction_progress < 1.0:  # Still being built.
			return GameCursor.STATE_WAIT  # Hourglass busy cursor.
		return _building_cursor_state(card["definition"] as BuildingDefinition)  # Functional building context.
	if card.has("entry"):  # Deployed wandering unit or legacy food/resource token.
		return _entry_cursor_state(card["entry"] as MenuEntry)  # Entry type context.
	return GameCursor.STATE_NORMAL  # Safe default.


# Maps a placeable/active building's function to a cursor context.
func _building_cursor_state(definition: BuildingDefinition) -> String:  # Active buildings share existing definitions.
	if definition.id == "healer":  # Herbalism/magic service.
		return GameCursor.STATE_CAST  # Blue crystal sceptre.
	if definition.category == "Military":  # Watchtower, barracks or future military buildings.
		return GameCursor.STATE_ATTACK  # Crossed swords.
	return GameCursor.STATE_HOVER  # Generic interactive object.


# Maps one menu-backed card template to cursor context.
func _entry_cursor_state(entry: MenuEntry) -> String:  # Food, wandering units and resources.
	if entry.menu_id == "units":  # Wandering soldiers are combat-related.
		return GameCursor.STATE_ATTACK  # Crossed blades.
	if entry.menu_id == "resources" or entry.menu_id == "food":  # Stored supplies and lootable stock.
		return GameCursor.STATE_GRAB  # Armored grasping hand.
	return GameCursor.STATE_HOVER  # Other interactive entries.


# Detects when the mouse cursor moves onto or away from an individual placed map card.
func _process(_delta: float) -> void:  # Poll cards under the cursor because the map can move beneath a stationary mouse.
	if _manager == null or _manager.camera == null:  # Wait until attached to a live world.
		return  # Nothing to inspect yet.
	var next_hover: Dictionary = {}  # Fresh hover data.
	var next_key: String = ""  # Fresh stable hover identity.
	if menu_open == 0 and _manager.placement_active == 0 and _mouse_pos != Vector2.ZERO and _pointer_over_topbar() == 0:  # Only inspect visible map cards outside menus and UI controls.
		next_hover = _manager.get_hovered_card(_manager.camera.get_global_mouse_position())  # O(1) occupancy lookup at map cursor.
		if next_hover.has("definition"):  # Building card data.
			next_key = "building:" + (next_hover["definition"] as BuildingDefinition).id  # Stable building hover identity.
		elif next_hover.has("entry"):  # Person, food, or unit card data.
			next_key = "entry:" + (next_hover["entry"] as MenuEntry).id  # Stable entry hover identity.
	if next_key != _world_hover_key:  # Repaint only when hover target changes.
		_world_hover = next_hover  # Store current map card data.
		_world_hover_key = next_key  # Store identity for change detection.
		queue_redraw()  # Show or hide the map hover preview.


# Reports whether the cursor lies over persistent navigation or resource controls.
func _pointer_over_topbar() -> int:  # Avoid showing a map tooltip beneath top-bar buttons.
	var s: float = clampf(minf(size.x / 1920.0, size.y / 1080.0), 0.30, 4.0)  # Same HUD scale as full layout.
	var top_bar: Dictionary = _top_bar_layout(s)  # Compute only compact top-bar rectangles, not roster/card collections.
	for item: Variant in top_bar["buttons"] as Array:  # Navigation buttons.
		if ((item as Dictionary)["rect"] as Rect2).has_point(_mouse_pos):  # Cursor over a navigation button.
			return 1  # Suppress world hover.
	for item: Variant in top_bar["pills"] as Array:  # Resource controls.
		if ((item as Dictionary)["rect"] as Rect2).has_point(_mouse_pos):  # Cursor over a resource pill.
			return 1  # Suppress world hover.
	return 0  # Cursor is over the map area.


# Reports whether a viewport point belongs to HUD/environment UI rather than the map surface.
func is_screen_over_ui(screen_pos: Vector2) -> int:  # Used to cancel drops over controls/panels.
	var s: float = clampf(minf(size.x / 1920.0, size.y / 1080.0), 0.30, 4.0)  # HUD scale.
	var top: Dictionary = _top_bar_layout(s)  # Navigation and resource pills.
	for item: Variant in top["buttons"] as Array:  # Top navigation.
		if ((item as Dictionary)["rect"] as Rect2).has_point(screen_pos):  # Over button.
			return 1  # UI.
	for item: Variant in top["pills"] as Array:  # Resource balances.
		if ((item as Dictionary)["rect"] as Rect2).has_point(screen_pos):  # Over pill.
			return 1  # UI.
	if _manager != null and _manager.placement_active == 1 and (_placement_hint_layout(s)["hint"] as Rect2).has_point(screen_pos):  # Placement hint/Confirm/Cancel card.
		return 1  # UI drop cancels.
	var env_s: float = clampf(minf(size.x / 1920.0, size.y / 1080.0), 0.6, 2.0)  # Matches atmosphere badge scale.
	var badge_width: float = minf(420.0 * env_s, size.x - 48.0 * env_s)  # Badge width.
	if badge_width >= 150.0 and Rect2(size.x - 24.0 * env_s - badge_width, 24.0 * env_s, badge_width, 76.0 * env_s).has_point(screen_pos):  # Weather/time badge.
		return 1  # UI.
	if menu_open == 1 and (_layout()["panel"] as Rect2).has_point(screen_pos):  # Open card drawer.
		return 1  # UI.
	return 0  # Map surface.


# Opens the selected menu, closes it on repeat, or switches to a separate menu.
func toggle_menu(menu_id: String = "buildings") -> void:  # Buildings, People, and Resources are independent menus.
	if menu_open == 1 and active_menu == menu_id:  # Clicking or pressing the active menu again closes it.
		close_menu()  # Collapse the menu and restore map input.
		return  # Finished.
	if _manager != null:  # Fresh feedback when entering any menu.
		_manager.status_message = ""  # Do not carry text from another activity.
		if _manager.placement_active == 1:  # Opening navigation abandons an old map preview.
			_manager.cancel_placement()  # Keep map placement inactive while browsing menus.
	active_menu = menu_id  # Switch directly to the requested top-level menu.
	menu_open = 1  # Mark the menu panel visible.
	selected_person_id = ""  # No resident detail during menu switch.
	selected_entry_id = ""  # No resource inspection highlight during switch.
	_person_detail_buttons.clear()  # Clear old resident controls.
	scroll_row = 0  # Start each opening at the first row.
	_mouse_pos = get_viewport().get_mouse_position()  # Refresh hover coordinates.
	queue_redraw()  # Repaint the selected menu.


# Closes the menu without changing an active map placement.
func close_menu() -> void:  # Collapse the card browser.
	menu_open = 0  # Mark the panel closed.
	_menu_press_card = {}  # Clear any pending card press with the drawer.
	_drag_source_key = ""  # Clear selected-card drag halo with the drawer.
	selected_person_id = ""  # Close resident detail with its menu.
	_person_detail_buttons.clear()  # Clear old assignment hit targets.
	_person_detail_rect = Rect2()  # Clear old detail panel bounds.
	_toolbar_hover_state = _pointer_over_topbar()  # Retain accurate compact-bar hover after closing.
	queue_redraw()  # Repaint HUD without panel.


# Returns a stable identity for an inventory card so its visual highlight survives layout rebuilds.
func _card_identity(card: Dictionary) -> String:  # Shared by pending presses and active drags.
	if card.has("definition"):  # Building inventory card.
		return "definition:" + (card["definition"] as BuildingDefinition).id  # Stable type/id key.
	if card.has("entry"):  # Generic entry card shown in Search or Resources.
		return "entry:" + (card["entry"] as MenuEntry).id  # Stable type/id key.
	if card.has("person"):  # Resident roster card.
		return "person:" + (card["person"] as Person).uid  # Stable individual key.
	return ""  # Empty/unknown card.


# Reports the card that should carry the subtle pressed/dragged highlight.
func _highlighted_card_key() -> String:  # Pending press or active inventory drag.
	if _manager != null and _manager.drag_active == 1 and not _drag_source_key.is_empty():  # Source card lifted into a drag.
		return _drag_source_key  # Keep halo on original inventory card.
	if not _menu_press_card.is_empty():  # Pressed and awaiting click or threshold.
		return _card_identity(_menu_press_card)  # Warm pressed halo immediately.
	return ""  # No selected drag source.


# Paints a restrained warm halo and wash over the currently held inventory card.
func _draw_dragged_card_highlight(rect: Rect2, s: float) -> void:  # Must be called after the card renderer so the wash stays translucent.
	var halo: Rect2 = rect.grow(4.0 * s)  # Slight outer glow without shifting layout.
	var pulse: float = 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.005)  # Gentle breathing highlight while held.
	_box(halo, Color(1.0, 0.78, 0.36, 0.065 + 0.025 * pulse), Color(1.0, 0.85, 0.50, 0.68 + 0.18 * pulse), 1.6 * s, 12.0 * s)  # Warm outer border and translucent wash.
	draw_rect(Rect2(rect.position + Vector2(7.0, 7.0) * s, Vector2(3.0, maxf(1.0, rect.size.y - 14.0 * s))), Color(1.0, 0.88, 0.55, 0.82), 1)  # Small left selection accent bar.


# Applies clear/query editing for the single search bar before navigation shortcuts.
func _handle_search_key(key: InputEventKey) -> int:  # Returns integer one when the key was consumed as text editing.
	if key.ctrl_pressed or key.alt_pressed or key.meta_pressed:  # Leave modifier combos alone without closing browsing.
		return 1  # Consume unsupported editor shortcuts while search is focused.
	if key.keycode == KEY_BACKSPACE:  # Remove one character.
		if not search_query.is_empty():  # Only edit existing text.
			search_query = search_query.left(search_query.length() - 1)  # Trim last Unicode character.
			_search_changed()  # Reset scroll and repaint matches instantly.
		return 1  # Backspace never reaches map shortcuts.
	if key.keycode == KEY_DELETE:  # Clear the whole query.
		search_query = ""  # Empty search matches all names in active category.
		_search_changed()  # Refresh results immediately.
		return 1  # Delete consumed.
	var code: int = key.unicode  # Text character supplied by keyboard layout.
	if code >= 32 and code != 127 and search_query.length() < SEARCH_QUERY_MAX_LENGTH:  # Accept printable characters within bounded length.
		search_query += char(code)  # Append typed character.
		_search_changed()  # Update category-filtered name matches on the same event.
		return 1  # Text input consumed.
	return 1  # Keep every key inside focused search; Escape is handled before this call.


# Immediately resets browsing offset and redraws after a query or category change.
func _search_changed() -> void:  # Search and category filtering share this single update path.
	scroll_row = 0  # Show first matching cards from the top.
	selected_person_id = ""  # Avoid stale resident detail from previous filtered result.
	_person_detail_buttons.clear()  # Clear old assignment hit targets.
	selected_entry_id = ""  # Clear old resource/card inspection highlight.
	if _manager != null:  # Clear instructions from previous menu state.
		_manager.status_message = ""  # Empty-result message is drawn by the search menu itself.
	queue_redraw()  # Recompute the shared CardIndex results and repaint instantly.


# Performs a normal card click action after release without crossing the drag threshold.
func _activate_menu_card(card: Dictionary) -> void:  # Preserves existing card interactions.
	if card.has("definition"):  # Individual building card.
		selected_person_id = ""  # Close resident detail when selecting buildings.
		var definition: BuildingDefinition = card["definition"] as BuildingDefinition  # Retrieve card building definition.
		var chosen: int = _manager.select_building(definition.id)  # Attempt selection with unlock/afford checks.
		if chosen == 1:  # Valid selection enters placement mode.
			close_menu()  # Collapse menu to expose map for placement.
		else:  # Unavailable click shows manager feedback.
			queue_redraw()  # Refresh message.
	elif card.has("person"):  # Real resident card opens detailed information and assignment panel.
		selected_person_id = (card["person"] as Person).uid  # Clicking a person opens that person's details.
		selected_entry_id = ""  # Clear static card selection.
		queue_redraw()  # Paint detailed information panel.
	else:  # Resource informational card.
		selected_person_id = ""  # Close resident detail for non-person cards.
		var menu_entry: MenuEntry = card["entry"] as MenuEntry  # Retrieve card entry definition.
		selected_entry_id = menu_entry.id  # Highlight inspected card.
		_manager.status_message = _entry_detail(menu_entry)  # Show relevant information for this resource.
		queue_redraw()  # Refresh selection and feedback.


# Handles separate menu opening, card browsing, scrolling and selection.
func _input(event: InputEvent) -> void:  # Consume UI interactions before map placement receives them.
	if _manager == null:  # Ignore input before configuration.
		return  # No HUD to operate.
	if event is InputEventMouseMotion:  # Track hover for buttons and available cards.
		_mouse_pos = (event as InputEventMouseMotion).position  # Store viewport-space hover point.
		if _manager.drag_active == 1:  # Active drag owns pointer and follows every movement immediately.
			_manager.update_drag_at_screen(_mouse_pos)  # Exact cursor-synchronized ghost position.
			get_viewport().set_input_as_handled()  # Keep drag input away from camera controls.
			return  # Drag consumed motion.
		if _manager.handle_drag_pointer_motion(_mouse_pos) == 1:  # Pending map card crossed threshold and lifted.
			get_viewport().set_input_as_handled()  # Own the started map drag gesture.
			return  # Done.
		if not _menu_press_card.is_empty():  # Card held under pointer may become new-object drag.
			var card_threshold: float = 10.0 * clampf(minf(size.x / 1920.0, size.y / 1080.0), 0.65, 2.0)  # Screen-scaled threshold.
			if _mouse_pos.distance_to(_menu_press_screen) >= card_threshold:  # Clear drag intent crossed.
				var pressed_card: Dictionary = _menu_press_card  # Preserve card payload.
				_menu_press_card = {}  # Stop pending click processing.
				if _manager.begin_card_drag(pressed_card) == 1:  # Placeable/affordable building or entry.
					_drag_source_key = _card_identity(pressed_card)  # Keep warm halo on source card in visible drawer.
					_manager.update_drag_at_screen(_mouse_pos)  # Follow exact pointer immediately.
					get_viewport().set_input_as_handled()  # Consume card-drag motion.
				else:  # Item is inspection-only, unavailable or not a spatial card.
					queue_redraw()  # Show manager feedback or restore hover.
				return  # Never treat a large drag movement as hover or click.
		var toolbar_over: int = _pointer_over_topbar()  # Only top controls need hover on closed map.
		if menu_open == 1 or _manager.placement_active == 1 or toolbar_over == 1 or toolbar_over != _toolbar_hover_state or not _world_hover.is_empty():  # Placement buttons and open cards need live hover; skip roaming bare map otherwise.
			_toolbar_hover_state = toolbar_over  # Remember compact-bar hover for next pointer movement.
			queue_redraw()  # Refresh hover styling for navigation buttons and open cards.
		return  # Motion is never consumed.
	if event is InputEventKey and event.pressed and not event.echo:  # Keyboard shortcuts.
		var key: InputEventKey = event as InputEventKey  # Typed key event.
		if _manager.drag_active == 1 or not _manager.drag_pending_uid.is_empty():  # Drag owns input until drop or cancel.
			if key.keycode == KEY_ESCAPE:  # Escape cancels every active/pending drag.
				_manager.cancel_drag()  # Restore lifted source and clear preview.
				_drag_source_key = ""  # Clear selected-card halo without closing inventory.
				queue_redraw()  # Repaint source card in its normal state.
				get_viewport().set_input_as_handled()  # Consume Escape.
			return  # Do not type into search or trigger menu shortcuts mid-drag; R still reaches world layer.
		if menu_open == 1 and active_menu == "search" and key.keycode != KEY_ESCAPE:  # Search bar owns text keys while open.
			if _handle_search_key(key) == 1:  # Edit or consume typed character before menu shortcuts.
				get_viewport().set_input_as_handled()  # Prevent B/P/E/C hotkeys from replacing typed letters.
				return  # Search update already queued.
		var handled_shortcut: int = 0  # Integer one when a navigation shortcut matched.
		for menu_item: Dictionary in MENUS:  # Discover each navigation shortcut from shared data.
			if key.keycode == int(menu_item["shortcut"]):  # Key belongs to a separate menu.
				toggle_menu(str(menu_item["id"]))  # Open, close or switch that menu.
				get_viewport().set_input_as_handled()  # Consume navigation key.
				handled_shortcut = 1  # Stop after the matched shortcut.
				break  # Only one menu matches each key.
		if handled_shortcut == 1:  # Navigation already processed.
			return  # Do not treat it as Escape or pass it to map rotation.
		if key.keycode == KEY_ESCAPE:  # Escape closes menu first, otherwise cancels placement.
			if _manager.drag_active == 1 or not _manager.drag_pending_uid.is_empty():  # Cancel any drag/pending gesture first.
				_manager.cancel_drag()  # Restore lifted source and clear preview.
				get_viewport().set_input_as_handled()  # Consume Escape.
			elif menu_open == 1:  # Close the overlay first.
				close_menu()  # Dismiss card browser.
				get_viewport().set_input_as_handled()  # Consume Escape.
			elif _manager.placement_active == 1:  # Cancel current placement ghost.
				_manager.cancel_placement()  # Leave placement mode.
				get_viewport().set_input_as_handled()  # Consume Escape.
			elif _manager._hud != null and _manager._hud.menu_open == 0:  # Clear stale feedback when idle.
				_manager.status_message = ""  # Dismiss lingering status message.
				queue_redraw()  # Refresh idle HUD.
		return  # Other keys continue to map input.
	if not (event is InputEventMouseButton):  # Only mouse buttons and motion are handled here.
		return  # Ignore other event types.
	var button: InputEventMouseButton = event as InputEventMouseButton  # Typed button event.
	var layout: Dictionary = _layout()  # Compute responsive hit rectangles from current viewport size.
	_mouse_pos = button.position  # Keep hover aligned with the clicked point.
	if _manager.drag_active == 1:  # Active drag handles release and cancellation globally.
		if button.button_index == MOUSE_BUTTON_LEFT and not button.pressed:  # Release drops or cancels.
			var menu_drag: int = int(not _drag_source_key.is_empty())  # Inventory-origin drag should return drawer after success.
			var finished: int = _manager.finish_drag_at_screen(button.position)  # Validate exact release point and commit/cancel.
			if menu_drag == 1:  # Finish selected-card visual for inventory drags.
				_drag_source_key = ""  # Clear selected-card halo.
				if finished == 1:  # Successful drop closes drawer to reveal the placed result.
					close_menu()  # Clear menu and refresh HUD.
				else:  # Invalid drop keeps inventory visible for another attempt.
					queue_redraw()  # Remove halo and repaint feedback.
			get_viewport().set_input_as_handled()  # Consume release.
		elif button.button_index == MOUSE_BUTTON_RIGHT and button.pressed:  # Right-click cancellation.
			var cancelled_menu_drag: int = int(not _drag_source_key.is_empty())  # Whether source is an inventory card.
			_manager.cancel_drag()  # Restore original state and clear ghost.
			if cancelled_menu_drag == 1:  # Inventory stays open on cancel.
				_drag_source_key = ""  # Remove selected-card halo.
				queue_redraw()  # Return card to normal styling.
			get_viewport().set_input_as_handled()  # Consume.
		elif button.button_index == MOUSE_BUTTON_LEFT:  # Extra left press while already held.
			get_viewport().set_input_as_handled()  # Never treat as placement click.
		return  # Drag owns mouse buttons.
	if not _manager.drag_pending_uid.is_empty():  # Map card pressed but not yet lifted.
		if (button.button_index == MOUSE_BUTTON_LEFT and not button.pressed) or (button.button_index == MOUSE_BUTTON_RIGHT and button.pressed):  # Release below threshold or cancel.
			_manager.release_pending_drag()  # Clear pending only, no world change.
			get_viewport().set_input_as_handled()  # Consume gesture ending.
		return  # Other buttons do not interfere with pending press.
	if button.button_index == MOUSE_BUTTON_LEFT and not button.pressed and not _menu_press_card.is_empty():  # Card press released.
		var released_card: Dictionary = _menu_press_card  # Preserve pressed card.
		_menu_press_card = {}  # Clear gesture state first.
		if (released_card["rect"] as Rect2).has_point(button.position):  # Still on same card => ordinary click.
			_activate_menu_card(released_card)  # Existing click behavior unchanged.
			get_viewport().set_input_as_handled()  # Consume release.
		else:  # Released away without enough movement for drag.
			queue_redraw()  # Clear pressed-card highlight.
		return  # Finished pending card gesture.
	if menu_open == 1 and (button.button_index == MOUSE_BUTTON_WHEEL_UP or button.button_index == MOUSE_BUTTON_WHEEL_DOWN) and button.pressed:  # Scroll card rows.
		scroll_row += -1 if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1  # Move one card row per notch.
		_layout()  # Clamp scroll position to available rows.
		get_viewport().set_input_as_handled()  # Do not zoom camera while browsing menu.
		queue_redraw()  # Repaint scrolled cards.
		return  # Wheel consumed.
	if not button.pressed:  # Only pressed clicks trigger actions.
		return  # Release events ignored.
	for menu_item: Variant in layout["nav"] as Array:  # Navigation buttons are always clickable.
		var nav_item: Dictionary = menu_item as Dictionary  # Button layout record.
		if button.button_index == MOUSE_BUTTON_LEFT and (nav_item["rect"] as Rect2).has_point(button.position):  # Cursor over this menu button.
			toggle_menu(str(nav_item["id"]))  # Open, close or switch this separate menu.
			get_viewport().set_input_as_handled()  # Consume click.
			return  # Done.
	if _manager.placement_active == 1 and button.button_index == MOUSE_BUTTON_LEFT:  # Explicit placement action buttons live on the HUD, never inside the map.
		var placement_scale: float = clampf(minf(size.x / 1920.0, size.y / 1080.0), 0.30, 4.0)  # Match hint layout scale.
		var placement_controls: Dictionary = _placement_hint_layout(placement_scale)  # Shared button geometry.
		if (placement_controls["confirm"] as Rect2).has_point(button.position):  # Confirm at currently selected map position.
			_manager.confirm_placement()  # Production confirmation revalidates and persists only on success.
			get_viewport().set_input_as_handled()  # Never let this button click fall through to map click.
			queue_redraw()  # Update placement state or invalid feedback immediately.
			return  # Done.
		if (placement_controls["cancel"] as Rect2).has_point(button.position):  # Cancel current placement without creating anything.
			_manager.cancel_placement()  # Removes ghost immediately and restores normal cursor.
			get_viewport().set_input_as_handled()  # Button click is fully consumed.
			return  # Done.
	if menu_open == 0:  # When panel closed, non-button clicks fall through to map placement/cancel.
		return  # Do not consume.
	if button.button_index == MOUSE_BUTTON_RIGHT:  # Right click closes the card browser.
		close_menu()  # Dismiss panel.
		get_viewport().set_input_as_handled()  # Consume click.
		return  # Done.
	if button.button_index != MOUSE_BUTTON_LEFT:  # Other mouse buttons while menu open are ignored.
		return  # Leave untouched.
	get_viewport().set_input_as_handled()  # Menu owns all left clicks while visible.
	for filter_item: Variant in layout["filters"] as Array:  # Search-category chips update the unified result list immediately.
		var filter: Dictionary = filter_item as Dictionary  # Chip layout record.
		if (filter["rect"] as Rect2).has_point(button.position):  # Clicked this category filter.
			search_category = CardCategory.normalize_filter(str(filter["id"]))  # Set validated category filter.
			_search_changed()  # Reset scroll and repaint with combined category/query criteria.
			return  # Category switch stays inside the open search menu.
	if not selected_person_id.is_empty() and _person_detail_rect.has_point(button.position):  # Click inside resident detail panel.
		_handle_person_detail_click(button.position)  # Route assignment buttons while keeping menu open.
		queue_redraw()  # Repaint updated job, home and stat values.
		return  # Detail click consumed.
	if not (layout["panel"] as Rect2).has_point(button.position):  # Clicking outside the panel dismisses it.
		close_menu()  # Close overlay.
		return  # Done.
	var cards: Array = layout["cards"] as Array  # Visible card hit rectangles.
	for entry: Variant in cards:  # Find clicked card.
		var card: Dictionary = entry as Dictionary  # Card layout dictionary.
		if (card["rect"] as Rect2).has_point(button.position):  # Cursor inside this card.
			_menu_press_card = card  # Defer click until release so movement can drag instead.
			_menu_press_screen = button.position  # Store threshold origin.
			queue_redraw()  # Paint subtle pressed-card highlight immediately.
			return  # Done.


# Computes the single search field and wrapping category chips inside the existing drawer.
func _search_controls_layout(panel: Rect2, s: float) -> Dictionary:  # Shared geometry for drawing and click handling.
	var inner: float = 16.0 * s  # Match menu horizontal padding.
	var gap: float = 6.0 * s  # Spacing between category chips.
	var field: Rect2 = Rect2(panel.position.x + inner, panel.position.y + 58.0 * s, panel.size.x - inner * 2.0, 42.0 * s)  # One name-search input across the drawer.
	var chip_font: int = maxi(9, int(round(15.0 * s)))  # Readable filter label size.
	var chip_height: float = 30.0 * s  # Category chip height.
	var filters: Array[Dictionary] = []  # Ordered clickable category chips.
	var x: float = field.position.x  # First chip aligns with search input.
	var y: float = field.end.y + 7.0 * s  # Chips sit immediately below search bar.
	for item: Dictionary in CardCategory.FILTERS:  # Exact requested categories and order.
		var label: String = str(item["label"])  # Chip caption.
		var chip_width: float = FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, chip_font).x + 20.0 * s  # Fit caption with padding.
		chip_width = minf(chip_width, field.size.x)  # Never exceed drawer width on tiny screens.
		if x + chip_width > panel.end.x - inner and x > field.position.x:  # Wrap categories only when needed.
			x = field.position.x  # Restart row at left edge.
			y += chip_height + gap  # Move down one chip row.
		filters.append({"id": str(item["id"]), "label": label, "rect": Rect2(x, y, chip_width, chip_height)})  # Store shared hit geometry.
		x += chip_width + gap  # Advance to next category.
	return {"field": field, "filters": filters, "bottom": y + chip_height}  # Bottom anchors card content below filters.


# Computes responsive navigation buttons, resource pills and individual card rectangles.
func _layout() -> Dictionary:  # Shared layout calculation for drawing and hit testing.
	if size.x <= 0.0 or size.y <= 0.0:  # Guard during initial layout.
		return {"scale": 0.3, "nav": [], "pills": [], "panel": Rect2(), "content": Rect2(), "tabs": [], "filters": [], "search_field": Rect2(), "cards": [], "row_height": 1.0}  # Empty safe layout.
	var s: float = clampf(minf(size.x / 1920.0, size.y / 1080.0), 0.30, 4.0)  # Full-screen HUD scale; map stays untouched beneath.
	var margin: float = 24.0 * s  # Outer safe spacing.
	var top_bar: Dictionary = _top_bar_layout(s)  # Shared navigation and resource geometry.
	var panel_width: float = minf(size.x - margin * 2.0, 700.0 * s)  # Compact drawer leaves most of the map visible.
	if size.x < 560.0 * s:  # Narrow windows use the available width rather than overflowing.
		panel_width = size.x - margin * 2.0  # Fit the drawer to small screens.
	var panel_x: float = size.x - margin - panel_width  # Right-side drawer remains a separate UI element.
	var panel_y: float = float(top_bar["bottom"]) + 8.0 * s  # Never cover navigation controls.
	panel_y = minf(panel_y, maxf(margin, size.y - margin - 60.0 * s))  # Keep the drawer on screen in tiny viewports.
	var panel: Rect2 = Rect2(panel_x, panel_y, panel_width, maxf(1.0, size.y - panel_y - margin))  # Ordinary menu panel, not a frame around the map.
	var header_height: float = 58.0 * s  # Menu title strip.
	var footer_height: float = 34.0 * s  # Feedback line at panel bottom.
	var inner: float = 16.0 * s  # Panel horizontal padding.
	var tabs: Array[Rect2] = []  # No category tabs; each top-level menu shows its own single card type.
	var search_field: Rect2 = Rect2()  # Search input geometry only for the unified search menu.
	var filters: Array[Dictionary] = []  # Unified category chips only for the search menu.
	var content_y: float = panel_y + header_height + 6.0 * s  # Default content starts after title strip.
	if active_menu == "search":  # Unified all-card browser adds search input and category filters above cards.
		var search_controls: Dictionary = _search_controls_layout(panel, s)  # Search bar and wrapping chips geometry.
		search_field = search_controls["field"] as Rect2  # Store input rectangle for shared layout.
		filters = search_controls["filters"] as Array[Dictionary]  # Store filter hit rectangles.
		content_y = float(search_controls["bottom"]) + 6.0 * s  # Cards start below all search controls.
	var content: Rect2 = Rect2(panel_x + inner, content_y, panel_width - inner * 2.0, maxf(1.0, panel.end.y - content_y - footer_height))  # Scrollable card area inside the menu.
	var columns: int = 2 if content.size.x >= 260.0 * s else 1  # Two card columns when width permits.
	var gap: float = 10.0 * s  # Gap between columns and rows.
	var card_width: float = (content.size.x - gap * float(columns - 1)) / float(columns)  # Responsive individual card width.
	var card_height: float = CARD_HEIGHT * s  # Scaled card height.
	var row_stride: float = card_height + gap  # Vertical row pitch.
	var visible_rows: int = int(floor((content.size.y + gap) / row_stride))  # Complete rows that fit without overflow.
	var definitions: Array[BuildingDefinition] = []  # Building card records when Buildings is active.
	var entries: Array[MenuEntry] = []  # Resource informational records for Resources menu.
	var people: Array[Person] = []  # Live generated residents for the separate People menu.
	var search_cards: Array[Dictionary] = []  # Unified matching records across every card type.
	var item_count: int = 0  # Total records in active menu.
	if active_menu == "buildings":  # Buildings menu contains building cards and nothing else.
		definitions = _manager.catalog.get_all()  # Ordered building catalog.
		item_count = definitions.size()  # Count building cards.
	elif active_menu == "people":  # Separate People menu contains resident cards only.
		people = _manager.population.get_people() if _manager.population != null else []  # Arrival-ordered residents.
		item_count = people.size()  # Count individual people cards.
	elif active_menu == "search":  # Single filtered and searched result pipeline for every category.
		search_cards = _manager.card_index.search(search_query, search_category) if _manager.card_index != null else []  # Category and name query combine with AND.
		item_count = search_cards.size()  # Count all cards matching both criteria.
	else:  # Resources menu contains resource tracking cards only.
		entries = _manager.menu_catalog.get_for_menu("resources")  # Data-driven resource entries.
		item_count = entries.size()  # Count informational cards.
	var total_rows: int = int(ceil(float(item_count) / float(columns)))  # Card rows in active menu.
	var max_scroll: int = maxi(0, total_rows - visible_rows)  # Highest legal first visible row.
	scroll_row = clampi(scroll_row, 0, max_scroll)  # Clamp browsing offset.
	var cards: Array[Dictionary] = []  # Visible card rectangles and matching data.
	if visible_rows > 0:  # Only draw when rows actually fit.
		for card_index: int in range(scroll_row * columns, item_count):  # Walk records from first visible row.
			var relative_index: int = card_index - scroll_row * columns  # Position within visible slice.
			var col: int = relative_index % columns  # Card column.
			var row: int = int(relative_index / columns)  # Card relative row.
			if row >= visible_rows:  # Stop at bottom of content area.
				break  # Remaining cards are available by scrolling.
			var rect: Rect2 = Rect2(content.position.x + float(col) * (card_width + gap), content.position.y + float(row) * row_stride, card_width, card_height)  # Individual card rectangle.
			if active_menu == "buildings":  # Building card record includes its reusable definition.
				cards.append({"rect": rect, "definition": definitions[card_index]})  # Pair layout with building data.
			elif active_menu == "people":  # Real resident card record.
				cards.append({"rect": rect, "person": people[card_index]})  # Pair layout with unique person.
			elif active_menu == "search":  # Matching unified record reuses the existing card renderers.
				var record: Dictionary = search_cards[card_index]  # Normalized card record.
				var search_entry: Dictionary = {"rect": rect, "search_card": record}  # Include normalized metadata for tests and diagnostics.
				if record.has("definition"):  # Building definition record.
					search_entry["definition"] = record["definition"]  # Reuse building card drawing.
				elif record.has("person"):  # Resident card record.
					search_entry["person"] = record["person"]  # Reuse person card drawing.
				else:  # Menu-backed food, unit or resource record.
					search_entry["entry"] = record["entry"]  # Reuse existing entry card drawing.
				cards.append(search_entry)  # Pair rect with typed renderer data.
			else:  # Entry card record includes its MenuEntry.
				cards.append({"rect": rect, "entry": entries[card_index]})  # Pair layout with entry data.
	return {"scale": s, "nav": top_bar["buttons"], "pills": top_bar["pills"], "panel": panel, "content": content, "tabs": tabs, "filters": filters, "search_field": search_field, "cards": cards, "columns": columns, "row_height": card_height}  # Complete responsive layout.


# Calculates navigation buttons and live resource pills, wrapping only when screen width requires it.
func _top_bar_layout(s: float) -> Dictionary:  # Shared top HUD geometry without any enclosing card.
	var margin: float = 24.0 * s  # Outer screen spacing.
	var gap: float = 6.0 * s  # Gap between controls.
	var button_height: float = 46.0 * s  # Height of one navigation button.
	var button_width: float = 142.0 * s  # Width shared by the four menu buttons.
	var x: float = margin  # Start at top-left of the full map screen.
	var y: float = margin  # First navigation row.
	var buttons: Array[Dictionary] = []  # Ordered navigation hit records.
	for menu_item: Dictionary in MENUS:  # One button per separate menu.
		if x + button_width > size.x - margin and x > margin:  # Wrap when the next button would overflow horizontally.
			x = margin  # Restart at left edge.
			y += button_height + gap  # Move to next row.
		buttons.append({"id": menu_item["id"], "label": menu_item["label"], "rect": Rect2(x, y, button_width, button_height)})  # Store button geometry and caption.
		x += button_width + gap  # Advance to next button.
	var nav_bottom: float = y + button_height  # Bottom of navigation area.
	var fs: int = maxi(10, int(round(19.0 * s)))  # Resource text size.
	var one_row: int = int(y == margin)  # Whether all menu buttons fit on the first row.
	var px: float = x + 6.0 * s if one_row == 1 else margin  # Put resources beside navigation when there is room.
	var py: float = margin if one_row == 1 else nav_bottom + 8.0 * s  # Otherwise use a second row.
	var pills: Array[Dictionary] = []  # Live resource pill geometry.
	for resource_name: String in BankState.RESOURCE_ORDER:  # Draw each known bank balance.
		var label: String = "%s %d" % [resource_name.capitalize(), int(_manager.bank.resources.get(resource_name, 0))]  # Readable current balance.
		var pill_width: float = FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 34.0 * s  # Room for text and coloured dot.
		if px + pill_width > size.x - margin:  # Wrap resource pills that do not fit this row.
			if py == margin and px > x:  # First row was partly filled beside nav buttons.
				py = nav_bottom + 8.0 * s  # Move remaining pills beneath navigation.
				px = margin  # Start second row from left edge.
			if px + pill_width > size.x - margin:  # Ultra-narrow screen cannot fit this pill.
				break  # Remaining resources still appear in their own menu.
		pills.append({"name": resource_name, "label": label, "rect": Rect2(px, py, pill_width, button_height)})  # Store resource pill geometry.
		px += pill_width + 8.0 * s  # Advance to next pill.
	var bottom: float = nav_bottom  # Top HUD always includes navigation.
	for pill: Dictionary in pills:  # Extend bottom to include resource row if present.
		bottom = maxf(bottom, (pill["rect"] as Rect2).end.y)  # Track lowest control.
	return {"buttons": buttons, "pills": pills, "bottom": bottom}  # Return top-bar measurements.


# Helper returning current panel height for content calculation.
func panel_height_for(panel: Rect2) -> float:  # Keep layout expression readable.
	return panel.size.y  # Panel already includes responsive height.


# Draws HUD, optional card menu, placement hints and status feedback.
func _draw() -> void:  # Custom canvas paint callback.
	if _manager == null or _manager.catalog == null:  # Wait for configured manager.
		return  # Nothing to draw yet.
	_tooltip_rect = Rect2()  # Clear previous frame's tooltip bounds before painting hover state.
	_tooltip_content = {}  # Clear previous frame's tooltip content.
	var layout: Dictionary = _layout()  # Compute shared responsive layout.
	var s: float = float(layout["scale"])  # UI scale factor.
	_draw_top_bar(layout, s)  # Always-visible resource bar and Buildings toggle.
	if menu_open == 1:  # Draw card browser over the map.
		_draw_menu(layout, s)  # Building categories and cards.
		if _manager.drag_active == 1:  # Keep drag guidance visible even while source card inventory remains open.
			_draw_placement_hint(layout, s)  # Valid/invalid instructions and moving/new price context.
	elif _manager.placement_active == 1:  # Draw placement instructions.
		_draw_placement_hint(layout, s)  # Controls and live validity.
	elif not _manager.status_message.is_empty():  # Draw transient construction or lock message.
		_draw_status_toast(layout, s)  # Bottom-left status message.
	if menu_open == 1:  # One menu may be open over the independent map.
		if not selected_person_id.is_empty():  # Clicked person shows persistent detail panel.
			_draw_person_detail(layout, s)  # Required name, age, family, skills, talent, needs and controls.
		elif _manager.drag_active == 0:  # Hover enlargement sits above menu but outside its panel; suppress while dragging.
			_draw_menu_hover_preview(layout, s)  # Show the hovered menu card with its name and stats.
	elif _manager.placement_active == 0 and not _world_hover.is_empty():  # Show map card details while hovering placed cards.
		_draw_world_hover_preview(s)  # Enlarged card near cursor.


# Draws the separate navigation buttons and current resource balances over the map edge.
func _draw_top_bar(layout: Dictionary, s: float) -> void:  # Compact navigation HUD, not a container around the map.
	var nav_fs: int = maxi(10, int(round(20.0 * s)))  # Navigation caption size.
	for item: Variant in layout["nav"] as Array:  # Draw each separate menu button.
		var nav_item: Dictionary = item as Dictionary  # Button layout record.
		var rect: Rect2 = nav_item["rect"] as Rect2  # Button rectangle.
		var menu_id: String = str(nav_item["id"])  # Navigation id.
		var active: int = int(menu_open == 1 and active_menu == menu_id)  # Active menu highlight.
		var hovered: int = int(rect.has_point(_mouse_pos))  # Hover feedback.
		var fill: Color = Color("76552b") if active == 1 else (Color("56412e") if hovered == 1 else Color("352a22"))  # Active, hover and idle fills.
		_box(rect, fill, GOLD if active == 1 else Color("9a815e"), (2.0 if active == 1 else 1.2) * s, 9.0 * s)  # Separate floating button.
		_text_centered(rect, _fit(str(nav_item["label"]), nav_fs, rect.size.x - 12.0 * s), nav_fs, CREAM if active == 1 or hovered == 1 else Color("d7c5a7"))  # Navigation caption fits its button on narrow screens.
	var fs: int = maxi(10, int(round(19.0 * s)))  # Resource text size.
	for item: Variant in layout["pills"] as Array:  # Draw live balances in compact pills.
		var pill_data: Dictionary = item as Dictionary  # Pill layout record.
		var pill: Rect2 = pill_data["rect"] as Rect2  # Resource pill rectangle.
		var resource_name: String = str(pill_data["name"])  # Resource id.
		_box(pill, Color(0.085, 0.07, 0.06, 0.88), Color(0.45, 0.36, 0.25, 0.72), 1.2 * s, 9.0 * s)  # Dark translucent resource pill.
		draw_circle(Vector2(pill.position.x + 13.0 * s, pill.position.y + pill.size.y * 0.5), maxf(2.0, 5.5 * s), RESOURCE_COLORS[resource_name] as Color)  # Coloured resource dot.
		_text(Vector2(pill.position.x + 23.0 * s, pill.position.y + pill.size.y * 0.5 + float(fs) * 0.36), str(pill_data["label"]), fs, CREAM)  # Current balance text.


# Finds the visible menu card under the pointer.
func _hovered_menu_card(layout: Dictionary) -> Dictionary:  # Shared hover detection for input and enlarged preview.
	for item: Variant in layout["cards"] as Array:  # Only cards in active menu can be hovered.
		var card: Dictionary = item as Dictionary  # Card layout record.
		if (card["rect"] as Rect2).has_point(_mouse_pos):  # Cursor is over this card.
			return card  # Return data for preview.
	return {}  # Not hovering a card.


# Draws an enlarged copy of the hovered menu card with its name, image and stats beside the menu panel.
func _draw_menu_hover_preview(layout: Dictionary, s: float) -> void:  # Hover inspection for menu cards.
	var hovered: Dictionary = _hovered_menu_card(layout)  # Card currently under pointer.
	if hovered.is_empty():  # No card hovered.
		return  # Keep map unobstructed.
	var panel: Rect2 = layout["panel"] as Rect2  # Menu panel bounds.
	var preview_scale: float = s * 1.18  # Enlarged but still complete card.
	var preview_size: Vector2 = Vector2(330.0 * preview_scale, CARD_HEIGHT * preview_scale)  # Natural enlarged card dimensions.
	var gap: float = 24.0 * s  # Separation between detail card and menu.
	var margin: float = 24.0 * s  # Screen safety margin.
	var x: float = panel.position.x - gap - preview_size.x  # Prefer the visible map side left of the drawer.
	var y: float = clampf(panel.position.y, margin, maxf(margin, size.y - margin - preview_size.y))  # Keep card vertically inside screen.
	var preview_rect: Rect2 = Rect2(x, y, preview_size.x, preview_size.y)  # Enlarged card and tooltip anchor.
	if x >= margin:  # Draw enlarged card whenever map-side space allows.
		_draw_preview_card(hovered, preview_rect, preview_scale)  # Enlarged named stats card.
	var tooltip_anchor: Rect2 = preview_rect if x >= margin else (hovered["rect"] as Rect2)  # Tooltip still works on narrow screens using hovered card bounds.
	_draw_card_tooltip(hovered, tooltip_anchor, s)  # Small type-aware information panel accompanies every hovered card.


# Draws an enlarged placed map card near the cursor with its name and stats.
func _draw_world_hover_preview(s: float) -> void:  # Hover inspection for placed buildings, people, food, and units.
	if _world_hover.is_empty():  # No placed card under pointer.
		return  # Nothing to show.
	var preview_scale: float = s * 1.18  # Enlarged readable map card.
	var preview_size: Vector2 = Vector2(330.0 * preview_scale, CARD_HEIGHT * preview_scale)  # Natural card dimensions.
	var margin: float = 24.0 * s  # Screen safety margin.
	if preview_size.x > size.x - margin * 2.0 or preview_size.y > size.y - margin * 2.0:  # Viewport too small for a complete enlarged card.
		_draw_card_tooltip(_world_hover, Rect2(_mouse_pos, Vector2.ONE), s)  # Still provide the small hovered-card information panel.
		return  # Do not overflow screen with the enlarged preview.
	var offset: Vector2 = Vector2(28.0 * s, 22.0 * s)  # Offset away from cursor so original tiny card stays visible.
	var position: Vector2 = _mouse_pos + offset  # Start right/below cursor.
	if position.x + preview_size.x > size.x - margin:  # Flip to left side near right edge.
		position.x = _mouse_pos.x - offset.x - preview_size.x  # Place preview left of cursor.
	if position.y + preview_size.y > size.y - margin:  # Flip above near bottom edge.
		position.y = _mouse_pos.y - offset.y - preview_size.y  # Place preview above cursor.
	position.x = clampf(position.x, margin, maxf(margin, size.x - margin - preview_size.x))  # Stay in screen horizontally.
	position.y = clampf(position.y, margin, maxf(margin, size.y - margin - preview_size.y))  # Stay in screen vertically.
	var world_preview_rect: Rect2 = Rect2(position, preview_size)  # Enlarged map card and tooltip anchor.
	_draw_preview_card(_world_hover, world_preview_rect, preview_scale)  # Draw enlarged hovered map card.
	_draw_card_tooltip(_world_hover, world_preview_rect, s)  # Small information panel for the hovered world card.


# Paints the popup backing and reuses the existing complete card renderers for consistent name and stats.
func _draw_preview_card(source: Dictionary, rect: Rect2, scale_value: float) -> void:  # Shared enlarged hover card.
	var pad: float = 7.0 * scale_value  # Glow inset for popup backdrop.
	_box(Rect2(rect.position - Vector2.ONE * pad, rect.size + Vector2.ONE * pad * 2.0), Color(0.055, 0.043, 0.034, 0.97), GOLD, 2.0 * scale_value, 13.0 * scale_value)  # Popup frame separates card from map.
	if source.has("definition"):  # Building card data.
		_draw_card({"rect": rect, "definition": source["definition"] as BuildingDefinition}, scale_value)  # Enlarged building card with name and stats.
		if source.has("plot"):  # Placed building has live construction state.
			var plot: PlacedBuilding = source["plot"] as PlacedBuilding  # Inspect placed building progress.
			if plot.construction_progress < 1.0:  # Show progress and stage until complete.
				_draw_construction_preview_badge(rect, plot, scale_value)  # Overlay percentage and stage on enlarged card.
	elif source.has("entry"):  # Person, food, unit, or resource card data.
		_draw_entry_card({"rect": rect, "entry": source["entry"] as MenuEntry}, scale_value)  # Enlarged entry card with details.
	elif source.has("person"):  # Live resident card data.
		_draw_person_card({"rect": rect, "person": source["person"] as Person}, scale_value)  # Enlarged resident card with name, family and talents.


# Wraps tooltip text to available width with bounded line count and a clean ellipsis.
func _wrap_tooltip_text(text: String, font_size: int, max_width: float, max_lines: int) -> Array[String]:  # Word-aware compact wrapping.
	var lines: Array[String] = []  # Completed lines.
	var current: String = ""  # Current line being built.
	for word: String in text.split(" ", 0):  # Preserve words rather than cutting mid-word when possible.
		var candidate: String = word if current.is_empty() else current + " " + word  # Try appending this word.
		if FONT.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width:  # Fits current line.
			current = candidate  # Keep widened line.
			continue  # Next word.
		if not current.is_empty():  # Flush completed line before processing word.
			lines.append(current)  # Save line.
			current = ""  # Start new line.
		var piece: String = word  # Handle very long unbroken words.
		while not piece.is_empty():  # Split only while necessary.
			if FONT.get_string_size(piece, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width:  # Whole remainder fits.
				current = piece  # Keep remainder on line.
				break  # Done with word.
			var cut: int = piece.length() - 1  # Search longest fitting prefix.
			while cut > 1 and FONT.get_string_size(piece.left(cut), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_width:  # Shrink prefix.
				cut -= 1  # Try shorter prefix.
			lines.append(piece.left(cut))  # Store fitted piece.
			piece = piece.substr(cut)  # Continue overflow.
	if not current.is_empty():  # Final partial line.
		lines.append(current)  # Save it.
	if lines.is_empty():  # Empty source text.
		lines.append("")  # Keep one renderable line.
	if lines.size() > max_lines:  # Bound panel height.
		lines.resize(max_lines)  # Keep first lines.
		var last_index: int = max_lines - 1  # Last visible line.
		var last_line: String = lines[last_index]  # Trim to make room for ellipsis.
		while last_line.length() > 0 and FONT.get_string_size(last_line + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_width:  # Fit ellipsis.
			last_line = last_line.left(last_line.length() - 1)  # Remove one character.
		lines[last_index] = last_line + "…"  # Signal truncated text.
	return lines  # Wrapped lines.


# Draws a compact type-aware tooltip panel adjacent to the enlarged card without covering the hovered card.
func _draw_card_tooltip(source: Dictionary, anchor_rect: Rect2, s: float) -> void:  # Shared by every menu and world card type.
	var content: Dictionary = CardTooltip.build(source, _manager)  # Unified labeled information rows.
	if content.is_empty():  # No individual item data.
		return  # Nothing to show.
	var margin: float = 24.0 * s  # Screen safe margin.
	var width: float = minf(360.0 * s, size.x - margin * 2.0)  # Small panel width bounded by screen.
	if width < 80.0:  # Extreme tiny viewport.
		return  # Cannot render meaningful content.
	var padding: float = 11.0 * s  # Internal panel spacing.
	var kind_fs: int = maxi(8, int(round(12.0 * s)))  # Small uppercase type caption.
	var title_fs: int = maxi(10, int(round(18.0 * s)))  # Item title.
	var label_fs: int = maxi(8, int(round(12.0 * s)))  # Field label size.
	var value_fs: int = maxi(9, int(round(14.0 * s)))  # Field value size.
	var line_height: float = roundf(float(value_fs) * 1.28)  # Deterministic wrapped line spacing.
	var label_width: float = minf(154.0 * s, width * 0.44)  # Wide enough for full field names at every scale.
	var column_gap: float = 8.0 * s  # Gap between labels and values.
	var value_width: float = maxf(20.0, width - padding * 2.0 - label_width - column_gap)  # Wrapping column width.
	var row_gap: float = 3.0 * s  # Separation between information rows.
	var header_height: float = float(kind_fs + title_fs) + 10.0 * s  # Type caption and title.
	var max_height: float = maxf(1.0, size.y - margin * 2.0)  # Never exceed viewport.
	var row_layout: Array[Dictionary] = []  # Pre-wrapped rows for height computation.
	var rows_height: float = 0.0  # Accumulated row height.
	var content_limit: float = max_height - padding * 2.0 - header_height  # Available row height.
	for row_item: Variant in content["rows"] as Array:  # Measure each row before drawing panel background.
		var row: Dictionary = row_item as Dictionary  # Label/value pair.
		var lines: Array[String] = _wrap_tooltip_text(str(row["value"]), value_fs, value_width, 3)  # Wrapped value, max three lines.
		var row_height: float = float(lines.size()) * line_height  # Height for this value.
		if rows_height + row_height + row_gap > content_limit and not row_layout.is_empty():  # Avoid overflowing tiny screens.
			break  # Stop adding rows that cannot fit.
		row_layout.append({"label": str(row["label"]), "lines": lines, "height": row_height})  # Store measured row.
		rows_height += row_height + row_gap  # Advance height.
	var panel_height: float = padding * 2.0 + header_height + rows_height  # Final compact panel height.
	var panel_width: float = width  # Aliased for readability.
	var x: float = clampf(anchor_rect.position.x, margin, maxf(margin, size.x - margin - panel_width))  # Align left with enlarged card.
	var gap: float = 12.0 * s  # Separation from enlarged card.
	var y: float = anchor_rect.end.y + gap  # Prefer directly below enlarged card.
	if y + panel_height > size.y - margin:  # Not enough room below.
		y = anchor_rect.position.y - gap - panel_height  # Place above enlarged card instead.
	if y < margin:  # Both sides tight on small viewport.
		y = clampf(anchor_rect.position.y + gap, margin, maxf(margin, size.y - margin - panel_height))  # Keep entire panel on screen.
	var panel: Rect2 = Rect2(x, y, panel_width, panel_height)  # Compact non-card information panel bounds.
	_tooltip_rect = panel  # Publish painted panel geometry for layout diagnostics.
	_tooltip_content = content  # Publish painted type-specific tooltip data for verification.
	_box(panel, Color(0.065, 0.052, 0.043, 0.975), Color("b29362"), 1.5 * s, 8.0 * s)  # Dark parchment-wood info panel matching HUD.
	draw_line(Vector2(panel.position.x + padding, panel.position.y + padding + kind_fs + 3.0 * s), Vector2(panel.end.x - padding, panel.position.y + padding + kind_fs + 3.0 * s), Color("6f583d"), maxf(1.0, s))  # Subtle divider under type caption.
	_text(Vector2(panel.position.x + padding, panel.position.y + padding + float(kind_fs)), str(content["kind"]).to_upper(), kind_fs, GOLD)  # Card type caption.
	_text(Vector2(panel.position.x + padding, panel.position.y + padding + float(kind_fs) + 8.0 * s + float(title_fs)), _fit(str(content["title"]), title_fs, panel_width - padding * 2.0), title_fs, CREAM)  # Card name.
	var cursor_y: float = panel.position.y + padding + header_height  # First row top.
	var value_x: float = panel.position.x + padding + label_width + column_gap  # Value column left.
	for row: Dictionary in row_layout:  # Paint measured rows.
		_text(Vector2(panel.position.x + padding, cursor_y + float(value_fs) * 0.88), _fit(str(row["label"]).to_upper(), label_fs, label_width), label_fs, MUTED)  # Field label from unified tooltip builder.
		var lines: Array[String] = row["lines"] as Array[String]  # Wrapped value lines.
		for line_index: int in range(lines.size()):  # Draw each wrapped line.
			_text(Vector2(value_x, cursor_y + float(value_fs) * 0.88 + float(line_index) * line_height), lines[line_index], value_fs, CREAM)  # Field value.
		cursor_y += float(row["height"]) + row_gap  # Advance row.


# Adds a live construction badge and tiny progress strip to a hovered map building card.
func _draw_construction_preview_badge(rect: Rect2, plot: PlacedBuilding, scale_value: float) -> void:  # Display stage and percent while building is unfinished.
	var pad: float = 10.0 * scale_value  # Match card inner padding.
	var icon_rect: Rect2 = Rect2(rect.position.x + pad, rect.position.y + pad, rect.size.x - pad * 2.0, 92.0 * scale_value)  # Match building art window.
	var badge_height: float = 27.0 * scale_value  # Badge strip height.
	var badge: Rect2 = Rect2(icon_rect.position.x + 3.0 * scale_value, icon_rect.end.y - badge_height - 3.0 * scale_value, icon_rect.size.x - 6.0 * scale_value, badge_height)  # Inside artwork window.
	_box(badge, Color(0.075, 0.06, 0.045, 0.94), Color(0.76, 0.61, 0.36, 0.72), 1.0 * scale_value, 5.0 * scale_value)  # Clear status ribbon.
	var percent: int = int(floor(plot.construction_progress * 100.0))  # Whole-number progress percent.
	var stage: String = WorldEntityArt.get_stage_name(plot.construction_progress)  # Read construction stage name.
	_text_centered(badge, "%d%%  •  %s" % [percent, stage], maxi(8, int(round(15.0 * scale_value))), Color("f2d78e"))  # Name current stage and percentage.
	var track: Rect2 = Rect2(badge.position.x + 6.0 * scale_value, badge.end.y - 4.5 * scale_value, badge.size.x - 12.0 * scale_value, 2.2 * scale_value)  # Thin progress track inside badge bottom.
	draw_rect(track, Color(0.18, 0.15, 0.12, 0.95), 1)  # Empty bar.
	draw_rect(Rect2(track.position, Vector2(track.size.x * plot.construction_progress, track.size.y)), GREEN, 1)  # Current construction fill.


# Draws the right-side removable panel with visible cards for one menu type.
func _draw_menu(layout: Dictionary, s: float) -> void:  # Custom drawn card menu.
	var panel: Rect2 = layout["panel"] as Rect2  # Panel outer rectangle.
	_box(panel, Color(0.090, 0.071, 0.058, 0.975), Color("b29362"), 2.0 * s, 14.0 * s)  # Ordinary drawer panel beside the map.
	var title_fs: int = maxi(12, int(round(30.0 * s)))  # Header font size.
	var inner: float = 16.0 * s  # Panel padding.
	_text(Vector2(panel.position.x + inner + 6.0 * s, panel.position.y + 39.0 * s), _menu_title(), title_fs, CREAM)  # Current menu title.
	var hint_fs: int = maxi(9, int(round(15.0 * s)))  # Small header hint font.
	_text_right(panel.position.x + panel.size.x - inner - 6.0 * s, panel.position.y + 37.0 * s, "Esc to close", hint_fs, MUTED)  # Close shortcut.
	if active_menu == "search":  # Unified browser draws its single search bar and category chips above cards.
		_draw_search_controls(layout, s)  # Keep same panel/card design with shared controls.
	var cards: Array[Dictionary] = layout["cards"] as Array[Dictionary]  # Visible card entries.
	var held_key: String = _highlighted_card_key()  # Resolve held source once per repaint.
	for entry: Dictionary in cards:  # Draw every visible card.
		if entry.has("definition"):  # Building menu shows one card per building definition.
			_draw_card(entry, s)  # One individual building card.
		elif entry.has("person"):  # People menu shows one card per real generated resident.
			_draw_person_card(entry, s)  # Individual person card with dynamic name, age and skills.
		else:  # Resources menu shows individual resource tracking cards.
			_draw_entry_card(entry, s)  # One individual information card.
		if not held_key.is_empty() and _card_identity(entry) == held_key:  # Warm subtle highlight on pressed/held source card.
			_draw_dragged_card_highlight(entry["rect"] as Rect2, s)  # Translucent halo and accent over the selected card.
	if active_menu == "search" and cards.is_empty():  # Clear feedback instead of a blank drawer.
		var empty_area: Rect2 = layout["content"] as Rect2  # Area below search controls.
		var empty_y: float = empty_area.position.y + minf(empty_area.size.y * 0.30, 140.0 * s)  # Centered near upper card result area.
		var empty_title_fs: int = maxi(11, int(round(25.0 * s)))  # Empty-state heading size.
		var empty_body_fs: int = maxi(9, int(round(15.0 * s)))  # Empty-state explanation size.
		_text_centered(Rect2(empty_area.position.x, empty_y - 24.0 * s, empty_area.size.x, 42.0 * s), _fit("No cards found", empty_title_fs, empty_area.size.x), empty_title_fs, CREAM)  # Heading.
		_text_centered(Rect2(empty_area.position.x, empty_y + 20.0 * s, empty_area.size.x, 36.0 * s), _fit(_search_empty_message(), empty_body_fs, empty_area.size.x), empty_body_fs, MUTED)  # Show category and query clearly.
	var footer_y: float = panel.end.y - 14.0 * s  # Status line inside panel bottom.
	if not _manager.status_message.is_empty():  # Feedback for locked/unaffordable clicks or save issues.
		_text(Vector2(panel.position.x + inner + 4.0 * s, footer_y), _fit(_manager.status_message, maxi(8, int(round(15.0 * s))), panel.size.x - inner * 2.0), maxi(8, int(round(15.0 * s))), GOLD)  # Show latest message.
	elif (layout["content"] as Rect2).end.y + float(layout["row_height"]) < panel.end.y - 34.0 * s:  # Hint about browsing when room remains.
		_text(Vector2(panel.position.x + inner + 4.0 * s, footer_y), _menu_hint(), maxi(8, int(round(15.0 * s))), MUTED)  # Friendly instruction for active menu.


# Draws the single search field and every category filter inside the drawer header.
func _draw_search_controls(layout: Dictionary, s: float) -> void:  # No separate per-category search field.
	var field: Rect2 = layout["search_field"] as Rect2  # Shared input rectangle.
	_box(field, Color("17120f"), GOLD if not search_query.is_empty() else Color("806b50"), 1.5 * s, 7.0 * s)  # Search input keeps drawer palette.
	var input_fs: int = maxi(10, int(round(18.0 * s)))  # Typed text size.
	var input_text: String = search_query + "|" if not search_query.is_empty() else "Search all cards by name..."  # Caret or placeholder.
	var input_color: Color = CREAM if not search_query.is_empty() else MUTED  # Distinguish typed query from hint.
	_text(Vector2(field.position.x + 12.0 * s, field.position.y + field.size.y * 0.5 + float(input_fs) * 0.34), _fit(input_text, input_fs, field.size.x - 24.0 * s), input_fs, input_color)  # Render focused name query.
	var chip_fs: int = maxi(9, int(round(15.0 * s)))  # Category caption size.
	for filter_item: Variant in layout["filters"] as Array:  # Draw all categories in requested order.
		var filter: Dictionary = filter_item as Dictionary  # Chip layout data.
		var rect: Rect2 = filter["rect"] as Rect2  # Chip bounds.
		var selected: int = int(str(filter["id"]) == search_category)  # Active filter state.
		var hovered: int = int(rect.has_point(_mouse_pos))  # Hover state.
		var fill: Color = Color("76552b") if selected == 1 else (Color("423328") if hovered == 1 else Color("30251e"))  # Match existing tab palette.
		var border: Color = GOLD if selected == 1 else (Color("927654") if hovered == 1 else Color("554432"))  # Active/hover/default border.
		_box(rect, fill, border, (1.8 if selected == 1 else 1.0) * s, 7.0 * s)  # Individual category chip.
		_text_centered(rect, _fit(str(filter["label"]), chip_fs, rect.size.x - 8.0 * s), chip_fs, CREAM if selected == 1 else Color("d4c4aa"))  # Category caption.


# Builds a plain empty-state explanation from the one active category and query.
func _search_empty_message() -> String:  # Explain why the unified result list is empty.
	var category_label: String = CardCategory.label_for(search_category)  # Active filter label.
	var scope: String = "any category" if search_category == CardCategory.ALL else category_label  # Readable scope for All versus one category.
	var trimmed_query: String = search_query.strip_edges()  # Ignore padding spaces.
	if trimmed_query.is_empty():  # Category itself currently has no card records.
		return "No cards in %s yet." % scope  # Clear category empty state.
	return "No cards match \"%s\" in %s." % [trimmed_query, scope]  # Show both criteria in AND search.


# Draws one complete reusable building card with image, name, description, cost, size and unlock state.
func _draw_card(entry: Dictionary, s: float) -> void:  # Paint one card from catalog data.
	var def: BuildingDefinition = entry["definition"] as BuildingDefinition  # Card building definition.
	var rect: Rect2 = entry["rect"] as Rect2  # Card rectangle.
	var unlocked: int = int(_manager.bank.level >= def.unlock_level)  # Unlock integer state.
	var affordable: int = _manager.bank.can_afford(def.cost)  # Affordability integer state.
	var available: int = int(unlocked == 1 and affordable == 1)  # Both required to select.
	var hover: int = int(rect.has_point(_mouse_pos))  # Hover feedback.
	var border: Color = GOLD if available == 1 and hover == 1 else (Color("a38456") if available == 1 else (Color("7c4b46") if unlocked == 1 else Color("5c534b")))  # Status-specific border.
	var fill: Color = CARD_BG if available == 1 else CARD_DISABLED  # Disabled tint for locked/unaffordable.
	if available == 1 and hover == 1:  # Lift available hovered card slightly.
		fill = Color("3a3025")  # Hover fill.
	_box(rect, fill, border, (2.4 if hover == 1 and available == 1 else 1.5) * s, 9.0 * s)  # Card frame and rounded corners.
	var pad: float = 10.0 * s  # Inner card padding.
	var icon_rect: Rect2 = Rect2(rect.position.x + pad, rect.position.y + pad, rect.size.x - pad * 2.0, 92.0 * s)  # Card artwork panel.
	_box(icon_rect, Color("1d2824") if available == 1 else Color("1b1d1c"), Color(1.0, 0.93, 0.78, 0.10), 1.0 * s, 6.0 * s)  # Artwork backdrop.
	var base_size: Vector2 = Vector2(def.size) * BuildingCatalog.GRID_SIZE  # Native building art footprint.
	var fit: float = minf((icon_rect.size.x - 22.0 * s) / base_size.x, (icon_rect.size.y - 10.0 * s) / base_size.y)  # Fit art inside icon area.
	BuildingArt.draw_building(self, icon_rect.get_center(), base_size * fit, def.style, 0, 1.0 if available == 1 else 0.58, def.roof_color, def.wall_color)  # Draw building image on every card.
	var text_x: float = rect.position.x + pad + 2.0 * s  # Left text alignment inside card.
	var text_width: float = rect.size.x - pad * 2.0 - 4.0 * s  # Available text width.
	var name_fs: int = maxi(10, int(round(23.0 * s)))  # Building name size.
	_text(Vector2(text_x, icon_rect.end.y + 24.0 * s), _fit(def.display_name, name_fs, text_width), name_fs, CREAM if available == 1 else Color("b8ada0"))  # Name line.
	var desc_fs: int = maxi(8, int(round(14.5 * s)))  # Description font size.
	var desc_lines: PackedStringArray = _wrap_lines(def.description, desc_fs, text_width, 2)  # Wrap description into at most two lines.
	for line_index: int in range(desc_lines.size()):  # Draw description lines.
		_text(Vector2(text_x, icon_rect.end.y + 45.0 * s + float(line_index) * 17.0 * s), desc_lines[line_index], desc_fs, MUTED if available == 1 else Color("8d8378"))  # One description line.
	var divider_y: float = rect.end.y - 55.0 * s  # Divider above cost/size row.
	draw_line(Vector2(text_x, divider_y), Vector2(rect.end.x - pad - 2.0 * s, divider_y), Color(1.0, 0.9, 0.75, 0.12), maxf(1.0, s))  # Subtle separator.
	var cost_fs: int = maxi(8, int(round(15.5 * s)))  # Cost and dimension font size.
	var cost_text: String = _cost_text(def.cost)  # Format construction cost.
	_text(Vector2(text_x, rect.end.y - 31.0 * s), _fit(cost_text, cost_fs, text_width * 0.72), cost_fs, GOLD if affordable == 1 else Color("e08a7e"))  # Construction cost line.
	var size_text: String = "%d x %d" % [def.size.x, def.size.y]  # Readable footprint dimensions.
	_text_right(rect.end.x - pad - 2.0 * s, rect.end.y - 31.0 * s, size_text, cost_fs, Color("d8ceb8"))  # Dimensions aligned right.
	var status_fs: int = maxi(8, int(round(14.0 * s)))  # Unlock/status font size.
	if unlocked == 0:  # Locked card status.
		_text(Vector2(text_x, rect.end.y - 12.0 * s), "LOCKED  •  Requires Level %d" % def.unlock_level, status_fs, Color("d0a36c"))  # Unlock requirement.
	elif affordable == 0:  # Unavailable due to insufficient resources.
		_text(Vector2(text_x, rect.end.y - 12.0 * s), "UNAVAILABLE  •  %s" % _missing_text(_manager.bank.missing_cost(def.cost)), status_fs, RED)  # Missing resource explanation.
	else:  # Available card.
		_text(Vector2(text_x, rect.end.y - 12.0 * s), "UNLOCKED  •  Available", status_fs, GREEN)  # Ready status.
		_text_right(rect.end.x - pad - 2.0 * s, rect.end.y - 12.0 * s, "Place  >", status_fs, GOLD)  # Relevant action for an available building card.


# Draws one individual food, person or resource card with its icon, details, quantity/status and action.
func _draw_entry_card(entry: Dictionary, s: float) -> void:  # Paint one non-building element as its own card.
	var info: MenuEntry = entry["entry"] as MenuEntry  # Card's reusable data definition.
	var rect: Rect2 = entry["rect"] as Rect2  # Individual card rectangle.
	var quantity: int = _entry_quantity(info)  # Live stock value or minus one for status-only entries.
	var affordable: int = _manager.bank.can_afford(info.cost) if info.placeable == 1 else 1  # Deployment affordability for placeable cards.
	var unavailable: int = int((not info.quantity_key.is_empty() and quantity <= 0) or (info.placeable == 1 and affordable == 0))  # Unavailable stock or insufficient deployment resources.
	var hover: int = int(rect.has_point(_mouse_pos))  # Hover state.
	var selected: int = int(selected_entry_id == info.id)  # Previously inspected card highlight.
	var border: Color = GOLD if hover == 1 or selected == 1 else (Color("8a7660") if unavailable == 0 else Color("5b5148"))  # Selection/hover/status border.
	var fill: Color = (Color("3a2f25") if hover == 1 else CARD_BG) if unavailable == 0 else CARD_DISABLED  # Card fill by state.
	_box(rect, fill, border, (2.2 if hover == 1 or selected == 1 else 1.4) * s, 9.0 * s)  # Rounded card frame only around this item.
	var pad: float = 10.0 * s  # Inner card padding.
	var icon_rect: Rect2 = Rect2(rect.position.x + pad, rect.position.y + pad, rect.size.x - pad * 2.0, 92.0 * s)  # Artwork area of this card.
	_box(icon_rect, Color("1d2421") if unavailable == 0 else Color("1a1b1a"), Color(1.0, 0.93, 0.78, 0.1), 1.0 * s, 6.0 * s)  # Icon backdrop.
	MenuArt.draw_icon(self, icon_rect.get_center(), minf(icon_rect.size.y * 0.82, icon_rect.size.x * 0.34), info.icon, info.tint, 1.0 if unavailable == 0 else 0.6)  # Draw this entry's unique icon.
	var text_x: float = rect.position.x + pad + 2.0 * s  # Left text baseline anchor.
	var text_width: float = rect.size.x - pad * 2.0 - 4.0 * s  # Inner text width.
	var name_fs: int = maxi(10, int(round(23.0 * s)))  # Card title size.
	_text(Vector2(text_x, icon_rect.end.y + 24.0 * s), _fit(info.display_name, name_fs, text_width), name_fs, CREAM if unavailable == 0 else Color("b8ada0"))  # Entry name.
	var desc_fs: int = maxi(8, int(round(14.5 * s)))  # Description text size.
	var desc_lines: PackedStringArray = _wrap_lines(info.description, desc_fs, text_width, 2)  # At most two description lines.
	for line_index: int in range(desc_lines.size()):  # Draw wrapped description.
		_text(Vector2(text_x, icon_rect.end.y + 45.0 * s + float(line_index) * 17.0 * s), desc_lines[line_index], desc_fs, MUTED if unavailable == 0 else Color("8d8378"))  # One description line.
	var divider_y: float = rect.end.y - 55.0 * s  # Divider above value/action row.
	draw_line(Vector2(text_x, divider_y), Vector2(rect.end.x - pad - 2.0 * s, divider_y), Color(1.0, 0.9, 0.75, 0.12), maxf(1.0, s))  # Subtle divider.
	var footer_fs: int = maxi(8, int(round(15.0 * s)))  # Footer font size.
	var value_color: Color = (GREEN if quantity > 0 else RED) if not info.quantity_key.is_empty() else Color("d6bd8f")  # Stock/status colour.
	if info.placeable == 1:  # People, food and units show deployment cost and Place action.
		_text(Vector2(text_x, rect.end.y - 15.0 * s), _fit("Cost: " + _cost_text(info.cost), footer_fs, text_width * 0.67), footer_fs, GOLD if affordable == 1 else RED)  # Deployment resource requirement.
		_text_right(rect.end.x - pad - 2.0 * s, rect.end.y - 15.0 * s, info.action_label + "  >", footer_fs, GOLD if unavailable == 0 else MUTED)  # Place action caption.
	else:  # Resource cards show live stock and Inspect action.
		_text(Vector2(text_x, rect.end.y - 15.0 * s), _fit(_entry_status(info), footer_fs, text_width * 0.67), footer_fs, value_color)  # Live stock or status.
		_text_right(rect.end.x - pad - 2.0 * s, rect.end.y - 15.0 * s, info.action_label + "  >", footer_fs, MUTED)  # Inspection action caption.


# Draws one live population resident card with unique portrait, name, age, family, talent and job.
func _draw_person_card(entry: Dictionary, s: float) -> void:  # Individual real person card in People category.
	var person: Person = entry["person"] as Person  # Live resident record.
	var rect: Rect2 = entry["rect"] as Rect2  # Card rectangle.
	var hover: int = int(rect.has_point(_mouse_pos))  # Pointer hover state.
	var selected: int = int(selected_person_id == person.uid)  # Detail panel currently showing this person.
	var border: Color = GOLD if hover == 1 or selected == 1 else Color("8a7660")  # Highlight hovered or opened resident.
	var fill: Color = Color("3a2f25") if hover == 1 or selected == 1 else CARD_BG  # Warm raised card face.
	_box(rect, fill, border, (2.2 if hover == 1 or selected == 1 else 1.4) * s, 9.0 * s)  # Rounded individual person card.
	var pad: float = 10.0 * s  # Inner card spacing.
	var icon_rect: Rect2 = Rect2(rect.position.x + pad, rect.position.y + pad, rect.size.x - pad * 2.0, 92.0 * s)  # Portrait area.
	_box(icon_rect, Color("1b2521"), Color(1.0, 0.93, 0.78, 0.1), 1.0 * s, 6.0 * s)  # Portrait backdrop.
	MenuArt.draw_icon(self, icon_rect.get_center(), minf(icon_rect.size.y * 0.82, icon_rect.size.x * 0.34), person.talent, JobCatalog.job_color(person.talent), 1.0)  # Procedural portrait keyed to natural talent.
	var text_x: float = rect.position.x + pad + 2.0 * s  # Text left edge.
	var text_width: float = rect.size.x - pad * 2.0 - 4.0 * s  # Text wrapping width.
	var name_fs: int = maxi(10, int(round(23.0 * s)))  # Resident name size.
	_text(Vector2(text_x, icon_rect.end.y + 24.0 * s), _fit(person.person_name, name_fs, text_width), name_fs, CREAM)  # Unique full name.
	var body_fs: int = maxi(8, int(round(14.5 * s)))  # Body information size.
	var identity_line: String = "Age %d  •  %s" % [person.age, person.get_family_status()]  # Age and alone/family arrival status.
	_text(Vector2(text_x, icon_rect.end.y + 45.0 * s), _fit(identity_line, body_fs, text_width), body_fs, MUTED)  # First information line.
	var affinity_line: String = "Talent: %s  •  Passion: %s" % [JobCatalog.job_label(person.talent), JobCatalog.job_label(person.passion)]  # Natural talent and passion.
	_text(Vector2(text_x, icon_rect.end.y + 62.0 * s), _fit(affinity_line, body_fs, text_width), body_fs, Color("d6bd8f"))  # Second information line.
	var divider_y: float = rect.end.y - 55.0 * s  # Divider above footer.
	draw_line(Vector2(text_x, divider_y), Vector2(rect.end.x - pad - 2.0 * s, divider_y), Color(1.0, 0.9, 0.75, 0.12), maxf(1.0, s))  # Footer separator.
	var footer_fs: int = maxi(8, int(round(15.0 * s)))  # Footer caption size.
	_text(Vector2(text_x, rect.end.y - 15.0 * s), _fit("Job: " + JobCatalog.job_label(person.job), footer_fs, text_width * 0.66), footer_fs, GOLD if not person.job.is_empty() else MUTED)  # Player-assigned job.
	_text_right(rect.end.x - pad - 2.0 * s, rect.end.y - 15.0 * s, "Details  >", footer_fs, GOLD)  # Action opens detailed information panel.


# Draws the persistent detailed information and assignment panel for a clicked person.
func _draw_person_detail(layout: Dictionary, s: float) -> void:  # Required name, age, family, skills, talents, energy and hunger plus player controls.
	_person_detail_buttons.clear()  # Rebuild clickable controls every paint.
	_person_detail_rect = Rect2()  # Reset rectangle before rebuilding.
	if _manager.population == null:  # No population attached.
		selected_person_id = ""  # Clear stale selection.
		return  # Nothing to draw.
	var person: Person = _manager.population.get_person(selected_person_id)  # Resolve selected live resident.
	if person == null:  # Reload removed this person or selection invalid.
		selected_person_id = ""  # Clear stale selection.
		return  # Nothing to draw.
	var menu_panel: Rect2 = layout["panel"] as Rect2  # Build Menu panel to the right.
	var margin: float = 24.0 * s  # Outer screen spacing.
	var width: float = minf(maxf(1.0, menu_panel.position.x - margin * 2.0), 600.0 * s)  # Normal information panel left of menu.
	var height: float = minf(560.0 * s, size.y - margin * 2.0)  # Enough room for all required facts and controls.
	if width < 270.0 * s or height < 500.0 * s:  # Tiny squish windows cannot fit full record.
		return  # Skip detail panel rather than overflow screen.
	var x: float = margin  # Left side of available map.
	var y: float = clampf(menu_panel.position.y, margin, maxf(margin, size.y - margin - height))  # Align vertically with menu.
	var rect: Rect2 = Rect2(x, y, width, height)  # Detail panel bounds.
	_person_detail_rect = rect  # Store hit area.
	_box(rect, Color(0.090, 0.072, 0.058, 0.985), Color("b29362"), 1.8 * s, 12.0 * s)  # Ordinary information panel, not a card container.
	var pad: float = 18.0 * s  # Panel padding.
	var tx: float = rect.position.x + pad  # Left content alignment.
	var content_width: float = rect.size.x - pad * 2.0  # Available text width.
	var portrait_size: float = 86.0 * s  # Portrait medallion bounds.
	MenuArt.draw_icon(self, Vector2(tx + portrait_size * 0.5, y + pad + portrait_size * 0.5), portrait_size, person.job if not person.job.is_empty() else person.talent, JobCatalog.job_color(person.job if not person.job.is_empty() else person.talent), 1.0)  # Portrait reflects current role or natural talent.
	var info_x: float = tx + portrait_size + 14.0 * s  # Right of portrait.
	var info_width: float = rect.end.x - pad - info_x  # Header text width.
	var name_fs: int = maxi(12, int(round(29.0 * s)))  # Resident name size.
	var header_fs: int = maxi(9, int(round(18.0 * s)))  # Identity rows size.
	_text(Vector2(info_x, y + pad + 25.0 * s), _fit(person.person_name, name_fs, info_width), name_fs, CREAM)  # Name.
	_text(Vector2(info_x, y + pad + 51.0 * s), "Age: %d" % person.age, header_fs, Color("e0d2b8"))  # Age.
	var family_line: String = ("Arrived alone" if person.arrived_with_family == 0 else "Arrived with family • %s family (%d members)" % [person.family_name, person.family_size])  # Required alone/family status.
	_text(Vector2(info_x, y + pad + 75.0 * s), _fit(family_line, header_fs, info_width), header_fs, GOLD)  # Family status row.
	var cursor: float = y + pad + 98.0 * s  # Top of skills section.
	draw_line(Vector2(tx, cursor), Vector2(rect.end.x - pad, cursor), Color(1.0, 0.9, 0.75, 0.14), maxf(1.0, s))  # Separator.
	var row_fs: int = maxi(9, int(round(17.0 * s)))  # Fact row font size.
	var row_height: float = 25.0 * s  # Consistent vertical rhythm.
	cursor += 24.0 * s  # First row baseline.
	_text(Vector2(tx, cursor), "Natural talent: %s (%d)" % [JobCatalog.job_label(person.talent), int(person.skills.get(person.talent, 0))], row_fs, Color("f2d78e"))  # High natural skill/talent.
	cursor += row_height  # Next baseline.
	_text(Vector2(tx, cursor), "Passion: %s (%d)" % [JobCatalog.job_label(person.passion), int(person.skills.get(person.passion, 0))], row_fs, Color("f2d78e"))  # Personal passion.
	cursor += row_height  # Next baseline.
	var ranked: Array[String] = person.get_ranked_jobs()  # Skills strongest to weakest.
	var best_text: String = _skill_summary(person, ranked.slice(0, 3))  # Three strongest skills.
	var weakest_text: String = _skill_summary(person, ranked.slice(ranked.size() - 2, ranked.size()))  # Two weakest skills.
	_text(Vector2(tx, cursor), "Best skills: " + _fit(best_text, row_fs, content_width - 120.0 * s), row_fs, GREEN)  # Best skills.
	cursor += row_height  # Next baseline.
	_text(Vector2(tx, cursor), "Weakest skills: " + _fit(weakest_text, row_fs, content_width - 142.0 * s), row_fs, Color("e79b89"))  # Weakest skills.
	cursor += 27.0 * s  # Space above bars.
	_draw_need_meter(tx, cursor, content_width, s, "Energy level", person.energy, GREEN)  # Energy level with bar and number.
	cursor += 32.0 * s  # Next meter baseline.
	_draw_need_meter(tx, cursor, content_width, s, "Hunger level", person.hunger, Color("e1a04e"))  # Hunger level with bar and number.
	cursor += 21.0 * s  # Separator below needs.
	draw_line(Vector2(tx, cursor), Vector2(rect.end.x - pad, cursor), Color(1.0, 0.9, 0.75, 0.14), maxf(1.0, s))  # Assignment separator.
	cursor += 25.0 * s  # Job label baseline.
	var job_text: String = "Job: %s" % JobCatalog.job_label(person.job)  # Current job.
	if not person.job.is_empty():  # Assigned job shows suitability and any mismatch.
		job_text += " • Skill %d • %s" % [int(person.skills.get(person.job, 0)), "Talent match" if person.job == person.talent else "Passion match" if person.job == person.passion else "Working outside talent"]  # Suitability context.
	_text(Vector2(tx, cursor), _fit(job_text, row_fs, content_width), row_fs, GOLD if not person.job.is_empty() else MUTED)  # Player-chosen job.
	var button_height: float = 34.0 * s  # Assignment button height.
	var button_gap: float = 6.0 * s  # Gap between controls.
	var half_button_width: float = (content_width - button_gap) * 0.5  # Two controls across panel.
	cursor += 7.0 * s  # Button top.
	_draw_detail_button("job_prev", Rect2(tx, cursor, half_button_width, button_height), "< Previous Job", s, 1)  # Player chooses job by cycling options.
	_draw_detail_button("job_next", Rect2(tx + half_button_width + button_gap, cursor, half_button_width, button_height), "Next Job >", s, 1)  # Every available job reachable.
	cursor += button_height + 19.0 * s  # Housing label baseline.
	var home_label: String = _manager.get_housing_label(person.housing_id)  # Player-assigned residence or Unassigned.
	if not person.housing_id.is_empty():  # Show household occupancy too.
		home_label += " • %d residents" % _manager.get_household_size(person.housing_id)  # Count assigned people.
	_text(Vector2(tx, cursor), _fit("Home: " + home_label, row_fs, content_width), row_fs, GREEN if not person.housing_id.is_empty() else MUTED)  # Housing.
	cursor += 7.0 * s  # Housing buttons top.
	_draw_detail_button("home_prev", Rect2(tx, cursor, half_button_width, button_height), "< Previous Home", s, 1)  # Player chooses residence.
	_draw_detail_button("home_next", Rect2(tx + half_button_width + button_gap, cursor, half_button_width, button_height), "Next Home >", s, 1)  # Includes Unassigned and finished houses.
	cursor += button_height + 19.0 * s  # Family assignment label baseline.
	if not person.family_id.is_empty():  # Family arrivals can be housed together by the player.
		var members: Array[Person] = _manager.population.get_family_members(person.family_id)  # Relatives.
		var all_same: int = 1  # Track whether family shares a home.
		for member: Person in members:  # Check each relative's assignment.
			if member.housing_id != person.housing_id:  # Different home.
				all_same = 0  # Mixed households.
		var family_home: String = _manager.get_housing_label(person.housing_id) if all_same == 1 else "Split between homes"  # Human summary.
		_text(Vector2(tx, cursor), _fit("Family housing: " + family_home, row_fs, content_width), row_fs, Color("d6bd8f"))  # Collective status.
		cursor += 7.0 * s  # Family buttons top.
		_draw_detail_button("family_prev", Rect2(tx, cursor, half_button_width, button_height), "< House Family", s, 1)  # Assign all relatives same previous home option.
		_draw_detail_button("family_next", Rect2(tx + half_button_width + button_gap, cursor, half_button_width, button_height), "House Family >", s, 1)  # Assign all relatives same next home option.
	else:  # Single arrival.
		_text(Vector2(tx, cursor), "Family: arrived alone; housing applies to this person only.", row_fs, MUTED)  # Clarify no family assignment.
	var footer: String = _fit("Assignments are saved immediately. Click another person card to switch.", maxi(8, int(round(14.0 * s))), content_width)  # Helpful footer.
	_text(Vector2(tx, rect.end.y - 12.0 * s), footer, maxi(8, int(round(14.0 * s))), MUTED)  # Footer inside panel.


# Formats several ranked skills as a readable comma-separated list.
func _skill_summary(person: Person, jobs: Array[String]) -> String:  # Best or weakest skill text.
	var parts: PackedStringArray = PackedStringArray()  # Collected skill fragments.
	for job_id: String in jobs:  # Walk ranked ids.
		parts.append("%s %d" % [JobCatalog.skill_label(job_id), int(person.skills.get(job_id, 0))])  # Label and proficiency value.
	return ", ".join(parts)  # Readable list.


# Draws one labeled need bar with a live numeric value.
func _draw_need_meter(tx: float, baseline: float, width: float, s: float, label: String, value: float, color: Color) -> void:  # Energy or hunger indicator.
	var row_fs: int = maxi(9, int(round(17.0 * s)))  # Label and numeric text size.
	var bar_x: float = tx + 116.0 * s  # Align bars after label area.
	var bar_width: float = maxf(20.0, width - 116.0 * s - 76.0 * s)  # Leave room for value at right.
	var bar_rect: Rect2 = Rect2(bar_x, baseline - 13.0 * s, bar_width, 13.0 * s)  # Meter track rectangle.
	_text(Vector2(tx, baseline), label, row_fs, Color("e0d2b8"))  # Meter name.
	_box(bar_rect, Color("251f1a"), Color(0.52, 0.43, 0.32, 0.75), 1.0 * s, 4.0 * s)  # Dark rounded meter track.
	var inset: float = 2.0 * s  # Inner bar padding.
	var fill: Rect2 = Rect2(bar_rect.position + Vector2(inset, inset), Vector2(maxf(0.0, (bar_width - inset * 2.0) * clampf(value / 100.0, 0.0, 1.0)), 13.0 * s - inset * 2.0))  # Proportional fill.
	if fill.size.x > 0.0:  # Avoid zero-size draw.
		draw_rect(fill, color, 1)  # Live colored meter fill.
	_text_right(tx + width, baseline, "%d / 100" % int(round(value)), maxi(8, int(round(15.0 * s))), color)  # Numeric value.


# Draws and registers one clickable person assignment button.
func _draw_detail_button(id: String, rect: Rect2, label: String, s: float, enabled: int) -> void:  # Shared button renderer.
	_person_detail_buttons.append({"id": id, "rect": rect})  # Register for click routing.
	var hover: int = int(rect.has_point(_mouse_pos))  # Feedback.
	_box(rect, Color("4a3524") if hover == 1 and enabled == 1 else Color("30251e"), GOLD if hover == 1 and enabled == 1 else Color("8d7452"), 1.4 * s, 7.0 * s)  # Button frame.
	var fs: int = maxi(8, int(round(15.5 * s)))  # Caption size.
	_text_centered(rect, _fit(label, fs, rect.size.x - 8.0 * s), fs, CREAM if enabled == 1 else MUTED)  # Button caption.


# Routes clicks on the open person detail panel to player-controlled job and housing actions.
func _handle_person_detail_click(position: Vector2) -> void:  # Change assignments only from explicit player clicks.
	if _manager.population == null:  # No population.
		return  # Nothing to control.
	var person: Person = _manager.population.get_person(selected_person_id)  # Detail owner.
	if person == null:  # Unknown selection.
		return  # Nothing to control.
	for item: Variant in _person_detail_buttons:  # Find clicked control.
		var button: Dictionary = item as Dictionary  # Button record.
		if not (button["rect"] as Rect2).has_point(position):  # Not this control.
			continue  # Try next.
		var action: String = str(button["id"])  # Button identity.
		if action == "job_prev" or action == "job_next":  # Job cycling.
			var job_choices: Array[String] = [""] # Start with explicit unassigned option.
			job_choices.append_array(JobCatalog.JOB_IDS)  # Append every valid job.
			var next_job: String = _cycle_text(person.job, job_choices, -1 if action == "job_prev" else 1)  # Player clicks choose any job.
			_manager.assign_person_job(person.uid, next_job)  # Apply and persist.
		elif action == "home_prev" or action == "home_next":  # Individual housing cycling.
			var homes: Array[Dictionary] = _housing_cycles()  # Unassigned plus completed houses.
			var current_index: int = 0  # Find current assigned option.
			for index: int in range(homes.size()):  # Locate matching uid.
				if str(homes[index]["uid"]) == person.housing_id:  # Current home.
					current_index = index  # Remember index.
					break  # Found.
			var next_index: int = posmod(current_index + (-1 if action == "home_prev" else 1), homes.size())  # Wrap through options.
			_manager.assign_person_housing(person.uid, str(homes[next_index]["uid"]), 0)  # Assign only this person.
		elif action == "family_prev" or action == "family_next":  # Whole-family housing cycling.
			if person.family_id.is_empty():  # Solo arrival has no family to house together.
				return  # Ignore.
			var home_choices: Array[Dictionary] = _housing_cycles()  # Home options including unassign.
			var family_index: int = 0  # Base on selected member's current home.
			for index: int in range(home_choices.size()):  # Find current option.
				if str(home_choices[index]["uid"]) == person.housing_id:  # Matching current assignment.
					family_index = index  # Remember.
					break  # Found.
			var family_next: int = posmod(family_index + (-1 if action == "family_prev" else 1), home_choices.size())  # Cycle.
			_manager.assign_person_housing(person.uid, str(home_choices[family_next]["uid"]), 1)  # Apply same home to every relative.
		return  # One button action per click.


# Cycles a string among explicit choices in a chosen direction.
func _cycle_text(current: String, choices: Array[String], direction: int) -> String:  # Job and housing finite option wrapper.
	var current_index: int = choices.find(current)  # Current selection or minus one.
	if current_index < 0:  # Unknown current value.
		current_index = 0  # Start at first option.
	return choices[posmod(current_index + direction, choices.size())]  # Next or previous option.


# Returns Unassigned plus every completed residential building option.
func _housing_cycles() -> Array[Dictionary]:  # Player-only home option list.
	var choices: Array[Dictionary] = [{"uid": "", "label": "Unassigned"}]  # Explicit unassign option.
	for option: Dictionary in _manager.get_housing_options():  # Finished houses from construction system.
		choices.append(option)  # Append home.
	return choices  # Return complete cycle.


# Computes the placement hint card and explicit Confirm/Cancel button rectangles.
func _placement_hint_layout(s: float) -> Dictionary:  # Shared geometry for drawing and real HUD clicks.
	var margin: float = 24.0 * s  # Match outer HUD spacing.
	var hint_rect: Rect2 = Rect2(margin, size.y - margin - 184.0 * s, minf(size.x - margin * 2.0, 680.0 * s), 184.0 * s)  # Responsive placement action card.
	var button_height: float = 42.0 * s  # Comfortable action button height.
	var button_gap: float = 10.0 * s  # Gap between confirm and cancel.
	var inner: float = 16.0 * s  # Card horizontal padding.
	var available_width: float = maxf(20.0, hint_rect.size.x - inner * 2.0)  # Width shared by two actions.
	var button_width: float = minf(190.0 * s, (available_width - button_gap) * 0.5)  # Never overflow narrow windows.
	var button_y: float = hint_rect.end.y - 14.0 * s - button_height  # Bottom anchored action row.
	var confirm_rect: Rect2 = Rect2(hint_rect.position.x + inner, button_y, button_width, button_height)  # Left confirm button.
	var cancel_rect: Rect2 = Rect2(confirm_rect.end.x + button_gap, button_y, button_width, button_height)  # Right cancel button.
	return {"hint": hint_rect, "confirm": confirm_rect, "cancel": cancel_rect}  # All explicit placement controls.


# Reports whether the pointer is over a placement action so map preview stays at selected position.
func is_over_placement_control() -> int:  # Prevent pointer travel to Confirm/Cancel from moving preview into UI space.
	if _manager == null or _manager.placement_active == 0:  # Only relevant during active placement.
		return 0  # No placement control state.
	var s: float = clampf(minf(size.x / 1920.0, size.y / 1080.0), 0.30, 4.0)  # Current HUD scale.
	var controls: Dictionary = _placement_hint_layout(s)  # Shared action card geometry.
	if (controls["confirm"] as Rect2).has_point(_mouse_pos) or (controls["cancel"] as Rect2).has_point(_mouse_pos):  # Pointer over explicit action.
		return 1  # Keep preview at last map position for button confirmation.
	return 0  # Pointer belongs to map or another UI region.


# Draws live placement controls, rotation, snapped footprint and validity feedback.
func _draw_placement_hint(layout: Dictionary, s: float) -> void:  # Bottom-left placement HUD.
	var def: BuildingDefinition = _manager.selected_definition  # Current building definition.
	var entry: MenuEntry = _manager.selected_entry  # Current person, food, or unit definition.
	if def == null and entry == null:  # Safety when state transitions.
		return  # Nothing to describe.
	var controls: Dictionary = _placement_hint_layout(s)  # Shared button/card geometry.
	var hint_rect: Rect2 = controls["hint"] as Rect2  # Responsive action card.
	_box(hint_rect, Color(0.08, 0.065, 0.055, 0.94), Color("b29362"), 1.6 * s, 10.0 * s)  # Dark parchment hint background.
	var fs_title: int = maxi(11, int(round(24.0 * s)))  # Selected name font.
	var fs_body: int = maxi(9, int(round(17.0 * s)))  # Controls and validity font.
	var tx: float = hint_rect.position.x + 16.0 * s  # Inner text left.
	var dragging: int = _manager.drag_active  # Integer one while mouse-holding an object.
	var title_line: String = "%s%s  •  %d x %d cells  •  Rotation %d°" % ["Dragging " if dragging == 1 else "", def.display_name, _manager.get_rotated_cells(def, _manager.rotation).x, _manager.get_rotated_cells(def, _manager.rotation).y, _manager.rotation * 90] if def != null else "%s%s  •  %d x %d cells  •  Card placement" % ["Dragging " if dragging == 1 else "", entry.display_name, entry.grid_size.x, entry.grid_size.y]  # Active card title and footprint.
	var controls_line: String = "Release on map: Drop    Right-click / Esc: Cancel    R: Rotate" if dragging == 1 and def != null else "Release on map: Drop    Right-click / Esc: Cancel" if dragging == 1 else "Left-click map: Confirm    Right-click / Esc: Cancel    R: Rotate" if def != null else "Left-click map: Confirm    Right-click / Esc: Cancel"  # Active placement/drag controls.
	var active_cost: Dictionary = def.cost if def != null else entry.cost  # Active placement resource requirement.
	_text(Vector2(tx, hint_rect.position.y + 34.0 * s), _fit(title_line, fs_title, hint_rect.size.x - 32.0 * s), fs_title, CREAM)  # Live card/footprint line.
	_text(Vector2(tx, hint_rect.position.y + 62.0 * s), _fit(controls_line, fs_body, hint_rect.size.x - 32.0 * s), fs_body, Color("e4d3b5"))  # Controls line.
	var state_color: Color = GREEN if _manager.preview_valid == 1 else RED  # Green valid or red invalid.
	var state_text: String = ("VALID — release to drop" if dragging == 1 else "VALID — ready to confirm placement") if _manager.preview_valid == 1 else "INVALID — %s" % _manager.preview_reason  # Explain validity reason.
	_text(Vector2(tx, hint_rect.position.y + 92.0 * s), _fit(state_text, fs_body, hint_rect.size.x - 32.0 * s), fs_body, state_color)  # Validity line.
	var cost_fs: int = maxi(8, int(round(15.0 * s)))  # Reminder caption.
	var cost_line: String = "Moving existing object — no resource cost" if dragging == 1 and _manager.drag_mode.begins_with("move_") else "Cost: %s" % _cost_text(active_cost)  # Relocation is free; new cards show price.
	_text(Vector2(tx, hint_rect.position.y + 118.0 * s), _fit(cost_line, cost_fs, hint_rect.size.x - 32.0 * s), cost_fs, GOLD)  # Show price or relocation status.
	var confirm_rect: Rect2 = controls["confirm"] as Rect2  # Explicit confirm hit rectangle.
	var cancel_rect: Rect2 = controls["cancel"] as Rect2  # Explicit cancel hit rectangle.
	var button_fs: int = maxi(9, int(round(16.0 * s)))  # Action caption size.
	var confirm_valid: int = _manager.preview_valid  # Confirm styling reflects live validity; click still revalidates.
	var confirm_hover: int = int(confirm_rect.has_point(_mouse_pos))  # Confirm hover feedback.
	var cancel_hover: int = int(cancel_rect.has_point(_mouse_pos))  # Cancel hover feedback.
	if dragging == 1:  # Active mouse hold uses the same footer row for drop instructions instead of click buttons.
		var drag_bar: Rect2 = Rect2(confirm_rect.position, Vector2(hint_rect.end.x - 16.0 * s - confirm_rect.position.x, confirm_rect.size.y))  # Full-width drag guidance row.
		_box(drag_bar, Color("3a2b21"), Color("927654"), 1.4 * s, 7.0 * s)  # Neutral brown drag instruction bar.
		_text_centered(drag_bar, _fit("HOLD & DRAG  •  RELEASE ON VALID MAP TO DROP  •  RIGHT-CLICK / ESC TO CANCEL", button_fs, drag_bar.size.x - 16.0 * s), button_fs, CREAM)  # Clear drag release/cancel guidance.
	else:  # Existing click placement retains explicit action buttons.
		var confirm_fill: Color = (Color("3d7049") if confirm_hover == 1 else Color("2f5a3a")) if confirm_valid == 1 else (Color("5a3a30") if confirm_hover == 1 else Color("3e2b25"))  # Valid green or unavailable muted action.
		_box(confirm_rect, confirm_fill, (GREEN if confirm_valid == 1 else RED), 1.6 * s, 7.0 * s)  # Confirm action frame.
		_text_centered(confirm_rect, _fit("CONFIRM  [LMB]", button_fs, confirm_rect.size.x - 12.0 * s), button_fs, CREAM if confirm_valid == 1 else Color("d7b4a9"))  # Confirm caption explains left-click shortcut.
		_box(cancel_rect, Color("603d32") if cancel_hover == 1 else Color("452f27"), Color("d09179"), 1.6 * s, 7.0 * s)  # Cancel action frame.
		_text_centered(cancel_rect, _fit("CANCEL  [RMB / ESC]", button_fs, cancel_rect.size.x - 12.0 * s), button_fs, CREAM)  # Cancel caption explains both shortcuts.


# Draws a small bottom-left feedback toast when not in placement mode.
func _draw_status_toast(layout: Dictionary, s: float) -> void:  # Show lock/cost/success message without menu.
	var fs: int = maxi(9, int(round(19.0 * s)))  # Toast font size.
	var margin: float = 24.0 * s  # Outer spacing.
	var toast_width: float = minf(size.x - margin * 2.0, 620.0 * s)  # Responsive width.
	var rect: Rect2 = Rect2(margin, size.y - margin - 56.0 * s, toast_width, 56.0 * s)  # Bottom-left toast rectangle.
	_box(rect, Color(0.08, 0.065, 0.055, 0.93), Color("b29362"), 1.4 * s, 9.0 * s)  # Toast background.
	_text(Vector2(rect.position.x + 16.0 * s, rect.position.y + 35.0 * s), _fit(_manager.status_message, fs, toast_width - 32.0 * s), fs, CREAM)  # Status message.


# Draws a rounded styled rectangle using a temporary StyleBoxFlat.
func _box(rect: Rect2, fill: Color, border: Color, border_width: float, radius: float) -> void:  # Shared UI panel painter.
	var box: StyleBoxFlat = StyleBoxFlat.new()  # Create simple configurable 2D style resource.
	box.bg_color = fill  # Fill colour.
	box.border_color = border  # Outline colour.
	box.set_border_width_all(maxi(1, int(round(border_width))))  # Uniform crisp border.
	box.set_corner_radius_all(maxi(1, int(round(radius))))  # Rounded card corners.
	draw_style_box(box, rect)  # Paint the rectangle.


# Draws left-aligned or clipped single-line text.
func _text(position: Vector2, text: String, font_size: int, color: Color) -> void:  # Shared text helper.
	draw_string(FONT, position, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)  # Draw ASCII and Unicode text with fallback font.


# Draws text aligned to the right edge of a baseline anchor.
func _text_right(right_x: float, baseline_y: float, text: String, font_size: int, color: Color) -> void:  # Right-aligned status helper.
	var text_width: float = FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x  # Measure exact rendered width.
	draw_string(FONT, Vector2(right_x - text_width, baseline_y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)  # Draw right-aligned text.


# Draws horizontally and vertically centered text inside a rectangle.
func _text_centered(rect: Rect2, text: String, font_size: int, color: Color) -> void:  # Center captions on buttons and tabs.
	var text_size: Vector2 = FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)  # Measure caption dimensions.
	var position: Vector2 = Vector2(rect.position.x + (rect.size.x - text_size.x) * 0.5, rect.position.y + (rect.size.y + text_size.y * 0.68) * 0.5)  # Center baseline accounting for ascent/descent.
	draw_string(FONT, position, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)  # Draw centered caption.


# Shortens text with an ellipsis when it exceeds available width.
func _fit(text: String, font_size: int, max_width: float) -> String:  # Keep text inside card and panel bounds.
	if FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width:  # Return unchanged when it fits.
		return text  # No truncation needed.
	var trimmed: String = text  # Working copy growing shorter.
	while trimmed.length() > 3 and FONT.get_string_size(trimmed + "...", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_width:  # Trim until ellipsis fits.
		trimmed = trimmed.left(trimmed.length() - 1)  # Remove final character.
	return trimmed.strip_edges() + "..."  # Return compact display text.


# Wraps a description into at most max_lines lines that fit a width.
func _wrap_lines(text: String, font_size: int, max_width: float, max_lines: int) -> PackedStringArray:  # Word-wrap card descriptions.
	var lines: PackedStringArray = PackedStringArray()  # Result line buffer.
	var current_line: String = ""  # Line being accumulated.
	for word: String in text.split(" ", 0):  # Walk words in order.
		var candidate: String = word if current_line.is_empty() else current_line + " " + word  # Candidate next line.
		if FONT.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width:  # Accept while within card width.
			current_line = candidate  # Keep extended line.
		else:  # Start a new line at this word.
			if not current_line.is_empty():  # Flush existing line.
				lines.append(current_line)  # Store completed line.
			current_line = word  # Begin next line.
		if lines.size() >= max_lines:  # Stop once line budget is full.
			break  # Avoid drawing extra lines.
	if not current_line.is_empty() and lines.size() < max_lines:  # Flush final line.
		lines.append(current_line)  # Store last line.
	if lines.size() == max_lines:  # Clamp final visible line.
		lines[max_lines - 1] = _fit(lines[max_lines - 1], font_size, max_width)  # Add ellipsis only when needed; also handles long last line.
	return lines  # Return wrapped lines.


# Formats a cost dictionary as a readable resource sentence fragment.
func _cost_text(cost: Dictionary) -> String:  # Human-readable construction cost.
	var parts: PackedStringArray = PackedStringArray()  # Collected resource fragments.
	for resource_name: String in BankState.RESOURCE_ORDER:  # Keep stable readable order.
		if cost.has(resource_name):  # Include only required resources.
			parts.append("%d %s" % [int(cost[resource_name]), resource_name])  # Format amount and name.
	return ", ".join(parts)  # Return comma-separated cost string.


# Formats missing resource amounts for unavailable card feedback.
func _missing_text(missing: Dictionary) -> String:  # Short explanation of what the player lacks.
	var parts: PackedStringArray = PackedStringArray()  # Missing resource fragments.
	for resource_name: String in BankState.RESOURCE_ORDER:  # Stable order.
		if missing.has(resource_name):  # Include each shortfall.
			parts.append("Need %d %s" % [int(missing[resource_name]), resource_name])  # Format missing amount.
	return ", ".join(parts) if parts.size() <= 1 else "Need " + _cost_text(missing)  # Compact shortfall.


# Returns the display title for the currently selected separate menu.
func _menu_title() -> String:  # Header labels distinguish the navigation destinations.
	if active_menu == "resources":  # Treasury and material stores remain a separate menu.
		return "RESOURCES"  # Resources title.
	if active_menu == "people":  # Separate resident roster menu.
		return "PEOPLE"  # People title.
	if active_menu == "search":  # Unified all-card browser.
		return "CARD SEARCH"  # Search title.
	return "BUILDINGS"  # Buildings-only menu title.


# Returns the footer guidance for the currently selected menu.
func _menu_hint() -> String:  # Helpful navigation instruction without affecting game state.
	if active_menu == "resources":  # Resource inspection guidance.
		return "Inspect each stored resource and treasury balance."  # Explain resource cards.
	if active_menu == "people":  # Population roster guidance.
		return "New people arrive over time. Click a person card to inspect and assign work or housing."  # Explain person cards.
	if active_menu == "search":  # Unified search guidance.
		return "Type a card name and choose a category; both filters combine instantly."  # Explain single combined search.
	return "Select an available building card to place it on the map."  # Buildings-only placement guidance.


# Reads a live stock quantity for an entry or returns minus one when status-only.
func _entry_quantity(info: MenuEntry) -> int:  # Bind informational cards to current bank values.
	if info.quantity_key.is_empty():  # Status-only card has no numeric quantity.
		return -1  # Distinguish static status from a zero stock value.
	return int(_manager.bank.resources.get(info.quantity_key, 0))  # Read current settlement balance.


# Formats the footer status for a food, person or resource card.
func _entry_status(info: MenuEntry) -> String:  # Readable live stock or authored status text.
	if not info.quantity_key.is_empty():  # Dynamic resource quantity.
		return "%s: %d" % [info.quantity_label, _entry_quantity(info)]  # Show current balance with wording.
	return info.status_text if not info.status_text.is_empty() else "No details"  # Show authored status for people and future foods.


# Builds the inspection feedback shown after clicking an individual entry card.
func _entry_detail(info: MenuEntry) -> String:  # Include live quantity in selected-card feedback.
	if info.quantity_key.is_empty():  # Static detail is already complete.
		return info.detail  # Return authored explanation.
	return "%s %s: %d." % [info.detail, info.quantity_label, _entry_quantity(info)]  # Append current stock to description.
