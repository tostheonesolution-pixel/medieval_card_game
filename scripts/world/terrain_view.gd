extends Node2D  # Purely 2D canvas item that displays outer ocean, the baked island and its fine-grain overlay.
class_name TerrainView  # Global class name for the terrain presentation node.

var _base_texture: Texture2D = null  # Baked RGBA island raster with alpha-feathered deep-ocean borders.
var _ocean_texture: Texture2D = null  # Seamless deep-ocean tile repeated across the full navigable world.
var _detail_texture: Texture2D = null  # Seamless fine-grain texture layered above the whole world.
var _island_size: float = 0.0  # Side length of the generated island square in world units.
var _island_origin: Vector2 = Vector2.ZERO  # Top-left world position where the generated island is drawn.
var _world_extent: float = 0.0  # Side length of the full navigable world including outer ocean.
var _texture_resolution: int = 0  # Texel side length of the baked island terrain.
var _detail_overlay: TerrainDetailOverlay = null  # Child canvas item responsible for crisp grain across the whole world.


# Assigns ocean, island and detail resources and recreates the tiled grain child layer.
func configure(base_texture: Texture2D, ocean_texture: Texture2D, detail_texture: Texture2D, island_size: float, island_origin: Vector2, world_extent: float, texture_resolution: int) -> void:  # Install finished terrain and ocean textures for presentation.
	_base_texture = base_texture  # Store the baked island raster.
	_ocean_texture = ocean_texture  # Store the seamless outer-ocean tile.
	_detail_texture = detail_texture  # Store the seamless detail tile.
	_island_size = island_size  # Record how large the generated island square is in world units.
	_island_origin = island_origin  # Record where the island begins inside the expanded world.
	_world_extent = world_extent  # Record the full navigable world size.
	_texture_resolution = texture_resolution  # Remember the island texel resolution for diagnostics.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # Smoothly magnify rasters and ocean tiles between texels.
	if _detail_overlay != null:  # Remove a previous overlay when reconfiguring an existing view.
		_detail_overlay.queue_free()  # Release the old overlay safely after the current frame.
		_detail_overlay = null  # Clear the stale reference immediately.
	if detail_texture != null:  # Only create the overlay when a detail texture was supplied.
		_detail_overlay = TerrainDetailOverlay.new()  # Create the 2D-only grain layer.
		_detail_overlay.name = "DetailOverlay"  # Give the grain child a stable scene-tree name.
		_detail_overlay.configure(detail_texture, world_extent)  # Cover the full expanded world so island and outer ocean share one grain field.
		add_child(_detail_overlay)  # Attach the overlay above the ocean and island draw.
	queue_redraw()  # Schedule the layered terrain redraw.


# Reports the layered presentation resources and geometry for diagnostics and headless tests.
func get_presentation_state() -> Dictionary:  # Expose read-only state for tests and diagnostics.
	return {  # Named fields keep diagnostics easy to inspect.
		"has_base_texture": int(_base_texture != null),  # Integer one when the island texture exists.
		"has_ocean_texture": int(_ocean_texture != null),  # Integer one when the outer-ocean tile exists.
		"has_detail_texture": int(_detail_texture != null),  # Integer one when the detail texture exists.
		"has_detail_overlay": int(_detail_overlay != null),  # Integer one when the grain child exists.
		"island_size": _island_size,  # World-unit side length of the generated island square.
		"island_origin": _island_origin,  # Top-left world position of the generated island.
		"world_extent": _world_extent,  # Full navigable world side length including outer ocean.
		"texture_resolution": _texture_resolution,  # Baked island raster resolution currently presented.
	}  # End of presentation state dictionary.


# Draws seamless outer ocean below the alpha-feathered island so no rectangular boundary or empty background can appear.
func _draw() -> void:  # Canvas callback for the layered world backdrop and island.
	if _ocean_texture != null and _world_extent > 0.0:  # Draw the continuous ocean backdrop first whenever it is available.
		var tile_world_size: float = float(_ocean_texture.get_width()) * TerrainOceanBaker.WORLD_TEXEL_SIZE  # World units covered by one full ocean tile.
		var tile_count: int = int(ceil(_world_extent / tile_world_size))  # Number of repeated tiles needed along each world axis.
		for tile_y: int in range(tile_count):  # Walk every row of ocean tiles.
			for tile_x: int in range(tile_count):  # Walk every column of ocean tiles.
				var tile_rect: Rect2 = Rect2(float(tile_x) * tile_world_size, float(tile_y) * tile_world_size, tile_world_size, tile_world_size)  # World rectangle covered by this repeated tile.
				draw_texture_rect(_ocean_texture, tile_rect, 0)  # Draw one opaque ocean tile at native tiling scale.
	if _base_texture != null and _island_size > 0.0:  # Draw the generated island above the outer ocean when available.
		draw_texture_rect(_base_texture, Rect2(_island_origin, Vector2(_island_size, _island_size)), 0)  # Stretch the feathered island raster across its centered world square.
