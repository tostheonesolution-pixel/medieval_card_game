extends Control  # Custom-drawn responsive building cards, category browser, resource bar and placement hints.
class_name BuildingHud  # Global class name for the construction interface.

const CATEGORIES: Array[String] = BuildingCatalog.CATEGORIES  # Ordered category names shared with the catalog.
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

var menu_open: int = 0  # Integer one when the building menu panel is visible.
var selected_category: int = 0  # Active category tab index.
var scroll_row: int = 0  # First visible card row for future library expansion.
var _manager: ConstructionManager = null  # Owning construction state controller.
var _mouse_pos: Vector2 = Vector2.ZERO  # Latest viewport-space mouse location for hover feedback.


# Stores the manager pointer and keeps the HUD transparent to map input when closed.
func configure(manager: ConstructionManager) -> void:  # Connect UI to catalog, bank and placement state.
	_manager = manager  # Keep the construction controller reference.
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # Let map input reach placement when HUD is not interactive.
	set_process_input(1)  # Receive global keyboard and mouse events for menu interaction.
	queue_redraw()  # Draw the initial resource bar and button.


# Requests a redraw after construction state, resources or preview validity changes.
func refresh() -> void:  # Called by manager after state mutations.
	queue_redraw()  # Schedule the custom interface to repaint.


# Opens or closes the building card menu.
func toggle_menu() -> void:  # Toggle panel visibility from button or B key.
	if menu_open == 0 and _manager != null and _manager.placement_active == 1:  # Opening the library abandons any old map preview.
		_manager.cancel_placement()  # Keep map placement inactive while browsing cards.
	menu_open = 1 - menu_open  # Switch integer menu state.
	scroll_row = 0  # Start each opening at the first row.
	_mouse_pos = get_viewport().get_mouse_position()  # Refresh hover coordinates.
	queue_redraw()  # Repaint the changed menu.


# Closes the menu without changing an active map placement.
func close_menu() -> void:  # Collapse the card browser.
	menu_open = 0  # Mark the panel closed.
	queue_redraw()  # Repaint HUD without panel.


# Handles menu opening, category tabs, card browsing, scrolling and selection.
func _input(event: InputEvent) -> void:  # Consume UI interactions before map placement receives them.
	if _manager == null:  # Ignore input before configuration.
		return  # No HUD to operate.
	if event is InputEventMouseMotion:  # Track hover for buttons and available cards.
		_mouse_pos = (event as InputEventMouseMotion).position  # Store viewport-space hover point.
		if menu_open == 1:  # Repaint highlights only while interactive.
			queue_redraw()  # Refresh hover styling.
		return  # Motion is never consumed.
	if event is InputEventKey and event.pressed and not event.echo:  # Keyboard shortcuts.
		var key: InputEventKey = event as InputEventKey  # Typed key event.
		if key.keycode == KEY_B:  # B toggles the building menu.
			toggle_menu()  # Open or close the card panel.
			get_viewport().set_input_as_handled()  # Consume toggle key.
		elif key.keycode == KEY_ESCAPE:  # Escape closes menu first, otherwise cancels placement.
			if menu_open == 1:  # Close the overlay first.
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
	if menu_open == 1 and (button.button_index == MOUSE_BUTTON_WHEEL_UP or button.button_index == MOUSE_BUTTON_WHEEL_DOWN) and button.pressed:  # Scroll card rows.
		scroll_row += -1 if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1  # Move one card row per notch.
		_layout()  # Clamp scroll position to available rows.
		get_viewport().set_input_as_handled()  # Do not zoom camera while browsing menu.
		queue_redraw()  # Repaint scrolled cards.
		return  # Wheel consumed.
	if not button.pressed:  # Only pressed clicks trigger actions.
		return  # Release events ignored.
	if button.button_index == MOUSE_BUTTON_LEFT and (layout["toggle"] as Rect2).has_point(button.position):  # Toggle button always clickable.
		toggle_menu()  # Open or close panel.
		get_viewport().set_input_as_handled()  # Consume click.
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
	if not (layout["panel"] as Rect2).has_point(button.position):  # Clicking outside the panel dismisses it.
		close_menu()  # Close overlay.
		return  # Done.
	for tab_index: int in range(CATEGORIES.size()):  # Test the six category tabs.
		var tab_rect: Rect2 = (layout["tabs"] as Array)[tab_index]  # Retrieve tab rectangle.
		if tab_rect.has_point(button.position):  # Tab clicked.
			selected_category = tab_index  # Switch active category.
			scroll_row = 0  # Reset browsing scroll.
			queue_redraw()  # Repaint cards for selected category.
			return  # Done.
	var cards: Array = layout["cards"] as Array  # Visible card hit rectangles.
	for entry: Variant in cards:  # Find clicked card.
		var card: Dictionary = entry as Dictionary  # Card layout dictionary.
		if (card["rect"] as Rect2).has_point(button.position):  # Cursor inside this card.
			var definition: BuildingDefinition = card["definition"] as BuildingDefinition  # Retrieve card building definition.
			var chosen: int = _manager.select_building(definition.id)  # Attempt selection with unlock/afford checks.
			if chosen == 1:  # Valid selection enters placement mode.
				close_menu()  # Collapse menu to expose map for placement.
			else:  # Unavailable click shows manager feedback.
				queue_redraw()  # Refresh message.
			return  # Done.


