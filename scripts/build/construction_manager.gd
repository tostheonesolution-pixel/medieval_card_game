extends Node  # Autoload coordinator for cards, placement, economy and persistent constructed buildings.
class_name ConstructionManager  # Global class name for the construction system controller.

const ISLAND_GRID_CELLS: int = 128  # Generated 4096-unit island divided by the 32-unit placement grid.
const MIN_BUILD_HEIGHT: float = TerrainProfile.SEA_LEVEL + 0.038  # Reject ocean, beaches and saturated shoreline.
const MAX_BUILD_HEIGHT: float = 0.78  # Reject alpine peaks and snowfields.
const RIVER_BLOCK_THRESHOLD: int = 8  # Reject footprint samples touching painted river water.

var auto_attach_state: int = 1  # Integer one lets the autoload attach itself to the running main scene; tests may set zero.
var world: WorldRoot = null  # Existing generated world being extended without modifying its terrain.
var camera: WorldCamera = null  # Existing mouse-anchored world camera.
var catalog: BuildingCatalog = null  # Reusable building definitions separated from UI.
var bank: BankState = null  # Persistent economy for construction resources.
var save_store: GameSaveStore = null  # Documents/My Games save backend with test override support.
var placed: Dictionary = {}  # O(1) map from instance uid to PlacedBuilding.
var occupancy: Dictionary = {}  # O(1) map from grid Vector2i cell to occupying instance uid.
var placement_active: int = 0  # Integer one while a selected card is awaiting map placement.
var selected_definition: BuildingDefinition = null  # Definition currently being previewed.
var rotation: int = 0  # Clockwise quarter turns applied to the preview footprint.
var preview_grid: Vector2i = Vector2i.ZERO  # Snapped top-left grid coordinate of the preview.
var preview_valid: int = 0  # Integer one for green valid placement, zero for red invalid placement.
var preview_reason: String = ""  # Human-readable invalidity reason shown in the HUD.
var status_message: String = ""  # Latest construction feedback message.

var _fields: TerrainFields = null  # Read-only reference to existing generated terrain heights.
var _hydrology: TerrainHydrology = null  # Read-only reference to existing generated river coverage.
var _attached: int = 0  # Integer one after the construction layer is live.
var _next_uid: int = 1  # Monotonic suffix for newly placed building ids.
var _cursor_world: Vector2 = TerrainProfile.WORLD_CENTER  # Latest world-space mouse target used for rotation refresh.
var _layer: BuildingPlacementLayer = null  # World-space 2D renderer for placed buildings and previews.
var _hud: BuildingHud = null  # Screen-space card menu and construction HUD.
var _hud_canvas: CanvasLayer = null  # High-layer canvas hosting the interface above terrain.
var _interface: CardInterface = null  # Separate parchment UI overlay drawn above the independent full-screen map.


# Schedules automatic attachment when launched as the real game autoload.
func _ready() -> void:  # Godot autoload lifecycle callback.
	if auto_attach_state == 1:  # Only the real game autoload performs automatic scene discovery.
		call_deferred("_attach_when_scene_ready")  # Wait until the main scene and terrain exist.


# Waits for the existing generated world to finish loading, then installs the construction layer.
func _attach_when_scene_ready() -> void:  # Attach safely after WorldRoot reports ready.
	while is_inside_tree():  # Remain harmless during script-based logic tests with no current scene.
		await get_tree().process_frame  # Let the main scene enter and finish its synchronous generation.
		var scene: Node = get_tree().current_scene  # Read the actual running scene root.
		if scene is WorldRoot and (scene as WorldRoot).get_world_state() == WorldRoot.WORLD_STATE_READY:  # Wait for the direct full-screen map, never nest or regenerate it.
			attach_to_world(scene as WorldRoot)  # Install map placement, card overlay and persistence on the ready world.
			return  # Automatic attachment is complete.


