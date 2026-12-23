extends RefCounted  # Reference-counted generator for the crisp tiled surface-grain overlay.
class_name TerrainDetailBaker  # Global class name for the fine detail texture baker.

const OVERLAY_SIZE: int = 512  # Square tile side in texels, drawn at two world units per texel.
const OCTAVE_ONE_LATTICE: int = 64  # Coarse lattice controlling broad soft grain shapes.
const OCTAVE_TWO_LATTICE: int = 128  # Medium lattice adding finer mottled texture.
const OCTAVE_THREE_LATTICE: int = 256  # Fine lattice adding tiny crisp speckles.
const OCTAVE_ONE_STRENGTH: float = 0.48  # Contribution of the coarse lattice to the grain value.
const OCTAVE_TWO_STRENGTH: float = 0.31  # Contribution of the medium lattice.
const OCTAVE_THREE_STRENGTH: float = 0.21  # Contribution of the fine lattice.
const CONTRAST_GAIN: float = 2.15  # Expansion around mid-grey makes the grain visible without overwhelming terrain colours.
const HIGHLIGHT_ALPHA_MAX: int = 30  # Maximum opacity of sunlit grain flecks out of 255.
const SHADOW_ALPHA_MAX: int = 46  # Maximum opacity of dark grain flecks out of 255.
const HIGHLIGHT_RED: int = 255  # Warm white highlight red channel.
const HIGHLIGHT_GREEN: int = 250  # Warm white highlight green channel.
const HIGHLIGHT_BLUE: int = 230  # Warm white highlight blue channel.
const SHADOW_RED: int = 13  # Cool organic shadow red channel.
const SHADOW_GREEN: int = 19  # Cool organic shadow green channel.
const SHADOW_BLUE: int = 17  # Cool organic shadow blue channel.
const HASH_MASK: int = 0x7FFFFFFF  # Positive-bit mask used for deterministic lattice seeds.

var texture: ImageTexture = null  # Finished seamlessly tiling RGBA detail tile.
var bake_msec: int = 0  # Time spent generating the overlay tile.


# Generates a seamlessly tiling light-and-shadow grain texture for crisp close-up surface detail.
func bake() -> void:  # Build the overlay texture once after the main terrain is ready.
	var started_msec: int = Time.get_ticks_msec()  # Time the overlay generation for diagnostics.
	var sample_count: int = OVERLAY_SIZE * OVERLAY_SIZE  # Total texels in the square tile.
	var grain_values: PackedFloat32Array = PackedFloat32Array()  # Accumulated seamless noise samples.
	grain_values.resize(sample_count)  # Allocate one float sample per overlay texel.
	var base_seed: int = TerrainProfile.WORLD_SEED + 907  # Distinct deterministic seed from the terrain layers.
	_accumulate_octave(grain_values, OVERLAY_SIZE, OCTAVE_ONE_LATTICE, OCTAVE_ONE_STRENGTH, base_seed)  # Add coarse wrapped value noise.
	_accumulate_octave(grain_values, OVERLAY_SIZE, OCTAVE_TWO_LATTICE, OCTAVE_TWO_STRENGTH, base_seed + 17)  # Add medium wrapped value noise.
	_accumulate_octave(grain_values, OVERLAY_SIZE, OCTAVE_THREE_LATTICE, OCTAVE_THREE_STRENGTH, base_seed + 43)  # Add fine wrapped value noise.
	var pixels: PackedByteArray = PackedByteArray()  # Destination RGBA8 pixel buffer.
	pixels.resize(sample_count * 4)  # Four channels for every overlay texel.
	var write_index: int = 0  # Current output byte offset.
	for sample_index: int in range(sample_count):  # Convert each seamless float sample into a subtle light or shadow fleck.
		var signed_value: float = clampf((grain_values[sample_index] - 0.5) * CONTRAST_GAIN, -1.0, 1.0)  # Center the sample around zero and increase contrast.
		if signed_value >= 0.0:  # Positive values become warm highlights.
			pixels[write_index] = HIGHLIGHT_RED  # Warm highlight red channel.
			pixels[write_index + 1] = HIGHLIGHT_GREEN  # Warm highlight green channel.
			pixels[write_index + 2] = HIGHLIGHT_BLUE  # Warm highlight blue channel.
			pixels[write_index + 3] = int(signed_value * float(HIGHLIGHT_ALPHA_MAX))  # Opacity scales gently with positive grain strength.
		else:  # Negative values become cool micro-shadow flecks.
			var shadow_strength: float = -signed_value  # Make the magnitude positive.
			pixels[write_index] = SHADOW_RED  # Shadow red channel.
			pixels[write_index + 1] = SHADOW_GREEN  # Shadow green channel.
			pixels[write_index + 2] = SHADOW_BLUE  # Shadow blue channel.
			pixels[write_index + 3] = int(shadow_strength * float(SHADOW_ALPHA_MAX))  # Opacity scales gently with negative grain strength.
		write_index += 4  # Advance to the next RGBA texel.
	var overlay_image: Image = Image.create_from_data(OVERLAY_SIZE, OVERLAY_SIZE, 0, Image.FORMAT_RGBA8, pixels)  # Wrap the tile bytes in an image.
	texture = ImageTexture.create_from_image(overlay_image)  # Upload the seamless overlay tile to texture memory.
	bake_msec = Time.get_ticks_msec() - started_msec  # Record overlay generation time.