# Computes responsive rectangles and the visible card slice from the current viewport.
func _layout() -> Dictionary:  # Shared layout calculation for drawing and hit testing.
	if size.x <= 0.0 or size.y <= 0.0:  # Guard during initial layout.
		return {"scale": 0.3, "toggle": Rect2(), "panel": Rect2(), "content": Rect2(), "tabs": [], "cards": []}  # Empty safe layout.
	var s: float = clampf(minf(size.x / 1200.0, size.y / 760.0), 0.30, 4.0)  # Enlarge interface within the compact card content window while remaining responsive.
	var margin: float = 24.0 * s  # Outer safe spacing.
	var toggle: Rect2 = Rect2(margin, margin, 238.0 * s, 54.0 * s)  # Always-visible Buildings toggle button.
	var panel_width: float = minf(size.x - margin * 2.0, 1010.0 * s)  # Card panel width capped by viewport.
	if size.x < 760.0 * s:  # Narrow windows use nearly full width.
		panel_width = size.x - margin * 2.0  # Expand panel across available width.
	var panel_x: float = size.x - margin - panel_width  # Anchor panel to the right edge.
	var panel_y: float = margin if toggle.end.x + margin <= panel_x else toggle.end.y + margin * 0.7  # Move panel below toggle when horizontal space is tight.
	var panel: Rect2 = Rect2(panel_x, panel_y, panel_width, maxf(60.0 * s, size.y - panel_y - margin))  # Responsive panel rectangle.
	var header_height: float = 62.0 * s  # Title/header strip height.
	var tabs_height: float = 86.0 * s  # Two rows of three category tabs.
	var footer_height: float = 34.0 * s  # Status feedback strip.
	var inner: float = 16.0 * s  # Panel horizontal padding.
	var tab_gap: float = 6.0 * s  # Gap between category buttons.
	var tab_width: float = (panel_width - inner * 2.0 - tab_gap * 2.0) / 3.0  # Width of each of three tab columns.
	var tab_height: float = (tabs_height - tab_gap) * 0.5  # Height of each of two tab rows.
	var tabs: Array[Rect2] = []  # Six tab rectangles in category order.
	for tab_index: int in range(6):  # Build two rows of three tabs.
		var col: int = tab_index % 3  # Column index.
		var row: int = int(tab_index / 3)  # Row index.
		tabs.append(Rect2(panel_x + inner + float(col) * (tab_width + tab_gap), panel_y + header_height + float(row) * (tab_height + tab_gap), tab_width, tab_height))  # Store tab rectangle.
	var content: Rect2 = Rect2(panel_x + inner, panel_y + header_height + tabs_height + 8.0 * s, panel_width - inner * 2.0, maxf(1.0, panel_height_for(panel) - header_height - tabs_height - footer_height - 12.0 * s))  # Scrollable card viewport inside panel.
	var columns: int = 2 if content.size.x >= 520.0 * s else 1  # Two columns when width permits, otherwise one.
	var gap: float = 12.0 * s  # Gap between card columns and rows.
	var card_width: float = (content.size.x - gap * float(columns - 1)) / float(columns)  # Responsive card width.
	var card_height: float = CARD_HEIGHT * s  # Scaled card height.
	var row_stride: float = card_height + gap  # Vertical row pitch.
	var visible_rows: int = maxi(1, int(floor((content.size.y + gap) / row_stride)))  # Complete rows fitting in content viewport.
	var definitions: Array[BuildingDefinition] = _manager.catalog.get_for_category(CATEGORIES[selected_category])  # Category data from catalog, not UI.
	var total_rows: int = int(ceil(float(definitions.size()) / float(columns)))  # Number of card rows in category.
	var max_scroll: int = maxi(0, total_rows - visible_rows)  # Highest legal first visible row.
	scroll_row = clampi(scroll_row, 0, max_scroll)  # Clamp browsing offset.
	var cards: Array[Dictionary] = []  # Visible card rectangles with definitions.
	for card_index: int in range(scroll_row * columns, definitions.size()):  # Walk cards from first visible row.
		var relative_index: int = card_index - scroll_row * columns  # Position within visible slice.
		var col: int = relative_index % columns  # Card column.
		var row: int = int(relative_index / columns)  # Card relative row.
		if row >= visible_rows:  # Stop at bottom of content viewport.
			break  # Remaining cards accessed through scrolling.
		var rect: Rect2 = Rect2(content.position.x + float(col) * (card_width + gap), content.position.y + float(row) * row_stride, card_width, card_height)  # Card rectangle.
		cards.append({"rect": rect, "definition": definitions[card_index]})  # Pair layout and data.
	return {"scale": s, "toggle": toggle, "panel": panel, "content": content, "tabs": tabs, "cards": cards, "columns": columns, "row_height": card_height}  # Return complete layout description.


