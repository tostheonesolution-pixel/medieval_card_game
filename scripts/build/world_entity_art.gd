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


# Returns the readable construction stage for a normalized progress value.
static func get_stage_name(progress: float) -> String:  # Stage labels for HUD hover details and tests.
	if progress >= 1.0:  # Fully complete building.
		return "Complete"  # No construction effects remain.
	if progress < 0.25:  # First quarter.
		return "Foundation"  # Surveying and laying stone footings.
	if progress < 0.55:  # Second stage.
		return "Raising timber"  # Wall frames rise from the foundation.
	if progress < 0.82:  # Third stage.
		return "Roof and walls"  # Building takes shape beneath scaffolding.
	return "Finishing"  # Final details and scaffold removal.


# Draws partial construction forms appropriate to one progress stage inside the card's art window.
static func _draw_stage_art(canvas: CanvasItem, art_window: Rect2, base_size: Vector2, turned_size: Vector2, fit: float, definition: BuildingDefinition, rotation: int, progress: float, opacity: float) -> void:  # Two-dimensional staged construction illustration.
	var k: float = minf(art_window.size.x, art_window.size.y)  # Stage-detail unit.
	var cx: float = art_window.get_center().x  # Horizontal centre of building site.
	var floor_y: float = art_window.end.y - k * 0.105  # Ground line above progress bar.
	var foundation_width: float = art_window.size.x * 0.62  # Footing spans most of window width.
	var foundation_height: float = art_window.size.y * 0.16  # Stone footing thickness.
	var foundation_rect: Rect2 = Rect2(cx - foundation_width * 0.5, floor_y - foundation_height, foundation_width, foundation_height)  # Site footing rectangle.
	var foundation_fraction: float = clampf(progress / 0.25, 0.15, 1.0)  # First stage fills footings with stones.
	canvas.draw_rect(Rect2(cx - foundation_width * 0.58, floor_y - k * 0.02, foundation_width * 1.16, k * 0.105), Color(0.30, 0.23, 0.15, opacity * 0.95))  # Excavated earth bed.
	canvas.draw_rect(foundation_rect, Color(0.32, 0.28, 0.23, opacity))  # Dark mortar bed.
	var block_count: int = maxi(1, int(ceil(6.0 * foundation_fraction)))  # Stones appear gradually along foundation.
	var block_width: float = foundation_width / 6.0  # One masonry block width.
	for block_index: int in range(block_count):  # Draw each laid footing stone.
		var block_rect: Rect2 = Rect2(foundation_rect.position.x + float(block_index) * block_width + k * 0.012, foundation_rect.position.y + k * 0.018, block_width - k * 0.024, foundation_height - k * 0.036)  # Individual stone block.
		canvas.draw_rect(block_rect, Color(0.61, 0.59, 0.54, opacity * 0.98))  # Light grey dressed stone.
		canvas.draw_rect(Rect2(block_rect.position, Vector2(block_rect.size.x, block_rect.size.y * 0.28)), Color(0.73, 0.70, 0.64, opacity * 0.72))  # Lit top edge.
	if progress < 0.25:  # Foundation-only stage shows no walls or roof yet.
		return  # Scaffolding and progress overlay are added by caller.
	var wall_width: float = art_window.size.x * 0.5  # Footprint of rising walls.
	var wall_base_y: float = foundation_rect.position.y  # Walls stand on footing top.
	var wall_max_height: float = art_window.size.y * 0.50  # Completed wall height in miniature.
	if progress < 0.55:  # Timber frame stage grows upward from footing.
		var wall_stage: float = (progress - 0.25) / 0.30  # Normalized wall construction progress.
		BuildingArt.draw_building(canvas, art_window.get_center() + Vector2(0, -k * 0.01), base_size * fit, definition.style, rotation, opacity * (0.12 + 0.20 * wall_stage), definition.roof_color, definition.wall_color)  # Faint emerging silhouette behind frames.
		var wall_height: float = wall_max_height * (0.18 + 0.82 * wall_stage)  # Walls rise gradually.
		var wall_rect: Rect2 = Rect2(cx - wall_width * 0.5, wall_base_y - wall_height, wall_width, wall_height)  # Wall infill panel.
		canvas.draw_rect(wall_rect, _fade_local(definition.wall_color.darkened(0.22), opacity * 0.94))  # Planks or masonry infill.
		var stud_count: int = 4  # Three bays of timber framing.
		for stud_index: int in range(stud_count):  # Vertical studs grow with wall height.
			var stud_x: float = wall_rect.position.x + float(stud_index) * wall_width / float(stud_count - 1)  # Evenly spaced uprights.
			canvas.draw_line(Vector2(stud_x, wall_base_y), Vector2(stud_x, wall_base_y - wall_height), Color(0.42, 0.27, 0.15, opacity), maxf(1.0, k * 0.042), 1)  # Timber stud.
		canvas.draw_line(Vector2(wall_rect.position.x, wall_rect.position.y), Vector2(wall_rect.end.x, wall_rect.position.y), Color(0.78, 0.56, 0.32, opacity), maxf(1.0, k * 0.045), 1)  # Top plate beam.
		for brace_index: int in range(mini(2, int(ceil(wall_stage * 2.0)))):  # Diagonal braces appear progressively.
			var bay_left: float = wall_rect.position.x + float(brace_index) * wall_width * 0.5  # Left of bay.
			canvas.draw_line(Vector2(bay_left, wall_base_y), Vector2(bay_left + wall_width * 0.5, wall_rect.position.y), Color(0.67, 0.45, 0.24, opacity * 0.88), maxf(1.0, k * 0.03), 1)  # Diagonal timber brace.
		return  # Wall stage complete.
	if progress < 0.82:  # Roof and walls stage reveals the building beneath scaffolding.
		var shell_stage: float = (progress - 0.55) / 0.27  # Normalized shell progress.
		BuildingArt.draw_building(canvas, art_window.get_center() + Vector2(0, -k * 0.01), base_size * fit, definition.style, rotation, opacity * (0.38 + 0.24 * shell_stage), definition.roof_color, definition.wall_color)  # Building shell becomes clearer.
		var roof_band_width: float = wall_width * (1.0 - 0.28 * shell_stage)  # Roof covering closes inward toward ridge.
		var roof_rect: Rect2 = Rect2(cx - roof_band_width * 0.5, foundation_rect.position.y - wall_max_height - k * 0.01, roof_band_width, k * 0.075)  # Roof sheathing band.
		canvas.draw_rect(roof_rect, _fade_local(definition.roof_color.darkened(0.05), opacity * 0.88))  # Roof covering under construction.
		canvas.draw_line(Vector2(roof_rect.position.x, roof_rect.position.y), Vector2(roof_rect.end.x, roof_rect.position.y), _fade_local(definition.roof_color.lightened(0.22), opacity), maxf(1.0, k * 0.022), 1)  # Highlight ridge board.
		return  # Shell stage complete.
	BuildingArt.draw_building(canvas, art_window.get_center() + Vector2(0, -k * 0.01), base_size * fit, definition.style, rotation, opacity * 0.93, definition.roof_color, definition.wall_color)  # Nearly finished building.
	var sparkle_alpha: float = opacity * clampf(1.0 - (progress - 0.82) / 0.18, 0.0, 1.0)  # Final polish glints fade out.
	canvas.draw_circle(Vector2(cx + turned_size.x * fit * 0.24, art_window.position.y + k * 0.12), maxf(1.0, k * 0.024), Color(1.0, 0.92, 0.62, sparkle_alpha))  # Finishing highlight.
	canvas.draw_circle(Vector2(cx - turned_size.x * fit * 0.3, art_window.position.y + k * 0.22), maxf(0.8, k * 0.017), Color(1.0, 0.92, 0.62, sparkle_alpha))  # Smaller finishing highlight.


