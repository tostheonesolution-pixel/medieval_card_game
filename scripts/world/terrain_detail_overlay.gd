extends Node2D  # Lightweight 2D canvas item that draws the tiled grain texture over the world.
class_name TerrainDetailOverlay  # Global class name for the crisp surface-grain layer.

const OVERLAY_WORLD_TEXEL_SIZE: float = 2.0  # Each grain texel covers this many world units to match the baked terrain density.

var _texture: Texture2D = null  # Seamless RGBA grain tile supplied by TerrainDetailBaker.
var _world_size: float = 0.0  # Side length of the square world in world units.


# Stores the overlay texture and configures linear filtered texture repetition.
func configure(texture: Texture2D, world_size: float) -> void:  # Prepare the overlay for drawing.
	_texture = texture  # Keep the overlay tile alive as long as this node exists.
	_world_size = world_size  # Cover the entire generated world square.
	scale = Vector2(OVERLAY_WORLD_TEXEL_SIZE, OVERLAY_WORLD_TEXEL_SIZE)  # Match the base raster density so grain stays visible at gameplay zoom.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # Keep the tile smooth at every camera zoom.
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED  # Wrap the tile seamlessly across the world.
	queue_redraw()  # Request a redraw using the new texture.


# Draws the seamless grain tile repeatedly across the whole world rectangle.
func _draw() -> void:  # Canvas callback that issues the tiled draw command.
	if _texture != null and _world_size > 0.0:  # Only draw after a texture and world size exist.
		var local_size: float = _world_size / OVERLAY_WORLD_TEXEL_SIZE  # Local rectangle size after the node scale is applied.
		draw_texture_rect(_texture, Rect2(Vector2.ZERO, Vector2(local_size, local_size)), 1)  # Integer state one tiles the grain across the full world rectangle.