# Attaches the construction system to an already generated world and restores saved state.
func attach_to_world(target_world: WorldRoot, explicit_save_path: String = "") -> void:  # Install construction on an existing map.
	_clear_runtime_nodes()  # Remove any previous HUD/layer before rebuilding to avoid stale UI.
	world = target_world  # Keep the existing world root untouched.
	camera = world.get_world_camera()  # Reuse the existing strictly 2D camera.
	_fields = world._fields  # Read existing terrain heights without changing them.
	_hydrology = world._hydrology  # Read existing river masks without changing them.
	catalog = BuildingCatalog.new()  # Load reusable building definitions separately from UI.
	bank = BankState.new()  # Start with a clean economy before loading saved values.
	save_store = GameSaveStore.new(explicit_save_path)  # Resolve persistent save path or test override.
	placed.clear()  # Clear placed instance registry first.
	occupancy.clear()  # Clear occupied-cell index first.
	_next_uid = 1  # Reset instance id counter for deterministic new uids.
	placement_active = 0  # Start outside placement mode.
	selected_definition = null  # Start with no selected building.
	rotation = 0  # Reset preview rotation.
	preview_valid = 0  # Clear old validity state.
	preview_reason = ""  # Clear old reason text.
	status_message = ""  # Clear old feedback.
	_install_runtime_nodes()  # Create the 2D world layer and responsive HUD.
	_load_persisted_state()  # Restore bank and placed buildings through the save system.
	_attached = 1  # Mark the system live after all nodes exist.
	_refresh_visuals()  # Draw the restored settlement and updated cards.


# Removes previously attached UI and layer nodes safely before rebuilding.
func _clear_runtime_nodes() -> void:  # Clear old visual state without touching existing map nodes.
	if _hud_canvas != null and is_instance_valid(_hud_canvas):  # Remove the previous HUD canvas when present.
		_hud_canvas.queue_free()  # Defer safe UI cleanup.
	if _layer != null and is_instance_valid(_layer):  # Remove the previous world layer when present.
		_layer.queue_free()  # Defer safe layer cleanup.
	_hud = null  # Clear stale HUD reference immediately.
	_hud_canvas = null  # Clear stale canvas reference immediately.
	_interface = null  # Clear stale card overlay reference immediately.
	_layer = null  # Clear stale layer reference immediately.
	_attached = 0  # Mark detached until installation completes.


# Creates the new 2D construction layer and full-rect responsive HUD under the existing world.
func _install_runtime_nodes() -> void:  # Build child nodes in dependency order.
	_layer = BuildingPlacementLayer.new()  # Allocate the world-space 2D renderer.
	_layer.name = "BuildingPlacementLayer"  # Stable scene-tree name for diagnostics.
	world.add_child(_layer)  # Add it above terrain beneath the world root.
	_layer.configure(self)  # Connect renderer to manager state.
	_hud_canvas = CanvasLayer.new()  # Allocate a separate screen-space UI canvas.
	_hud_canvas.name = "ConstructionHudLayer"  # Stable tree name for the UI layer.
	_hud_canvas.layer = 20  # Keep cards above terrain and world art.
	world.add_child(_hud_canvas)  # Attach HUD canvas to existing world.
	_interface = CardInterface.new()  # Allocate separate parchment UI overlay; world nodes are never added to its viewport.
	_interface.name = "CardInterface"  # Stable tree name for the separate card UI.
	_interface.configure(self)  # Build HUD-only viewport and load the card artwork.
	_hud_canvas.add_child(_interface)  # Draw the card overlay above the independent full-screen world.
	_interface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # Let overlay cover the current window and respond to resizing.
	_hud = _interface.hud  # Expose HUD for refresh calls and live diagnostics.


# Advances the snapped transparent preview under the real mouse while placement is active.
func _process(_delta: float) -> void:  # Update preview target every rendered frame.
	if _attached == 0 or placement_active == 0 or selected_definition == null or camera == null:  # Skip when not placing.
		return  # Nothing to update outside placement mode.
	update_preview_at_world(camera.get_global_mouse_position())  # Follow the mouse cursor over the existing map.


