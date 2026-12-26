extends Node2D  # Purely 2D world-space layer for placed buildings, snap grid and translucent placement preview.
class_name BuildingPlacementLayer  # Global class name for the construction world renderer.

var _manager: ConstructionManager = null  # Owning construction system providing state and catalog data.
var _sprite_cache: WorldCardSpriteCache = null  # Runtime texture cache for repeated completed cards.


# Connects this renderer to the construction manager without taking ownership of gameplay logic.
func configure(manager: ConstructionManager) -> void:  # Attach the state owner before drawing.
	_manager = manager  # Keep the manager pointer for redraws.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # Smoothly filter supersampled cached card textures.
	if _sprite_cache == null:  # Install cache once per renderer.
		_sprite_cache = WorldCardSpriteCache.new()  # Runtime-only helper child.
		_sprite_cache.name = "CardSpriteCache"  # Stable name for diagnostics.
		add_child(_sprite_cache)  # Keep viewport textures alive for cache lifetime.
		_sprite_cache.configure(self)  # Bind redraw callback.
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
		var building_footprint: Vector2 = Vector2(placed_cells) * grid  # Oriented world footprint.
		if _sprite_cache == null or _sprite_cache.draw_building(self, center, building_footprint, definition, plot.rotation, 1.0, plot.construction_progress) == 0:  # One cached quad for completed buildings; live procedural art while under construction.
			WorldEntityArt.draw_building_card(self, center, building_footprint, definition, plot.rotation, 1.0, plot.construction_progress)  # Procedural fallback or active construction stage.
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
		var entry_footprint: Vector2 = Vector2(entry.grid_size) * grid  # Native entry card footprint.
		if _sprite_cache == null or _sprite_cache.draw_entry(self, entity_center, entry_footprint, entry, 1.0) == 0:  # Reuse baked card texture; one draw call per repeated unit.
			WorldEntityArt.draw_entry_card(self, entity_center, entry_footprint, entry, 1.0)  # Procedural fallback until first bake completes.
	if _manager.placement_active == 1 and (_manager.selected_definition != null or _manager.selected_entry != null):  # Draw the mouse-attached card ghost.
		var preview_kind: String = _manager.placement_kind  # Active building or entry placement path.
		var cells: Vector2i = _manager.get_active_cells()  # Oriented active footprint in grid cells.
		var footprint: Vector2 = Vector2(cells) * grid  # World footprint of the selected card.
		var preview_center: Vector2 = origin + (Vector2(_manager.preview_grid) + Vector2(cells) * 0.5) * grid  # Snapped footprint center in world space.
		var dragging: int = _manager.drag_active  # Integer one while held by mouse.
		var ghost_opacity: float = 0.56 if dragging == 1 else 0.70  # Drag ghost is noticeably translucent; click previews remain slightly clearer.
		if preview_kind == "entry":  # Person, food, or unit card preview.
			if _sprite_cache == null or _sprite_cache.draw_entry(self, preview_center, footprint, _manager.selected_entry, ghost_opacity) == 0:  # Cached texture modulated with translucent ghost alpha.
				WorldEntityArt.draw_entry_card(self, preview_center, footprint, _manager.selected_entry, ghost_opacity)  # Procedural human/animal/food/resource ghost.
		else:  # Building card preview.
			var ghost_progress: float = 1.0  # New buildings show complete card art as placement preview.
			if _manager.drag_active == 1 and _manager.drag_mode == "move_building":  # Relocated existing building keeps its real construction stage.
				var source_plot: PlacedBuilding = _manager.placed.get(_manager.drag_source_uid, null) as PlacedBuilding  # Lifted record.
				if source_plot != null:  # Preserve unfinished stage visually while moving.
					ghost_progress = source_plot.construction_progress  # Show same stage at target.
			if _sprite_cache == null or _sprite_cache.draw_building(self, preview_center, footprint, _manager.selected_definition, _manager.rotation, ghost_opacity, ghost_progress) == 0:  # Completed cards use the cached quad with alpha modulation.
				WorldEntityArt.draw_building_card(self, preview_center, footprint, _manager.selected_definition, _manager.rotation, ghost_opacity, ghost_progress)  # Procedural ghost, also used for unfinished stages.
		var valid_state: int = _manager.preview_valid  # Read integer placement validity.
		var pulse: float = 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.0045) if dragging == 1 else 0.4  # Gentle smooth breathing while held.
		var glow_rgb: Color = Color(0.20, 0.92, 0.46) if valid_state == 1 else Color(1.0, 0.20, 0.16)  # Green valid / red invalid hue.
		var tint: Color = Color(glow_rgb.r, glow_rgb.g, glow_rgb.b, 0.22) if valid_state == 1 else Color(glow_rgb.r, glow_rgb.g, glow_rgb.b, 0.25)  # Translucent status wash lets ghost art remain readable.
		var border: Color = Color(0.50, 1.0, 0.64, 1.0) if valid_state == 1 else Color(1.0, 0.37, 0.32, 1.0)  # Bright crisp footprint outline.
		var preview_rect: Rect2 = Rect2(preview_center - footprint * 0.5, footprint)  # World rectangle covered by the rotated footprint.
		var halo_outer: float = (7.0 + 1.8 * pulse) / zoom_value  # World-space outer glow screen-constant width.
		var halo_inner: float = 3.4 / zoom_value  # Closer concentrated glow hugging footprint.
		var border_width: float = 2.6 / zoom_value  # Crisp two-and-a-half-pixel screen outline at every zoom.
		draw_rect(preview_rect.grow(halo_outer), Color(glow_rgb.r, glow_rgb.g, glow_rgb.b, 0.055 + 0.035 * pulse), 1)  # Wide soft outer validity aura.
		draw_rect(preview_rect.grow(halo_inner), Color(glow_rgb.r, glow_rgb.g, glow_rgb.b, 0.11 + 0.05 * pulse), 1)  # Inner halo glow.
		draw_rect(preview_rect, tint, 1)  # Overlay transparent green or red validity tint.
		draw_rect(preview_rect, border, 0, border_width)  # Bright footprint border.
		draw_rect(preview_rect.grow(1.4 / zoom_value), Color(border.r, border.g, border.b, 0.28), 0, maxf(0.8, 1.1 / zoom_value))  # Soft secondary rim.
		var bracket: float = 13.0 / zoom_value  # Screen-constant corner bracket arm length.
		for corner_index: int in range(4):  # Mark all four snapped corners with clean L brackets.
			var corner: Vector2 = preview_rect.position + Vector2(float(corner_index % 2) * footprint.x, float(corner_index / 2) * footprint.y)  # Compute each corner in world space.
			var direction_x: float = 1.0 if corner_index % 2 == 0 else -1.0  # Bracket extends inward horizontally.
			var direction_y: float = 1.0 if corner_index < 2 else -1.0  # Bracket extends inward vertically.
			draw_line(corner, corner + Vector2(direction_x * bracket, 0.0), border, border_width)  # Horizontal bracket arm.
			draw_line(corner, corner + Vector2(0.0, direction_y * bracket), border, border_width)  # Vertical bracket arm.
		var marker_radius: float = minf(10.0 / zoom_value, minf(footprint.x, footprint.y) * 0.16)  # Clear validity emblem bounded by footprint size.
		if dragging == 1 and marker_radius >= 1.5 / zoom_value:  # Draw larger emblem on drag ghosts at usable zoom.
			var marker_center: Vector2 = preview_rect.position + Vector2(1.0, 1.0) * marker_radius * 1.9  # Inset corner emblem without hiding building art.
			var marker_width: float = maxf(1.4, 2.1 / zoom_value)  # Screen-readable check/cross stroke.
			draw_circle(marker_center, marker_radius, Color(0.045, 0.05, 0.045, 0.88))  # Dark medallion backing.
			draw_arc(marker_center, marker_radius, 0.0, TAU, 24, border, marker_width, 1)  # Colored status ring.
			if valid_state == 1:  # Green check emblem.
				draw_polyline(PackedVector2Array([marker_center + Vector2(-0.43, 0.02) * marker_radius, marker_center + Vector2(-0.12, 0.34) * marker_radius, marker_center + Vector2(0.48, -0.34) * marker_radius]), border, marker_width, 1)  # Crisp valid check.
			else:  # Red cross emblem.
				draw_line(marker_center + Vector2(-0.34, -0.34) * marker_radius, marker_center + Vector2(0.34, 0.34) * marker_radius, border, marker_width, 1)  # Cross stroke one.
				draw_line(marker_center + Vector2(0.34, -0.34) * marker_radius, marker_center + Vector2(-0.34, 0.34) * marker_radius, border, marker_width, 1)  # Cross stroke two.
