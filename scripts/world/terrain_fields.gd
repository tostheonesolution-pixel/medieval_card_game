extends RefCounted  # Reference-counted supplier of the shared procedural terrain fields.
class_name TerrainFields  # Global class name for terrain field generation.

var _profile: TerrainProfile  # Generation constants that describe the shape of the world.
var heights: PackedFloat32Array = PackedFloat32Array()  # Normalized elevation for every terrain texel.
var coast_masks: PackedByteArray = PackedByteArray()  # Byte-encoded coastal falloff, zero inland and rising offshore.
var ridge_values: PackedByteArray = PackedByteArray()  # Byte-encoded ridged relief used for mountains and grain.
var moisture_values: PackedByteArray = PackedByteArray()  # Byte-encoded moisture availability for vegetation.
var climate_values: PackedByteArray = PackedByteArray()  # Byte-encoded broad temperature variation.
var detail_values: PackedByteArray = PackedByteArray()  # Byte-encoded fine mottling for natural colour variation.
var micro_values: PackedByteArray = PackedByteArray()  # Byte-encoded high-frequency crisp surface grain.
var canopy_values: PackedByteArray = PackedByteArray()  # Byte-encoded cellular crown and rock-facet pattern.
var generation_msec: int = 0  # Time spent sampling the noise layers and assembling elevation.


# Stores the shared terrain profile before the fields are generated.
func _init(profile: TerrainProfile) -> void:  # Receive the immutable generation settings from the world.
	_profile = profile  # Keep the profile for the lifetime of this field set.


# Generates every noise layer, then combines them into a continent-shaped elevation field.
func generate() -> void:  # Populate all public terrain buffers from the deterministic recipe.
	var started_msec: int = Time.get_ticks_msec()  # Start timing so the headless report can expose generation cost.
	var resolution: int = TerrainProfile.TEXTURE_RESOLUTION  # Work at the final baked texture resolution.
	var seed_value: int = TerrainProfile.WORLD_SEED  # Use one root seed so every layer varies together.
	var frequency_scale: float = 2048.0 / float(resolution)  # Halve noise frequencies when doubling texel density so world-space landforms stay identical.
	var base_bytes: PackedByteArray = _sample_noise(seed_value, 0.0032 * frequency_scale, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 5, 0.52, 2.0).get_image(resolution, resolution).get_data()  # Sample the broad continental land mass at resolution-independent world scale.
	ridge_values = _sample_noise(seed_value + 17, 0.0068 * frequency_scale, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_RIDGED, 5, 0.55, 2.1).get_image(resolution, resolution).get_data()  # Sample sharp branching mountain ridges at resolution-independent world scale.
	moisture_values = _sample_noise(seed_value + 101, 0.0024 * frequency_scale, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 4, 0.50, 2.0).get_image(resolution, resolution).get_data()  # Sample broad wet and dry climate belts at resolution-independent world scale.
	climate_values = _sample_noise(seed_value + 211, 0.0018 * frequency_scale, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 3, 0.50, 2.0).get_image(resolution, resolution).get_data()  # Sample slow regional temperature shifts at resolution-independent world scale.
	detail_values = _sample_noise(seed_value + 307, 0.0520 * frequency_scale, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 3, 0.55, 2.0).get_image(resolution, resolution).get_data()  # Sample fine texture and canopy mottling at resolution-independent world scale.
	micro_values = _sample_noise(seed_value + 409, 0.1550 * frequency_scale, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 3, 0.55, 2.0).get_image(resolution, resolution).get_data()  # Sample high-frequency crisp grain at resolution-independent world scale.
	var canopy_noise: FastNoiseLite = FastNoiseLite.new()  # Create a cellular generator for rounded crowns and stone facets.
	canopy_noise.seed = seed_value + 503  # Choose a deterministic cellular seed.
	canopy_noise.noise_type = FastNoiseLite.TYPE_CELLULAR  # Rounded cells give recognizable tree crowns and fractured rock faces.
	canopy_noise.frequency = 0.078 * frequency_scale  # Keep crown and facet world size unchanged while doubling raster resolution.
	canopy_noise.fractal_type = FastNoiseLite.FRACTAL_NONE  # A single cellular layer keeps cell borders crisp.
	canopy_noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB  # Bright cell interiors with dark separating borders.
	canopy_noise.cellular_jitter = 0.9  # Irregular crown spacing looks more natural than a regular grid.
	canopy_values = canopy_noise.get_image(resolution, resolution).get_data()  # Sample the cellular crown and facet pattern.
	_combine_elevation(base_bytes, resolution)  # Shape the base layer into a continent with mountains and oceans.
	generation_msec = Time.get_ticks_msec() - started_msec  # Record total field sampling time.


# Builds one deterministic FastNoiseLite generator from explicit numeric settings.
func _sample_noise(seed_value: int, frequency: float, noise_type, fractal_type, octaves: int, gain: float, lacunarity: float) -> FastNoiseLite:  # Configure one reusable noise instance.
	var noise: FastNoiseLite = FastNoiseLite.new()  # Allocate a native Godot noise generator.
	noise.seed = seed_value  # Fix the seed for reproducible worlds.
	noise.frequency = frequency  # Set the size of the dominant noise features.
	noise.noise_type = noise_type  # Choose smooth gradient noise or another supported noise family.
	noise.fractal_type = fractal_type  # Choose additive or ridged fractal composition.
	noise.fractal_octaves = octaves  # Set how many detail layers are stacked.
	noise.fractal_gain = gain  # Control the persistence of each finer octave.
	noise.fractal_lacunarity = lacunarity  # Control the frequency jump between octaves.
	return noise  # Return the configured native generator.