# Multiplies a colour's alpha for staged construction illustrations.
static func _fade_local(color: Color, opacity: float) -> Color:  # Preserve RGB while applying overall opacity.
	return Color(color.r, color.g, color.b, color.a * opacity)  # Return faded colour.


# Draws timber scaffolding, planks and braces over an unfinished building.
static func _draw_scaffold(canvas: CanvasItem, art_window: Rect2, k: float, progress: float, opacity: float) -> void:  # Scaffolding stays until exact completion.
	var fade: float = opacity  # Scaffold opacity.
	if progress >= 0.82:  # Remove scaffolding gradually during finishing stage.
		fade *= clampf((1.0 - progress) / 0.18, 0.28, 1.0)  # Keep faint poles until one hundred percent.
	var frame: Rect2 = art_window.grow(-k * 0.035)  # Scaffolding sits inside card window.
	var rail: Color = Color(0.88, 0.63, 0.31, fade)  # Sunlit timber poles.
	var dark_rail: Color = Color(0.53, 0.33, 0.16, fade)  # Shaded braces.
	var width: float = maxf(1.0, k * 0.034)  # Zoom-readable scaffold beams.
	var left_x: float = frame.position.x + frame.size.x * 0.08  # Left upright line.
	var right_x: float = frame.end.x - frame.size.x * 0.08  # Right upright line.
	var centre_x: float = frame.position.x + frame.size.x * 0.5  # Central upright.
	var top_y: float = frame.position.y + frame.size.y * 0.08  # Top scaffold pole.
	var bottom_y: float = frame.end.y - frame.size.y * 0.13  # Ground clearance above progress bar.
	for upright_x: float in [left_x, centre_x, right_x]:  # Draw three vertical scaffold poles.
		canvas.draw_line(Vector2(upright_x, top_y), Vector2(upright_x, bottom_y), rail, width, 1)  # Vertical timber pole.
		canvas.draw_circle(Vector2(upright_x, top_y), maxf(1.0, width * 0.7), Color(0.96, 0.78, 0.48, fade))  # Pole cap highlight.
	var deck_y: Array[float] = [top_y + (bottom_y - top_y) * 0.18, top_y + (bottom_y - top_y) * 0.52, bottom_y]  # Three working platforms.
	for row_index: int in range(deck_y.size()):  # Horizontal ledgers and plank lines.
		var y_value: float = deck_y[row_index]  # Working deck height.
		canvas.draw_line(Vector2(frame.position.x, y_value), Vector2(frame.end.x, y_value), rail if row_index == deck_y.size() - 1 else dark_rail, width * 1.08, 1)  # Horizontal scaffold ledger.
		for plank_index: int in range(5):  # Plank divisions along each working deck.
			var plank_x: float = frame.position.x + frame.size.x * (float(plank_index) + 0.5) / 5.0  # Plank division position.
			canvas.draw_line(Vector2(plank_x, y_value - width * 0.9), Vector2(plank_x, y_value + width * 0.9), Color(0.35, 0.22, 0.11, fade), maxf(0.8, width * 0.45), 1)  # Plank joint tick.
	canvas.draw_line(Vector2(left_x, deck_y[2]), Vector2(right_x, deck_y[1]), dark_rail, maxf(1.0, width * 0.78), 1)  # Lower diagonal cross brace.
	canvas.draw_line(Vector2(right_x, deck_y[2]), Vector2(left_x, deck_y[1]), dark_rail, maxf(1.0, width * 0.78), 1)  # Opposite diagonal cross brace.
	canvas.draw_line(Vector2(left_x, deck_y[0]), Vector2(right_x, deck_y[0] + (bottom_y - top_y) * 0.12), dark_rail, maxf(1.0, width * 0.65), 1)  # Upper cross brace.