# Handles placement confirmation, cancellation and rotation from the world-space input bridge inside the game viewport.
func handle_placement_input(event: InputEvent) -> void:  # Receive map input forwarded by BuildingPlacementLayer.
	if _attached == 0 or placement_active == 0:  # Ignore world build actions outside placement mode.
		return  # Leave ordinary map navigation unchanged.
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:  # R rotates clockwise before placement.
		rotate_placement()  # Rotate the selected preview.
		get_viewport().set_input_as_handled()  # Consume the rotation key.
	elif event is InputEventMouseButton and event.pressed:  # Map clicks confirm or cancel placement.
		var click: InputEventMouseButton = event as InputEventMouseButton  # Typed mouse button view.
		if click.button_index == MOUSE_BUTTON_LEFT:  # Left click confirms at the clicked cursor location.
			update_preview_at_world(world_from_screen(click.position))  # Re-evaluate at the exact click location.
			confirm_placement()  # Attempt construction and payment.
			get_viewport().set_input_as_handled()  # Consume the placement click.
		elif click.button_index == MOUSE_BUTTON_RIGHT:  # Right click cancels placement mode.
			cancel_placement()  # Exit placement and remove the ghost.
			get_viewport().set_input_as_handled()  # Consume the cancel click.


# Converts a viewport-space mouse position to world coordinates using the live 2D camera.
func world_from_screen(screen_position: Vector2) -> Vector2:  # Invert the active camera transform.
	var viewport_size: Vector2 = camera.get_viewport_rect().size  # Current logical viewport size.
	var zoom_value: float = maxf(0.001, camera.zoom.x)  # Current scalar camera magnification.
	return camera.position + (screen_position - viewport_size * 0.5) / zoom_value  # Return the world point under the screen coordinate.


# Reports rotated footprint dimensions in grid cells.
func get_rotated_cells(definition: BuildingDefinition, turns: int) -> Vector2i:  # Swap width and height for odd quarter turns.
	return Vector2i(definition.size.y, definition.size.x) if posmod(turns, 4) % 2 == 1 else definition.size  # Return rotated grid footprint.


# Selects an unlocked affordable card and enters placement mode.
func select_building(id: String) -> int:  # Begin placing a catalog building when allowed.
	if _attached == 0:  # Reject selection before world attachment.
		return 0  # Report failure.
	var definition: BuildingDefinition = catalog.get_by_id(id)  # Resolve reusable definition.
	if definition == null:  # Reject unknown ids safely.
		return 0  # No selection occurred.
	if bank.level < definition.unlock_level:  # Locked cards cannot be selected.
		status_message = "Locked: requires settlement level %d" % definition.unlock_level  # Explain unlock requirement.
		_refresh_visuals()  # Refresh feedback.
		return 0  # Selection denied.
	if bank.can_afford(definition.cost) == 0:  # Unaffordable cards are unavailable.
		status_message = "Cannot afford %s" % definition.display_name  # Explain resource shortage.
		_refresh_visuals()  # Refresh unavailable feedback.
		return 0  # Selection denied.
	selected_definition = definition  # Store selected definition.
	placement_active = 1  # Enter placement mode.
	rotation = 0  # Start in authored orientation.
	status_message = ""  # Clear old feedback when starting fresh placement.
	preview_grid = Vector2i.ZERO  # Reset preview coordinate before mouse update.
	update_preview_at_world(camera.get_global_mouse_position())  # Immediately evaluate the cell beneath the mouse.
	_refresh_visuals()  # Show grid and preview.
	return 1  # Selection succeeded.


# Leaves placement mode and clears the transparent preview.
func cancel_placement() -> void:  # Right-click or Escape cancellation path.
	placement_active = 0  # Leave placement mode.
	selected_definition = null  # Deselect current building.
	preview_valid = 0  # Clear validity flag.
	preview_reason = ""  # Clear reason text.
	status_message = ""  # Clear previous feedback.
	_refresh_visuals()  # Remove preview and placement hint.


# Rotates the unplaced building clockwise by one quarter turn.
func rotate_placement() -> void:  # Supported before confirming placement.
	if placement_active == 0 or selected_definition == null:  # Rotation only applies to an active preview.
		return  # Ignore otherwise.
	rotation = (rotation + 1) % 4  # Advance orientation in quarter turns.
	update_preview_at_world(_cursor_world)  # Re-snap footprint around the same cursor target.
	_refresh_visuals()  # Redraw rotated art and validity overlay.