# Adds one octave of periodic wrapped value noise to an existing sample buffer.
func _accumulate_octave(output: PackedFloat32Array, tile_size: int, lattice_size: int, strength: float, seed_value: int) -> void:  # Sum a tileable bilinear noise octave into output.
	var lattice_values: PackedFloat32Array = PackedFloat32Array()  # Control values at the lattice corners.
	lattice_values.resize(lattice_size * lattice_size)  # One float per periodic lattice corner.
	var random: RandomNumberGenerator = RandomNumberGenerator.new()  # Deterministic random source for corner values.
	random.seed = seed_value & HASH_MASK  # Seed the generator with a positive integer.
	for corner_index: int in range(lattice_values.size()):  # Fill every lattice corner.
		lattice_values[corner_index] = random.randf()  # Assign a random value between zero and one.
	var scale: float = float(lattice_size) / float(tile_size)  # Convert tile texels to lattice coordinates.
	for y: int in range(tile_size):  # Visit every overlay row.
		var lattice_y: float = float(y) * scale  # Continuous vertical lattice coordinate.
		var y0: int = int(floor(lattice_y)) % lattice_size  # Wrapped top lattice corner row.
		var y1: int = (y0 + 1) % lattice_size  # Wrapped bottom lattice corner row.
		var blend_y: float = lattice_y - floor(lattice_y)  # Fractional vertical position inside the lattice cell.
		blend_y = blend_y * blend_y * (3.0 - 2.0 * blend_y)  # Smoothstep interpolation removes directional creases.
		var row0_offset: int = y0 * lattice_size  # Buffer offset of the top lattice row.
		var row1_offset: int = y1 * lattice_size  # Buffer offset of the bottom lattice row.
		var output_row: int = y * tile_size  # Starting overlay buffer index for this row.
		for x: int in range(tile_size):  # Visit every overlay column.
			var lattice_x: float = float(x) * scale  # Continuous horizontal lattice coordinate.
			var x0: int = int(floor(lattice_x)) % lattice_size  # Wrapped left lattice corner column.
			var x1: int = (x0 + 1) % lattice_size  # Wrapped right lattice corner column.
			var blend_x: float = lattice_x - floor(lattice_x)  # Fractional horizontal position inside the lattice cell.
			blend_x = blend_x * blend_x * (3.0 - 2.0 * blend_x)  # Smoothstep interpolation removes grid lines.
			var top_left: float = lattice_values[row0_offset + x0]  # Top-left corner value.
			var top_right: float = lattice_values[row0_offset + x1]  # Top-right corner value.
			var bottom_left: float = lattice_values[row1_offset + x0]  # Bottom-left corner value.
			var bottom_right: float = lattice_values[row1_offset + x1]  # Bottom-right corner value.
			var top_value: float = lerpf(top_left, top_right, blend_x)  # Interpolate across the top edge.
			var bottom_value: float = lerpf(bottom_left, bottom_right, blend_x)  # Interpolate across the bottom edge.
			var corner_value: float = lerpf(top_value, bottom_value, blend_y)  # Interpolate between the two edges.
			output[output_row + x] += corner_value * strength  # Accumulate the weighted periodic sample.
