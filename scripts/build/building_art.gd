extends RefCounted  # Stateless procedural 2D illustration renderer shared by cards, previews and placed buildings.
class_name BuildingArt  # Global class name for top-down building artwork.


# Rotates one local point by quarter turns around the footprint center.
static func _pt(center: Vector2, local_point: Vector2, rotation: int) -> Vector2:  # Apply clockwise quarter-turn rotation.
	match rotation % 4:  # Select one of four legal orientations.
		1:  # Ninety degrees clockwise.
			return center + Vector2(-local_point.y, local_point.x)  # Rotate coordinates in screen space.
		2:  # One hundred eighty degrees.
			return center - local_point  # Flip both local axes.
		3:  # Two hundred seventy degrees.
			return center + Vector2(local_point.y, -local_point.x)  # Rotate counter-clockwise.
		_:  # Zero or four quarter turns.
			return center + local_point  # Keep the authored orientation.


# Builds a translucent colour variant used for ghost previews and soft shading.
static func _fade(color: Color, opacity: float) -> Color:  # Multiply alpha while preserving RGB.
	return Color(color.r, color.g, color.b, color.a * opacity)  # Return the faded colour without mutating the source.


# Fills a rotated local rectangle as a four-point polygon.
static func _rect(canvas: CanvasItem, center: Vector2, rect: Rect2, rotation: int, color: Color, opacity: float) -> void:  # Draw one local rectangle at any quarter rotation.
	var corners: PackedVector2Array = PackedVector2Array([_pt(center, rect.position, rotation), _pt(center, Vector2(rect.end.x, rect.position.y), rotation), _pt(center, rect.end, rotation), _pt(center, Vector2(rect.position.x, rect.end.y), rotation)])  # Transform the four corners.
	canvas.draw_colored_polygon(corners, _fade(color, opacity))  # Fill the rotated rectangle.


# Fills a rotated free-form polygon from local points.
static func _shape(canvas: CanvasItem, center: Vector2, points: PackedVector2Array, rotation: int, color: Color, opacity: float) -> void:  # Draw a custom roof or emblem polygon.
	var transformed: PackedVector2Array = PackedVector2Array()  # Destination rotated point buffer.
	for point: Vector2 in points:  # Transform every authored vertex.
		transformed.append(_pt(center, point, rotation))  # Append the rotated point.
	canvas.draw_colored_polygon(transformed, _fade(color, opacity))  # Fill the polygon.


# Draws one rotated line segment with round caps.
static func _line(canvas: CanvasItem, center: Vector2, start: Vector2, end: Vector2, rotation: int, color: Color, width: float, opacity: float) -> void:  # Draw roof ridges, beams or details.
	canvas.draw_line(_pt(center, start, rotation), _pt(center, end, rotation), _fade(color, opacity), maxf(1.0, width), 1)  # Use rounded antialiased strokes.


# Draws one rotated circular detail such as a window, hay bale or fountain.
static func _circle(canvas: CanvasItem, center: Vector2, offset: Vector2, radius: float, rotation: int, color: Color, opacity: float) -> void:  # Draw a small local circle.
	canvas.draw_circle(_pt(center, offset, rotation), maxf(0.7, radius), _fade(color, opacity))  # Fill the rotated circle.


# Draws a rectangular striped market awning from alternating light and dark slats.
static func _awning(canvas: CanvasItem, center: Vector2, rect: Rect2, rotation: int, color: Color, opacity: float, slats: int) -> void:  # Paint a colourful striped stall canopy.
	var slat_width: float = rect.size.x / float(slats)  # Width of one fabric stripe.
	for slat_index: int in range(slats):  # Alternate two fabric colours across the canopy.
		var slat_color: Color = color if slat_index % 2 == 0 else Color("f1dcb2")  # Choose roof colour or warm cream.
		_rect(canvas, center, Rect2(rect.position.x + slat_width * float(slat_index), rect.position.y, slat_width + 0.4, rect.size.y), rotation, slat_color, opacity)  # Draw one vertical fabric stripe.
	_line(canvas, center, Vector2(rect.position.x, rect.position.y), Vector2(rect.end.x, rect.position.y), rotation, color.darkened(0.35), 1.2, opacity)  # Darken the front awning edge.


