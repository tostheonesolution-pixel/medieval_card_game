extends RefCounted  # Top-down individual map cards for placed buildings, people, food and units.
class_name WorldEntityArt  # Global class name for world-space entity card drawing.


# Fits text inside one small world-card label using ellipsis.
static func _fit(font: Font, text: String, font_size: int, width: float, opacity: float) -> String:  # Truncate label without overflowing card frame.
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:  # Fits unchanged.
		return text  # Keep full label.
	var working: String = text  # Trim working copy.
	while working.length() > 2 and font.get_string_size(working + "...", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:  # Remove characters until ellipsis fits.
		working = working.left(working.length() - 1)  # Drop final character.
	return working.strip_edges() + "..."  # Return compact label.


# Draws parchment card backing, rounded frame and shadow for one placed map entity.
static func _backing(canvas: CanvasItem, center: Vector2, footprint: Vector2, opacity: float) -> Rect2:  # Shared world-card body.
	var inset: Vector2 = footprint * 0.045  # Keep a visible gap inside occupied grid footprint.
	var rect: Rect2 = Rect2(center - footprint * 0.5 + inset, footprint - inset * 2.0)  # Card rectangle centered in footprint.
	var k: float = minf(footprint.x, footprint.y)  # Footprint scale unit.
	canvas.draw_rect(Rect2(rect.position + Vector2(k * 0.045, k * 0.07), rect.size), Color(0.03, 0.025, 0.02, 0.30 * opacity))  # Subtle drop shadow.
	var box: StyleBoxFlat = StyleBoxFlat.new()  # Rounded parchment backing.
	box.bg_color = Color(0.84, 0.74, 0.57, opacity)  # Warm parchment fill.
	box.border_color = Color(0.25, 0.17, 0.11, opacity)  # Dark ink border.
	box.set_border_width_all(maxi(1, int(round(k * 0.042))))  # Thin but zoom-readable outline.
	box.set_corner_radius_all(maxi(1, int(round(k * 0.11))))  # Rounded individual card corners.
	canvas.draw_style_box(box, rect)  # Paint card backing.
	var pad: float = k * 0.075  # Inner card padding.
	var art_rect: Rect2 = Rect2(rect.position + Vector2(pad, pad), Vector2(rect.size.x - pad * 2.0, rect.size.y * 0.56))  # Dark inset illustration area.
	canvas.draw_rect(art_rect, Color(0.075, 0.12, 0.105, 0.97 * opacity))  # Deep green-black art window.
	return rect  # Return outer card rectangle for labels.


# Draws the small name strip at the bottom of a world card.
static func _label(canvas: CanvasItem, rect: Rect2, text: String, opacity: float) -> void:  # Add the entity's name on its own card.
	var font: Font = ThemeDB.fallback_font  # Built-in font for world card labels.
	var k: float = minf(rect.size.x, rect.size.y)  # Card scale unit.
	var font_size: int = maxi(6, int(round(k * 0.125)))  # Fit label beneath illustration.
	var fitted: String = _fit(font, text, font_size, rect.size.x - k * 0.12, opacity)  # Truncate when needed.
	var text_size: Vector2 = font.get_string_size(fitted, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)  # Measure fitted text.
	var baseline: Vector2 = Vector2(rect.position.x + (rect.size.x - text_size.x) * 0.5, rect.position.y + rect.size.y - k * 0.105)  # Center label in parchment strip.
	canvas.draw_string(font, baseline, fitted, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.16, 0.11, 0.075, opacity))  # Dark ink text.


# Draws one placed or preview building as an individual miniature card on the map.
static func draw_building_card(canvas: CanvasItem, center: Vector2, footprint: Vector2, definition: BuildingDefinition, rotation: int, opacity: float) -> void:  # Procedural building art framed inside its own card.
	var rect: Rect2 = _backing(canvas, center, footprint, opacity)  # Card backing.
	var k: float = minf(footprint.x, footprint.y)  # Art scale relative to footprint.
	var art_window: Rect2 = Rect2(rect.position + Vector2(k * 0.075, k * 0.075), Vector2(rect.size.x - k * 0.15, rect.size.y * 0.56))  # Inset icon window.
	var base_size: Vector2 = Vector2(definition.size) * BuildingCatalog.GRID_SIZE  # Native building footprint dimensions.
	var turned_size: Vector2 = Vector2(base_size.y, base_size.x) if rotation % 2 == 1 else base_size  # Thumbnail bounds after quarter-turn rotation.
	var fit: float = minf((art_window.size.x - k * 0.08) / turned_size.x, (art_window.size.y - k * 0.06) / turned_size.y)  # Fit rotated top-down building inside window.
	BuildingArt.draw_building(canvas, art_window.get_center(), base_size * fit, definition.style, rotation, opacity, definition.roof_color, definition.wall_color)  # Building illustration inside card.
	_label(canvas, rect, definition.display_name, opacity)  # Individual building name on card strip.


# Draws one placed or preview person, food supply, or unit as an individual map card.
static func draw_entry_card(canvas: CanvasItem, center: Vector2, footprint: Vector2, info: MenuEntry, opacity: float) -> void:  # Non-building entity card.
	var rect: Rect2 = _backing(canvas, center, footprint, opacity)  # Card backing.
	var k: float = minf(footprint.x, footprint.y)  # Card scale unit.
	var art_window: Rect2 = Rect2(rect.position + Vector2(k * 0.075, k * 0.075), Vector2(rect.size.x - k * 0.15, rect.size.y * 0.56))  # Inset illustration area.
	MenuArt.draw_icon(canvas, art_window.get_center(), k * 0.39, info.icon, info.tint, opacity)  # Person, food, or unit icon inside card.
	_label(canvas, rect, info.display_name, opacity)  # Individual name on parchment strip.