# Draws the stage-coloured progress bar along the bottom of an unfinished art window.
static func _draw_progress_bar(canvas: CanvasItem, art_window: Rect2, k: float, progress: float, opacity: float) -> void:  # Visual numeric progress inside map card.
	var bar: Rect2 = Rect2(art_window.position.x + k * 0.09, art_window.end.y - k * 0.085, art_window.size.x - k * 0.18, maxf(2.0, k * 0.052))  # Progress bar track.
	canvas.draw_rect(bar.grow(maxf(0.7, k * 0.012)), Color(0.075, 0.06, 0.045, opacity * 0.96))  # Dark bar outline/track.
	canvas.draw_rect(bar, Color(0.25, 0.21, 0.16, opacity))  # Empty track.
	var fill_color: Color = Color(0.96, 0.71, 0.29, opacity) if progress < 0.55 else (Color(0.91, 0.80, 0.41, opacity) if progress < 0.9 else Color(0.51, 0.86, 0.53, opacity))  # Warming gold then completion green.
	canvas.draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(progress, 0.0, 1.0), bar.size.y)), fill_color)  # Filled progress portion.
	for stage_index: int in range(1, 4):  # Quarter-stage markers along bar.
		var marker_x: float = bar.position.x + bar.size.x * float(stage_index) / 4.0  # Marker position.
		canvas.draw_line(Vector2(marker_x, bar.position.y), Vector2(marker_x, bar.end.y), Color(0.08, 0.065, 0.05, opacity * 0.8), maxf(0.7, k * 0.012), 1)  # Stage separator tick.