# Draws a complete top-down building illustration for one definition style.
static func draw_building(canvas: CanvasItem, center: Vector2, base_size: Vector2, style: String, rotation: int, opacity: float, roof: Color, wall: Color) -> void:  # Render one procedural building silhouette.
	var w: float = base_size.x  # Unrotated footprint width in draw units.
	var h: float = base_size.y  # Unrotated footprint height in draw units.
	var k: float = minf(w, h) / 64.0  # Detail scale relative to a two-cell building.
	var lw: float = maxf(1.1, 1.7 * k)  # Crisp outline width that still works on small cards.
	var rotated_size: Vector2 = Vector2(h, w) if rotation % 2 == 1 else Vector2(w, h)  # Swap extents for quarter turns.
	var dark: Color = Color("2b211b")  # Shared dark timber outline colour.
	var cream: Color = Color("f1e2c0")  # Shared parchment and window highlight.
	canvas.draw_rect(Rect2(center - rotated_size * 0.48 + Vector2(3.0 * k, 4.0 * k), rotated_size * 0.96), Color(0.03, 0.04, 0.05, 0.30 * opacity))  # Soft top-down drop shadow.
	match style:  # Select the style-specific silhouette and details.
		"cottage":  # Timber cottage with glowing roof and chimney.
			_rect(canvas, center, Rect2(-w * 0.44, -h * 0.44, w * 0.88, h * 0.88), rotation, wall.darkened(0.12), opacity)  # Stone and timber walls.
			_rect(canvas, center, Rect2(-w * 0.41, -h * 0.40, w * 0.82, h * 0.80), rotation, roof, opacity)  # Terracotta roof plane.
			_rect(canvas, center, Rect2(-w * 0.41, -h * 0.40, w * 0.82, h * 0.37), rotation, roof.lightened(0.16), opacity)  # Sunlit upper roof slope.
			_line(canvas, center, Vector2(-w * 0.42, 0), Vector2(w * 0.42, 0), rotation, roof.darkened(0.38), 2.6 * k, opacity)  # Dark roof ridge.
			_line(canvas, center, Vector2(-w * 0.20, -h * 0.40), Vector2(-w * 0.20, h * 0.40), rotation, roof.darkened(0.2), lw, opacity)  # Timber seam.
			_line(canvas, center, Vector2(w * 0.20, -h * 0.40), Vector2(w * 0.20, h * 0.40), rotation, roof.darkened(0.2), lw, opacity)  # Timber seam.
			_rect(canvas, center, Rect2(w * 0.12, -h * 0.32, w * 0.15, h * 0.14), rotation, Color("b6a186"), opacity)  # Stone chimney stack.
			_rect(canvas, center, Rect2(w * 0.14, -h * 0.30, w * 0.11, h * 0.10), rotation, Color("e9d6ae"), opacity)  # Chimney stone rim.
			_rect(canvas, center, Rect2(-w * 0.08, -h * 0.27, w * 0.16, h * 0.14), rotation, Color("ffd778"), opacity)  # Warm dormer window.
		"farm":  # Golden wheat rows with barn and hay bales.
			_rect(canvas, center, Rect2(-w * 0.47, -h * 0.45, w * 0.94, h * 0.90), rotation, wall.darkened(0.26), opacity)  # Tilled field base.
			for row_index: int in range(6):  # Draw six ordered crop rows.
				var row_color: Color = Color("d8b454") if row_index % 2 == 0 else Color("c99f3f")  # Alternate ripe wheat tones.
				_rect(canvas, center, Rect2(-w * 0.44, -h * 0.39 + float(row_index) * h * 0.13, w * 0.86, h * 0.065), rotation, row_color, opacity)  # One wheat row.
			_rect(canvas, center, Rect2(w * 0.04, -h * 0.34, w * 0.38, h * 0.68), rotation, wall.darkened(0.12), opacity)  # Barn timber walls.
			_rect(canvas, center, Rect2(w * 0.07, -h * 0.31, w * 0.32, h * 0.62), rotation, roof, opacity)  # Barn gable roof.
			_rect(canvas, center, Rect2(w * 0.07, -h * 0.31, w * 0.15, h * 0.62), rotation, roof.lightened(0.17), opacity)  # Sunlit roof slope.
			_line(canvas, center, Vector2(w * 0.23, -h * 0.32), Vector2(w * 0.23, h * 0.32), rotation, roof.darkened(0.36), 2.3 * k, opacity)  # Barn ridge line.
			_rect(canvas, center, Rect2(w * 0.10, -h * 0.08, w * 0.09, h * 0.16), rotation, cream, opacity)  # Barn door.
			_circle(canvas, center, Vector2(-w * 0.31, h * 0.22), h * 0.085, rotation, Color("e3c464"), opacity)  # Round hay bale.
			_circle(canvas, center, Vector2(-w * 0.23, h * 0.27), h * 0.07, rotation, Color("f2d77f"), opacity)  # Smaller hay bale.
			_circle(canvas, center, Vector2(-w * 0.35, h * 0.29), h * 0.055, rotation, Color("b98d3f"), opacity)  # Shaded hay bale.
		"stonecutter":  # Stone yard with workshop roof and stacked masonry.
			_rect(canvas, center, Rect2(-w * 0.46, -h * 0.46, w * 0.92, h * 0.92), rotation, wall, opacity)  # Dusty workshop yard.
			_rect(canvas, center, Rect2(-w * 0.08, -h * 0.36, w * 0.46, h * 0.62), rotation, wall.darkened(0.2), opacity)  # Shed walls.
			_rect(canvas, center, Rect2(-w * 0.04, -h * 0.38, w * 0.44, h * 0.60), rotation, roof, opacity)  # Slate shed roof.
			_rect(canvas, center, Rect2(-w * 0.04, -h * 0.38, w * 0.44, h * 0.28), rotation, roof.lightened(0.16), opacity)  # Lit roof slope.
			_line(canvas, center, Vector2(-w * 0.04, -h * 0.08), Vector2(w * 0.40, -h * 0.08), rotation, roof.darkened(0.4), 2.2 * k, opacity)  # Roof ridge.
			for block_index: int in range(5):  # Stack cut stone blocks along the left and bottom edges.
				var bx: float = -w * 0.41 + float(block_index % 2) * w * 0.16  # Alternate stacks in two columns.
				var by: float = -h * 0.36 + float(block_index) * h * 0.105  # Stagger blocks down the yard.
				var shade: Color = Color("c2bcb2") if block_index % 2 == 0 else Color("8c8a86")  # Vary stone tones.
				_rect(canvas, center, Rect2(bx, by, w * 0.14, h * 0.095), rotation, shade, opacity)  # One cut stone block.
			_line(canvas, center, Vector2(-w * 0.16, h * 0.06), Vector2(-w * 0.32, -h * 0.16), rotation, Color("6f4b2e"), 3.0 * k, opacity)  # Wooden hoist boom.
			_circle(canvas, center, Vector2(-w * 0.34, -h * 0.18), 3.0 * k, rotation, Color("3d3732"), opacity)  # Hoist pulley.
			_line(canvas, center, Vector2(-w * 0.34, -h * 0.15), Vector2(-w * 0.34, -h * 0.04), rotation, Color("3d3732"), lw, opacity)  # Hoist rope.
			_rect(canvas, center, Rect2(-w * 0.39, -h * 0.04, w * 0.10, h * 0.09), rotation, Color("d2ccc1"), opacity)  # Suspended stone block.
		"market":  # Plaza with striped stalls, crates and fountain.
			_rect(canvas, center, Rect2(-w * 0.47, -h * 0.46, w * 0.94, h * 0.92), rotation, wall, opacity)  # Warm cobbled market square.
			for tile_index: int in range(4):  # Add cobble paving courses.
				_line(canvas, center, Vector2(-w * 0.43, -h * 0.26 + float(tile_index) * h * 0.17), Vector2(w * 0.43, -h * 0.26 + float(tile_index) * h * 0.17), rotation, wall.darkened(0.13), 1.0, opacity)  # One paving seam.
			_awning(canvas, center, Rect2(-w * 0.41, -h * 0.40, w * 0.30, h * 0.30), rotation, roof, opacity, 4)  # West merchant stall.
			_awning(canvas, center, Rect2(w * 0.10, -h * 0.40, w * 0.30, h * 0.30), rotation, roof.lightened(0.1), opacity, 4)  # East merchant stall.
			_awning(canvas, center, Rect2(-w * 0.15, h * 0.10, w * 0.30, h * 0.29), rotation, roof.darkened(0.06), opacity, 4)  # South merchant stall.
			_circle(canvas, center, Vector2(0, -h * 0.02), h * 0.12, rotation, Color("9da7a6"), opacity)  # Stone fountain rim.
			_circle(canvas, center, Vector2(0, -h * 0.02), h * 0.085, rotation, Color("42a9c4"), opacity)  # Fountain water.
			_circle(canvas, center, Vector2(-w * 0.04, -h * 0.05), h * 0.027, rotation, Color("bdeef5"), opacity)  # Water glint.
			_rect(canvas, center, Rect2(w * 0.04, h * 0.15, w * 0.07, h * 0.09), rotation, Color("7a5232"), opacity)  # Wooden crate.
			_rect(canvas, center, Rect2(-w * 0.11, h * 0.20, w * 0.07, h * 0.08), rotation, Color("c68845"), opacity)  # Produce crate.
			_circle(canvas, center, Vector2(w * 0.075, h * 0.17), h * 0.022, rotation, Color("e9cf74"), opacity)  # Grain sack.
		"healer":  # Herbal garden with round green roof and healing cross.
			_rect(canvas, center, Rect2(-w * 0.46, -h * 0.46, w * 0.92, h * 0.92), rotation, Color("63845a"), opacity)  # Cloister herb garden.
			_rect(canvas, center, Rect2(-w * 0.08, -h * 0.46, w * 0.16, h * 0.92), rotation, Color("d9cda8"), opacity)  # North-south garden path.
			_rect(canvas, center, Rect2(-w * 0.46, -h * 0.07, w * 0.92, h * 0.14), rotation, Color("d9cda8"), opacity)  # East-west garden path.
			_circle(canvas, center, Vector2(0, 0), w * 0.29, rotation, roof.darkened(0.22), opacity)  # Thatch roof shadow rim.
			_circle(canvas, center, Vector2(0, 0), w * 0.255, rotation, roof, opacity)  # Round herb-workshop roof.
			_line(canvas, center, Vector2(-w * 0.23, 0), Vector2(w * 0.23, 0), rotation, roof.lightened(0.2), 4.0 * k, opacity)  # Healing cross horizontal arm.
			_line(canvas, center, Vector2(0, -h * 0.23), Vector2(0, h * 0.23), rotation, roof.lightened(0.2), 4.0 * k, opacity)  # Healing cross vertical arm.
			_circle(canvas, center, Vector2(-w * 0.33, -h * 0.31), w * 0.045, rotation, Color("b7d46f"), opacity)  # Herb bed blossom.
			_circle(canvas, center, Vector2(w * 0.33, -h * 0.31), w * 0.05, rotation, Color("e8c66a"), opacity)  # Herb bed blossom.
			_circle(canvas, center, Vector2(-w * 0.34, h * 0.31), w * 0.05, rotation, Color("8fbd78"), opacity)  # Herb bed foliage.
			_circle(canvas, center, Vector2(w * 0.34, h * 0.31), w * 0.045, rotation, Color("d89182"), opacity)  # Herb bed blossom.
		"watchtower":  # Crenellated stone tower with pyramidal slate cap.
			_rect(canvas, center, Rect2(-w * 0.44, -h * 0.44, w * 0.88, h * 0.88), rotation, roof.darkened(0.2), opacity)  # Tower shadowed outer wall.
			_rect(canvas, center, Rect2(-w * 0.38, -h * 0.38, w * 0.76, h * 0.76), rotation, wall, opacity)  # Thick stone parapet.
			for corner_index: int in range(4):  # Emphasize four corner battlements.
				var cx: float = (-w * 0.44) if corner_index % 2 == 0 else w * 0.29  # Left or right battlement column.
				var cy: float = (-h * 0.44) if corner_index < 2 else h * 0.29  # Top or bottom battlement row.
				_rect(canvas, center, Rect2(cx, cy, w * 0.15, h * 0.15), rotation, wall.lightened(0.13), opacity)  # One raised corner merlon.
			_rect(canvas, center, Rect2(-w * 0.27, -h * 0.27, w * 0.54, h * 0.54), rotation, wall.darkened(0.24), opacity)  # Recessed fighting platform.
			_shape(canvas, center, PackedVector2Array([Vector2(-w * 0.24, 0), Vector2(0, -h * 0.24), Vector2(w * 0.24, 0), Vector2(0, h * 0.24)]), rotation, roof, opacity)  # Four-sided slate tower roof.
			_shape(canvas, center, PackedVector2Array([Vector2(-w * 0.12, 0), Vector2(0, -h * 0.15), Vector2(0, 0)]), rotation, roof.lightened(0.22), opacity)  # Sunlit roof facet.
			_shape(canvas, center, PackedVector2Array([Vector2(0, 0), Vector2(0, -h * 0.15), Vector2(w * 0.12, 0)]), rotation, roof.lightened(0.1), opacity)  # Second roof facet.
			_line(canvas, center, Vector2(-w * 0.24, 0), Vector2(w * 0.24, 0), rotation, roof.darkened(0.35), 2.0 * k, opacity)  # Roof ridge.
			_circle(canvas, center, Vector2(0, 0), 3.0 * k, rotation, Color("d6b25e"), opacity)  # Gilded finial.
			_rect(canvas, center, Rect2(-w * 0.025, -h * 0.39, w * 0.05, h * 0.09), rotation, dark, opacity)  # Arrow slit on north wall.
			_rect(canvas, center, Rect2(-w * 0.025, h * 0.30, w * 0.05, h * 0.09), rotation, dark, opacity)  # Arrow slit on south wall.
		"manor":  # Grand H-shaped estate with blue slate roofs and courtyard.
			_rect(canvas, center, Rect2(-w * 0.45, -h * 0.45, w * 0.90, h * 0.90), rotation, wall.darkened(0.2), opacity)  # Stone courtyard terrace.
			_rect(canvas, center, Rect2(-w * 0.09, h * 0.10, w * 0.18, h * 0.37), rotation, Color("d8c9aa"), opacity)  # Grand entrance path.
			_circle(canvas, center, Vector2(0, h * 0.29), w * 0.075, rotation, Color("67b9cf"), opacity)  # Courtyard fountain.
			_rect(canvas, center, Rect2(-w * 0.40, -h * 0.08, w * 0.22, h * 0.40), rotation, wall, opacity)  # West wing walls.
			_rect(canvas, center, Rect2(w * 0.18, -h * 0.08, w * 0.22, h * 0.40), rotation, wall, opacity)  # East wing walls.
			for wing_index: int in range(2):  # Draw matching slate roofs on both wings.
				var wx: float = -w * 0.42 if wing_index == 0 else w * 0.16  # Left or right wing origin.
				_rect(canvas, center, Rect2(wx, -h * 0.12, w * 0.26, h * 0.44), rotation, roof, opacity)  # Wing slate roof.
				_rect(canvas, center, Rect2(wx, -h * 0.12, w * 0.26, h * 0.18), rotation, roof.lightened(0.17), opacity)  # Lit wing roof slope.
				_line(canvas, center, Vector2(wx + w * 0.04, -h * 0.02), Vector2(wx + w * 0.04, h * 0.28), rotation, roof.darkened(0.35), 1.8 * k, opacity)  # Wing roof ridge.
			_rect(canvas, center, Rect2(-w * 0.24, -h * 0.39, w * 0.48, h * 0.44), rotation, roof.lightened(0.05), opacity)  # Main keep roof.
			_rect(canvas, center, Rect2(-w * 0.24, -h * 0.39, w * 0.48, h * 0.20), rotation, roof.lightened(0.22), opacity)  # Sunlit main roof.
			_line(canvas, center, Vector2(-w * 0.24, -h * 0.19), Vector2(w * 0.24, -h * 0.19), rotation, roof.darkened(0.38), 2.6 * k, opacity)  # Main roof ridge.
			_circle(canvas, center, Vector2(0, -h * 0.26), w * 0.035, rotation, Color("ffd778"), opacity)  # Rose window glow.
			_rect(canvas, center, Rect2(-w * 0.39, -h * 0.36, w * 0.10, h * 0.17), rotation, roof.darkened(0.12), opacity)  # Northwest turret roof.
			_rect(canvas, center, Rect2(w * 0.29, -h * 0.36, w * 0.10, h * 0.17), rotation, roof.darkened(0.12), opacity)  # Northeast turret roof.
			_circle(canvas, center, Vector2(-w * 0.34, -h * 0.275), w * 0.024, rotation, Color("d6b25e"), opacity)  # Turret finial.
			_circle(canvas, center, Vector2(w * 0.34, -h * 0.275), w * 0.024, rotation, Color("d6b25e"), opacity)  # Turret finial.
		"siege":  # Timber siege workshop with catapult engine and wheels.
			_rect(canvas, center, Rect2(-w * 0.46, -h * 0.46, w * 0.92, h * 0.92), rotation, wall.darkened(0.3), opacity)  # Muddy engineering yard.
			_rect(canvas, center, Rect2(-w * 0.42, -h * 0.40, w * 0.38, h * 0.52), rotation, wall, opacity)  # Workshop walls.
			_rect(canvas, center, Rect2(-w * 0.44, -h * 0.43, w * 0.42, h * 0.50), rotation, roof, opacity)  # Heavy workshop roof.
			_rect(canvas, center, Rect2(-w * 0.44, -h * 0.43, w * 0.42, h * 0.21), rotation, roof.lightened(0.18), opacity)  # Sunlit workshop slope.
			_line(canvas, center, Vector2(-w * 0.44, -h * 0.22), Vector2(-w * 0.02, -h * 0.22), rotation, roof.darkened(0.38), 2.4 * k, opacity)  # Workshop roof ridge.
			for stack_index: int in range(3):  # Stack timber beams beside the workshop.
				_line(canvas, center, Vector2(w * 0.19, h * 0.20 - float(stack_index) * h * 0.065), Vector2(w * 0.42, h * 0.20 - float(stack_index) * h * 0.065), rotation, Color("a5774b") if stack_index % 2 == 0 else Color("805a36"), 3.3 * k, opacity)  # One stacked beam.
			_circle(canvas, center, Vector2(w * 0.18, h * 0.16), w * 0.105, rotation, Color("523723"), opacity)  # Catapult wheel rim.
			_circle(canvas, center, Vector2(w * 0.18, h * 0.16), w * 0.075, rotation, wall, opacity)  # Wheel wooden spokes body.
			_circle(canvas, center, Vector2(w * 0.18, h * 0.16), w * 0.032, rotation, roof.darkened(0.2), opacity)  # Wheel hub.
			_circle(canvas, center, Vector2(w * 0.34, h * 0.29), w * 0.07, rotation, Color("523723"), opacity)  # Rear catapult wheel.
			_line(canvas, center, Vector2(w * 0.17, h * 0.13), Vector2(w * 0.39, -h * 0.24), rotation, Color("c08b54"), 4.4 * k, opacity)  # Thick catapult throwing arm.
			_line(canvas, center, Vector2(w * 0.08, h * 0.03), Vector2(w * 0.33, h * 0.16), rotation, Color("9c7047"), 3.0 * k, opacity)  # Catapult support brace.
			_rect(canvas, center, Rect2(w * 0.36, -h * 0.34, w * 0.075, h * 0.11), rotation, Color("8e8b84"), opacity)  # Loaded stone projectile.
		"barracks":  # Fortified garrison with twin red-roofed wings and courtyard.
			_rect(canvas, center, Rect2(-w * 0.45, -h * 0.45, w * 0.90, h * 0.90), rotation, roof.darkened(0.3), opacity)  # Fortified outer stone wall.
			_rect(canvas, center, Rect2(-w * 0.39, -h * 0.39, w * 0.78, h * 0.78), rotation, wall, opacity)  # Interior garrison stone.
			_rect(canvas, center, Rect2(-w * 0.31, -h * 0.04, w * 0.62, h * 0.43), rotation, wall.darkened(0.25), opacity)  # Training courtyard earth.
			for corner_index: int in range(4):  # Raise four corner guard towers.
				var tx: float = -w * 0.43 if corner_index % 2 == 0 else w * 0.29  # Left or right tower origin.
				var ty: float = -h * 0.43 if corner_index < 2 else h * 0.29  # Top or bottom tower origin.
				_rect(canvas, center, Rect2(tx, ty, w * 0.14, h * 0.14), rotation, wall.lightened(0.12), opacity)  # Tower stone base.
				_rect(canvas, center, Rect2(tx + w * 0.025, ty + h * 0.025, w * 0.09, h * 0.09), rotation, roof.lightened(0.05), opacity)  # Red tower roof cap.
			for wing_index: int in range(2):  # Draw north and south barrack wings.
				var wy: float = -h * 0.34 if wing_index == 0 else h * 0.20  # Top or bottom wing origin.
				_rect(canvas, center, Rect2(-w * 0.33, wy, w * 0.66, h * 0.17), rotation, roof, opacity)  # Barrack wing roof.
				_rect(canvas, center, Rect2(-w * 0.33, wy, w * 0.66, h * 0.07), rotation, roof.lightened(0.17), opacity)  # Lit roof slope.
				_line(canvas, center, Vector2(-w * 0.33, wy + h * 0.09), Vector2(w * 0.33, wy + h * 0.09), rotation, roof.darkened(0.35), 2.0 * k, opacity)  # Long roof ridge.
			for window_index: int in range(2):  # Add warm yellow windows to the north barracks wing.
				_rect(canvas, center, Rect2(-w * 0.23 + float(window_index) * w * 0.24, -h * 0.285, w * 0.07, h * 0.055), rotation, Color("ffd778"), opacity)  # Barracks window.
			_line(canvas, center, Vector2(-w * 0.16, h * 0.11), Vector2(-w * 0.16, h * 0.32), rotation, Color("6b4b31"), 3.0 * k, opacity)  # Training dummy post.
			_line(canvas, center, Vector2(-w * 0.22, h * 0.17), Vector2(-w * 0.10, h * 0.17), rotation, Color("6b4b31"), 3.0 * k, opacity)  # Training dummy arms.
			_circle(canvas, center, Vector2(-w * 0.16, h * 0.11), w * 0.035, rotation, Color("d5b36a"), opacity)  # Straw dummy head.
			_line(canvas, center, Vector2(w * 0.10, h * 0.29), Vector2(w * 0.10, h * 0.10), rotation, Color("4a3324"), 2.4 * k, opacity)  # Royal banner pole.
			_shape(canvas, center, PackedVector2Array([Vector2(w * 0.10, h * 0.10), Vector2(w * 0.29, h * 0.15), Vector2(w * 0.10, h * 0.21)]), rotation, roof.lightened(0.2), opacity)  # Crimson royal banner.
			_circle(canvas, center, Vector2(w * 0.17, h * 0.155), w * 0.018, rotation, Color("e7c35b"), opacity)  # Gold banner emblem.
		_:  # Unknown future style fallback.
			_rect(canvas, center, Rect2(-w * 0.4, -h * 0.4, w * 0.8, h * 0.8), rotation, roof, opacity)  # Simple roof fallback.
			_line(canvas, center, Vector2(-w * 0.4, 0), Vector2(w * 0.4, 0), rotation, dark, 2.0 * k, opacity)  # Simple ridge fallback.