# Combines raw continental noise, a coastal falloff and ridged uplift into final normalized elevations.
func _combine_elevation(base_bytes: PackedByteArray, resolution: int) -> void:  # Build elevation and coast buffers in one pass.
	var texel_count: int = resolution * resolution  # Total texels in the square terrain raster.
	heights.resize(texel_count)  # Allocate one float elevation per terrain texel.
	coast_masks.resize(texel_count)  # Allocate one coastal falloff byte per terrain texel.
	var inv_span: float = 1.0 / float(resolution - 1)  # Convert texel indices to the zero-to-one normalized range.
	for y: int in range(resolution):  # Visit every raster row.
		var ny: float = float(y) * inv_span * 2.0 - 1.0  # Center the vertical normalized coordinate on zero.
		var ny_squared: float = ny * ny  # Cache the vertical radius term for the row.
		var row_offset: int = y * resolution  # Starting buffer index for this row.
		for x: int in range(resolution):  # Visit every raster column in the row.
			var texel_index: int = row_offset + x  # Linear index of the current texel.
			var nx: float = float(x) * inv_span * 2.0 - 1.0  # Center the horizontal normalized coordinate on zero.
			var distance_from_center: float = sqrt(nx * nx + ny_squared)  # Radial distance from the center of the world.
			var rim: float = smoothstep(TerrainProfile.COAST_INNER_RADIUS, TerrainProfile.COAST_OUTER_RADIUS, distance_from_center)  # Smooth coastal drop that is zero inland and one at the outer rim.
			coast_masks[texel_index] = int(round(rim * 255.0))  # Store coastal weight compactly for later colour work and basin tests.
			var base_sample: float = float(base_bytes[texel_index]) / 255.0  # Normalize the continental noise byte.
			var inland_height: float = TerrainProfile.BASE_HEIGHT_OFFSET + base_sample * TerrainProfile.BASE_HEIGHT_SCALE  # Form rolling continental land before coastal shaping.
			var base_height: float = lerpf(inland_height, TerrainProfile.OCEAN_FLOOR_HEIGHT, rim)  # Ease land smoothly down to a guaranteed deep-ocean floor at the rim.
			var ridge_sample: float = float(ridge_values[texel_index]) / 255.0  # Normalize the ridged relief sample.
			var uplift_mask: float = smoothstep(TerrainProfile.RIDGE_BOOST_START, TerrainProfile.RIDGE_BOOST_FULL, base_height)  # Limit ridged uplift to upland regions so lowlands stay gentle.
			var shaped_height: float = base_height + (ridge_sample - 0.5) * TerrainProfile.RIDGE_BOOST_WEIGHT * uplift_mask  # Raise ridge crests and lower adjacent troughs.
			if shaped_height > TerrainProfile.SEA_LEVEL:  # Compress only land so coastlines and lake basins stay exactly where they formed.
				shaped_height = TerrainProfile.SEA_LEVEL + (shaped_height - TerrainProfile.SEA_LEVEL) * TerrainProfile.LAND_HEIGHT_COMPRESSION  # Ease over-high interiors into broader lowlands and foothills.
			heights[texel_index] = clampf(shaped_height, 0.02, 0.99)  # Keep normalized elevation inside a safe, useful range.


# Samples normalized elevation at a continuous raster coordinate with clamped edges.
func sample_height(texel_x: float, texel_y: float) -> float:  # Bilinear lookup for tests and exploratory probes.
	var resolution: int = TerrainProfile.TEXTURE_RESOLUTION  # Read the raster side length once.
	var clamped_x: float = clampf(texel_x, 0.0, float(resolution - 1))  # Prevent horizontal sampling outside the raster.
	var clamped_y: float = clampf(texel_y, 0.0, float(resolution - 1))  # Prevent vertical sampling outside the raster.
	var left: int = int(floor(clamped_x))  # Integer column on the left side of the sample.
	var top: int = int(floor(clamped_y))  # Integer row above the sample.
	var right: int = mini(left + 1, resolution - 1)  # Integer column on the right side of the sample.
	var bottom: int = mini(top + 1, resolution - 1)  # Integer row below the sample.
	var blend_x: float = clamped_x - float(left)  # Horizontal interpolation weight.
	var blend_y: float = clamped_y - float(top)  # Vertical interpolation weight.
	var upper_left: float = heights[top * resolution + left]  # Elevation at the top-left texel.
	var upper_right: float = heights[top * resolution + right]  # Elevation at the top-right texel.
	var lower_left: float = heights[bottom * resolution + left]  # Elevation at the bottom-left texel.
	var lower_right: float = heights[bottom * resolution + right]  # Elevation at the bottom-right texel.
	var upper_mix: float = lerpf(upper_left, upper_right, blend_x)  # Interpolate along the top edge.
	var lower_mix: float = lerpf(lower_left, lower_right, blend_x)  # Interpolate along the bottom edge.
	return lerpf(upper_mix, lower_mix, blend_y)  # Return the bilinearly interpolated elevation.
