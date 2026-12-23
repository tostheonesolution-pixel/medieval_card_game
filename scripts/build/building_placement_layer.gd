extends Node2D  # Purely 2D world-space layer for placed buildings, snap grid and translucent placement preview.
class_name BuildingPlacementLayer  # Global class name for the construction world renderer.

var _manager: ConstructionManager = null  # Owning construction system providing state and catalog data.


# Connects this renderer to the construction manager without taking ownership of gameplay logic.
func configure(manager: ConstructionManager) -> void:  # Attach the state owner before drawing.
	_manager = manager  # Keep the manager pointer for redraws.
	queue_redraw()  # Request the initial building rendering.


# Bridges viewport-local map input to the manager even when it is an autoload outside this SubViewport.
func _unhandled_input(event: InputEvent) -> void:  # World layer lives inside the same viewport as the camera and HUD.
	if _manager != null:  # Guard against input before configuration.
		_manager.handle_placement_input(event)  # Let the manager confirm, cancel or rotate the active placement.


# Paints placed buildings plus grid and preview overlays while placement is active.
func _draw() -> void:  # Render every persistent building and the live placement ghost.
	if _manager == null:  # Nothing can be drawn before configuration.
		return  # Skip an unconfigured layer safely.
	var origin: Vector2 = TerrainProfile.ISLAND_ORIGIN  # Existing generated island top-left in world space.
	var grid: float = BuildingCatalog.GRID_SIZE  # Existing placement grid cell size.
	var zoom_value: float = maxf(0.05, _manager.camera.zoom.x if _manager.camera != null else 1.0)  # Camera zoom used to keep line widths readable.
	if _manager.placement_active == 1:  # Show the invisible snap grid only during placement mode.
		var grid_color: Color = Color(1.0, 0.96, 0.82, 0.13)  # Subtle parchment-white grid lines.
		for line_index: int in range(129):  # Draw 128 cells across and down the generated island only.
			var offset: float = float(line_index) * grid  # World offset from the island origin.
			draw_line(origin + Vector2(offset, 0), origin + Vector2(offset, TerrainProfile.WORLD_SIZE), grid_color, maxf(0.7, 1.1 / zoom_value))  # Vertical grid line.
			draw_line(origin + Vector2(0, offset), origin + Vector2(TerrainProfile.WORLD_SIZE, offset), grid_color, maxf(0.7, 1.1 / zoom_value))  # Horizontal grid line.
	for item: Variant in _manager.placed.values():  # Draw every persistent placed building above the map.
		var plot: PlacedBuilding = item as PlacedBuilding  # Typed view of the record.
		var definition: BuildingDefinition = _manager.catalog.get_by_id(plot.definition_id)  # Resolve reusable building art and footprint data.
		if definition == null:  # Ignore unknown future/corrupt definitions safely.
			continue  # Leave the rest of the world renderable.
		var center: Vector2 = origin + (Vector2(plot.grid_x, plot.grid_y) + Vector2(definition.size) * 0.5) * grid  # World center of the unrotated footprint.
		BuildingArt.draw_building(self, center, Vector2(definition.size) * grid, definition.style, plot.rotation, 1.0, definition.roof_color, definition.wall_color)  # Render the top-down building illustration.
	if _manager.placement_active == 1 and _manager.selected_definition != null:  # Draw the mouse-attached ghost when a card is selected.
		var selected: BuildingDefinition = _manager.selected_definition  # Read the selected catalog definition.
		var cells: Vector2i = _manager.get_rotated_cells(selected, _manager.rotation)  # Rotated footprint width and height in cells.
		var footprint: Vector2 = Vector2(cells) * grid  # Rotated world footprint.
		var preview_center: Vector2 = origin + (Vector2(_manager.preview_grid) + Vector2(cells) * 0.5) * grid  # Snapped footprint center in world space.
		BuildingArt.draw_building(self, preview_center, Vector2(selected.size) * grid, selected.style, _manager.rotation, 0.70, selected.roof_color, selected.wall_color)  # Translucent building preview follows the snapped mouse cell.
		var valid_state: int = _manager.preview_valid  # Read integer placement validity.
		var tint: Color = Color(0.25, 0.90, 0.45, 0.27) if valid_state == 1 else Color(0.95, 0.22, 0.20, 0.34)  # Green means valid and red means invalid.
		var border: Color = Color(0.50, 1.0, 0.63, 0.96) if valid_state == 1 else Color(1.0, 0.36, 0.32, 0.98)  # Strong outline communicates validity.
		var preview_rect: Rect2 = Rect2(preview_center - footprint * 0.5, footprint)  # World rectangle covered by the rotated footprint.
		draw_rect(preview_rect, tint, 1)  # Overlay transparent green or red validity tint.
		draw_rect(preview_rect, border, 0, maxf(1.6, 3.2 / zoom_value))  # Draw crisp footprint border.
		for corner_index: int in range(4):  # Mark snapped corners with small anchor squares.
			var corner: Vector2 = preview_rect.position + Vector2(float(corner_index % 2) * footprint.x, float(corner_index / 2) * footprint.y)  # Compute each corner in world space.
			draw_rect(Rect2(corner - Vector2.ONE * 4.0 / zoom_value, Vector2.ONE * 8.0 / zoom_value), border, 1)  # Small clear snap handle.
