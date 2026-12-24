extends RefCounted  # Procedural icons for individual food, people and resource cards.
class_name MenuArt  # Global class name for non-building menu artwork.


# Returns an alpha-adjusted copy of a colour.
static func _fade(color: Color, opacity: float) -> Color:  # Apply supplied fade to icon strokes and fills.
	return Color(color.r, color.g, color.b, color.a * opacity)  # Preserve original alpha semantics.


# Draws a filled local polygon around an icon centre.
static func _poly(canvas: CanvasItem, center: Vector2, points: Array, color: Color, opacity: float) -> void:  # Rounded vector-style icon shape.
	var packed: PackedVector2Array = PackedVector2Array()  # Destination point buffer.
	for point: Vector2 in points:  # Convert relative points to absolute pixels.
		packed.append(center + point)  # Offset authored local shape.
	canvas.draw_colored_polygon(packed, _fade(color, opacity))  # Fill shape.


# Draws one circular icon component.
static func _circle(canvas: CanvasItem, center: Vector2, offset: Vector2, radius: float, color: Color, opacity: float) -> void:  # Fill circular emblem or food detail.
	canvas.draw_circle(center + offset, maxf(1.0, radius), _fade(color, opacity))  # Draw the circle.


# Draws one line inside a local icon.
static func _line(canvas: CanvasItem, center: Vector2, start: Vector2, end: Vector2, color: Color, width: float, opacity: float) -> void:  # Draw stems, hair, straps or outlines.
	canvas.draw_line(center + start, center + end, _fade(color, opacity), maxf(1.2, width), 1)  # Draw antialiased stroke.