# Snaps a world-space cursor target to the top-left grid cell of the footprint.
func snap_to_grid(world_position: Vector2, cells: Vector2i) -> Vector2i:  # Convert free mouse position to grid coordinates.
	var footprint: Vector2 = Vector2(cells) * BuildingCatalog.GRID_SIZE  # World size of the oriented footprint.
	var local_top_left: Vector2 = world_position - footprint * 0.5 - TerrainProfile.ISLAND_ORIGIN  # Center footprint on cursor in island coordinates.
	return Vector2i(roundi(local_top_left.x / BuildingCatalog.GRID_SIZE), roundi(local_top_left.y / BuildingCatalog.GRID_SIZE))  # Snap both axes to grid indices.


# Updates the preview position, validity colour and feedback for a world-space cursor target.
func update_preview_at_world(world_position: Vector2) -> void:  # Follow the cursor with snapping and validation.
	if _attached == 0 or placement_active == 0 or selected_definition == null:  # Skip inactive placement.
		return  # Nothing to preview.
	_cursor_world = world_position  # Remember target for rotation updates.
	var cells: Vector2i = get_rotated_cells(selected_definition, rotation)  # Compute oriented footprint.
	preview_grid = snap_to_grid(world_position, cells)  # Snap top-left cell to existing 32-unit grid.
	var verdict: Dictionary = evaluate_placement(selected_definition, preview_grid.x, preview_grid.y, rotation)  # Validate full site and economy.
	preview_valid = int(verdict["valid"])  # Store integer one valid or zero invalid.
	preview_reason = str(verdict["reason"])  # Store readable invalidity explanation.
	if _layer != null:  # Keep layer access null-safe.
		_layer.queue_redraw()  # Redraw preview and validity tint.
	_refresh_hud_only()  # Update placement hint/status text.


# Evaluates unlock, affordability, bounds, occupancy and terrain for one candidate placement.
func evaluate_placement(definition: BuildingDefinition, grid_x: int, grid_y: int, turns: int) -> Dictionary:  # Validate a footprint without changing state.
	if definition == null:  # Missing definition is invalid.
		return {"valid": 0, "reason": "No building selected"}  # Return readable rejection.
	var site_reason: String = evaluate_site(definition, grid_x, grid_y, turns)  # Check geometry, occupancy and existing terrain.
	if not site_reason.is_empty():  # Return first site problem.
		return {"valid": 0, "reason": site_reason}  # Invalid site result.
	if bank.level < definition.unlock_level:  # Check unlock level again at confirmation time.
		return {"valid": 0, "reason": "Building is locked"}  # Return unlock rejection.
	if bank.can_afford(definition.cost) == 0:  # Ensure resources are sufficient before showing valid green.
		return {"valid": 0, "reason": "Not enough resources"}  # Return affordability rejection.
	return {"valid": 1, "reason": ""}  # Placement is valid.


# Checks map bounds, overlapping buildings and buildable terrain without checking cost.
func evaluate_site(definition: BuildingDefinition, grid_x: int, grid_y: int, turns: int) -> String:  # Validate physical site only.
	var cells: Vector2i = get_rotated_cells(definition, turns)  # Oriented footprint dimensions.
	if grid_x < 0 or grid_y < 0 or grid_x + cells.x > ISLAND_GRID_CELLS or grid_y + cells.y > ISLAND_GRID_CELLS:  # Generated island map bounds.
		return "Outside the map"  # Reject placement outside existing map.
	for dy: int in range(cells.y):  # Visit every occupied row.
		for dx: int in range(cells.x):  # Visit every occupied column.
			if occupancy.has(Vector2i(grid_x + dx, grid_y + dy)):  # Overlap with any existing building.
				return "Blocked by another building"  # Reject overlapping footprints.
	if _terrain_is_buildable(grid_x, grid_y, cells) == 0:  # Query existing terrain without modifying it.
		return "Invalid terrain"  # Reject water, beaches, rivers and alpine peaks.
	return ""  # Empty reason marks a legal physical site.


