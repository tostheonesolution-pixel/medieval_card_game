extends RefCounted  # Reference-counted generator for the seamless open-ocean backdrop around the island.
class_name TerrainOceanBaker  # Global class name for the outer ocean texture baker.

# The tile is repeated across the expanded world, so every octave wraps seamlessly at the tile border.
const TILE_SIZE: int = 1024  # Square tile side in texels; drawn at two world units per texel.
const WORLD_TEXEL_SIZE: float = 2.0  # World units covered by one ocean texel.
const OCTAVE_ONE_LATTICE: int = 16  # Coarse lattice producing broad slow ocean swells.
const OCTAVE_TWO_LATTICE: int = 32  # Medium lattice producing overlapping current bands.
const OCTAVE_THREE_LATTICE: int = 64  # Fine lattice breaking up current shapes.
const OCTAVE_FOUR_LATTICE: int = 128  # Very fine lattice adding small ripples.
const OCTAVE_ONE_STRENGTH: float = 0.46  # Contribution of the broad swell layer.
const OCTAVE_TWO_STRENGTH: float = 0.27  # Contribution of the medium current layer.
const OCTAVE_THREE_STRENGTH: float = 0.17  # Contribution of the fine ripple layer.
const OCTAVE_FOUR_STRENGTH: float = 0.10  # Contribution of the smallest ripple layer.
const VALUE_CONTRAST: float = 1.85  # Expand the mid-range of the noise field into richer tone variation.
const HASH_MASK: int = 0x7FFFFFFF  # Positive-bit mask used for deterministic lattice seeds.

# The outer sea uses the same deep navy family as the terrain rasterizer border so the alpha-feathered island blends invisibly.
const OCEAN_DEEP_COLOR: Color = Color("061a29")  # Abyssal navy for the darkest current troughs, matched to the island's deep-water border.
const OCEAN_OPEN_COLOR: Color = Color("09273a")  # Typical open-water blue-teal, only slightly lighter than abyssal water.
const OCEAN_SWELL_COLOR: Color = Color("0d354a")  # Broad ocean swell kept subtle to avoid visible pattern repetition.
const OCEAN_CREST_COLOR: Color = Color("19566b")  # Soft brighter crest highlights on the largest swells.

var texture: ImageTexture = null  # Finished seamless RGBA tile repeated across the outer world.
var bake_msec: int = 0  # Time spent generating and uploading the ocean tile.


# Generates a seamless, softly patterned deep-ocean tile for the area surrounding the island.
func bake() -> void:  # Build the outer ocean texture once before the world becomes playable.
	var started_msec: int = Time.get_ticks_msec()  # Time the ocean tile generation for diagnostics.
	var sample_count: int = TILE_SIZE * TILE_SIZE  # Total texels in the square ocean tile.
	var water_values: PackedFloat32Array = PackedFloat32Array()  # Accumulated periodic noise field driving current colour.
	water_values.resize(sample_count)  # Allocate one float sample per ocean texel.
	var base_seed: int = TerrainProfile.WORLD_SEED + 1409  # Distinct deterministic seed for the outer ocean.
	_accumulate_octave(water_values, TILE_SIZE, OCTAVE_ONE_LATTICE, OCTAVE_ONE_STRENGTH, base_seed)  # Add broad wrapped ocean swells.
	_accumulate_octave(water_values, TILE_SIZE, OCTAVE_TWO_LATTICE, OCTAVE_TWO_STRENGTH, base_seed + 19)  # Add medium wrapped currents.
	_accumulate_octave(water_values, TILE_SIZE, OCTAVE_THREE_LATTICE, OCTAVE_THREE_STRENGTH, base_seed + 41)  # Add fine wrapped ripples.
	_accumulate_octave(water_values, TILE_SIZE, OCTAVE_FOUR_LATTICE, OCTAVE_FOUR_STRENGTH, base_seed + 73)  # Add small wrapped wave texture.
	var pixels: PackedByteArray = PackedByteArray()  # Destination RGBA8 buffer for the tile.
	pixels.resize(sample_count * 4)  # Four colour channels for every ocean texel.
	var write_index: int = 0  # Current byte offset in the destination buffer.
	for sample_index: int in range(sample_count):  # Convert every periodic water sample into a natural deep-sea colour.
		var field_value: float = clampf((water_values[sample_index] - 0.5) * VALUE_CONTRAST + 0.5, 0.0, 1.0)  # Normalize and contrast the swell field.
		var color: Color = OCEAN_DEEP_COLOR.lerp(OCEAN_OPEN_COLOR, smoothstep(0.24, 0.62, field_value))  # Dark troughs blend into normal open water.
		color = color.lerp(OCEAN_SWELL_COLOR, smoothstep(0.55, 0.82, field_value) * 0.48)  # Broad lighter swells lift the sea surface gently.
		color = color.lerp(OCEAN_CREST_COLOR, smoothstep(0.78, 0.95, field_value) * 0.24)  # Rare soft crests add wave rhythm without bright patches.
		pixels[write_index] = int(color.r * 255.0 + 0.5)  # Store underwater red as an unsigned byte.
		pixels[write_index + 1] = int(color.g * 255.0 + 0.5)  # Store underwater green as an unsigned byte.
		pixels[write_index + 2] = int(color.b * 255.0 + 0.5)  # Store underwater blue as an unsigned byte.
		pixels[write_index + 3] = 255  # The outer ocean tile is completely opaque.
		write_index += 4  # Advance to the next RGBA texel.
	var ocean_image: Image = Image.create_from_data(TILE_SIZE, TILE_SIZE, 0, Image.FORMAT_RGBA8, pixels)  # Wrap the finished tile in a Godot image.
	texture = ImageTexture.create_from_image(ocean_image)  # Upload the seamless ocean tile to texture memory.
	bake_msec = Time.get_ticks_msec() - started_msec  # Record how long the ocean tile took to generate.