# Helper returning current panel height for content calculation.
func panel_height_for(panel: Rect2) -> float:  # Keep layout expression readable.
	return panel.size.y  # Panel already includes responsive height.


# Draws HUD, optional card menu, placement hints and status feedback.
func _draw() -> void:  # Custom canvas paint callback.
	if _manager == null or _manager.catalog == null:  # Wait for configured manager.
		return  # Nothing to draw yet.
	var layout: Dictionary = _layout()  # Compute shared responsive layout.
	var s: float = float(layout["scale"])  # UI scale factor.
	_draw_top_bar(layout, s)  # Always-visible resource bar and Buildings toggle.
	if menu_open == 1:  # Draw card browser over the map.
		_draw_menu(layout, s)  # Building categories and cards.
	elif _manager.placement_active == 1:  # Draw placement instructions.
		_draw_placement_hint(layout, s)  # Controls and live validity.
	elif not _manager.status_message.is_empty():  # Draw transient construction or lock message.
		_draw_status_toast(layout, s)  # Bottom-left status message.


# Draws the menu toggle and current resource bank balances.
func _draw_top_bar(layout: Dictionary, s: float) -> void:  # Persistent top HUD.
	var toggle: Rect2 = layout["toggle"] as Rect2  # Buildings button rectangle.
	var hovered: int = int(toggle.has_point(_mouse_pos))  # Hover feedback integer.
	_box(toggle, Color("4a3524") if hovered == 0 else Color("60462d"), GOLD if hovered == 1 or menu_open == 1 else Color("b39767"), 2.0 * s, 11.0 * s)  # Styled menu button.
	_text_centered(toggle, "Buildings  [B]", int(round(24.0 * s)), CREAM)  # Button caption.
	var fs: int = maxi(10, int(round(19.0 * s)))  # Resource font size.
	var x: float = toggle.end.x + 12.0 * s  # Start resource pills after button.
	for resource_name: String in BankState.RESOURCE_ORDER:  # Draw every bank resource.
		var value: int = int(_manager.bank.resources.get(resource_name, 0))  # Current balance.
		var label: String = "%s %d" % [resource_name.capitalize(), value]  # Readable resource label.
		var text_width: float = FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x  # Measure label for pill width.
		var pill_width: float = text_width + 34.0 * s  # Room for coloured coin dot.
		var pill: Rect2 = Rect2(x, toggle.position.y + 5.0 * s, pill_width, toggle.size.y - 10.0 * s)  # Resource pill rectangle.
		if pill.end.x > size.x - 8.0 * s:  # Hide pills that would overflow ultra-narrow viewports.
			break  # Remaining resources still represented in cards.
		_box(pill, Color(0.09, 0.075, 0.065, 0.88), Color(0.45, 0.36, 0.25, 0.72), 1.2 * s, 9.0 * s)  # Dark resource pill.
		draw_circle(Vector2(pill.position.x + 13.0 * s, pill.position.y + pill.size.y * 0.5), maxf(2.0, 5.5 * s), RESOURCE_COLORS[resource_name] as Color)  # Coloured resource dot.
		_text(Vector2(pill.position.x + 23.0 * s, pill.position.y + pill.size.y * 0.5 + float(fs) * 0.36), label, fs, CREAM)  # Balance text.
		x += pill_width + 8.0 * s  # Advance to next resource pill.


