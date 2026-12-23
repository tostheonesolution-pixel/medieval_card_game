extends RefCounted  # Reference-counted painter that turns terrain fields into one coloured raster.
class_name TerrainRasterizer  # Global class name for the terrain colour baker.

# Deep water uses a cool navy gradient so coastlines and shallow shelves stand out clearly.
const DEEP_OCEAN_COLOR: Color = Color("081f30")  # Darkest abyssal ocean tone.
const MID_OCEAN_COLOR: Color = Color("12506a")  # Mid-depth ocean teal-blue.
const SHALLOW_OCEAN_COLOR: Color = Color("49b3b6")  # Bright coastal turquoise.
const FOAM_COLOR: Color = Color("b9ebe2")  # Pale waterline fringe around every shore.
const LAKE_DEEP_COLOR: Color = Color("155065")  # Deep fresh-water lake tone.
const LAKE_BRIGHT_COLOR: Color = Color("55bdc5")  # Sunlit shallow lake water.
const RIVER_SHADE_COLOR: Color = Color("1c6279")  # Deeper, naturally muted river channel colour.
const RIVER_LIGHT_COLOR: Color = Color("5faeC4")  # Soft sky-reflecting ripples on river water.
const RIVER_BANK_COLOR: Color = Color("365740")  # Damp mossy earth along the riparian corridor.

# Land colours are earthy and varied so neighbouring ground types remain distinguishable.
const SAND_LIGHT_COLOR: Color = Color("e2cf98")  # Dry warm beach sand.
const SAND_WET_COLOR: Color = Color("ad9567")  # Damp sand next to water.
const GRASS_LUSH_COLOR: Color = Color("4d8b45")  # Moist lowland green.
const GRASS_MEADOW_COLOR: Color = Color("739f54")  # Balanced temperate meadow green.
const GRASS_DRY_COLOR: Color = Color("aa9f5a")  # Warm golden dry grassland.
const HILL_GREEN_COLOR: Color = Color("708c50")  # Grassy upland slope.
const HILL_HEATHER_COLOR: Color = Color("958269")  # Dry heather and scrub on hills.
const FOREST_DARK_COLOR: Color = Color("173d32")  # Deep shadow between tree crowns.
const FOREST_MID_COLOR: Color = Color("2b5c42")  # Mid-tone mixed forest canopy.
const FOREST_LIGHT_COLOR: Color = Color("589058")  # Sunlit leafy crown tops.
const DENSE_DARK_COLOR: Color = Color("0f3029")  # Dark closed-canopy conifer shadow.
const DENSE_MID_COLOR: Color = Color("204c3c")  # Dense forest interior green.
const DENSE_LIGHT_COLOR: Color = Color("437d50")  # Highlight on dense forest crowns.
const WETLAND_DARK_COLOR: Color = Color("365a4c")  # Saturated marsh vegetation.
const WETLAND_LIGHT_COLOR: Color = Color("71905e")  # Reeds and moss catching light.
const WETLAND_POOL_COLOR: Color = Color("438989")  # Small pools inside marshes.
const TUNDRA_GREEN_COLOR: Color = Color("86977a")  # Cold hardy alpine vegetation.
const TUNDRA_GOLD_COLOR: Color = Color("a69a74")  # Dry alpine grasses and lichen.
const ROCK_DARK_COLOR: Color = Color("4d4c51")  # Shadowed mountain stone.
const ROCK_COOL_COLOR: Color = Color("69777d")  # Cold slate rock at altitude.
const ROCK_WARM_COLOR: Color = Color("8d7d70")  # Warm exposed highland stone.
const ROCK_LIGHT_COLOR: Color = Color("b9ad9a")  # Bright weathered rock faces.
const SNOW_SHADOW_COLOR: Color = Color("b9d3e1")  # Cool shaded snow on ridges.
const SNOW_BRIGHT_COLOR: Color = Color("f3f8fa")  # Bright snowfield highlight.