# Samples the existing generated terrain fields across every footprint cell.
func _terrain_is_buildable(grid_x: int, grid_y: int, cells: Vector2i) -> int:  # Read map heights and river mask only.
	if _fields == null or _hydrology == null:  # Safety for incomplete setup.
		return 0  # Cannot validate terrain.
	var resolution: int = TerrainProfile.TEXTURE_RESOLUTION  # Existing 4K terrain grid resolution.
	var samples: Array[float] = [0.18, 0.50, 0.82]  # Three-by-three samples inside every footprint cell catch partial water.
	for cell_y: int in range(cells.y):  # Visit each footprint row.
		for cell_x: int in range(cells.x):  # Visit each footprint column.
			for sample_y: float in samples:  # Sample across cell height.
				for sample_x: float in samples:  # Sample across cell width.
					var world_offset: Vector2 = (Vector2(grid_x + cell_x + sample_x, grid_y + cell_y + sample_y)) * BuildingCatalog.GRID_SIZE  # Local island world offset.
					var texture_x: int = clampi(int(world_offset.x / TerrainProfile.WORLD_SIZE * float(resolution)), 0, resolution - 1)  # Convert to existing height-buffer column.
					var texture_y: int = clampi(int(world_offset.y / TerrainProfile.WORLD_SIZE * float(resolution)), 0, resolution - 1)  # Convert to existing height-buffer row.
					var texture_index: int = texture_y * resolution + texture_x  # O(1) linear index in existing map buffers.
					var height: float = _fields.heights[texture_index]  # Read existing normalized elevation.
					if height < MIN_BUILD_HEIGHT or height > MAX_BUILD_HEIGHT:  # Reject ocean, beaches, snow peaks and cliffs.
						return 0  # Invalid terrain detected.
					if int(_hydrology.river_mask[texture_index]) > RIVER_BLOCK_THRESHOLD:  # Reject footprints over any river channel.
						return 0  # River blocks construction.
	return 1  # Every sampled point is legal buildable terrain.


# Confirms the current preview, deducts resources only on success and persists the placed building.
func confirm_placement() -> int:  # Left-click build confirmation path.
	if _attached == 0 or placement_active == 0 or selected_definition == null:  # Require active preview.
		return 0  # Nothing confirmed.
	var definition: BuildingDefinition = selected_definition  # Keep selected definition during state transition.
	var verdict: Dictionary = evaluate_placement(definition, preview_grid.x, preview_grid.y, rotation)  # Revalidate full placement at click time.
	if int(verdict["valid"]) == 0:  # Reject invalid placements with visible feedback.
		status_message = "Cannot build: %s" % str(verdict["reason"])  # Explain why red preview was refused.
		preview_valid = 0  # Ensure preview stays red.
		preview_reason = str(verdict["reason"])  # Store reason.
		_refresh_visuals()  # Redraw preview and feedback.
		return 0  # Do not deduct resources or place anything.
	var plot: PlacedBuilding = PlacedBuilding.new({"uid": _make_uid(), "definition_id": definition.id, "grid_x": preview_grid.x, "grid_y": preview_grid.y, "rotation": rotation})  # Create persistent instance record.
	_commit_plot(plot)  # Occupy cells and add placed building only now.
	bank.deduct(definition.cost)  # Deduct construction resources only after successful placement.
	status_message = "Built %s" % definition.display_name  # Positive construction feedback.
	placement_active = 0  # Leave placement mode after one successful building.
	selected_definition = null  # Clear selected card.
	preview_valid = 0  # Clear preview validity.
	preview_reason = ""  # Clear preview reason.
	save_state()  # Persist bank and every placed building in real time.
	_refresh_visuals()  # Show placed building and updated cards.
	return 1  # Placement succeeded.


# Generates the next unique instance identifier.
func _make_uid() -> String:  # Create persistent placed-building id.
	var uid: String = "building_%04d" % _next_uid  # Readable zero-padded identifier.
	_next_uid += 1  # Advance counter for next placement.
	return uid  # Return unique id.


# Adds one validated building record to the placed and occupancy indexes.
func _commit_plot(plot: PlacedBuilding) -> void:  # Register a placed building and all occupied grid cells.
	var definition: BuildingDefinition = catalog.get_by_id(plot.definition_id)  # Resolve footprint size.
	var cells: Vector2i = get_rotated_cells(definition, plot.rotation)  # Oriented footprint dimensions.
	placed[plot.uid] = plot  # Index instance for O(1) access.
	for dy: int in range(cells.y):  # Mark every occupied row.
		for dx: int in range(cells.x):  # Mark every occupied column.
			occupancy[Vector2i(plot.grid_x + dx, plot.grid_y + dy)] = plot.uid  # Map cell to owning instance in O(1).
	var numeric_suffix: int = int(plot.uid.get_slice("_", 1)) if plot.uid.begins_with("building_") else 0  # Derive numeric uid suffix.
	_next_uid = maxi(_next_uid, numeric_suffix + 1)  # Never reuse a restored id.