# Draws one placed or preview building as an individual miniature card on the map.
static func draw_building_card(canvas: CanvasItem, center: Vector2, footprint: Vector2, definition: BuildingDefinition, rotation: int, opacity: float, construction_progress: float = 1.0) -> void:  # Procedural building art framed inside its own card, optionally under construction.
	var rect: Rect2 = _backing(canvas, center, footprint, opacity)  # Card backing.
	var k: float = minf(footprint.x, footprint.y)  # Art scale relative to footprint.
	var art_window: Rect2 = Rect2(rect.position + Vector2(k * 0.075, k * 0.075), Vector2(rect.size.x - k * 0.15, rect.size.y * 0.56))  # Inset icon window.
	var base_size: Vector2 = Vector2(definition.size) * BuildingCatalog.GRID_SIZE  # Native building footprint dimensions.
	var turned_size: Vector2 = Vector2(base_size.y, base_size.x) if rotation % 2 == 1 else base_size  # Thumbnail bounds after quarter-turn rotation.
	var fit: float = minf((art_window.size.x - k * 0.08) / turned_size.x, (art_window.size.y - k * 0.06) / turned_size.y)  # Fit rotated top-down building inside window.
	var progress: float = clampf(construction_progress, 0.0, 1.0)  # Normalize progress input.
	if progress >= 1.0:  # Completed building: no scaffolding, construction effects or progress bar.
		BuildingArt.draw_building(canvas, art_window.get_center(), base_size * fit, definition.style, rotation, opacity, definition.roof_color, definition.wall_color)  # Full completed building illustration.
	else:  # Under construction: staged forms plus scaffolding and visible progress.
		canvas.draw_rect(art_window, Color(0.13, 0.11, 0.085, opacity * 0.97))  # Prepared dirt-work backdrop.
		_draw_stage_art(canvas, art_window, base_size, turned_size, fit, definition, rotation, progress, opacity)  # Foundation, timber, shell and finishing stages.
		_draw_scaffold(canvas, art_window, k, progress, opacity)  # Scaffolding overlays unfinished building.
		_draw_progress_bar(canvas, art_window, k, progress, opacity)  # Fill bar shows percentage completion.
	_label(canvas, rect, definition.display_name, opacity)  # Individual building name on card strip.


# Draws one placed or preview person, food supply, or unit as an individual map card.
static func draw_entry_card(canvas: CanvasItem, center: Vector2, footprint: Vector2, info: MenuEntry, opacity: float) -> void:  # Non-building entity card.
	var rect: Rect2 = _backing(canvas, center, footprint, opacity)  # Card backing.
	var k: float = minf(footprint.x, footprint.y)  # Card scale unit.
	var art_window: Rect2 = Rect2(rect.position + Vector2(k * 0.075, k * 0.075), Vector2(rect.size.x - k * 0.15, rect.size.y * 0.56))  # Inset illustration area.
	MenuArt.draw_icon(canvas, art_window.get_center(), k * 0.39, info.icon, info.tint, opacity)  # Person, food, or unit icon inside card.
	_label(canvas, rect, info.display_name, opacity)  # Individual name on parchment strip.