var _fields: TerrainFields  # Elevation, climate and detail fields prepared by TerrainFields.
var _river_mask: PackedByteArray  # Antialiased coverage bytes prepared by TerrainHydrology.
var _bank_mask: PackedByteArray  # Antialiased damp riparian corridor strength around rivers.
var _resolution: int = TerrainProfile.TEXTURE_RESOLUTION  # Square side length of the baked raster.
var texture: ImageTexture = null  # GPU texture uploaded after the colour pass completes.
var state_counts: Dictionary = {}  # O(1) lookup from integer terrain state to pixel count.
var raster_msec: int = 0  # Time spent blending colours, shading relief and uploading the texture.


# Keeps references to the generated fields and river coverage until the raster is baked.
func _init(fields: TerrainFields, river_mask: PackedByteArray, bank_mask: PackedByteArray) -> void:  # Receive the completed terrain data.
	_fields = fields  # Store the elevation and material fields for the colour pass.
	_river_mask = river_mask  # Store the antialiased river coverage buffer.
	_bank_mask = bank_mask  # Store the wider damp corridor buffer that cushions rivers into the landscape.


# Paints every terrain texel, counts biome states, and uploads the finished RGBA texture once.
func bake() -> void:  # Run the complete land, water, river and relief colour pass.
	var started_msec: int = Time.get_ticks_msec()  # Start timing the full rasterization.
	var total_texels: int = _resolution * _resolution  # Number of terrain texels to paint.
	var pixels: PackedByteArray = PackedByteArray()  # Destination RGBA8 byte buffer for the baked image.
	pixels.resize(total_texels * 4)  # Four colour channels per terrain texel.
	state_counts.clear()  # Reset the biome histogram before counting.
	for state_index: int in range(TerrainProfile.STATE_COUNT):  # Seed every possible state with a zero count.
		state_counts[state_index] = 0  # O(1) histogram slot for each integer state.
	var heights: PackedFloat32Array = _fields.heights  # Local alias for fast elevation access.
	var coast_masks: PackedByteArray = _fields.coast_masks  # Local alias for the coastal falloff bytes.
	var ridge_values: PackedByteArray = _fields.ridge_values  # Local alias for ridged relief bytes.
	var moisture_values: PackedByteArray = _fields.moisture_values  # Local alias for vegetation moisture bytes.
	var climate_values: PackedByteArray = _fields.climate_values  # Local alias for temperature variation bytes.
	var detail_values: PackedByteArray = _fields.detail_values  # Local alias for fine mottling bytes.
	var micro_values: PackedByteArray = _fields.micro_values  # Local alias for crisp high-frequency surface grain bytes.
	var canopy_values: PackedByteArray = _fields.canopy_values  # Local alias for rounded crown and stone-facet pattern bytes.
	var river_mask: PackedByteArray = _river_mask  # Local alias for river coverage bytes.
	var bank_mask: PackedByteArray = _bank_mask  # Local alias for riparian corridor strength bytes.
	var sea_level: float = TerrainProfile.SEA_LEVEL  # Elevation threshold separating water from land.
	var inv_span: float = 1.0 / float(_resolution - 1)  # Normalize raster coordinates for latitude and snow variation.
	var byte_index: int = 0  # Destination write position in the RGBA buffer.
	for y: int in range(_resolution):  # Paint the terrain row by row from north to south.
		var north_coordinate: float = float(y) * inv_span  # Zero at the north edge and one at the south edge.
		var latitude_cooling: float = (0.5 - north_coordinate) * 0.24  # Cooler north and slightly warmer south.
		var row_offset: int = y * _resolution  # First texel index of the current row.
		for x: int in range(_resolution):  # Paint every texel in the row from west to east.
			var texel_index: int = row_offset + x  # Linear elevation buffer index for the current texel.
			var height: float = heights[texel_index]  # Normalized elevation at this texel.
			var ridge: float = float(ridge_values[texel_index]) / 255.0  # Normalized mountain-ridge noise sample.
			var moisture: float = float(moisture_values[texel_index]) / 255.0  # Normalized moisture sample.
			var climate: float = float(climate_values[texel_index]) / 255.0  # Normalized regional climate sample.
			var detail: float = float(detail_values[texel_index]) / 255.0  # Normalized fine detail sample.
			var micro: float = float(micro_values[texel_index]) / 255.0  # Normalized crisp high-frequency grain sample.
			var crown: float = float(canopy_values[texel_index]) / 255.0  # Normalized cellular crown or rock-facet sample.
			var coast: float = float(coast_masks[texel_index]) / 255.0  # Normalized coastal falloff sample.
			var river: float = float(river_mask[texel_index]) / 255.0  # Normalized antialiased river coverage.
			var bank: float = float(bank_mask[texel_index]) / 255.0  # Normalized damp riparian corridor strength.
			var color: Color  # Final straight-alpha colour for this texel.
			var state: int = TerrainProfile.STATE_GRASSLAND  # Dominant surface state written into the histogram.
			var alpha_value: float = 1.0  # Opacity of the island raster over the seamless outer ocean; land and shallow water remain opaque.
			if height < sea_level:  # Water texels use depth and inland position instead of land palettes.
				var depth: float = sea_level - height  # Positive distance below the water surface.
				var inland: float = 1.0 - smoothstep(0.06, 0.32, coast)  # Interior flooded basins are lakes rather than ocean.
				var ocean_opacity: float = 1.0 - smoothstep(TerrainProfile.OCEAN_FADE_START_DEPTH, TerrainProfile.OCEAN_FADE_END_DEPTH, depth)  # Deep offshore pixels fade into the continuous outer ocean tile.
				var lake_opacity: float = smoothstep(0.35, 0.55, inland)  # Enclosed inland lakes stay opaque regardless of depth.
				alpha_value = lerpf(ocean_opacity, 1.0, lake_opacity)  # Preserve lakes while letting open deep sea reveal the seamless backdrop.
				color = MID_OCEAN_COLOR.lerp(DEEP_OCEAN_COLOR, smoothstep(0.025, 0.14, depth))  # Deepen ocean colour with depth.
				if inland > 0.001:  # Blend fresh-water tones into enclosed inland basins.
					var lake_color: Color = LAKE_BRIGHT_COLOR.lerp(LAKE_DEEP_COLOR, smoothstep(0.012, 0.085, depth))  # Lake depth gradient.
					color = color.lerp(lake_color, inland * 0.90)  # Replace ocean water with lake water inland.
				var shallows_weight: float = 1.0 - smoothstep(0.0, 0.050, depth)  # Brightness near any shoreline.
				if inland > 0.5:  # Lake shallows use clear turquoise.
					color = color.lerp(LAKE_BRIGHT_COLOR, shallows_weight * 0.52)  # Lift lake margins toward sunlight turquoise.
				else:  # Coastal shallows blend toward sea-glass turquoise.
					color = color.lerp(SHALLOW_OCEAN_COLOR, shallows_weight * 0.82)  # Lift coastal water toward turquoise.
				var foam_weight: float = 1.0 - smoothstep(0.0, 0.008, depth)  # Thin pale fringe at the waterline.
				color = color.lerp(FOAM_COLOR, foam_weight * 0.55)  # Add a soft waterline glow.
				var water_modulation: float = clampf(1.0 + (detail - 0.50) * 0.05 + (micro - 0.50) * 0.08 + (crown - 0.50) * 0.05 + (ridge - 0.58) * 0.04, 0.78, 1.24)  # Subtle ripple and sparkle variation.
				color.r = clampf(color.r * water_modulation, 0.0, 1.0)  # Modulate red for gentle water texture.
				color.g = clampf(color.g * water_modulation, 0.0, 1.0)  # Modulate green for gentle water texture.
				color.b = clampf(color.b * water_modulation, 0.0, 1.0)  # Modulate blue for gentle water texture.
				state = TerrainProfile.STATE_OCEAN  # Default open-ocean classification.
				if depth < 0.030:  # Very shallow water hugs every coast and lake shore.
					state = TerrainProfile.STATE_SHALLOW_WATER  # Mark bright shallows separately for verification.
				elif inland > 0.48:  # Deep enough inland basins are enclosed lakes.
					state = TerrainProfile.STATE_LAKE  # Mark enclosed fresh water as lake.
				elif depth > 0.095:  # Deep offshore water becomes abyssal ocean.
					state = TerrainProfile.STATE_DEEP_OCEAN  # Mark deep ocean separately.
			else:  # Land texels blend grassland, forest, wetland, hills, rock, tundra and snow.
				var shore: float = height - sea_level  # Positive elevation above the waterline.
				var temperature: float = 0.52 + (climate - 0.50) * 0.56 + latitude_cooling - maxf(height - 0.50, 0.0) * 0.92  # Warm lowlands and cold high ground.
				var surface_moisture: float = clampf(moisture + (detail - 0.50) * 0.06 + (micro - 0.50) * 0.04 + (1.0 - smoothstep(0.0, 0.08, shore)) * 0.08, 0.0, 1.0)  # Local moisture with shore humidity and fine variation.
				var aridity: float = clampf(0.52 - (surface_moisture - 0.50) * 1.20 + (temperature - 0.52) * 0.55, 0.0, 1.0)  # Dryness drives grassland colour and scrub.
				if aridity < 0.5:  # Moist half of the grassland gradient.
					color = GRASS_LUSH_COLOR.lerp(GRASS_MEADOW_COLOR, aridity * 2.0)  # Blend lush lowland green toward meadow.
				else:  # Dry half of the grassland gradient.
					color = GRASS_MEADOW_COLOR.lerp(GRASS_DRY_COLOR, (aridity - 0.5) * 2.0)  # Blend meadow toward golden dry grass.
				state = TerrainProfile.STATE_GRASSLAND  # Default lowland vegetation state.
				if aridity > 0.63:  # Warm dry regions read as golden savanna-like grass.
					state = TerrainProfile.STATE_DRY_GRASSLAND  # Classify dry grassland.
				elif aridity < 0.37 and temperature < 0.66:  # Cool moist lowlands are flower-rich meadows.
					state = TerrainProfile.STATE_MEADOW  # Classify temperate meadow.
				var adjusted_moisture: float = surface_moisture + (detail - 0.50) * 0.18 + (micro - 0.50) * 0.10  # Patchy edges make woodland irregular at both broad and fine scales.
				var forest_presence: float = smoothstep(0.45, 0.58, adjusted_moisture)  # Moisture threshold for tree growth.
				var lowland_clearance: float = smoothstep(0.045, 0.105, shore)  # Keep beaches, wet shores and river mouths open.
				var below_treeline: float = 1.0 - smoothstep(TerrainProfile.ALPINE_START, TerrainProfile.ALPINE_FULL, height)  # Thin woodland near alpine ground.
				var forest_weight: float = clampf(forest_presence * lowland_clearance * below_treeline, 0.0, 1.0)  # Overall woodland coverage.
				var dense_weight: float = smoothstep(0.59, 0.71, adjusted_moisture)  # Wettest cores become closed-canopy forest.
				var leaf_detail: float = clampf(crown * 0.50 + micro * 0.26 + detail * 0.24, 0.0, 1.0)  # Rounded cellular crowns break into crisp leaf clusters.
				if forest_weight > 0.001:  # Paint mottled tree crowns wherever woodland grows.
					var forest_color: Color = FOREST_DARK_COLOR.lerp(FOREST_MID_COLOR, smoothstep(0.20, 0.58, leaf_detail))  # Dark gaps between crowns blend into mid canopy.
					forest_color = forest_color.lerp(FOREST_LIGHT_COLOR, smoothstep(0.56, 0.84, leaf_detail) * 0.78)  # Sunlit rounded crowns catch light.
					if dense_weight > 0.001:  # Darken and sharpen texture inside closed-canopy cores.
						var dense_color: Color = DENSE_DARK_COLOR.lerp(DENSE_MID_COLOR, smoothstep(0.20, 0.60, leaf_detail))  # Deep shadowed conifer crowns.
						dense_color = dense_color.lerp(DENSE_LIGHT_COLOR, smoothstep(0.58, 0.86, leaf_detail) * 0.64)  # Lighter crown tips inside dense forest.
						forest_color = forest_color.lerp(dense_color, dense_weight * 0.86)  # Mix dense canopy into woodland edge.
					color = color.lerp(forest_color, forest_weight * 0.96)  # Replace grass with canopy texture.
				var wet_height_weight: float = 1.0 - smoothstep(TerrainProfile.WETLAND_LOW_HEIGHT, TerrainProfile.WETLAND_HIGH_HEIGHT, shore)  # Low ground stays wet near water bodies.
				var wet_moisture_weight: float = smoothstep(0.48, 0.58, surface_moisture)  # Wetlands need ample moisture.
				var wet_altitude_limit: float = 1.0 - smoothstep(0.60, 0.66, height)  # No marshes high on mountain slopes.
				var wetland_weight: float = wet_height_weight * wet_moisture_weight * wet_altitude_limit  # Overall marsh coverage.
				if wetland_weight > 0.001:  # Paint reeds, moss and small pools in low wet ground.
					var marsh_detail: float = clampf(detail * 0.35 + micro * 0.30 + crown * 0.35, 0.0, 1.0)  # Crisp marsh texture blends reed clumps with fine grain.
					var wetland_color: Color = WETLAND_DARK_COLOR.lerp(WETLAND_LIGHT_COLOR, smoothstep(0.32, 0.64, marsh_detail))  # Marsh vegetation texture.
					wetland_color = wetland_color.lerp(WETLAND_POOL_COLOR, smoothstep(0.62, 0.78, marsh_detail) * 0.62)  # Occasional blue-green pools.
					color = color.lerp(wetland_color, clampf(wetland_weight * 0.92, 0.0, 1.0))  # Blend marsh colour over lowland green.
				var hill_weight: float = smoothstep(0.53, 0.61, height)  # Rolling uplands begin above the main lowlands.
				if hill_weight > 0.001:  # Tint slopes with grassy heath and scrub.
					var heather_weight: float = clampf(aridity * 0.82 + (detail - 0.50) * 0.35, 0.0, 1.0)  # Dryness and mottling decide heather coverage.
					var hill_color: Color = HILL_GREEN_COLOR.lerp(HILL_HEATHER_COLOR, heather_weight)  # Hill grass blends into heather.
					color = color.lerp(hill_color, hill_weight * 0.72)  # Lift rolling terrain into hills.
				var alpine_weight: float = smoothstep(TerrainProfile.ALPINE_START, TerrainProfile.ALPINE_FULL, height)  # Treeless high ground rises above woodland.
				if alpine_weight > 0.001:  # Paint cold hardy alpine ground.
					var tundra_color: Color = TUNDRA_GREEN_COLOR.lerp(TUNDRA_GOLD_COLOR, clampf(aridity * 0.75 + (detail - 0.50) * 0.40, 0.0, 1.0))  # Alpine vegetation pattern.
					color = color.lerp(tundra_color, alpine_weight * 0.85)  # Blend tundra over lower vegetation.
				var altitude_rock: float = smoothstep(TerrainProfile.ROCK_START, TerrainProfile.ROCK_FULL, height) * 0.88  # Bare rock exposure from elevation.
				var ridge_rock: float = smoothstep(0.68, 0.88, ridge) * smoothstep(0.58, 0.68, height) * 0.58  # Sharp ridges break through soil as crags.
				var rock_weight: float = clampf(altitude_rock + ridge_rock, 0.0, 1.0)  # Overall exposed rock coverage.
				if rock_weight > 0.001:  # Paint layered mountain stone with tonal facets.
					var rock_tone: float = clampf(detail * 0.20 + ridge * 0.30 + micro * 0.22 + crown * 0.28, 0.0, 1.0)  # Fractured facets, ridges and grain combine into stone texture.
					var rock_color: Color = ROCK_DARK_COLOR.lerp(ROCK_WARM_COLOR, smoothstep(0.30, 0.60, rock_tone))  # Shadowed warm stone.
					var cold_weight: float = (1.0 - smoothstep(0.40, 0.58, temperature)) * 0.55  # Cool slate tone at high cold altitude.
					rock_color = rock_color.lerp(ROCK_COOL_COLOR, cold_weight)  # Shift cold stone toward blue slate.
					rock_color = rock_color.lerp(ROCK_LIGHT_COLOR, smoothstep(0.64, 0.86, rock_tone) * 0.80)  # Pale weathered facets.
					color = color.lerp(rock_color, rock_weight)  # Expose rock above vegetation.
				var snowline: float = TerrainProfile.SNOW_BASE_LINE + (temperature - 0.50) * 0.12 + (detail - 0.50) * 0.04  # Cold peaks gather snow lower on the mountain.
				var snow_weight: float = smoothstep(snowline, snowline + TerrainProfile.SNOW_VARIATION, height) * smoothstep(0.66, 0.74, height)  # Smooth snow cap on the highest ground.
				if snow_weight > 0.001:  # Paint bright snowfields with soft blue shadows.
					var snow_tone: float = clampf(0.52 + (detail - 0.50) * 0.42 + (micro - 0.50) * 0.42 + (ridge - 0.50) * 0.30, 0.0, 1.0)  # Snow texture variation with crisp wind-packed grain.
					var snow_color: Color = SNOW_SHADOW_COLOR.lerp(SNOW_BRIGHT_COLOR, snow_tone)  # Shaded snow to sunlit snow.
					color = color.lerp(snow_color, snow_weight * 0.97)  # Apply the snow cap last over rock.
				if forest_weight > 0.42:  # Record woodland when canopy strongly dominates.
					state = TerrainProfile.STATE_FOREST  # Mixed or normal forest state.
				if forest_weight > 0.72 and dense_weight > 0.40:  # Record closed-canopy cores.
					state = TerrainProfile.STATE_DENSE_FOREST  # Dense dark forest state.
				if wetland_weight > 0.36:  # Record marsh where wetland overlay is strong.
					state = TerrainProfile.STATE_WETLAND  # Wetland state.
				if hill_weight > 0.35:  # Record high rolling ground after forests.
					if aridity > 0.55:  # Dry hills are heathery scrubland.
						state = TerrainProfile.STATE_SCRUBLAND  # Scrubland state on dry slopes.
					else:  # Damper hills remain grassy.
						state = TerrainProfile.STATE_HILLS  # Grassy hill state.
				if alpine_weight > 0.35:  # Record cold treeless high ground.
					state = TerrainProfile.STATE_ALPINE_TUNDRA  # Alpine tundra state.
				if rock_weight > 0.50:  # Record exposed rock faces and high crags.
					if height >= 0.71:  # Tall exposed stone reads as proper mountain.
						state = TerrainProfile.STATE_MOUNTAIN  # Mountain state.
					else:  # Lower exposed stone is highland rock.
						state = TerrainProfile.STATE_ROCKY_HIGHLAND  # Rocky highland state.
				if snow_weight > 0.45:  # Snow overrides rock and tundra classification.
					state = TerrainProfile.STATE_SNOW  # Snowfield state.
				var beach_limit: float = TerrainProfile.BEACH_BASE_HEIGHT + TerrainProfile.BEACH_VARIATION_HEIGHT * detail  # Variable-width sandy shoreline.
				if shore < beach_limit:  # Beaches replace vegetation along every shore and lake edge.
					var dampness: float = 1.0 - smoothstep(0.0, beach_limit, shore)  # Dampness increases toward the waterline.
					var sand_color: Color = SAND_LIGHT_COLOR.lerp(SAND_WET_COLOR, dampness * 0.78)  # Dry sand blends into wet darker sand.
					var sand_variation: float = 0.90 + detail * 0.06 + micro * 0.10  # Fine grain variation in sand brightness.
					sand_color.r = clampf(sand_color.r * sand_variation, 0.0, 1.0)  # Vary warm red channel of sand.
					sand_color.g = clampf(sand_color.g * sand_variation, 0.0, 1.0)  # Vary green channel of sand.
					sand_color.b = clampf(sand_color.b * (sand_variation - 0.02), 0.0, 1.0)  # Keep sand slightly warmer.
					color = sand_color  # Override all land palettes inside the beach strip.
					state = TerrainProfile.STATE_BEACH  # Beach state.
				var left_index: int = texel_index - 1 if x > 0 else texel_index  # Western neighbor for hillshading.
				var right_index: int = texel_index + 1 if x < _resolution - 1 else texel_index  # Eastern neighbor for hillshading.
				var up_index: int = texel_index - _resolution if y > 0 else texel_index  # Northern neighbor for hillshading.
				var down_index: int = texel_index + _resolution if y < _resolution - 1 else texel_index  # Southern neighbor for hillshading.
				var gradient_x: float = heights[right_index] - heights[left_index]  # East-west elevation change across the texel.
				var gradient_y: float = heights[down_index] - heights[up_index]  # North-south elevation change across the texel.
				var relief_gain: float = 7.5 + 5.5 * rock_weight  # Rock faces catch more directional light and shadow.
				var relief_light: float = clampf(1.0 + (gradient_x + gradient_y) * relief_gain, 0.56, 1.42)  # Light from the upper-left.
				relief_light = lerpf(relief_light, 1.0, snow_weight * 0.30)  # Soften harsh shadows on bright snow.
				var grain_light: float = 1.0 + (detail - 0.50) * 0.08 + (micro - 0.50) * 0.18 + (ridge - 0.57) * 0.06  # Fine organic variation before clamping.
				var light_factor: float = clampf(relief_light * grain_light, 0.48, 1.48)  # Combined relief and micro-texture light multiplier.
				color.r = clampf(color.r * light_factor, 0.0, 1.0)  # Shade the red channel.
				color.g = clampf(color.g * light_factor, 0.0, 1.0)  # Shade the green channel.
				color.b = clampf(color.b * light_factor, 0.0, 1.0)  # Shade the blue channel.
				if bank > 0.001:  # Darken damp earth and lush growth along riverbanks.
					color = color.lerp(RIVER_BANK_COLOR, clampf(bank * 0.62, 0.0, 1.0))  # Blend the riparian corridor softly into surrounding terrain.
			if river > 0.001:  # Rivers and streams are painted over both land and water outlets.
				var ripple_mix: float = clampf(0.45 + (detail - 0.50) * 0.65 + (river - 0.50) * 0.40, 0.0, 1.0)  # Lighter ripples follow noise detail.
				var river_color: Color = RIVER_SHADE_COLOR.lerp(RIVER_LIGHT_COLOR, ripple_mix)  # Build the fresh flowing-water colour.
				color = color.lerp(river_color, clampf(river * 0.98, 0.0, 1.0))  # Composite antialiased river coverage.
				alpha_value = 1.0  # River channels must remain fully opaque even when they cross faded deep water.
				if river > 0.45:  # Strong coverage marks the visible river channel.
					state = TerrainProfile.STATE_RIVER  # River state for diagnostics.
			pixels[byte_index] = int(color.r * 255.0 + 0.5)  # Store red as an unsigned byte.
			pixels[byte_index + 1] = int(color.g * 255.0 + 0.5)  # Store green as an unsigned byte.
			pixels[byte_index + 2] = int(color.b * 255.0 + 0.5)  # Store blue as an unsigned byte.
			pixels[byte_index + 3] = int(alpha_value * 255.0 + 0.5)  # Store depth-based ocean transparency or full land opacity.
			byte_index += 4  # Advance to the next RGBA texel slot.
			state_counts[state] = int(state_counts.get(state, 0)) + 1  # Increment this texel's biome histogram bucket.
	var image: Image = Image.create_from_data(_resolution, _resolution, 0, Image.FORMAT_RGBA8, pixels)  # Wrap the finished pixel bytes in a Godot image.
	texture = ImageTexture.create_from_image(image)  # Upload the baked terrain to texture memory.
	raster_msec = Time.get_ticks_msec() - started_msec  # Record how long the colour pass took.


# Produces a compact named report of terrain state coverage for diagnostics and headless tests.
func state_report() -> Dictionary:  # Convert integer histogram buckets into readable labels and ratios.
	var report: Dictionary = {}  # O(1) label-to-ratio result dictionary.
	var total: float = float(_resolution * _resolution)  # Total number of painted texels.
	for state_index: int in range(TerrainProfile.STATE_COUNT):  # Visit every defined biome state.
		var label: String = str(TerrainProfile.STATE_NAMES.get(state_index, str(state_index)))  # Resolve the readable biome name.
		report[label] = float(state_counts.get(state_index, 0)) / total  # Store the fraction of the map covered by this state.
	return report  # Return the completed coverage report.