# Draws the right-side card browser panel with category tabs and visible cards.
func _draw_menu(layout: Dictionary, s: float) -> void:  # Custom drawn card menu.
	var panel: Rect2 = layout["panel"] as Rect2  # Panel outer rectangle.
	_box(panel, Color(0.090, 0.071, 0.058, 0.982), Color("b29362"), 2.0 * s, 14.0 * s)  # Parchment-dark panel body.
	var title_fs: int = maxi(12, int(round(30.0 * s)))  # Header font size.
	var inner: float = 16.0 * s  # Panel padding.
	_text(Vector2(panel.position.x + inner + 6.0 * s, panel.position.y + 39.0 * s), "BUILDING CARDS", title_fs, CREAM)  # Menu title.
	var hint_fs: int = maxi(9, int(round(15.0 * s)))  # Small header hint font.
	_text_right(panel.position.x + panel.size.x - inner - 6.0 * s, panel.position.y + 37.0 * s, "B / Esc to close", hint_fs, MUTED)  # Close shortcut.
	var tabs: Array[Rect2] = layout["tabs"] as Array[Rect2]  # Category tab rectangles.
	var tab_fs: int = maxi(9, int(round(18.0 * s)))  # Tab text size.
	for tab_index: int in range(CATEGORIES.size()):  # Draw each category tab.
		var tab: Rect2 = tabs[tab_index]  # Current tab rectangle.
		var active: int = int(tab_index == selected_category)  # Selected integer state.
		var hover: int = int(tab.has_point(_mouse_pos))  # Hover integer state.
		var fill: Color = Color("76552b") if active == 1 else (Color("423328") if hover == 1 else Color("30251e"))  # Active/hover/default fills.
		_box(tab, fill, GOLD if active == 1 else Color("745f48"), (1.8 if active == 1 else 1.0) * s, 7.0 * s)  # Category button frame.
		_text_centered(tab, CATEGORIES[tab_index], tab_fs, CREAM if active == 1 else Color("d4c4aa"))  # Category caption.
	var cards: Array[Dictionary] = layout["cards"] as Array[Dictionary]  # Visible card entries.
	for entry: Dictionary in cards:  # Draw every visible card.
		_draw_card(entry, s)  # One individual building card.
	var footer_y: float = panel.end.y - 14.0 * s  # Status line inside panel bottom.
	if not _manager.status_message.is_empty():  # Feedback for locked/unaffordable clicks or save issues.
		_text(Vector2(panel.position.x + inner + 4.0 * s, footer_y), _fit(_manager.status_message, maxi(8, int(round(15.0 * s))), panel.size.x - inner * 2.0), maxi(8, int(round(15.0 * s))), GOLD)  # Show latest message.
	elif (layout["content"] as Rect2).end.y + float(layout["row_height"]) < panel.end.y - 34.0 * s:  # Hint about wheel browsing when room remains.
		_text(Vector2(panel.position.x + inner + 4.0 * s, footer_y), "Select an available card to place it on the map.", maxi(8, int(round(15.0 * s))), MUTED)  # Friendly instruction.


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


# Draws live placement controls, rotation, snapped footprint and validity feedback.
func _draw_placement_hint(layout: Dictionary, s: float) -> void:  # Bottom-left placement HUD.
	var def: BuildingDefinition = _manager.selected_definition  # Current building definition.
	if def == null:  # Safety when state transitions.
		return  # Nothing to describe.
	var margin: float = 24.0 * s  # Match outer HUD spacing.
	var hint_rect: Rect2 = Rect2(margin, size.y - margin - 136.0 * s, minf(size.x - margin * 2.0, 640.0 * s), 136.0 * s)  # Responsive instruction card.
	_box(hint_rect, Color(0.08, 0.065, 0.055, 0.94), Color("b29362"), 1.6 * s, 10.0 * s)  # Dark parchment hint background.
	var fs_title: int = maxi(11, int(round(24.0 * s)))  # Selected name font.
	var fs_body: int = maxi(9, int(round(17.0 * s)))  # Controls and validity font.
	var tx: float = hint_rect.position.x + 16.0 * s  # Inner text left.
	_text(Vector2(tx, hint_rect.position.y + 34.0 * s), "%s  •  %d x %d cells  •  Rotation %d°" % [def.display_name, _manager.get_rotated_cells(def, _manager.rotation).x, _manager.get_rotated_cells(def, _manager.rotation).y, _manager.rotation * 90], fs_title, CREAM)  # Live building/footprint/rotation line.
	_text(Vector2(tx, hint_rect.position.y + 64.0 * s), "Left-click: Build    Right-click: Cancel    R: Rotate", fs_body, Color("e4d3b5"))  # Controls line.
	var state_color: Color = GREEN if _manager.preview_valid == 1 else RED  # Green valid or red invalid.
	var state_text: String = "VALID PLACEMENT — click to build" if _manager.preview_valid == 1 else "INVALID — %s" % _manager.preview_reason  # Explain validity reason.
	_text(Vector2(tx, hint_rect.position.y + 92.0 * s), _fit(state_text, fs_body, hint_rect.size.x - 32.0 * s), fs_body, state_color)  # Validity line.
	_text(Vector2(tx, hint_rect.position.y + 118.0 * s), "Cost: %s" % _cost_text(def.cost), maxi(8, int(round(15.0 * s))), GOLD)  # Remind cost until placement succeeds.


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
