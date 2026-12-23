extends RefCounted  # Reference-counted configuration object shared by the terrain classes.
class_name TerrainProfile  # Global class name for the world generation profile.

# The generated island sits at the center of a larger, navigable world filled by seamless outer ocean.
const WORLD_SIZE: float = 4096.0  # Side length of the square generated island in world units.
const WORLD_EXTENT: float = 8192.0  # Side length of the full navigable world including surrounding ocean.
const WORLD_CENTER: Vector2 = Vector2(4096.0, 4096.0)  # Center of the full navigable world in world units.
const ISLAND_ORIGIN: Vector2 = Vector2(2048.0, 2048.0)  # Top-left world position where the island texture is placed.
const TEXTURE_RESOLUTION: int = 4096  # Side length of the 4K baked terrain raster in texels.
const WORLD_SEED: int = 48271  # Deterministic seed for the complete terrain recipe.

# Height shaping constants turn layered noise into a continent with a ragged coastline.
const SEA_LEVEL: float = 0.405  # Normalized elevation below which land is flooded.
const BASE_HEIGHT_OFFSET: float = 0.23  # Minimum elevation offset contributed by the base layer.
const BASE_HEIGHT_SCALE: float = 0.78  # Amount of the normalized base noise kept in elevation.
const COAST_INNER_RADIUS: float = 0.66  # Normalized radius where land begins easing down into the ocean.
const COAST_OUTER_RADIUS: float = 1.0  # Normalized radius reached at every map edge, guaranteeing an all-ocean rim.
const OCEAN_FLOOR_HEIGHT: float = 0.08  # Deep-ocean floor elevation applied wherever the coastal blend is complete.
const RIDGE_BOOST_START: float = 0.50  # Elevation where ridged noise starts lifting the terrain.
const RIDGE_BOOST_FULL: float = 0.72  # Elevation where ridged noise reaches full strength.
const RIDGE_BOOST_WEIGHT: float = 0.16  # Maximum elevation added by mountain ridges.
const LAND_HEIGHT_COMPRESSION: float = 0.86  # Compresses land above sea level so plains, forests and foothills dominate while peaks stay tall.

# Surface thresholds drive colour blending and the integer biome classification.
const BEACH_BASE_HEIGHT: float = 0.020  # Minimum land height above sea level treated as beach.
const BEACH_VARIATION_HEIGHT: float = 0.017  # Extra beach width supplied by surface detail.
const WETLAND_LOW_HEIGHT: float = 0.018  # Lower land height bound for wetland blending.
const WETLAND_HIGH_HEIGHT: float = 0.095  # Upper land height bound for wetland blending.
const ROCK_START: float = 0.625  # Elevation where bare rocky ground starts blending into vegetation.
const ROCK_FULL: float = 0.755  # Elevation where rocky ground dominates vegetation.
const ALPINE_START: float = 0.575  # Elevation where alpine ground begins replacing forest.
const ALPINE_FULL: float = 0.675  # Elevation where alpine ground fully replaces lowland vegetation.
const SNOW_BASE_LINE: float = 0.772  # Base elevation where snow begins settling on peaks.
const SNOW_VARIATION: float = 0.024  # Elevation range over which snow becomes complete.
const OCEAN_FADE_START_DEPTH: float = 0.070  # Water depth where deep offshore colour begins fading into the seamless outer ocean.
const OCEAN_FADE_END_DEPTH: float = 0.135  # Water depth where open ocean is fully transparent over the outer ocean tile.

