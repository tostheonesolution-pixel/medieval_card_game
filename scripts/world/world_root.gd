extends Node2D  # Strictly 2D scene root that assembles and presents the procedural world.
class_name WorldRoot  # Global class name for the playable world scene controller.

const WORLD_STATE_GENERATING: int = 0  # World is still running its deterministic generation pipeline.
const WORLD_STATE_READY: int = 1  # Terrain is baked, displayed and the camera is active.

var _world_state: int = WORLD_STATE_GENERATING  # Current lifecycle state of the playable world.
var _profile: TerrainProfile = null  # Shared immutable world generation profile.
var _fields: TerrainFields = null  # Elevation and climate fields generated for this world.
var _hydrology: TerrainHydrology = null  # River network solver and coverage mask.
var _rasterizer: TerrainRasterizer = null  # Baked terrain raster and biome histogram.
var _detail_baker: TerrainDetailBaker = null  # Generates the crisp tiled grain overlay.
var _ocean_baker: TerrainOceanBaker = null  # Generates the seamless deep-ocean backdrop surrounding the island.
var _terrain_view: TerrainView = null  # Purely 2D canvas item showing the finished world.
var _camera: WorldCamera = null  # Top-down camera serving as the player's viewpoint.
var _generation_report: Dictionary = {}  # Named timings, coverage and river diagnostics.


# Generates and presents the complete world as soon as the scene enters the tree.
func _ready() -> void:  # Godot lifecycle callback for the active world scene.
	build_world()  # Run the deterministic terrain pipeline and install the 2D view and camera.


# Runs the deterministic terrain pipeline in order from noise fields through to the active camera.
func build_world() -> void:  # Create, bake, display and report the world.
	var started_msec: int = Time.get_ticks_msec()  # Start timing the complete generation pipeline.
	_world_state = WORLD_STATE_GENERATING  # Mark the world as not yet ready.
	_profile = TerrainProfile.new()  # Create the shared configuration profile.
	_fields = TerrainFields.new(_profile)  # Create the noise and elevation field generator.
	_fields.generate()  # Sample all noise layers and shape the continent.
	_hydrology = TerrainHydrology.new()  # Create the downhill drainage and river solver.
	_hydrology.generate(_fields.heights)  # Fill basins, accumulate runoff and paint antialiased rivers.
	_rasterizer = TerrainRasterizer.new(_fields, _hydrology.river_mask, _hydrology.bank_mask)  # Prepare the colours, riparian banks and relief shading.
	_rasterizer.bake()  # Blend all land and water palettes into one RGBA terrain texture.
	_detail_baker = TerrainDetailBaker.new()  # Prepare the seamless crisp grain overlay generator.
	_detail_baker.bake()  # Generate the tiled fine-detail texture.
	_ocean_baker = TerrainOceanBaker.new()  # Prepare the seamless outer-ocean texture generator.
	_ocean_baker.bake()  # Generate the tiled deep-sea backdrop that surrounds the island.
	_install_view()  # Create the 2D terrain view and attach it to this scene.
	_install_camera()  # Create the top-down camera, center it, and make it current.
	_world_state = WORLD_STATE_READY  # Mark generation complete after both view and camera are installed.
	_generation_report = _compose_report(Time.get_ticks_msec() - started_msec)  # Build a readable diagnostics dictionary.
	print("[Terrain] seed=", TerrainProfile.WORLD_SEED, " island=", int(TerrainProfile.WORLD_SIZE), " world=", int(TerrainProfile.WORLD_EXTENT), " texture=", TerrainProfile.TEXTURE_RESOLUTION, " ready in ", _generation_report["total_msec"], " ms | rivers=", _hydrology.river_cells)  # Emit one concise generation summary for logs and headless tests.


# Creates the terrain presentation node and hands it the baked base texture and detail texture.
func _install_view() -> void:  # Add the purely 2D terrain canvas to the world scene.
	_terrain_view = TerrainView.new()  # Allocate the 2D terrain view class.
	_terrain_view.name = "TerrainView"  # Give the presentation node a stable scene-tree name.
	add_child(_terrain_view)  # Attach it beneath the world root.
	_terrain_view.configure(_rasterizer.texture, _ocean_baker.texture, _detail_baker.texture, TerrainProfile.WORLD_SIZE, TerrainProfile.ISLAND_ORIGIN, TerrainProfile.WORLD_EXTENT, TerrainProfile.TEXTURE_RESOLUTION)  # Supply the island raster, ocean tile, grain tile, centered island geometry and navigable world extent.


# Creates the top-down world camera and places it at the center of the generated terrain.
func _install_camera() -> void:  # Add and activate the player camera.
	_camera = WorldCamera.new()  # Allocate the 2D camera controller.
	_camera.name = "WorldCamera"  # Give the camera a stable scene-tree name.
	_camera.configure(TerrainProfile.WORLD_EXTENT, TerrainProfile.CAMERA_START_ZOOM, TerrainProfile.CAMERA_MIN_ZOOM, TerrainProfile.CAMERA_MAX_ZOOM)  # Apply expanded navigable bounds and zoom limits before entering the tree.
	add_child(_camera)  # Attach the camera so its ready callback centers and activates it.


# Collects timings, river diagnostics and biome coverage into one O(1)-keyed report dictionary.
func _compose_report(total_msec: int) -> Dictionary:  # Package generation metrics for tests and future tooling.
	return {  # Named report fields keep headless assertions clear.
		"total_msec": total_msec,  # Total wall-clock generation time.
		"fields_msec": _fields.generation_msec,  # Noise sampling and elevation shaping time.
		"hydrology_msec": _hydrology.hydrology_msec,  # Drainage solving and river painting time.
		"raster_msec": _rasterizer.raster_msec,  # Terrain colour blending time.
		"detail_msec": _detail_baker.bake_msec,  # Seamless detail tile generation time.
		"ocean_msec": _ocean_baker.bake_msec,  # Seamless outer-ocean tile generation time.
		"seed": TerrainProfile.WORLD_SEED,  # Deterministic world seed.
		"world_size": TerrainProfile.WORLD_SIZE,  # Generated island side length in world units.
		"world_extent": TerrainProfile.WORLD_EXTENT,  # Full navigable world side length including outer ocean.
		"island_origin": TerrainProfile.ISLAND_ORIGIN,  # Top-left world position of the generated island.
		"texture_resolution": TerrainProfile.TEXTURE_RESOLUTION,  # Terrain raster side length in texels.
		"river_cells": _hydrology.river_cells,  # Coarse drainage cells that reached river status.
		"river_chains": _hydrology.river_chains,  # Smoothed source-to-outlet river curves painted into the masks.
		"max_accumulation": _hydrology.max_accumulation,  # Largest upstream runoff count observed.
		"biome_coverage": _rasterizer.state_report(),  # Fraction of texels assigned to each biome state.
	}  # End of the generation report.


# Returns the named generation report for HUDs, diagnostics and headless verification.
func get_generation_report() -> Dictionary:  # Expose read-only performance and coverage metrics.
	return _generation_report  # Callers should treat the returned dictionary as read-only.


# Returns the active world camera so tests and future interface layers can inspect it.
func get_world_camera() -> WorldCamera:  # Expose the camera controller reference.
	return _camera  # Return the camera or null before the world has been built.


# Returns the terrain view containing both the baked terrain and its grain overlay.
func get_terrain_view() -> TerrainView:  # Expose the terrain presentation node reference.
	return _terrain_view  # Return the view or null before installation.


# Returns the integer lifecycle state of the world.
func get_world_state() -> int:  # Report whether world construction has completed.
	return _world_state  # Integer generating or ready state.
