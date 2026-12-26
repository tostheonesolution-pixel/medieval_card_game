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
	var view_size: Vector2 = _manager.camera.get_viewport_rect().size / zoom_value if _manager.camera != null else Vector2(4096.0, 4096.0)  # Visible world extent at current zoom.
	var view_rect: Rect2 = Rect2(_manager.camera.position - view_size * 0.5, view_size).grow(grid * 4.0) if _manager.camera != null else Rect2(origin, Vector2(TerrainProfile.WORLD_SIZE, TerrainProfile.WORLD_SIZE))  # Generous culling bounds including card shadows.
	if _manager.placement_active == 1:  # Show the invisible snap grid only during placement mode.
		var grid_color: Color = Color(1.0, 0.96, 0.82, 0.13)  # Subtle parchment-white grid lines.
		for line_index: int in range(129):  # Draw 128 cells across and down the generated island only.
			var offset: float = float(line_index) * grid  # World offset from the island origin.
			draw_line(origin + Vector2(offset, 0), origin + Vector2(offset, TerrainProfile.WORLD_SIZE), grid_color, maxf(0.7, 1.1 / zoom_value))  # Vertical grid line.
			draw_line(origin + Vector2(0, offset), origin + Vector2(TerrainProfile.WORLD_SIZE, offset), grid_color, maxf(0.7, 1.1 / zoom_value))  # Horizontal grid line.
	for item: Variant in _manager.placed.values():  # Draw every persistent placed building above the map.
		var plot: PlacedBuilding = item as PlacedBuilding  # Typed view of the record.
		if _manager.drag_active == 1 and _manager.drag_mode == "move_building" and plot.uid == _manager.drag_source_uid:  # Hide lifted original; preview represents it.
			continue  # Avoid drawing duplicate while dragging.
		var definition: BuildingDefinition = _manager.catalog.get_by_id(plot.definition_id)  # Resolve reusable building art and footprint data.
		if definition == null:  # Ignore unknown future/corrupt definitions safely.
			continue  # Leave the rest of the world renderable.
		var placed_cells: Vector2i = _manager.get_rotated_cells(definition, plot.rotation)  # Oriented footprint dimensions.
		var center: Vector2 = origin + (Vector2(plot.grid_x, plot.grid_y) + Vector2(placed_cells) * 0.5) * grid  # World center of the occupied footprint.
		var building_extent: Vector2 = Vector2(placed_cells) * grid  # World footprint for off-screen culling.
		if not view_rect.intersects(Rect2(center - building_extent * 0.5, building_extent)):  # Off-screen buildings consume neither draw calls nor temporary art objects.
			continue  # Data remains intact and draws immediately when panned into view.
		WorldEntityArt.draw_building_card(self, center, Vector2(placed_cells) * grid, definition, plot.rotation, 1.0, plot.construction_progress)  # Individual building card with stage art, scaffolding and progress until complete.
	for item: Variant in _manager.deployed.values():  # Draw every persistent person, food, and unit card.
		var entity: PlacedEntity = item as PlacedEntity  # Typed deployed card record.
		if _manager.drag_active == 1 and _manager.drag_mode == "move_entry" and entity.uid == _manager.drag_source_uid:  # Hide lifted entity until dropped/cancelled.
			continue  # Preview is the dragged card.
		var entry: MenuEntry = _manager.menu_catalog.get_by_id(entity.entry_id)  # Resolve card icon, tint, name and footprint.
		if entry == null:  # Ignore unknown future entries safely.
			continue  # Leave other cards renderable.
		var entity_center: Vector2 = origin + (Vector2(entity.grid_x, entity.grid_y) + Vector2(entry.grid_size) * 0.5) * grid  # World center of deployed entity footprint.
		var entity_extent: Vector2 = Vector2(entry.grid_size) * grid  # World footprint for off-screen culling.
		if not view_rect.intersects(Rect2(entity_center - entity_extent * 0.5, entity_extent)):  # Off-screen units/entities remain saved and culled without drawing.
			continue  # Panning back redraws them from complete in-memory data.
		WorldEntityArt.draw_entry_card(self, entity_center, Vector2(entry.grid_size) * grid, entry, 1.0)  # Individual people, food, or unit card on map.
	if _manager.placement_active == 1 and (_manager.selected_definition != null or _manager.selected_entry != null):  # Draw the mouse-attached card ghost.
		var preview_kind: String = _manager.placement_kind  # Active building or entry placement path.
		var cells: Vector2i = _manager.get_active_cells()  # Oriented active footprint in grid cells.
		var footprint: Vector2 = Vector2(cells) * grid  # World footprint of the selected card.
		var preview_center: Vector2 = origin + (Vector2(_manager.preview_grid) + Vector2(cells) * 0.5) * grid  # Snapped footprint center in world space.
		if preview_kind == "entry":  # Person, food, or unit card preview.
			WorldEntityArt.draw_entry_card(self, preview_center, footprint, _manager.selected_entry, 0.70)  # Translucent entry card ghost.
		else:  # Building card preview.
			var ghost_progress: float = 1.0  # New buildings show complete card art as placement preview.
			if _manager.drag_active == 1 and _manager.drag_mode == "move_building":  # Relocated existing building keeps its real construction stage.
				var source_plot: PlacedBuilding = _manager.placed.get(_manager.drag_source_uid, null) as PlacedBuilding  # Lifted record.
				if source_plot != null:  # Preserve unfinished stage visually while moving.
					ghost_progress = source_plot.construction_progress  # Show same stage at target.
			WorldEntityArt.draw_building_card(self, preview_center, footprint, _manager.selected_definition, _manager.rotation, 0.70, ghost_progress)  # Translucent building card ghost.
		var valid_state: int = _manager.preview_valid  # Read integer placement validity.
		var tint: Color = Color(0.25, 0.90, 0.45, 0.27) if valid_state == 1 else Color(0.95, 0.22, 0.20, 0.34)  # Green means valid and red means invalid.
		var border: Color = Color(0.50, 1.0, 0.63, 0.96) if valid_state == 1 else Color(1.0, 0.36, 0.32, 0.98)  # Strong outline communicates validity.
		var preview_rect: Rect2 = Rect2(preview_center - footprint * 0.5, footprint)  # World rectangle covered by the rotated footprint.
		draw_rect(preview_rect, tint, 1)  # Overlay transparent green or red validity tint.
		draw_rect(preview_rect, border, 0, maxf(1.6, 3.2 / zoom_value))  # Draw crisp footprint border.
		for corner_index: int in range(4):  # Mark snapped corners with small anchor squares.
			var corner: Vector2 = preview_rect.position + Vector2(float(corner_index % 2) * footprint.x, float(corner_index / 2) * footprint.y)  # Compute each corner in world space.
			draw_rect(Rect2(corner - Vector2.ONE * 4.0 / zoom_value, Vector2.ONE * 8.0 / zoom_value), border, 1)  # Small clear snap handle.