# Biome state identifiers use integers instead of boolean flags.
const STATE_DEEP_OCEAN: int = 0  # Deep water far below sea level.
const STATE_OCEAN: int = 1  # Mid-depth water in the outer ocean.
const STATE_SHALLOW_WATER: int = 2  # Shallow coastal or lake water just below sea level.
const STATE_LAKE: int = 3  # Inland water body below sea level.
const STATE_RIVER: int = 4  # Flowing water painted from accumulated downhill drainage.
const STATE_BEACH: int = 5  # Sandy shoreline directly above sea level.
const STATE_WETLAND: int = 6  # Moist low ground supporting marsh vegetation.
const STATE_GRASSLAND: int = 7  # Moist lowland grass.
const STATE_MEADOW: int = 8  # Cooler or balanced meadow grass.
const STATE_DRY_GRASSLAND: int = 9  # Warm, dry golden grass and savanna ground.
const STATE_SCRUBLAND: int = 10  # Dry upland scrub and heather.
const STATE_FOREST: int = 11  # Mixed woodland canopy.
const STATE_DENSE_FOREST: int = 12  # Thick closed-canopy woodland.
const STATE_ALPINE_TUNDRA: int = 13  # Cold treeless ground above the tree line.
const STATE_HILLS: int = 14  # Vegetated rolling hills and high meadows.
const STATE_ROCKY_HIGHLAND: int = 15  # Exposed rocky ground at high elevation.
const STATE_MOUNTAIN: int = 16  # Steep alpine rock faces and ridges.
const STATE_SNOW: int = 17  # Snow and ice on the highest peaks.
const STATE_COUNT: int = 18  # Number of integer terrain states.

# Readable names make diagnostics and headless verification reports self-explanatory.
const STATE_NAMES: Dictionary = {  # O(1) lookup from integer state to report label.
	STATE_DEEP_OCEAN: "deep_ocean",  # Deep sea label.
	STATE_OCEAN: "ocean",  # Open ocean label.
	STATE_SHALLOW_WATER: "shallow_water",  # Coastal shallows label.
	STATE_LAKE: "lake",  # Inland lake label.
	STATE_RIVER: "river",  # River label.
	STATE_BEACH: "beach",  # Beach label.
	STATE_WETLAND: "wetland",  # Wetland label.
	STATE_GRASSLAND: "grassland",  # Grassland label.
	STATE_MEADOW: "meadow",  # Meadow label.
	STATE_DRY_GRASSLAND: "dry_grassland",  # Dry grassland label.
	STATE_SCRUBLAND: "scrubland",  # Scrubland label.
	STATE_FOREST: "forest",  # Forest label.
	STATE_DENSE_FOREST: "dense_forest",  # Dense forest label.
	STATE_ALPINE_TUNDRA: "alpine_tundra",  # Alpine tundra label.
	STATE_HILLS: "hills",  # Hills label.
	STATE_ROCKY_HIGHLAND: "rocky_highland",  # Rocky highland label.
	STATE_MOUNTAIN: "mountain",  # Mountain label.
	STATE_SNOW: "snow",  # Snow label.
}  # End of the state-name dictionary.

# Camera controls are scaled for the 3840 x 2160 game window, preserving the original world-space framing and pan feel.
const CAMERA_START_ZOOM: float = 0.55 * 3840.0 / 1152.0  # Initial 4K magnification showing the same broad scenic region as the earlier 1152-wide view.
const CAMERA_START_POSITION: Vector2 = Vector2(5008.0, 4168.0)  # Scenic eastern viewpoint shifted into the expanded world coordinates.
const CAMERA_MIN_ZOOM: float = 0.125  # Preferred zoom-out floor; the camera raises it whenever needed to keep the viewport covered.
const CAMERA_MAX_ZOOM: float = 4.40  # Closest 4K zoom in, doubled alongside terrain texel density for comparable perceived sharpness.
const CAMERA_PAN_SPEED: float = 950.0 * 3840.0 / 1152.0  # Screen-relative pan speed scaled so 4K movement covers the same fraction of screen per second.
const CAMERA_ACCELERATION: float = 9.0  # Exponential response rate for pan velocity.
const CAMERA_ZOOM_STEP: float = 1.12  # Multiplicative zoom change per mouse wheel notch.
const CAMERA_ZOOM_RESPONSE: float = 16.0  # Exponential response rate for smooth zooming.
const CAMERA_BUTTON_STATE_OFF: int = 0  # Integer state for an idle middle mouse button.
const CAMERA_BUTTON_STATE_HELD: int = 1  # Integer state for a held middle mouse button.


# Returns a readable biome label for reports without exposing raw integer identifiers.
func state_name(state: int) -> String:  # Map one integer terrain state to its report label.
	return str(STATE_NAMES.get(state, "unknown"))  # Fall back safely when an unknown state is supplied.