# Draws a complete icon inside a square centred on one menu card.
static func draw_icon(canvas: CanvasItem, center: Vector2, box: float, icon: String, tint: Color, opacity: float = 1.0) -> void:  # Render one food, person or resource pictogram.
	var r: float = box * 0.5  # Icon radius used as relative design unit.
	canvas.draw_circle(center, r * 0.96, _fade(Color("1b1612"), opacity))  # Dark medallion interior.
	canvas.draw_arc(center, r * 0.88, 0.0, TAU, 48, _fade(tint, opacity * 0.8), maxf(1.5, r * 0.055), 1)  # Tinted medallion rim.
	var skin: Color = Color("e0b58f")  # Shared face and hand tone.
	var skin_shadow: Color = Color("b98768")  # Shaded skin detail.
	var dark: Color = Color("3b2b20")  # Darkest portrait and glyph outline.
	var light: Color = Color("f6e5bd")  # Shared highlight tone.
	match icon:  # Choose the per-entry vector illustration.
		"grain":  # Golden ear of wheat.
			_line(canvas, center, Vector2(0, r * 0.65), Vector2(0, -r * 0.42), Color("c49b45"), r * 0.07, opacity)  # Central wheat stalk.
			for grain_index: int in range(4):  # Four pairs of fat golden kernels.
				var gy: float = -r * 0.35 + float(grain_index) * r * 0.22  # Kernel height along stalk.
				_circle(canvas, center, Vector2(-r * 0.14, gy), r * 0.115, Color("e6c35e"), opacity)  # Left kernel.
				_circle(canvas, center, Vector2(r * 0.14, gy), r * 0.115, Color("d6ad4c"), opacity)  # Right kernel.
			_circle(canvas, center, Vector2(0, -r * 0.54), r * 0.14, Color("f4d77a"), opacity)  # Top kernel highlight.
			_line(canvas, center, Vector2(0, r * 0.38), Vector2(-r * 0.28, r * 0.62), Color("b9853c"), r * 0.055, opacity)  # Left leaf.
			_line(canvas, center, Vector2(0, r * 0.38), Vector2(r * 0.28, r * 0.62), Color("b9853c"), r * 0.055, opacity)  # Right leaf.
		"bread":  # Rustic round loaf with scored crust.
			_poly(canvas, center, [Vector2(-r * 0.65, r * 0.4), Vector2(-r * 0.57, -r * 0.05), Vector2(-r * 0.3, -r * 0.42), Vector2(r * 0.12, -r * 0.5), Vector2(r * 0.5, -r * 0.2), Vector2(r * 0.66, r * 0.4)], tint.darkened(0.22), opacity)  # Crust dark outline.
			_poly(canvas, center, [Vector2(-r * 0.57, r * 0.31), Vector2(-r * 0.5, -r * 0.01), Vector2(-r * 0.25, -r * 0.35), Vector2(r * 0.12, -r * 0.4), Vector2(r * 0.44, -r * 0.16), Vector2(r * 0.57, r * 0.31)], tint, opacity)  # Warm baked crust.
			_line(canvas, center, Vector2(-r * 0.32, r * 0.01), Vector2(-r * 0.13, -r * 0.2), light, r * 0.085, opacity)  # First scoring slash.
			_line(canvas, center, Vector2(0, r * 0.03), Vector2(r * 0.2, -r * 0.18), light, r * 0.085, opacity)  # Second scoring slash.
			_line(canvas, center, Vector2(-r * 0.45, r * 0.36), Vector2(r * 0.48, r * 0.36), dark, r * 0.07, opacity)  # Bottom crust line.
		"cheese":  # Golden cheese wedge with holes.
			_poly(canvas, center, [Vector2(-r * 0.61, r * 0.36), Vector2(r * 0.62, r * 0.36), Vector2(r * 0.48, -r * 0.2), Vector2(-r * 0.48, -r * 0.42)], tint.darkened(0.16), opacity)  # Wedge side tone.
			_poly(canvas, center, [Vector2(-r * 0.56, r * 0.2), Vector2(r * 0.53, r * 0.2), Vector2(r * 0.44, -r * 0.22), Vector2(-r * 0.45, -r * 0.4)], tint, opacity)  # Bright cheese face.
			_circle(canvas, center, Vector2(-r * 0.23, r * 0.02), r * 0.095, dark, opacity * 0.48)  # Round cheese eye.
			_circle(canvas, center, Vector2(r * 0.2, -r * 0.08), r * 0.07, dark, opacity * 0.48)  # Small cheese eye.
			_circle(canvas, center, Vector2(r * 0.29, r * 0.31), r * 0.11, dark, opacity * 0.48)  # Lower cheese eye.
		"gold":  # Stacked gold coins.
			_circle(canvas, center, Vector2(r * 0.12, r * 0.18), r * 0.48, tint.darkened(0.32), opacity)  # Back coin shadow.
			_circle(canvas, center, Vector2(r * 0.06, r * 0.12), r * 0.46, tint.darkened(0.1), opacity)  # Back coin rim.
			_circle(canvas, center, Vector2(-r * 0.1, -r * 0.04), r * 0.5, tint.darkened(0.22), opacity)  # Front coin outline.
			_circle(canvas, center, Vector2(-r * 0.1, -r * 0.04), r * 0.4, tint, opacity)  # Front coin face.
			_line(canvas, center, Vector2(-r * 0.27, -r * 0.04), Vector2(r * 0.07, -r * 0.04), light, r * 0.1, opacity)  # Embossed crown band.
			_line(canvas, center, Vector2(-r * 0.17, -r * 0.05), Vector2(-r * 0.1, -r * 0.24), light, r * 0.07, opacity)  # Crown left point.
			_line(canvas, center, Vector2(r * 0.0, -r * 0.05), Vector2(r * 0.0, -r * 0.25), light, r * 0.07, opacity)  # Crown centre point.
		"wood":  # Stacked timber logs.
			_circle(canvas, center, Vector2(-r * 0.31, r * 0.14), r * 0.3, Color("6f4a2f"), opacity)  # Lower-left log bark.
			_circle(canvas, center, Vector2(-r * 0.31, r * 0.14), r * 0.21, tint, opacity)  # Cut timber end.
			_circle(canvas, center, Vector2(r * 0.22, r * 0.15), r * 0.3, Color("7b5234"), opacity)  # Lower-right log bark.
			_circle(canvas, center, Vector2(r * 0.22, r * 0.15), r * 0.21, tint.lightened(0.08), opacity)  # Cut timber end.
			_circle(canvas, center, Vector2(-r * 0.05, -r * 0.2), r * 0.3, Color("815737"), opacity)  # Top log bark.
			_circle(canvas, center, Vector2(-r * 0.05, -r * 0.2), r * 0.21, tint.lightened(0.15), opacity)  # Top cut timber.
			_circle(canvas, center, Vector2(-r * 0.05, -r * 0.2), r * 0.09, Color("855a38"), opacity)  # Growth ring.
		"stone":  # Dressed masonry blocks.
			_poly(canvas, center, [Vector2(-r * 0.61, r * 0.12), Vector2(-r * 0.12, r * 0.02), Vector2(-r * 0.03, r * 0.54), Vector2(-r * 0.5, r * 0.6)], tint.darkened(0.15), opacity)  # Lower-left stone.
			_poly(canvas, center, [Vector2(-r * 0.5, -r * 0.36), Vector2(r * 0.02, -r * 0.5), Vector2(r * 0.17, -r * 0.06), Vector2(-r * 0.32, r * 0.08)], tint.lightened(0.15), opacity)  # Upper stone.
			_poly(canvas, center, [Vector2(r * 0.1, -r * 0.16), Vector2(r * 0.62, -r * 0.2), Vector2(r * 0.68, r * 0.42), Vector2(r * 0.12, r * 0.51)], tint, opacity)  # Right stone.
			_line(canvas, center, Vector2(-r * 0.45, r * 0.22), Vector2(-r * 0.14, r * 0.17), light, r * 0.045, opacity * 0.6)  # Stone chisel highlight.
		_:  # Human portrait icons share common shoulders and head.
			var coat: Color = tint.darkened(0.25)  # Shared tunic base colour.
			_poly(canvas, center, [Vector2(-r * 0.48, r * 0.65), Vector2(-r * 0.38, r * 0.22), Vector2(-r * 0.15, r * 0.1), Vector2(r * 0.15, r * 0.1), Vector2(r * 0.38, r * 0.22), Vector2(r * 0.48, r * 0.65)], tint, opacity)  # Shoulders and tunic.
			_poly(canvas, center, [Vector2(-r * 0.14, r * 0.14), Vector2(0, r * 0.22), Vector2(r * 0.14, r * 0.14), Vector2(r * 0.08, r * 0.61), Vector2(-r * 0.08, r * 0.61)], coat, opacity)  # Tunic collar.
			_circle(canvas, center, Vector2(0, -r * 0.18), r * 0.3, skin, opacity)  # Face.
			_circle(canvas, center, Vector2(-r * 0.1, -r * 0.2), r * 0.033, dark, opacity)  # Left eye.
			_circle(canvas, center, Vector2(r * 0.1, -r * 0.2), r * 0.033, dark, opacity)  # Right eye.
			_line(canvas, center, Vector2(-r * 0.07, -r * 0.07), Vector2(r * 0.07, -r * 0.07), skin_shadow, r * 0.035, opacity)  # Simple mouth.
			if icon == "farmer":  # Straw hat and field tunic.
				_circle(canvas, center, Vector2(0, -r * 0.34), r * 0.35, Color("d9b45d"), opacity)  # Broad straw brim.
				_poly(canvas, center, [Vector2(-r * 0.24, -r * 0.37), Vector2(-r * 0.15, -r * 0.62), Vector2(r * 0.15, -r * 0.62), Vector2(r * 0.24, -r * 0.37)], Color("c69a49"), opacity)  # Straw hat crown.
				_line(canvas, center, Vector2(-r * 0.42, -r * 0.33), Vector2(r * 0.42, -r * 0.33), Color("7b5a30"), r * 0.05, opacity)  # Hat band.
				_line(canvas, center, Vector2(-r * 0.16, r * 0.19), Vector2(-r * 0.25, r * 0.59), Color("e3d28c"), r * 0.055, opacity)  # Left suspender.
				_line(canvas, center, Vector2(r * 0.16, r * 0.19), Vector2(r * 0.25, r * 0.59), Color("e3d28c"), r * 0.055, opacity)  # Right suspender.
			elif icon == "mason":  # Stone dust cap and leather apron.
				_poly(canvas, center, [Vector2(-r * 0.3, -r * 0.33), Vector2(-r * 0.2, -r * 0.55), Vector2(r * 0.2, -r * 0.55), Vector2(r * 0.3, -r * 0.33)], Color("7d858a"), opacity)  # Grey mason cap.
				_line(canvas, center, Vector2(-r * 0.31, -r * 0.33), Vector2(r * 0.31, -r * 0.33), dark, r * 0.07, opacity)  # Cap brim.
				_line(canvas, center, Vector2(-r * 0.15, r * 0.17), Vector2(-r * 0.21, r * 0.59), Color("9c6e43"), r * 0.09, opacity)  # Leather apron strap.
				_line(canvas, center, Vector2(r * 0.15, r * 0.17), Vector2(r * 0.21, r * 0.59), Color("9c6e43"), r * 0.09, opacity)  # Leather apron strap.
				_line(canvas, center, Vector2(-r * 0.23, r * 0.34), Vector2(r * 0.23, r * 0.34), Color("8c603b"), r * 0.09, opacity)  # Apron bib line.
			elif icon == "healer":  # Green hood and white healing cross.
				_circle(canvas, center, Vector2(0, -r * 0.2), r * 0.38, tint.darkened(0.12), opacity)  # Rounded herbal hood.
				_circle(canvas, center, Vector2(0, -r * 0.18), r * 0.29, skin, opacity)  # Face inside hood.
				_circle(canvas, center, Vector2(0, -r * 0.2), r * 0.05, dark, opacity)  # Right eye accent.
				_line(canvas, center, Vector2(-r * 0.24, r * 0.26), Vector2(r * 0.24, r * 0.26), light, r * 0.075, opacity)  # Cross horizontal arm.
				_line(canvas, center, Vector2(-r * 0.06, r * 0.15), Vector2(-r * 0.06, r * 0.46), light, r * 0.075, opacity)  # Cross vertical arm.
			elif icon == "guard":  # Guard helm and red surcoat.
				_poly(canvas, center, [Vector2(-r * 0.33, -r * 0.18), Vector2(-r * 0.23, -r * 0.48), Vector2(r * 0.23, -r * 0.48), Vector2(r * 0.33, -r * 0.18)], Color("9ba9b3"), opacity)  # Steel helmet.
				_line(canvas, center, Vector2(-r * 0.32, -r * 0.17), Vector2(r * 0.32, -r * 0.17), dark, r * 0.085, opacity)  # Helmet nose guard.
				_line(canvas, center, Vector2(0, -r * 0.35), Vector2(0, r * 0.04), Color("5e7180"), r * 0.075, opacity)  # Helmet centre ridge.
				_poly(canvas, center, [Vector2(-r * 0.12, r * 0.14), Vector2(r * 0.12, r * 0.14), Vector2(r * 0.18, r * 0.6), Vector2(-r * 0.18, r * 0.6)], Color("8e3c39"), opacity)  # Red guard tabard.
				_circle(canvas, center, Vector2(0, r * 0.38), r * 0.055, Color("d9ad56"), opacity)  # Gold tabard emblem.
			elif icon == "cook":  # Cook with tall white cap and pale apron.
				_circle(canvas, center, Vector2(-r * 0.16, -r * 0.48), r * 0.19, Color("f1e7d1"), opacity)  # Left puff of chef hat.
				_circle(canvas, center, Vector2(r * 0.16, -r * 0.48), r * 0.19, Color("f4ecd9"), opacity)  # Right puff of chef hat.
				_circle(canvas, center, Vector2(0, -r * 0.57), r * 0.22, Color("fbf4e3"), opacity)  # Top puff of chef hat.
				_poly(canvas, center, [Vector2(-r * 0.22, -r * 0.36), Vector2(r * 0.22, -r * 0.36), Vector2(r * 0.26, -r * 0.16), Vector2(-r * 0.26, -r * 0.16)], Color("f0e5cc"), opacity)  # White hat band.
				_line(canvas, center, Vector2(-r * 0.25, -r * 0.17), Vector2(r * 0.25, -r * 0.17), Color("c7b89d"), r * 0.045, opacity)  # Hat band seam.
				_poly(canvas, center, [Vector2(-r * 0.23, r * 0.17), Vector2(r * 0.23, r * 0.17), Vector2(r * 0.3, r * 0.61), Vector2(-r * 0.3, r * 0.61)], Color("eadfc5"), opacity)  # Cook apron.
				_line(canvas, center, Vector2(-r * 0.16, r * 0.25), Vector2(-r * 0.21, r * 0.59), Color("c7b28c"), r * 0.06, opacity)  # Apron left tie.
				_line(canvas, center, Vector2(r * 0.16, r * 0.25), Vector2(r * 0.21, r * 0.59), Color("c7b28c"), r * 0.06, opacity)  # Apron right tie.
				_line(canvas, center, Vector2(-r * 0.19, r * 0.45), Vector2(r * 0.19, r * 0.45), Color("9b6f4b"), r * 0.1, opacity)  # Apron pocket band.
			elif icon == "carpenter":  # Carpenter with leather cap and tool belt.
				_circle(canvas, center, Vector2(0, -r * 0.34), r * 0.34, Color("8b6039"), opacity)  # Round leather work cap.
				_poly(canvas, center, [Vector2(-r * 0.22, -r * 0.38), Vector2(-r * 0.06, -r * 0.65), Vector2(r * 0.16, -r * 0.54), Vector2(r * 0.24, -r * 0.36)], Color("a67648"), opacity)  # Folded cap crown.
				_line(canvas, center, Vector2(-r * 0.33, -r * 0.32), Vector2(r * 0.33, -r * 0.32), Color("4e3522"), r * 0.07, opacity)  # Cap visor line.
				_line(canvas, center, Vector2(-r * 0.19, r * 0.21), Vector2(-r * 0.24, r * 0.58), Color("6f4a2f"), r * 0.085, opacity)  # Leather apron strap.
				_line(canvas, center, Vector2(r * 0.19, r * 0.21), Vector2(r * 0.24, r * 0.58), Color("6f4a2f"), r * 0.085, opacity)  # Leather apron strap.
				_line(canvas, center, Vector2(-r * 0.27, r * 0.46), Vector2(r * 0.27, r * 0.46), Color("c29a62"), r * 0.08, opacity)  # Tool belt.
				_line(canvas, center, Vector2(r * 0.17, r * 0.35), Vector2(r * 0.34, r * 0.59), Color("cfd3d1"), r * 0.075, opacity)  # Small saw blade.
			elif icon == "merchant":  # Prosperous merchant with plum cap, feather and gold collar.
				_circle(canvas, center, Vector2(0, -r * 0.4), r * 0.34, tint.darkened(0.2), opacity)  # Wide beret brim.
				_poly(canvas, center, [Vector2(-r * 0.22, -r * 0.43), Vector2(-r * 0.1, -r * 0.69), Vector2(r * 0.2, -r * 0.62), Vector2(r * 0.27, -r * 0.4)], tint, opacity)  # Soft merchant cap.
				_line(canvas, center, Vector2(-r * 0.35, -r * 0.4), Vector2(r * 0.35, -r * 0.4), Color("5e3e6a"), r * 0.065, opacity)  # Hat brim.
				_poly(canvas, center, [Vector2(r * 0.1, -r * 0.50), Vector2(r * 0.43, -r * 0.75), Vector2(r * 0.3, -r * 0.47), Vector2(r * 0.16, -r * 0.38)], light, opacity)  # Tall creamy feather.
				_circle(canvas, center, Vector2(0, r * 0.38), r * 0.115, Color("d9ad56"), opacity)  # Gold medallion.
				_line(canvas, center, Vector2(-r * 0.24, r * 0.21), Vector2(r * 0.24, r * 0.21), Color("d9ad56"), r * 0.07, opacity)  # Gold collar trim.
			elif icon == "brewer":  # Brewer with warm scarf and a foaming tankard.
				_circle(canvas, center, Vector2(0, -r * 0.35), r * 0.31, Color("8d613d"), opacity)  # Warm brown brewer's cap.
				_line(canvas, center, Vector2(-r * 0.29, -r * 0.33), Vector2(r * 0.29, -r * 0.33), Color("5d3e27"), r * 0.065, opacity)  # Cap headband.
				_poly(canvas, center, [Vector2(-r * 0.26, -r * 0.12), Vector2(r * 0.26, -r * 0.12), Vector2(r * 0.2, r * 0.25), Vector2(-r * 0.2, r * 0.25)], Color("a87946"), opacity)  # Full brewer's beard.
				_poly(canvas, center, [Vector2(-r * 0.15, r * 0.27), Vector2(r * 0.15, r * 0.27), Vector2(r * 0.18, r * 0.59), Vector2(-r * 0.18, r * 0.59)], Color("d5b786"), opacity)  # Apron front.
				_poly(canvas, center, [Vector2(-r * 0.46, r * 0.25), Vector2(-r * 0.22, r * 0.25), Vector2(-r * 0.25, r * 0.61), Vector2(-r * 0.43, r * 0.61)], Color("b38a55"), opacity)  # Wooden tankard body.
				_circle(canvas, center, Vector2(-r * 0.34, r * 0.21), r * 0.17, Color("f2e2b6"), opacity)  # Frothy tankard head.
				_line(canvas, center, Vector2(-r * 0.21, r * 0.38), Vector2(-r * 0.43, r * 0.38), Color("6e4b2c"), r * 0.065, opacity)  # Tankard hoop.
			elif icon == "spearman":  # Foot soldier with kettle helm and upright spear.
				_circle(canvas, center, Vector2(0, -r * 0.38), r * 0.37, Color("8c9aa4"), opacity)  # Wide kettle helmet brim.
				_poly(canvas, center, [Vector2(-r * 0.24, -r * 0.4), Vector2(-r * 0.14, -r * 0.63), Vector2(r * 0.14, -r * 0.63), Vector2(r * 0.24, -r * 0.4)], Color("a8b6c0"), opacity)  # Raised helmet crown.
				_line(canvas, center, Vector2(-r * 0.35, -r * 0.38), Vector2(r * 0.35, -r * 0.38), dark, r * 0.075, opacity)  # Helmet rim.
				_circle(canvas, center, Vector2(-r * 0.34, r * 0.38), r * 0.2, Color("748286"), opacity)  # Round shield boss.
				_circle(canvas, center, Vector2(-r * 0.34, r * 0.38), r * 0.1, Color("c0a264"), opacity)  # Shield boss center.
				_line(canvas, center, Vector2(r * 0.46, r * 0.68), Vector2(r * 0.46, -r * 0.68), Color("8a623e"), r * 0.065, opacity)  # Wooden spear shaft.
				_poly(canvas, center, [Vector2(r * 0.46, -r * 0.76), Vector2(r * 0.39, -r * 0.5), Vector2(r * 0.46, -r * 0.55), Vector2(r * 0.53, -r * 0.5)], Color("c8d2d8"), opacity)  # Spearhead.
				_line(canvas, center, Vector2(-r * 0.12, r * 0.22), Vector2(r * 0.18, r * 0.22), Color("d0b887"), r * 0.07, opacity)  # Leather strap.
			elif icon == "archer":  # Green-hooded archer with a drawn yew bow.
				_circle(canvas, center, Vector2(0, -r * 0.34), r * 0.36, Color("5f7e56"), opacity)  # Pointed archer hood brim.
				_poly(canvas, center, [Vector2(-r * 0.24, -r * 0.36), Vector2(-r * 0.05, -r * 0.68), Vector2(r * 0.12, -r * 0.55), Vector2(r * 0.24, -r * 0.36)], Color("78996a"), opacity)  # Folded green cap.
				_line(canvas, center, Vector2(-r * 0.33, -r * 0.33), Vector2(r * 0.33, -r * 0.33), dark, r * 0.07, opacity)  # Hood band.
				canvas.draw_arc(center + Vector2(r * 0.37, 0.0), r * 0.48, -PI * 0.48, PI * 0.48, 18, _fade(Color("d2a35f"), opacity), maxf(1.2, r * 0.07), 1)  # Curved yew bow.
				_line(canvas, center, Vector2(r * 0.37, -r * 0.48), Vector2(r * 0.37, r * 0.48), light, r * 0.035, opacity)  # Bow string.
				_line(canvas, center, Vector2(r * 0.37, 0.0), Vector2(-r * 0.2, 0.0), Color("a37b4c"), r * 0.05, opacity)  # Arrow shaft and quiver detail.
				_circle(canvas, center, Vector2(-r * 0.38, r * 0.36), r * 0.14, Color("8d6a42"), opacity)  # Hip quiver.
			else:  # Mounted knight with great helm and armoured mantle.
				_poly(canvas, center, [Vector2(-r * 0.55, r * 0.62), Vector2(-r * 0.4, r * 0.2), Vector2(-r * 0.15, r * 0.12), Vector2(r * 0.15, r * 0.12), Vector2(r * 0.4, r * 0.2), Vector2(r * 0.55, r * 0.62)], Color("77818e"), opacity)  # Steel pauldrons.
				_circle(canvas, center, Vector2(0, -r * 0.2), r * 0.31, Color("aeb7bf"), opacity)  # Great helm.
				_line(canvas, center, Vector2(0, -r * 0.5), Vector2(0, r * 0.02), dark, r * 0.075, opacity)  # Visor ridge.
				_line(canvas, center, Vector2(-r * 0.24, -r * 0.21), Vector2(r * 0.24, -r * 0.21), dark, r * 0.085, opacity)  # Eye slit.
				_poly(canvas, center, [Vector2(-r * 0.11, -r * 0.48), Vector2(-r * 0.28, -r * 0.78), Vector2(r * 0.1, -r * 0.64), Vector2(r * 0.22, -r * 0.48)], Color("a94a3f"), opacity)  # Crimson helmet plume.
				_line(canvas, center, Vector2(-r * 0.18, r * 0.21), Vector2(r * 0.18, r * 0.21), Color("d9ad56"), r * 0.07, opacity)  # Gold breastplate trim.
				_circle(canvas, center, Vector2(0, r * 0.38), r * 0.075, Color("d9ad56"), opacity)  # Breastplate emblem.