# Serializes bank and all placed buildings through the cross-platform save store.
func save_state() -> int:  # Save every construction change immediately.
	if save_store == null or bank == null:  # Avoid saving before attachment.
		return 0  # Report failure safely.
	var rows: Array = []  # JSON array of placed building objects.
	for item: Variant in placed.values():  # Preserve live placed buildings.
		rows.append((item as PlacedBuilding).to_save_data())  # Append serializable instance data.
	var saved: int = save_store.save_data({"version": 1, "bank": bank.to_save_data(), "buildings": rows})  # Write atomically to Documents/My Games path.
	if saved == 0:  # Surface persistence failure without discarding the placed building.
		status_message = "Warning: save file could not be written"  # Tell the player.
	return saved  # Return persistence result.


# Restores bank and placed buildings from disk, skipping any invalid legacy records.
func _load_persisted_state() -> void:  # Rebuild runtime state from the save system.
	var data: Dictionary = save_store.load_data()  # Read saved JSON or empty defaults.
	if data.is_empty():  # Fresh game keeps starting resources.
		return  # No saved buildings to restore.
	bank.apply_save_data(data.get("bank", {}) as Dictionary)  # Restore economy first.
	var rows: Array = data.get("buildings", []) as Array  # Read placed building array.
	for entry: Variant in rows:  # Restore each saved building independently.
		if not (entry is Dictionary):  # Ignore malformed entries safely.
			continue  # Keep loading remaining records.
		var plot: PlacedBuilding = PlacedBuilding.new(entry as Dictionary)  # Build record from saved fields.
		var definition: BuildingDefinition = catalog.get_by_id(plot.definition_id)  # Validate catalog id.
		if definition == null:  # Skip buildings added/removed across future expansions safely.
			continue  # Preserve valid records only.
		if evaluate_site(definition, plot.grid_x, plot.grid_y, plot.rotation) == "":  # Validate bounds, overlap and terrain against existing map.
			_commit_plot(plot)  # Restore visible building and occupancy.


# Reloads persisted state into the live attached world (used for save/load verification).
func reload_from_disk() -> void:  # Rebuild runtime construction state from saved JSON.
	placed.clear()  # Clear visual/runtime placement state first.
	occupancy.clear()  # Clear occupancy index.
	placement_active = 0  # Cancel any active placement.
	selected_definition = null  # Clear selection.
	bank.reset_starting()  # Clear old economy before restoring.
	_next_uid = 1  # Reset id allocator before restore.
	_load_persisted_state()  # Reload saved bank and buildings.
	_refresh_visuals()  # Redraw restored buildings and cards.


# Refreshes both world-space and screen-space construction visuals.
func _refresh_visuals() -> void:  # Synchronize rendering with manager state.
	if _layer != null:  # Guard against missing world layer.
		_layer.queue_redraw()  # Redraw placed buildings and preview.
	_refresh_hud_only()  # Refresh cards, resource bar and hints.


# Refreshes only the UI canvas when preview validity changes.
func _refresh_hud_only() -> void:  # Update UI without unnecessary world redraw.
	if _hud != null:  # Guard against missing HUD.
		_hud.refresh()  # Queue a HUD redraw.


# Reports a read-only snapshot for live driving, HUD diagnostics and tests.
func get_state_snapshot() -> Dictionary:  # Expose construction state as plain values.
	return {"attached": _attached, "placement_active": placement_active, "selected_id": selected_definition.id if selected_definition != null else "", "rotation": rotation, "preview_grid": preview_grid, "preview_valid": preview_valid, "preview_reason": preview_reason, "status_message": status_message, "resources": bank.resources.duplicate() if bank != null else {}, "level": bank.level if bank != null else 0, "placed_count": placed.size(), "occupied_cells": occupancy.size(), "save_path": save_store.save_path if save_store != null else "", "menu_open": _hud.menu_open if _hud != null else 0}  # Return fresh diagnostic values.