# Adds one octave of periodic wrapped value noise to the water field.
func _accumulate_octave(output: PackedFloat32Array, tile_size: int, lattice_size: int, strength: float, seed_value: int) -> void:  # Sum a tileable bilinear noise octave into output.
	var lattice_values: PackedFloat32Array = PackedFloat32Array()  # Control values at periodic lattice corners.
	lattice_values.resize(lattice_size * lattice_size)  # One float per lattice corner.
	var random: RandomNumberGenerator = RandomNumberGenerator.new()  # Deterministic random source for corner values.
	random.seed = seed_value & HASH_MASK  # Seed the generator with a positive integer.
	for corner_index: int in range(lattice_values.size()):  # Fill every lattice corner.
		lattice_values[corner_index] = random.randf()  # Assign a value between zero and one.
	var scale: float = float(lattice_size) / float(tile_size)  # Convert tile texels to lattice coordinates.
	for y: int in range(tile_size):  # Visit every tile row.
		var lattice_y: float = float(y) * scale  # Continuous vertical lattice coordinate.
		var y0: int = int(floor(lattice_y)) % lattice_size  # Wrapped top lattice row.
		var y1: int = (y0 + 1) % lattice_size  # Wrapped bottom lattice row.
		var blend_y: float = lattice_y - floor(lattice_y)  # Fractional vertical position inside the lattice cell.
		blend_y = blend_y * blend_y * (3.0 - 2.0 * blend_y)  # Smoothstep interpolation hides the lattice grid.
		var row0_offset: int = y0 * lattice_size  # Buffer offset of the top lattice row.
		var row1_offset: int = y1 * lattice_size  # Buffer offset of the bottom lattice row.
		var output_row: int = y * tile_size  # Starting output buffer index for this tile row.
		for x: int in range(tile_size):  # Visit every tile column.
			var lattice_x: float = float(x) * scale  # Continuous horizontal lattice coordinate.
			var x0: int = int(floor(lattice_x)) % lattice_size  # Wrapped left lattice column.
			var x1: int = (x0 + 1) % lattice_size  # Wrapped right lattice column.
			var blend_x: float = lattice_x - floor(lattice_x)  # Fractional horizontal position inside the lattice cell.
			blend_x = blend_x * blend_x * (3.0 - 2.0 * blend_x)  # Smoothstep interpolation hides the lattice grid.
			var top_left: float = lattice_values[row0_offset + x0]  # Top-left corner value.
			var top_right: float = lattice_values[row0_offset + x1]  # Top-right corner value.
			var bottom_left: float = lattice_values[row1_offset + x0]  # Bottom-left corner value.
			var bottom_right: float = lattice_values[row1_offset + x1]  # Bottom-right corner value.
			var top_value: float = lerpf(top_left, top_right, blend_x)  # Interpolate along the top edge.
			var bottom_value: float = lerpf(bottom_left, bottom_right, blend_x)  # Interpolate along the bottom edge.
			var corner_value: float = lerpf(top_value, bottom_value, blend_y)  # Interpolate vertically between the edges.
			output[output_row + x] += corner_value * strength  # Accumulate the weighted periodic sample.
