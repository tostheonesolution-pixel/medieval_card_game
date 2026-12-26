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
var menu_catalog: MenuCatalog = null  # Reusable food, people and resource card definitions separated from UI.
var bank: BankState = null  # Persistent economy for construction resources.
var save_store: GameSaveStore = null  # Documents/My Games save backend with test override support.
var population: PopulationState = null  # Persistent roster of real people with arrivals, skills, jobs and homes.
var unit_arrivals: UnitArrivalState = null  # Persistent random timer, type and location generator for units.
var performance: PerformanceGovernor = null  # Runtime-only adaptive quality governor for CPU, RAM and FPS safeguards.
var card_index: CardIndex = null  # Unified live index of every individual card for cross-category search.
var card_database: CardDatabase = null  # Central startup-loaded, schema-validated card definition registry.
var world_sim: WorldSimulation = null  # Persistent synchronized clock, calendar, weather, season and temperature.
var placed: Dictionary = {}  # O(1) map from instance uid to PlacedBuilding.
var deployed: Dictionary = {}  # O(1) map from instance uid to placed person, food, or unit card.
var occupancy: Dictionary = {}  # O(1) map from grid Vector2i cell to occupying instance uid.
var placement_active: int = 0  # Integer one while a selected card is awaiting map placement.
var selected_definition: BuildingDefinition = null  # Definition currently being previewed.
var selected_entry: MenuEntry = null  # Placeable person, food, or unit card currently being previewed.
var placement_kind: String = ""  # building or entry while placement is active.
var rotation: int = 0  # Clockwise quarter turns applied to the preview footprint.
var preview_grid: Vector2i = Vector2i.ZERO  # Snapped top-left grid coordinate of the preview.
var preview_valid: int = 0  # Integer one for green valid placement, zero for red invalid placement.
var preview_reason: String = ""  # Human-readable invalidity reason shown in the HUD.
var status_message: String = ""  # Latest construction feedback message.
var drag_active: int = 0  # Integer one while a mouse drag owns the shared placement preview.
var drag_mode: String = ""  # new_building, new_entry, move_building or move_entry.
var drag_source_uid: String = ""  # Existing map instance being relocated; empty for menu drags.
var drag_pending_kind: String = ""  # building or entry under a pressed map card before threshold.
var drag_pending_uid: String = ""  # Existing instance awaiting drag threshold.
var drag_press_screen: Vector2 = Vector2.ZERO  # Viewport point where map drag started.
var drag_grab_offset: Vector2 = Vector2.ZERO  # World offset from footprint center to grab point.

var _fields: TerrainFields = null  # Read-only reference to existing generated terrain heights.
var _hydrology: TerrainHydrology = null  # Read-only reference to existing generated river coverage.
var _attached: int = 0  # Integer one after the construction layer is live.
var _next_uid: int = 1  # Monotonic suffix for newly placed building ids.
var _next_entity_uid: int = 1  # Monotonic suffix for newly placed non-building card ids.
var _save_progress_accumulator: float = 0.0  # Seconds since last periodic mid-construction save.
var _population_ui_accumulator: float = 0.0  # Accumulates real seconds between live need-bar repaints.
var _population_save_accumulator: float = 0.0  # Accumulates real seconds between population autosaves.
var _population_sim_accumulator: float = 0.0  # Real elapsed time batched into the next adaptive NPC simulation tick.
var _animation_accumulator: float = 0.0  # Real seconds accumulated toward the next permitted animation redraw.
var _last_population_event_serial: int = 0  # Tracks arrival notices already announced in HUD.
var _cursor_world: Vector2 = TerrainProfile.WORLD_CENTER  # Latest world-space mouse target used for rotation refresh.
var _layer: BuildingPlacementLayer = null  # World-space 2D renderer for placed buildings and previews.
var _hud: BuildingHud = null  # Screen-space card menu and construction HUD.
var _hud_canvas: CanvasLayer = null  # High-layer canvas hosting the interface above terrain.
var _cursor_layer: CanvasLayer = null  # Highest UI-only canvas hosting the custom pointer.
var _cursor: GameCursor = null  # Custom arrow rendered above every game object without consuming input.
var _cursor_context_key: String = ""  # Cheap cache key avoids rebuilding HUD layout every frame while cursor context is unchanged.
var _atmosphere_layer: CanvasLayer = null  # Screen-space atmosphere layer between world art and HUD.
var _atmosphere: WorldAtmosphere = null  # Full-map day/night lighting and weather visualizer.


# Schedules automatic attachment when launched as the real game autoload.
func _ready() -> void:  # Godot autoload lifecycle callback.
	if auto_attach_state == 1:  # Only the real game autoload performs automatic scene discovery.
		call_deferred("_attach_when_scene_ready")  # Wait until the main scene and terrain exist.


# Feeds focus state to the governor and persists progress on normal window close.
func _notification(what: int) -> void:  # Runtime-only power and persistence safeguards.
	if performance == null:  # Notification may arrive before subsystem creation.
		return  # Nothing to adjust yet.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:  # Game window moved to background.
		performance.window_focused = 0  # Lower animation and simulation cadence without losing elapsed time.
		if _cursor != null and is_instance_valid(_cursor):  # Pointer belongs to active game play only.
			_cursor.set_pointer_active(0)  # Restore normal system cursor when player leaves the game window.
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:  # Player returned to game.
		performance.window_focused = 1  # Allow governor to restore full quality when load is healthy.
		if _cursor != null and is_instance_valid(_cursor):  # Re-entering active play.
			_cursor.set_pointer_active(1)  # Hide system arrow again and show custom UI arrow.
	elif what == NOTIFICATION_WM_CLOSE_REQUEST and _attached == 1 and save_store != null:  # Normal window close.
		if _cursor != null and is_instance_valid(_cursor):  # Closing leaves the game.
			_cursor.set_pointer_active(0)  # Restore normal system pointer during shutdown.
		save_state()  # Preserve latest NPC needs and partial construction progress.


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
	card_database = CardDatabase.new()  # Fresh central database loader.
	card_database.load_default()  # Load, validate, deduplicate and index every static card definition at game startup.
	catalog = BuildingCatalog.new(card_database)  # Build reusable definitions from validated central records.
	menu_catalog = MenuCatalog.new(card_database)  # Load non-building templates from the same central records.
	bank = BankState.new()  # Start with a clean economy before loading saved values.
	population = PopulationState.new()  # Fresh residents and timed arrivals before loading saved population.
	unit_arrivals = UnitArrivalState.new()  # Fresh random unit arrival scheduler before loading saved timer.
	performance = PerformanceGovernor.new()  # Fresh runtime-only adaptive quality governor.
	card_index = CardIndex.new(self)  # Single search pipeline reading every live card source.
	world_sim = WorldSimulation.new()  # Fresh clock/weather before loading saved environment.
	save_store = GameSaveStore.new(explicit_save_path)  # Resolve persistent save path or test override.
	placed.clear()  # Clear placed instance registry first.
	deployed.clear()  # Clear placed people, food, and units first.
	occupancy.clear()  # Clear occupied-cell index first.
	_next_uid = 1  # Reset instance id counter for deterministic new uids.
	_next_entity_uid = 1  # Reset card entity id counter.
	_save_progress_accumulator = 0.0  # Reset construction autosave timer.
	_population_ui_accumulator = 0.0  # Reset live population repaint timer.
	_population_save_accumulator = 0.0  # Reset population autosave timer.
	_population_sim_accumulator = 0.0  # Reset adaptive simulation tick accumulation.
	_animation_accumulator = 0.0  # Reset animation redraw budget.
	_last_population_event_serial = population.event_serial  # Avoid replaying old arrival notices.
	placement_active = 0  # Start outside placement mode.
	selected_definition = null  # Start with no selected building.
	selected_entry = null  # Start with no selected non-building item.
	placement_kind = ""  # Start outside both placement types.
	rotation = 0  # Reset preview rotation.
	preview_valid = 0  # Clear old validity state.
	preview_reason = ""  # Clear old reason text.
	status_message = ""  # Clear old feedback.
	drag_active = 0  # Start outside drag operations.
	drag_mode = ""  # No drag mode.
	drag_source_uid = ""  # No existing map source grabbed.
	drag_pending_kind = ""  # No pending map drag.
	drag_pending_uid = ""  # No pending source id.
	drag_grab_offset = Vector2.ZERO  # Reset pointer-to-center offset.
	_install_runtime_nodes()  # Create the 2D world layer and responsive HUD.
	_load_persisted_state()  # Restore bank and placed buildings through the save system.
	_attached = 1  # Mark the system live after all nodes exist.
	_refresh_visuals()  # Draw the restored settlement and updated cards.


# Removes previously attached UI and layer nodes safely before rebuilding.
func _clear_runtime_nodes() -> void:  # Clear old visual state without touching existing map nodes.
	if _cursor != null and is_instance_valid(_cursor):  # Old topmost pointer must release the system cursor before another replaces it.
		_cursor.set_pointer_active(0)  # Restore normal cursor before deferring node removal.
		_cursor.queue_free()  # Remove old custom pointer safely.
	if _cursor_layer != null and is_instance_valid(_cursor_layer):  # Remove its dedicated topmost canvas.
		_cursor_layer.queue_free()  # Defer safe UI cleanup.
	if _atmosphere_layer != null and is_instance_valid(_atmosphere_layer):  # Remove atmosphere canvas when present.
		_atmosphere_layer.queue_free()  # Defer safe overlay cleanup.
	if _hud_canvas != null and is_instance_valid(_hud_canvas):  # Remove the previous HUD canvas when present.
		_hud_canvas.queue_free()  # Defer safe UI cleanup.
	if _layer != null and is_instance_valid(_layer):  # Remove the previous world layer when present.
		_layer.queue_free()  # Defer safe layer cleanup.
	_hud = null  # Clear stale HUD reference immediately.
	_hud_canvas = null  # Clear stale canvas reference immediately.
	_cursor = null  # Clear stale custom cursor reference immediately.
	_cursor_layer = null  # Clear stale cursor canvas reference immediately.
	_cursor_context_key = ""  # Reset cursor context cache after detaching UI.
	_atmosphere = null  # Clear stale atmosphere renderer reference.
	_atmosphere_layer = null  # Clear stale atmosphere canvas reference.
	_layer = null  # Clear stale layer reference immediately.
	_attached = 0  # Mark detached until installation completes.


# Creates the new 2D construction layer and full-rect responsive HUD under the existing world.
func _install_runtime_nodes() -> void:  # Build child nodes in dependency order.
	_layer = BuildingPlacementLayer.new()  # Allocate the world-space 2D renderer.
	_layer.name = "BuildingPlacementLayer"  # Stable scene-tree name for diagnostics.
	world.add_child(_layer)  # Add it above terrain beneath the world root.
	_layer.configure(self)  # Connect renderer to manager state.
	_atmosphere_layer = CanvasLayer.new()  # Separate screen-space lighting/weather canvas.
	_atmosphere_layer.name = "WorldAtmosphereLayer"  # Stable tree name.
	_atmosphere_layer.layer = 10  # Above terrain/buildings and cards, below HUD twenty and cursor one hundred.
	world.add_child(_atmosphere_layer)  # Attach overlay without enclosing or replacing the map.
	_atmosphere = WorldAtmosphere.new()  # Full-screen procedural atmosphere and moving weather.
	_atmosphere.name = "WorldAtmosphere"  # Stable tree name.
	_atmosphere.configure(self)  # Connect to synchronized simulation.
	_atmosphere_layer.add_child(_atmosphere)  # Enter CanvasLayer.
	_atmosphere.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # Cover entire independent map view.
	_hud_canvas = CanvasLayer.new()  # Allocate a separate screen-space UI canvas.
	_hud_canvas.name = "ConstructionHudLayer"  # Stable tree name for the UI layer.
	_hud_canvas.layer = 20  # Keep cards above terrain and world art.
	world.add_child(_hud_canvas)  # Attach HUD canvas to existing world.
	_hud = BuildingHud.new()  # Allocate full-screen transparent HUD hosting separate navigation menus.
	_hud.name = "BuildingHud"  # Stable tree name for the navigation interface.
	_hud.configure(self)  # Connect UI to catalog, bank and placement state.
	_hud_canvas.add_child(_hud)  # Add HUD so it fills the current viewport without enclosing the map.
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # Make the HUD responsive to viewport changes.
	_cursor_layer = CanvasLayer.new()  # Dedicated UI canvas above the map and card menus.
	_cursor_layer.name = "GameCursorLayer"  # Stable tree name for the custom pointer layer.
	_cursor_layer.layer = 100  # Strictly above HUD canvas layer twenty and all world objects.
	world.add_child(_cursor_layer)  # Attach screen-space pointer canvas without changing terrain.
	_cursor = GameCursor.new()  # Allocate procedural arrow pointer.
	_cursor.name = "GameCursor"  # Stable tree name for diagnostics and tests.
	_cursor_layer.add_child(_cursor)  # Add arrow to highest UI canvas; mouse_filter stays transparent.
	if performance != null and performance.window_focused == 0:  # Game may attach while unfocused.
		_cursor.set_pointer_active(0)  # Keep normal OS cursor visible until player returns.


# Advances real-time construction sites and the snapped transparent placement preview.
func _process(delta: float) -> void:  # Update every rendered frame.
	if _attached == 0:  # Wait until attached to the existing world.
		return  # Nothing to advance yet.
	if performance == null:  # Safeguard for manually constructed test controllers.
		performance = PerformanceGovernor.new()  # Always have an adaptive governor.
	var population_count: int = population.people.size() if population != null else 0  # O(1) resident workload measure.
	var card_count: int = placed.size() + deployed.size()  # O(1) placed-card workload measure.
	performance.update(delta, Engine.get_frames_per_second(), population_count, card_count, get_under_construction_count())  # Dynamically adjust cadence without restart.
	if world_sim != null:  # Synchronized environment clock runs every active frame.
		world_sim.advance(delta)  # Advance exact two-real-hour day, seasons and random weather together.
	_advance_population(delta)  # People arrive and needs change continuously.
	_advance_unit_arrivals(delta)  # Units arrive randomly on their own schedule and map locations.
	_advance_construction(delta)  # Progress all incomplete placed buildings.
	var over_placement_controls: int = _hud.is_over_placement_control() if _hud != null else 0  # Explicit Confirm/Cancel hover must not relocate selected map preview.
	if placement_active == 1 and (selected_definition != null or selected_entry != null) and camera != null and (drag_active == 1 or over_placement_controls == 0):  # Dragged objects follow even over UI; click placement stays stable over its buttons.
		var pointer_world: Vector2 = camera.get_global_mouse_position()  # Exact world point under current pointer.
		if drag_active == 1:  # Existing map objects preserve where the player grabbed them.
			pointer_world -= drag_grab_offset  # Shift target so grabbed point remains under the pointer.
		update_preview_at_world(pointer_world)  # Follow every rendered frame with zero throttling or interpolation.
	_update_cursor_state()  # Select one of eight themed contextual cursors without touching input.


# Chooses the active cursor state from placement, map dragging and actual hovered UI/world item.
func _update_cursor_state() -> void:  # Context resolution runs automatically every frame with cached signature.
	if _cursor == null or camera == null or _hud == null:  # Wait until UI pointer is installed.
		return  # Nothing to style yet.
	var hover_ready: String = ""  # Capture construction completion change while hovering same building.
	if _hud._world_hover.has("plot"):  # Live placed building under pointer.
		var hover_plot: PlacedBuilding = _hud._world_hover["plot"] as PlacedBuilding  # Construction state.
		hover_ready = str(int(hover_plot != null and hover_plot.construction_progress >= 1.0))  # Busy or ready token.
	var economy_sig: String = "%s:%s" % [bank.level if bank != null else 0, str(bank.resources) if bank != null else ""]  # Affordability changes cursor state even with stationary mouse.
	var signature: String = "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [drag_active, _hud.menu_open, _hud.active_menu, _hud.search_query, _hud.search_category, _hud.scroll_row, _hud._mouse_pos, _hud.selected_person_id, _hud._world_hover_key, hover_ready, placement_active, preview_valid, camera._drag_state, selected_entry.id if selected_entry != null else "", economy_sig, selected_definition.id if selected_definition != null else "", selected_definition.category if selected_definition != null else ""]  # All inputs that can change pointer context.
	if signature == _cursor_context_key:  # Avoid expensive menu layout resolution on unchanged frames.
		return  # Current cursor already reflects context.
	_cursor_context_key = signature  # Remember resolved context signature.
	var next_state: String = GameCursor.STATE_NORMAL  # Default dagger over open map.
	if drag_active == 1:  # Active mouse drag uses the grab/loot cursor.
		next_state = GameCursor.STATE_GRAB  # Grasping armored hand communicates held object.
	elif placement_active == 1 and (selected_definition != null or selected_entry != null):  # Active building placement.
		if preview_valid == 0:  # Invalid terrain, overlap, bounds or funds.
			next_state = GameCursor.STATE_BLOCKED  # Rusted chained sword.
		elif selected_definition != null and selected_definition.id == "healer":  # Healer placement is restorative magic context.
			next_state = GameCursor.STATE_CAST  # Blue crystal sceptre.
		elif selected_definition != null and selected_definition.category == "Military":  # Defensive/military buildings.
			next_state = GameCursor.STATE_ATTACK  # Crossed flaming swords.
		else:  # Valid ordinary building placement.
			next_state = GameCursor.STATE_HOVER  # Interactive gauntlet.
	elif camera._drag_state == 1:  # Middle-button map grab in progress.
		next_state = GameCursor.STATE_GRAB  # Armored grabbing hand.
	else:  # Normal hover over menus, top bar, map cards or bare map.
		next_state = _hud.get_cursor_state_hint()  # Single UI-owned context mapping.
	_cursor.set_cursor_state(next_state)  # Switch only visible sprite when context differs.


# Advances every under-construction building and saves progress periodically and on completion.
func _advance_construction(delta: float) -> void:  # Real-time construction stage driver.
	if delta <= 0.0 or placed.is_empty():  # Skip idle or empty settlements.
		return  # No progress to apply.
	var progressed: int = 0  # Integer one when any site advanced.
	var completed_names: Array[String] = []  # Buildings that reached 100 percent this frame.
	for item: Variant in placed.values():  # Visit every placed building once.
		var plot: PlacedBuilding = item as PlacedBuilding  # Typed placed record.
		if plot.construction_progress >= 1.0:  # Completed buildings stay complete.
			continue  # Skip finished sites.
		var before: float = plot.construction_progress  # Previous normalized progress.
		var duration: float = maxf(0.5, plot.construction_duration)  # Avoid divide by zero on damaged saves.
		plot.construction_progress = minf(1.0, before + delta / duration)  # Advance by real elapsed seconds.
		if plot.construction_progress > before:  # Real progress was applied.
			progressed = 1  # Mark visual update required.
		if plot.construction_progress >= 1.0:  # Newly completed building.
			var definition: BuildingDefinition = catalog.get_by_id(plot.definition_id)  # Resolve display name.
			if definition != null:  # Safely ignore unknown future definitions.
				completed_names.append(definition.display_name)  # Record completion notice.
	if progressed == 0:  # No site moved this frame.
		return  # Avoid unnecessary redraws and saves.
	_save_progress_accumulator += delta  # Accumulate elapsed progress time.
	if not completed_names.is_empty():  # Announce finished construction.
		status_message = "Completed %s" % completed_names[completed_names.size() - 1]  # Show completion feedback.
	if _save_progress_accumulator >= 1.0 or not completed_names.is_empty():  # Persist periodically and exactly at completion.
		_save_progress_accumulator = 0.0  # Reset autosave timer.
		save_state()  # Keep mid-construction progress and completion durable.
	_animation_accumulator += delta  # Accumulate elapsed animation time.
	if not completed_names.is_empty() or _animation_accumulator >= performance.get_animation_interval():  # Respect adaptive animation cadence.
		_animation_accumulator = 0.0  # Reset animation repaint budget.
		if _layer != null:  # Guard missing renderer.
			_layer.queue_redraw()  # Repaint stages, scaffolding and progress bars without forcing a HUD rebuild.
		_refresh_hud_only()  # Keep hovered construction details updated at the same cadence.


# Advances population arrival timing and needs, announcing new arrivals and persisting changes.
func _advance_population(delta: float) -> void:  # Real-time population driver.
	if population == null or delta <= 0.0:  # Guard detached or zero-time tick.
		return  # Nothing to advance.
	_population_sim_accumulator += delta  # Batch tiny frame deltas into allocation-free NPC ticks.
	var simulation_step: float = performance.get_population_tick_interval()  # Current adaptive tick cadence.
	if _population_sim_accumulator < simulation_step:  # Wait until enough real time accumulated.
		return  # No full NPC pass every rendered frame at lower quality tiers.
	var elapsed_step: float = _population_sim_accumulator  # Preserve all elapsed gameplay time.
	_population_sim_accumulator = 0.0  # Reset accumulator after consuming elapsed time.
	var changed: int = population.advance(elapsed_step, world_sim)  # Advance arrivals, routines, needs and weather reactions by full elapsed time.
	if changed == 0:  # No residents or changes yet.
		return  # Skip redraw/save work.
	_population_ui_accumulator += elapsed_step  # Accumulate UI cadence.
	_population_save_accumulator += elapsed_step  # Accumulate autosave cadence.
	var arrival_changed: int = int(population.event_serial != _last_population_event_serial)  # New group notice awaiting display.
	if arrival_changed == 1:  # New people joined since previous frame.
		_last_population_event_serial = population.event_serial  # Mark this notice as announced.
		status_message = population.last_event  # Show alone or family arrival feedback.
		_refresh_hud_only()  # New people cards and status appear immediately without redrawing unchanged world cards.
		save_state()  # Persist arrivals immediately.
		_population_save_accumulator = 0.0  # Reset autosave timer.
	elif _population_ui_accumulator >= performance.get_population_ui_interval():  # Periodic repaint at adaptive cadence.
		_refresh_hud_only()  # Update person cards/details without redrawing world layer.
		_population_ui_accumulator = 0.0  # Reset repaint cadence.
	if _population_save_accumulator >= performance.get_save_interval():  # Persist need drift at adaptive cadence.
		_population_save_accumulator = 0.0  # Reset cadence before writing.
		save_state()  # Persist residents and all shared game state.


# Advances the random unit scheduler, then places every arriving unit on random valid terrain.
func _advance_unit_arrivals(delta: float) -> void:  # Independent random unit arrival driver.
	if unit_arrivals == null or delta <= 0.0 or menu_catalog == null:  # Guard detached or zero-time tick.
		return  # Nothing to advance.
	var arriving_types: Array[String] = unit_arrivals.advance(delta)  # Random unit types due this tick.
	var spawned_names: Array[String] = []  # Names of units successfully positioned on the map.
	for unit_id: String in arriving_types:  # Spawn each randomly selected unit independently.
		var template: MenuEntry = menu_catalog.get_by_id(unit_id)  # Resolve unit icon, name and footprint.
		if template == null or template.menu_id != "units":  # Ignore unknown future template.
			continue  # Keep processing valid arrivals.
		var chosen_site: Vector2i = _random_unit_site(template.grid_size)  # Pick random valid unoccupied terrain.
		if chosen_site.x < 0:  # Map could not fit this arrival.
			continue  # Skip without adding anything to a menu.
		var entity: PlacedEntity = PlacedEntity.new({"uid": _make_entity_uid(), "entry_id": unit_id, "category": "units", "grid_x": chosen_site.x, "grid_y": chosen_site.y})  # Persistent random unit card on map.
		_commit_entity(entity)  # Register unit world card and occupied cells.
		spawned_names.append(template.display_name)  # Record readable arrival.
	if spawned_names.is_empty():  # No unit placed this tick.
		return  # Avoid empty save or redraw.
	status_message = "A wandering %s has arrived in the kingdom." % spawned_names[spawned_names.size() - 1]  # Announce the random unit arrival.
	save_state()  # Persist scheduler state and spawned unit cards.
	_refresh_visuals()  # Draw new unit card(s) on the independent map.


# Finds a random valid and unoccupied map site for an arriving unit footprint.
func _random_unit_site(cells: Vector2i) -> Vector2i:  # Rejection sampling respects bounds, terrain and overlapping cards.
	for attempt: int in range(180):  # Plenty of attempts on the mostly open island.
		var candidate: Vector2i = unit_arrivals.random_grid_position(cells)  # Random grid coordinates generated from persisted RNG.
		if evaluate_site_cells(cells, candidate.x, candidate.y) == "":  # Reuse actual terrain and occupancy validation.
			return candidate  # Legal random location.
	return Vector2i(-999, -999)  # No valid location found this tick.


# Handles placement confirmation, cancellation and rotation from the world-space input bridge inside the game viewport.
func handle_placement_input(event: InputEvent) -> void:  # Receive map input forwarded by BuildingPlacementLayer.
	if _attached == 0:  # Ignore input before live world attachment.
		return  # Nothing to manipulate yet.
	if drag_active == 0 and placement_active == 0 and event is InputEventMouseButton:  # Menu-closed map press may start repositioning an existing card.
		var press: InputEventMouseButton = event as InputEventMouseButton  # Typed pointer press.
		if press.pressed and press.button_index == MOUSE_BUTTON_LEFT and (_hud == null or _hud.menu_open == 0):  # Empty hand left press on map.
			if _begin_pending_map_drag(press.position) == 1:  # Pressed directly on a placed building or entity card.
				get_viewport().set_input_as_handled()  # Own this gesture until release or threshold failure.
				return  # Pending drag; motion beyond threshold lifts card.
		return  # Other map buttons keep camera/navigation behavior.
	if placement_active == 0:  # Ignore world build actions outside placement/drag mode.
		return  # Leave ordinary map navigation unchanged.
	if event is InputEventMouseMotion:  # Resolve pointer movement immediately on the event, without waiting for next frame.
		var move_event: InputEventMouseMotion = event as InputEventMouseMotion  # Typed pointer motion.
		if camera != null and drag_active == 1:  # Dragged object follows pointer even across UI; release over UI cancels.
			update_drag_at_screen(move_event.position)  # Apply grab offset and exact current cursor world point.
		elif camera != null and (_hud == null or _hud.is_over_placement_control() == 0):  # Keep preview frozen while pointer visits Confirm/Cancel controls.
			update_preview_at_world(world_from_screen(move_event.position))  # Move shared building/entry preview to exact current cursor world point.
		return  # Motion stays unconsumed so camera and normal pointer behavior remain untouched.
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:  # R rotates clockwise before placement.
		rotate_placement()  # Rotate the selected preview.
		get_viewport().set_input_as_handled()  # Consume the rotation key.
	elif event is InputEventMouseButton and event.pressed:  # Map clicks confirm or cancel placement.
		var click: InputEventMouseButton = event as InputEventMouseButton  # Typed mouse button view.
		if click.button_index == MOUSE_BUTTON_LEFT:  # Left click confirms at the clicked cursor location.
			if drag_active == 1:  # Direct event delivery fallback for drag release.
				finish_drag_at_screen(click.position)  # Drop, validate and clear drag transaction.
				get_viewport().set_input_as_handled()  # Consume release.
				return  # Finished drag branch.
			update_preview_at_world(world_from_screen(click.position))  # Re-evaluate at the exact click location.
			confirm_placement()  # Attempt construction and payment.
			get_viewport().set_input_as_handled()  # Consume the placement click.
		elif click.button_index == MOUSE_BUTTON_RIGHT:  # Right click cancels placement mode.
			if drag_active == 1:  # Cancel active drag and restore any lifted original object.
				cancel_drag()  # Full drag transaction rollback.
			else:  # Regular placement cancellation.
				cancel_placement()  # Exit placement and remove the ghost.
			get_viewport().set_input_as_handled()  # Consume the cancel click.


# Converts a viewport-space mouse position to world coordinates using the live 2D camera.
func world_from_screen(screen_position: Vector2) -> Vector2:  # Invert the active camera transform.
	var viewport_size: Vector2 = camera.get_viewport_rect().size  # Current logical viewport size.
	var zoom_value: float = maxf(0.001, camera.zoom.x)  # Current scalar camera magnification.
	return camera.position + (screen_position - viewport_size * 0.5) / zoom_value  # Return the world point under the screen coordinate.


# Converts an existing map card's center to world coordinates.
func get_plot_world_center(plot: PlacedBuilding) -> Vector2:  # Grab offset calculation.
	var definition: BuildingDefinition = catalog.get_by_id(plot.definition_id)  # Footprint owner.
	if definition == null:  # Missing definition.
		return TerrainProfile.WORLD_CENTER  # Safe fallback.
	var cells: Vector2i = get_rotated_cells(definition, plot.rotation)  # Oriented footprint.
	return TerrainProfile.ISLAND_ORIGIN + (Vector2(plot.grid_x, plot.grid_y) + Vector2(cells) * 0.5) * BuildingCatalog.GRID_SIZE  # World center.


# Converts an existing deployed entity card's center to world coordinates.
func get_entity_world_center(entity: PlacedEntity) -> Vector2:  # Grab offset calculation.
	var entry: MenuEntry = menu_catalog.get_by_id(entity.entry_id)  # Footprint owner.
	if entry == null:  # Missing definition.
		return TerrainProfile.WORLD_CENTER  # Safe fallback.
	return TerrainProfile.ISLAND_ORIGIN + (Vector2(entity.grid_x, entity.grid_y) + Vector2(entry.grid_size) * 0.5) * BuildingCatalog.GRID_SIZE  # World center.


# Resolves the player's pointer to a placed map card and records a pending drag press.
func _begin_pending_map_drag(screen_pos: Vector2) -> int:  # Threshold avoids stealing ordinary clicks.
	if camera == null:  # Not ready.
		return 0  # No drag.
	if _hud != null and _hud.is_screen_over_ui(screen_pos) == 1:  # Never start from HUD controls.
		return 0  # Leave UI interaction alone.
	var hovered: Dictionary = get_hovered_card(world_from_screen(screen_pos))  # Exact occupancy under press.
	if hovered.has("definition") and hovered.has("plot"):  # Existing building card.
		var plot: PlacedBuilding = hovered["plot"] as PlacedBuilding  # Real persistent record.
		if plot == null or not placed.has(plot.uid):  # Validate live record.
			return 0  # Nothing to grab.
		drag_pending_kind = "building"  # Remember source type.
		drag_pending_uid = plot.uid  # Remember record id.
		drag_press_screen = screen_pos  # Store press location.
		return 1  # Pending map drag armed.
	if hovered.has("entry") and hovered.has("entity"):  # Existing deployed unit/food/resource/animal card.
		var entity: PlacedEntity = hovered["entity"] as PlacedEntity  # Real persistent record.
		if entity == null or not deployed.has(entity.uid):  # Validate live record.
			return 0  # Nothing to grab.
		drag_pending_kind = "entry"  # Remember source type.
		drag_pending_uid = entity.uid  # Remember record id.
		drag_press_screen = screen_pos  # Store press location.
		return 1  # Pending map drag armed.
	return 0  # Pressed empty terrain.


# Clears only the pending press state without touching normal placement.
func _clear_pending_drag() -> void:  # Gesture cancellation/release below threshold.
	drag_pending_kind = ""  # No pending kind.
	drag_pending_uid = ""  # No pending record.
	drag_press_screen = Vector2.ZERO  # Clear press coordinate.


# Clears a pending map press released before the drag threshold without consuming other state.
func release_pending_drag() -> void:  # HUD release callback for ordinary map-card clicks.
	_clear_pending_drag()  # Clear pending gesture only.


# Clears all runtime drag transaction fields after success/cancel.
func _reset_drag_state() -> void:  # Transaction cleanup.
	drag_active = 0  # No active drag.
	drag_mode = ""  # No mode.
	drag_source_uid = ""  # No lifted instance.
	drag_grab_offset = Vector2.ZERO  # No grab offset.
	_clear_pending_drag()  # No pending press either.


# Starts dragging an existing map card only after pointer movement passes the threshold.
func handle_drag_pointer_motion(screen_pos: Vector2) -> int:  # Called from HUD motion before hover handling.
	if drag_active == 1:  # Already holding an object.
		update_drag_at_screen(screen_pos)  # Immediate exact pointer tracking.
		return 1  # Input owned by drag.
	if drag_pending_uid.is_empty() or camera == null:  # No pending pressed card.
		return 0  # Normal pointer motion.
	var threshold: float = 10.0 * clampf(camera.get_viewport_rect().size.y / 1080.0, 0.65, 2.0)  # Screen-scaled grab threshold.
	if drag_press_screen.distance_to(screen_pos) < threshold:  # Still a possible ordinary click.
		return 0  # Wait for clear drag intent.
	if _start_existing_drag() == 0:  # Source became invalid/missing.
		_clear_pending_drag()  # Clear safely.
		return 0  # No drag started.
	update_drag_at_screen(screen_pos)  # Follow current pointer immediately.
	return 1  # Input now owned by active drag.


# Lifts an existing building or entry off its cells and enters shared preview mode.
func _start_existing_drag() -> int:  # Transactional map relocation start.
	var press_world: Vector2 = world_from_screen(drag_press_screen)  # Exact original grab point.
	if drag_pending_kind == "building":  # Relocate persistent building.
		var plot: PlacedBuilding = placed.get(drag_pending_uid, null) as PlacedBuilding  # Source.
		var definition: BuildingDefinition = catalog.get_by_id(plot.definition_id) if plot != null else null  # Footprint.
		if plot == null or definition == null:  # Invalid source.
			return 0  # Fail safely.
		drag_grab_offset = press_world - get_plot_world_center(plot)  # Preserve grabbed point under cursor.
		for dy: int in range(get_rotated_cells(definition, plot.rotation).y):  # Release own occupied cells while lifted.
			for dx: int in range(get_rotated_cells(definition, plot.rotation).x):  # Footprint columns.
				var cell: Vector2i = Vector2i(plot.grid_x + dx, plot.grid_y + dy)  # Cell key.
				if str(occupancy.get(cell, "")) == plot.uid:  # Never erase another owner.
					occupancy.erase(cell)  # Temporarily free source footprint for relocation validation.
		selected_definition = definition  # Reuse building preview renderer.
		selected_entry = null  # Clear entry selection.
		placement_kind = "building"  # Building preview path.
		rotation = plot.rotation  # Keep authored orientation during drag.
		preview_grid = Vector2i(plot.grid_x, plot.grid_y)  # Start at original cell.
		drag_active = 1  # Active transaction.
		drag_mode = "move_building"  # Existing building relocation.
		drag_source_uid = plot.uid  # Preserve original uid.
		placement_active = 1  # Shared preview active.
		_clear_pending_drag()  # Pending converted to active.
		status_message = "Dragging %s — release to drop" % definition.display_name  # Clear feedback.
		if _hud != null:  # Suppress map tooltip while lifting.
			_hud._world_hover = {}  # Clear stale hover.
			_hud._world_hover_key = ""  # Clear hover identity.
		update_preview_at_world(press_world - drag_grab_offset)  # Validate original location without self-overlap.
		_refresh_visuals()  # Show lifted preview.
		_cursor_context_key = ""  # Refresh grab cursor context.
		return 1  # Started.
	if drag_pending_kind == "entry":  # Relocate deployed entity card.
		var entity: PlacedEntity = deployed.get(drag_pending_uid, null) as PlacedEntity  # Source.
		var entry: MenuEntry = menu_catalog.get_by_id(entity.entry_id) if entity != null else null  # Footprint.
		if entity == null or entry == null:  # Invalid source.
			return 0  # Fail safely.
		drag_grab_offset = press_world - get_entity_world_center(entity)  # Preserve grab point.
		for dy: int in range(entry.grid_size.y):  # Release own cells while lifted.
			for dx: int in range(entry.grid_size.x):  # Footprint columns.
				var cell: Vector2i = Vector2i(entity.grid_x + dx, entity.grid_y + dy)  # Cell key.
				if str(occupancy.get(cell, "")) == entity.uid:  # Never erase another owner.
					occupancy.erase(cell)  # Temporarily free source cells.
		selected_entry = entry  # Reuse generic entry preview renderer.
		selected_definition = null  # Clear building selection.
		placement_kind = "entry"  # Entry preview path.
		rotation = 0  # Entries keep fixed orientation.
		preview_grid = Vector2i(entity.grid_x, entity.grid_y)  # Start at original cell.
		drag_active = 1  # Active transaction.
		drag_mode = "move_entry"  # Existing entity relocation.
		drag_source_uid = entity.uid  # Preserve original uid.
		placement_active = 1  # Shared preview active.
		_clear_pending_drag()  # Pending converted to active.
		status_message = "Dragging %s — release to drop" % entry.display_name  # Clear feedback.
		if _hud != null:  # Suppress tooltip while dragging.
			_hud._world_hover = {}  # Clear stale hover.
			_hud._world_hover_key = ""  # Clear hover identity.
		update_preview_at_world(press_world - drag_grab_offset)  # Validate original location.
		_refresh_visuals()  # Show lifted entry preview.
		_cursor_context_key = ""  # Refresh grab cursor context.
		return 1  # Started.
	return 0  # Unknown pending kind.


# Starts a drag transaction directly from a HUD card press plus movement.
func begin_card_drag(card: Dictionary) -> int:  # New placements use same preview/confirm pipeline.
	if _attached == 0:  # Not live.
		return 0  # No drag.
	if card.has("definition"):  # Building card.
		var definition: BuildingDefinition = card["definition"] as BuildingDefinition  # Card definition.
		if select_building(definition.id) == 0:  # Unavailable/unaffordable cards cannot start a transaction.
			return 0  # Keep menu and feedback.
		drag_active = 1  # Active new-building drag.
		drag_mode = "new_building"  # New building transaction.
		drag_grab_offset = Vector2.ZERO  # Preview centered directly under pointer.
		status_message = "Dragging %s — release to drop" % definition.display_name  # Consistent drag feedback.
		_cursor_context_key = ""  # Refresh cursor as grab.
		return 1  # Ready for drop.
	if card.has("entry"):  # Menu-backed generic placeable entry (future human/animal/food/resource cards).
		var entry: MenuEntry = card["entry"] as MenuEntry  # Data-driven card.
		if entry.placeable == 0:  # Inspection-only stock/unit cards stay unchanged.
			return 0  # Not draggable onto map.
		if select_entry(entry.id) == 0:  # Affordability/state checked by existing selection.
			return 0  # Keep menu and feedback.
		drag_active = 1  # Active new-entry drag.
		drag_mode = "new_entry"  # New entry transaction.
		drag_grab_offset = Vector2.ZERO  # Center preview on pointer.
		status_message = "Dragging %s — release to drop" % entry.display_name  # Consistent drag feedback.
		_cursor_context_key = ""  # Refresh cursor.
		return 1  # Ready for drop.
	return 0  # Roster/resource informational cards are not spatial map objects.


# Moves active drag preview to a viewport point immediately.
func update_drag_at_screen(screen_pos: Vector2) -> void:  # Shared for new cards and relocated map instances.
	if drag_active == 0 or camera == null:  # No drag.
		return  # Ignore.
	var target_world: Vector2 = world_from_screen(screen_pos) - drag_grab_offset  # Preserve grab offset for map cards; zero for new cards.
	update_preview_at_world(target_world)  # Immediate exact pointer follow through existing preview.


# Finishes mouse release: drop valid map location or cancel cleanly with no side effects.
func finish_drag_at_screen(screen_pos: Vector2) -> int:  # Mouse release transaction finalizer.
	if drag_active == 0:  # Nothing being dragged.
		return 0  # No-op.
	if _hud != null and _hud.is_screen_over_ui(screen_pos) == 1:  # Releasing over HUD/env controls is not a world drop.
		cancel_placement()  # Rollback lifted source and preview.
		status_message = "Drag cancelled"  # Explain cancelled drop.
		_refresh_hud_only()  # Show feedback.
		return 0  # Cancelled.
	update_drag_at_screen(screen_pos)  # Validate exact release point.
	if preview_valid == 0:  # Invalid terrain, overlap, bounds or cost.
		var reason: String = preview_reason  # Preserve failure reason before cancel clears fields.
		cancel_placement()  # Remove preview and restore lifted source if any.
		status_message = "Cannot drop: %s" % reason  # Explain invalid drop.
		_refresh_hud_only()  # Repaint feedback.
		return 0  # Nothing placed or moved.
	return confirm_placement()  # Existing confirm validates again, charges new builds once, moves existing without charge.


# Cancels an active drag or pending map press safely.
func cancel_drag() -> void:  # Right-click and Escape path for drag gestures.
	if drag_active == 0 and drag_pending_uid.is_empty():  # No drag transaction.
		return  # Nothing to cancel.
	cancel_placement()  # Restores lifted occupancy and clears preview.
	status_message = "Drag cancelled"  # Explain cancel.
	_refresh_hud_only()  # Update feedback.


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
	selected_entry = null  # Building placement never mixes with entry state.
	placement_kind = "building"  # Select building placement path.
	placement_active = 1  # Enter placement mode.
	rotation = 0  # Start in authored orientation.
	status_message = ""  # Clear old feedback when starting fresh placement.
	preview_grid = Vector2i.ZERO  # Reset preview coordinate before mouse update.
	update_preview_at_world(camera.get_global_mouse_position())  # Immediately evaluate the cell beneath the mouse.
	_refresh_visuals()  # Show grid and preview.
	return 1  # Selection succeeded.


# Selects an affordable placeable food card and enters card placement mode.
func select_entry(id: String) -> int:  # Begin placing a non-building catalog card.
	if _attached == 0:  # Reject before world attachment.
		return 0  # No selection occurred.
	var entry: MenuEntry = menu_catalog.get_by_id(id) if menu_catalog != null else null  # Resolve data-driven entry.
	if entry == null or entry.placeable == 0:  # Only placeable entries can enter map placement.
		return 0  # Inspection-only resources stay in their menu.
	if bank.can_afford(entry.cost) == 0:  # Check resources before entering placement.
		status_message = "Cannot afford %s" % entry.display_name  # Explain the shortage.
		_refresh_visuals()  # Refresh unavailable card feedback.
		return 0  # Selection denied.
	selected_entry = entry  # Store chosen person, food, or unit definition.
	selected_definition = null  # No building is selected.
	placement_kind = "entry"  # Select entry placement path.
	placement_active = 1  # Enter map placement mode.
	rotation = 0  # Card tokens keep authored orientation.
	status_message = ""  # Clear old feedback.
	preview_grid = Vector2i.ZERO  # Reset preview coordinate.
	update_preview_at_world(camera.get_global_mouse_position())  # Immediately preview under the mouse.
	_refresh_visuals()  # Show grid and translucent card ghost.
	return 1  # Selection succeeded.


# Returns the active footprint in grid cells for either placement type.
func get_active_cells() -> Vector2i:  # Shared footprint lookup for preview and layer rendering.
	if selected_definition != null:  # Building footprints rotate with R.
		return get_rotated_cells(selected_definition, rotation)  # Return oriented building footprint.
	if selected_entry != null:  # People, food and unit cards use fixed cell footprint.
		return selected_entry.grid_size  # Return entry footprint.
	return Vector2i.ZERO  # No active placement.


# Leaves placement mode and clears the transparent preview.
func cancel_placement() -> void:  # Right-click or Escape cancellation path.
	if drag_active == 1:  # Relocating an existing map object must roll back its lifted cells.
		_restore_drag_source_cells()  # Put original building/entity back exactly where it was.
	_reset_drag_state()  # Clear active/pending drag metadata.
	placement_active = 0  # Leave placement mode.
	selected_definition = null  # Deselect current building.
	selected_entry = null  # Deselect current entry card.
	placement_kind = ""  # Clear placement type.
	preview_valid = 0  # Clear validity flag.
	preview_reason = ""  # Clear reason text.
	status_message = ""  # Clear previous feedback.
	_refresh_visuals()  # Remove preview and placement hint.
	if _cursor != null:  # Return player to normal cursor mode immediately.
		_cursor.set_cursor_state(GameCursor.STATE_NORMAL)  # Dagger default replaces blocked/placement cursor at once.
	_cursor_context_key = ""  # Force next frame to resolve fresh non-placement context.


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
	if _attached == 0 or placement_active == 0 or (selected_definition == null and selected_entry == null):  # Skip inactive placement.
		return  # Nothing to preview.
	_cursor_world = world_position  # Remember target for rotation updates.
	var cells: Vector2i = get_active_cells()  # Compute oriented building or entry footprint.
	preview_grid = snap_to_grid(world_position, cells)  # Snap top-left cell to existing 32-unit grid.
	var verdict: Dictionary = {}  # Validation result for active operation.
	if drag_active == 1 and drag_mode == "move_building":  # Existing building relocation ignores original purchase cost/unlock.
		verdict = evaluate_relocation(selected_definition, preview_grid.x, preview_grid.y, rotation)  # Physical site validation only.
	elif drag_active == 1 and drag_mode == "move_entry":  # Existing entity relocation ignores original deployment cost.
		verdict = evaluate_relocation_cells(selected_entry.grid_size, preview_grid.x, preview_grid.y)  # Physical footprint validation only.
	elif selected_entry != null:  # New generic entry placement.
		verdict = evaluate_entry_placement(selected_entry, preview_grid.x, preview_grid.y)  # Existing cost/site validation.
	else:  # New building placement.
		verdict = evaluate_placement(selected_definition, preview_grid.x, preview_grid.y, rotation)  # Existing unlock/cost/site validation.
	preview_valid = int(verdict["valid"])  # Store integer one valid or zero invalid.
	preview_reason = str(verdict["reason"])  # Store readable invalidity explanation.
	if _layer != null:  # Keep layer access null-safe.
		_layer.queue_redraw()  # Redraw preview and validity tint.
	_refresh_hud_only()  # Update placement hint/status text.


# Evaluates a relocated building using physical terrain, bounds and overlap only.
func evaluate_relocation(definition: BuildingDefinition, grid_x: int, grid_y: int, turns: int) -> Dictionary:  # Moving existing buildings is free.
	if definition == null:  # Missing source.
		return {"valid": 0, "reason": "No building selected"}  # Safe rejection.
	var reason: String = evaluate_site(definition, grid_x, grid_y, turns)  # Source cells already lifted so own footprint is allowed.
	return {"valid": 1, "reason": ""} if reason.is_empty() else {"valid": 0, "reason": reason}  # Return validation.


# Evaluates a relocated entry using physical terrain, bounds and overlap only.
func evaluate_relocation_cells(cells: Vector2i, grid_x: int, grid_y: int) -> Dictionary:  # Moving existing entries is free.
	var reason: String = evaluate_site_cells(cells, grid_x, grid_y)  # Validate target footprint.
	return {"valid": 1, "reason": ""} if reason.is_empty() else {"valid": 0, "reason": reason}  # Return validation.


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


# Evaluates a non-building card placement including bounds, overlap, terrain and cost.
func evaluate_entry_placement(entry: MenuEntry, grid_x: int, grid_y: int) -> Dictionary:  # Validate one person, food, or unit card.
	if entry == null:  # Missing definition is invalid.
		return {"valid": 0, "reason": "No item selected"}  # Return readable rejection.
	var site_reason: String = evaluate_site_cells(entry.grid_size, grid_x, grid_y)  # Validate footprint against existing map and occupancy.
	if not site_reason.is_empty():  # Return first physical site problem.
		return {"valid": 0, "reason": site_reason}  # Invalid site result.
	if bank.can_afford(entry.cost) == 0:  # Check deployment resources before showing green.
		return {"valid": 0, "reason": "Not enough resources"}  # Affordability rejection.
	return {"valid": 1, "reason": ""}  # Placement is valid.


# Checks map bounds, overlapping buildings and buildable terrain without checking cost.
func evaluate_site(definition: BuildingDefinition, grid_x: int, grid_y: int, turns: int) -> String:  # Validate physical site only.
	var cells: Vector2i = get_rotated_cells(definition, turns)  # Oriented footprint dimensions.
	return evaluate_site_cells(cells, grid_x, grid_y)  # Delegate shared physical validation.


# Checks a footprint in cells for map bounds, occupied cells and terrain.
func evaluate_site_cells(cells: Vector2i, grid_x: int, grid_y: int) -> String:  # Shared physical placement validation.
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
	if _attached == 1 and drag_active == 1 and (drag_mode == "move_building" or drag_mode == "move_entry"):  # Drag relocation transaction.
		return _confirm_move_drag()  # Reposition existing record without charging or duplicating.
	if drag_active == 1:  # New card drag shares normal creation/payment confirmation.
		_reset_drag_state()  # Clear drag metadata before falling through to existing new-placement logic.
	if _attached == 1 and placement_active == 1 and selected_entry != null:  # Non-building card placement path.
		return _confirm_entry_placement()  # Place the person, food, or unit card.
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
	var plot: PlacedBuilding = PlacedBuilding.new({"uid": _make_uid(), "definition_id": definition.id, "grid_x": preview_grid.x, "grid_y": preview_grid.y, "rotation": rotation, "construction_progress": 0.0, "construction_duration": definition.build_seconds})  # New buildings begin an animated construction site at zero percent.
	_commit_plot(plot)  # Occupy cells and add placed building only now.
	bank.deduct(definition.cost)  # Deduct construction resources only after successful placement.
	status_message = "Construction started: %s" % definition.display_name  # Announce the newly started construction, not instant completion.
	placement_active = 0  # Leave placement mode after one successful building.
	selected_definition = null  # Clear selected card.
	placement_kind = ""  # Return to idle placement type.
	preview_valid = 0  # Clear preview validity.
	preview_reason = ""  # Clear preview reason.
	save_state()  # Persist bank and every placed building in real time.
	_refresh_visuals()  # Show placed building and updated cards.
	if _cursor != null:  # Placement session finished successfully.
		_cursor.set_cursor_state(GameCursor.STATE_NORMAL)  # Leave placement cursor mode immediately.
	_cursor_context_key = ""  # Resolve normal contextual hover on next frame.
	return 1  # Placement succeeded.


# Commits one lifted building/entity at the validated preview location without respending resources.
func _confirm_move_drag() -> int:  # Existing map object relocation confirmation.
	var mode: String = drag_mode  # Preserve transaction mode.
	var source_uid: String = drag_source_uid  # Preserve original persistent uid.
	var verdict: Dictionary = evaluate_relocation(selected_definition, preview_grid.x, preview_grid.y, rotation) if mode == "move_building" else evaluate_relocation_cells(selected_entry.grid_size, preview_grid.x, preview_grid.y)  # Final physical validation.
	if int(verdict["valid"]) == 0:  # Should only happen if state changed after invalid drop path.
		var invalid_reason: String = str(verdict["reason"])  # Preserve reason.
		cancel_placement()  # Restore source cells and remove preview.
		status_message = "Cannot move: %s" % invalid_reason  # Feedback.
		_refresh_hud_only()  # Repaint.
		return 0  # No movement applied.
	var display_name: String = ""  # Readable success feedback.
	if mode == "move_building":  # Reposition building record.
		var plot: PlacedBuilding = placed.get(source_uid, null) as PlacedBuilding  # Target source.
		if plot == null:  # Missing source safety.
			cancel_placement()  # Rollback.
			return 0  # Failure.
		plot.grid_x = preview_grid.x  # Apply validated new column.
		plot.grid_y = preview_grid.y  # Apply validated new row.
		plot.rotation = rotation  # Apply any rotation chosen while dragging.
		_occupy_plot_cells(plot)  # Reserve new footprint.
		display_name = catalog.get_by_id(plot.definition_id).display_name  # Feedback name.
	else:  # Reposition deployed entity record.
		var entity: PlacedEntity = deployed.get(source_uid, null) as PlacedEntity  # Target source.
		if entity == null:  # Missing source safety.
			cancel_placement()  # Rollback.
			return 0  # Failure.
		entity.grid_x = preview_grid.x  # Apply validated new column.
		entity.grid_y = preview_grid.y  # Apply validated new row.
		_occupy_entity_cells(entity)  # Reserve new footprint.
		display_name = menu_catalog.get_by_id(entity.entry_id).display_name  # Feedback name.
	_reset_drag_state()  # Transaction complete.
	placement_active = 0  # Leave preview mode.
	selected_definition = null  # Clear building selection.
	selected_entry = null  # Clear entry selection.
	placement_kind = ""  # Return idle.
	preview_valid = 0  # Clear preview state.
	preview_reason = ""  # Clear reason.
	status_message = "Moved %s" % display_name  # Explain successful relocation.
	save_state()  # Persist new world coordinates immediately.
	_refresh_visuals()  # Redraw map at destination.
	if _cursor != null:  # Return contextual pointer.
		_cursor.set_cursor_state(GameCursor.STATE_NORMAL)  # Normal cursor immediately.
	_cursor_context_key = ""  # Refresh next frame.
	return 1  # Relocation succeeded.


# Confirms a placeable person, food, or unit card and persists it on the independent map.
func _confirm_entry_placement() -> int:  # Place one non-building card.
	var entry: MenuEntry = selected_entry  # Keep entry during state transition.
	var verdict: Dictionary = evaluate_entry_placement(entry, preview_grid.x, preview_grid.y)  # Revalidate site and resources at click time.
	if int(verdict["valid"]) == 0:  # Reject invalid card placement.
		status_message = "Cannot place: %s" % str(verdict["reason"])  # Explain failure.
		preview_valid = 0  # Keep preview red.
		preview_reason = str(verdict["reason"])  # Store reason.
		_refresh_visuals()  # Refresh feedback.
		return 0  # Do not spend resources.
	var entity: PlacedEntity = PlacedEntity.new({"uid": _make_entity_uid(), "entry_id": entry.id, "category": entry.menu_id, "grid_x": preview_grid.x, "grid_y": preview_grid.y})  # Create persistent card record.
	_commit_entity(entity)  # Occupy its cells and register the visible card.
	bank.deduct(entry.cost)  # Spend food deployment resources only after successful player placement.
	status_message = "Placed %s" % entry.display_name  # Positive placement feedback.
	placement_active = 0  # Leave placement mode after one placement.
	selected_entry = null  # Clear selected entry.
	placement_kind = ""  # Return to idle placement type.
	preview_valid = 0  # Clear preview validity.
	preview_reason = ""  # Clear preview reason.
	save_state()  # Persist bank, buildings and deployed cards.
	_refresh_visuals()  # Show placed card and updated resource balances.
	if _cursor != null:  # Entry placement session finished successfully.
		_cursor.set_cursor_state(GameCursor.STATE_NORMAL)  # Return to normal cursor mode.
	_cursor_context_key = ""  # Resolve next frame from fresh state.
	return 1  # Placement succeeded.


# Generates the next unique instance identifier.
func _make_uid() -> String:  # Create persistent placed-building id.
	var uid: String = "building_%04d" % _next_uid  # Readable zero-padded identifier.
	_next_uid += 1  # Advance counter for next placement.
	return uid  # Return unique id.


# Generates the next unique identifier for a placed person, food, or unit card.
func _make_entity_uid() -> String:  # Create persistent entry instance id.
	var uid: String = "entity_%04d" % _next_entity_uid  # Readable zero-padded card identifier.
	_next_entity_uid += 1  # Advance counter for next placement.
	return uid  # Return unique id.


# Adds one validated building record to the placed and occupancy indexes.
func _commit_plot(plot: PlacedBuilding) -> void:  # Register a placed building and all occupied grid cells.
	placed[plot.uid] = plot  # Index instance for O(1) access.
	_occupy_plot_cells(plot)  # Mark every footprint cell for the building.
	var numeric_suffix: int = int(plot.uid.get_slice("_", 1)) if plot.uid.begins_with("building_") else 0  # Derive numeric uid suffix.
	_next_uid = maxi(_next_uid, numeric_suffix + 1)  # Never reuse a restored id.


# Marks all occupied cells for one placed building using its current coordinates and rotation.
func _occupy_plot_cells(plot: PlacedBuilding) -> void:  # Shared initial placement, restore and relocation helper.
	var definition: BuildingDefinition = catalog.get_by_id(plot.definition_id)  # Resolve footprint size.
	if definition == null:  # Unknown future definition safety.
		return  # Nothing to occupy.
	var cells: Vector2i = get_rotated_cells(definition, plot.rotation)  # Oriented footprint dimensions.
	for dy: int in range(cells.y):  # Mark every occupied row.
		for dx: int in range(cells.x):  # Mark every occupied column.
			occupancy[Vector2i(plot.grid_x + dx, plot.grid_y + dy)] = plot.uid  # Map cell to owning instance in O(1).


# Adds one placed non-building card to the deployed and occupancy indexes.
func _commit_entity(entity: PlacedEntity) -> void:  # Register a person, food, or unit card.
	deployed[entity.uid] = entity  # Index card for O(1) rendering.
	_occupy_entity_cells(entity)  # Mark every footprint cell for the card.
	var numeric_suffix: int = int(entity.uid.get_slice("_", 1)) if entity.uid.begins_with("entity_") else 0  # Derive numeric id suffix.
	_next_entity_uid = maxi(_next_entity_uid, numeric_suffix + 1)  # Never reuse restored ids.


# Marks all occupied cells for one deployed entry using its current coordinates.
func _occupy_entity_cells(entity: PlacedEntity) -> void:  # Shared initial placement, restore and relocation helper.
	var entry: MenuEntry = menu_catalog.get_by_id(entity.entry_id)  # Resolve icon, name and footprint.
	if entry == null:  # Safety for unknown future entries.
		return  # Nothing to occupy.
	for dy: int in range(entry.grid_size.y):  # Mark every occupied row.
		for dx: int in range(entry.grid_size.x):  # Mark every occupied column.
			occupancy[Vector2i(entity.grid_x + dx, entity.grid_y + dy)] = entity.uid  # Share occupancy with buildings to prevent overlap.


# Restores lifted source occupancy if an active drag is cancelled or dropped invalidly.
func _restore_drag_source_cells() -> void:  # Roll back temporary relocation release.
	if drag_mode == "move_building":  # Lifted building.
		var plot: PlacedBuilding = placed.get(drag_source_uid, null) as PlacedBuilding  # Original record retained coordinates.
		if plot != null:  # Still exists.
			_occupy_plot_cells(plot)  # Restore original footprint.
	elif drag_mode == "move_entry":  # Lifted entity.
		var entity: PlacedEntity = deployed.get(drag_source_uid, null) as PlacedEntity  # Original record retained coordinates.
		if entity != null:  # Still exists.
			_occupy_entity_cells(entity)  # Restore original footprint.


# Serializes bank and all placed buildings through the cross-platform save store.
func save_state() -> int:  # Save every construction change immediately.
	if save_store == null or bank == null:  # Avoid saving before attachment.
		return 0  # Report failure safely.
	var rows: Array = []  # JSON array of placed building objects.
	for item: Variant in placed.values():  # Preserve live placed buildings.
		rows.append((item as PlacedBuilding).to_save_data())  # Append serializable instance data.
	var entity_rows: Array = []  # JSON array of placed people, food, and unit cards.
	for item: Variant in deployed.values():  # Preserve deployed individual cards.
		entity_rows.append((item as PlacedEntity).to_save_data())  # Append serializable entity data.
	var saved: int = save_store.save_data({"version": 1, "bank": bank.to_save_data(), "buildings": rows, "placed_entries": entity_rows, "population": population.save_data() if population != null else {}, "unit_arrivals": unit_arrivals.save_data() if unit_arrivals != null else {}, "world_simulation": world_sim.save_data() if world_sim != null else {}})  # Persist economy, buildings, cards, residents, random unit scheduling and world clock/weather atomically.
	if saved == 0:  # Surface persistence failure without discarding the placed building.
		status_message = "Warning: save file could not be written"  # Tell the player.
	return saved  # Return persistence result.


# Restores bank and placed buildings from disk, skipping any invalid legacy records.
func _load_persisted_state() -> void:  # Rebuild runtime state from the save system.
	var data: Dictionary = save_store.load_data()  # Read saved JSON or empty defaults.
	if data.is_empty():  # Fresh game keeps starting resources.
		return  # No saved buildings to restore.
	bank.apply_save_data(data.get("bank", {}) as Dictionary)  # Restore economy first.
	world_sim.load_data(data.get("world_simulation", {}) as Dictionary)  # Restore exact clock, day, season, weather and RNG.
	population.load_data(data.get("population", {}) as Dictionary)  # Restore residents, skills, assignments and arrivals.
	unit_arrivals.load_data(data.get("unit_arrivals", {}) as Dictionary)  # Restore random unit timer, RNG and lifetime count.
	_last_population_event_serial = population.event_serial  # Do not replay already-announced arrivals on reload.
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
	var entity_rows: Array = data.get("placed_entries", []) as Array  # Read optional deployed card array for backward compatibility.
	for raw: Variant in entity_rows:  # Restore every saved person, food, and unit card.
		if not (raw is Dictionary):  # Ignore malformed rows.
			continue  # Keep loading remaining cards.
		var entity: PlacedEntity = PlacedEntity.new(raw as Dictionary)  # Build persistent card record.
		var entry: MenuEntry = menu_catalog.get_by_id(entity.entry_id)  # Resolve its data-driven definition.
		if entry == null or evaluate_site_cells(entry.grid_size, entity.grid_x, entity.grid_y) != "":  # Skip unknown entries or now-invalid locations; random units remain valid templates.
			continue  # Preserve valid placed cards only.
		_commit_entity(entity)  # Restore individual map card and occupied cells.
	population.update_routines(world_sim)  # Synchronize every resident's schedule and weather reaction with restored time.


# Reloads persisted state into the live attached world (used for save/load verification).
func reload_from_disk() -> void:  # Rebuild runtime construction state from saved JSON.
	placed.clear()  # Clear visual/runtime placement state first.
	deployed.clear()  # Clear deployed people, food, and unit cards.
	occupancy.clear()  # Clear occupancy index.
	_reset_drag_state()  # Cancel any in-progress drag transaction state.
	placement_active = 0  # Cancel any active placement.
	selected_definition = null  # Clear selection.
	selected_entry = null  # Clear entry selection.
	placement_kind = ""  # Clear placement type.
	bank.reset_starting()  # Clear old economy before restoring.
	_next_uid = 1  # Reset id allocator before restore.
	_next_entity_uid = 1  # Reset entity id allocator.
	_save_progress_accumulator = 0.0  # Reset construction autosave timer.
	population = PopulationState.new()  # Clear old residents before restoring saved population.
	world_sim = WorldSimulation.new()  # Clear old clock/weather before loading saved environment.
	unit_arrivals = UnitArrivalState.new()  # Clear old random unit scheduler before loading.
	_population_ui_accumulator = 0.0  # Reset need-bar repaint timer.
	_population_save_accumulator = 0.0  # Reset population autosave timer.
	_population_sim_accumulator = 0.0  # Reset accumulated simulation time.
	_animation_accumulator = 0.0  # Reset animation redraw budget.
	if performance != null:  # Governor is runtime-only.
		performance.reset()  # Re-evaluate adaptive quality from fresh load.
	_last_population_event_serial = 0  # Reset arrival notice tracking.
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
	return {"attached": _attached, "placement_active": placement_active, "placement_kind": placement_kind, "drag_active": drag_active, "drag_mode": drag_mode, "drag_source_uid": drag_source_uid, "drag_pending_uid": drag_pending_uid, "selected_id": selected_definition.id if selected_definition != null else "", "selected_entry_id": selected_entry.id if selected_entry != null else "", "rotation": rotation, "preview_grid": preview_grid, "preview_valid": preview_valid, "preview_reason": preview_reason, "status_message": status_message, "resources": bank.resources.duplicate() if bank != null else {}, "level": bank.level if bank != null else 0, "placed_count": placed.size(), "under_construction_count": get_under_construction_count(), "deployed_count": deployed.size(), "occupied_cells": occupancy.size(), "population_count": population.people.size() if population != null else 0, "next_random_unit_in": unit_arrivals.time_until_next_unit if unit_arrivals != null else 0.0, "world_simulation": world_sim.save_data() if world_sim != null else {}, "performance": performance.get_state() if performance != null else {}, "population_tick_interval": performance.get_population_tick_interval() if performance != null else 0.1, "animation_interval": performance.get_animation_interval() if performance != null else 0.0, "save_interval": performance.get_save_interval() if performance != null else 15.0, "save_path": save_store.save_path if save_store != null else "", "menu_open": _hud.menu_open if _hud != null else 0}  # Return fresh diagnostic values.


# Returns how many placed buildings are still actively under construction.
func get_under_construction_count() -> int:  # O(n) status helper for HUD, diagnostics and tests.
	var total: int = 0  # Count active sites.
	for item: Variant in placed.values():  # Visit each placed building.
		if (item as PlacedBuilding).construction_progress < 1.0:  # Not yet complete.
			total += 1  # Count active site.
	return total  # Return active sites count.


# Returns the individual placed card under a world-space cursor position for hover inspection.
func get_hovered_card(world_position: Vector2) -> Dictionary:  # O(1) lookup from occupancy to placed card data.
	var cell: Vector2i = Vector2i(int(floor((world_position.x - TerrainProfile.ISLAND_ORIGIN.x) / BuildingCatalog.GRID_SIZE)), int(floor((world_position.y - TerrainProfile.ISLAND_ORIGIN.y) / BuildingCatalog.GRID_SIZE)))  # World cursor to island grid cell.
	if not occupancy.has(cell):  # Cursor outside every placed card footprint.
		return {}  # No hover preview.
	var uid: String = str(occupancy[cell])  # Owning placed instance identifier.
	if placed.has(uid):  # Building card.
		var plot: PlacedBuilding = placed[uid] as PlacedBuilding  # Placed building record.
		var definition: BuildingDefinition = catalog.get_by_id(plot.definition_id)  # Resolve building stats.
		return {"type": "building", "definition": definition, "plot": plot} if definition != null else {}  # Include live progress for preview.
	if deployed.has(uid):  # Person, food, or unit card.
		var entity: PlacedEntity = deployed[uid] as PlacedEntity  # Placed entry record.
		var info: MenuEntry = menu_catalog.get_by_id(entity.entry_id)  # Resolve entry stats.
		return {"type": "entry", "entry": info, "entity": entity} if info != null else {}  # Return data for hover/drag preview.
	return {}  # Unknown owner cannot be inspected.


# Lists completed residential buildings the player may choose as homes.
func get_housing_options() -> Array[Dictionary]:  # Player-controlled housing choices only.
	var options: Array[Dictionary] = []  # Ordered home options.
	for item: Variant in placed.values():  # Inspect placed buildings.
		var plot: PlacedBuilding = item as PlacedBuilding  # Placed record.
		var definition: BuildingDefinition = catalog.get_by_id(plot.definition_id)  # Resolve residential category.
		if definition != null and definition.category == "Residential" and plot.construction_progress >= 1.0:  # Only finished houses can be assigned.
			options.append({"uid": plot.uid, "label": "%s • %s" % [definition.display_name, plot.uid]})  # Readable unique option.
	return options  # Return completed homes.


# Returns the displayed home label for one resident.
func get_housing_label(housing_uid: String) -> String:  # Readable current assignment for UI.
	if housing_uid.is_empty():  # No home selected.
		return "Unassigned"  # Explicit player decision still pending.
	for option: Dictionary in get_housing_options():  # Match completed residential uid.
		if str(option["uid"]) == housing_uid:  # Exact home.
			return str(option["label"])  # Display readable label.
	return "Unassigned"  # Treat missing or unfinished homes safely.


# Returns the count of residents assigned to a particular house.
func get_household_size(housing_uid: String) -> int:  # Show household occupancy without auto-assignment.
	if population == null or housing_uid.is_empty():  # No residents or home.
		return 0  # Empty household.
	var count: int = 0  # Occupant counter.
	for item: Variant in population.people.values():  # Inspect every resident.
		if (item as Person).housing_id == housing_uid:  # Resident assigned to this house.
			count += 1  # Count occupant.
	return count  # Return occupancy.


# Lets the player choose or clear one person's job; people never choose automatically.
func assign_person_job(uid: String, job_id: String) -> int:  # Player-driven job assignment.
	if population == null or JobCatalog.is_valid_job(job_id) == 0:  # Reject missing resident or invalid job.
		return 0  # Assignment failed.
	var person: Person = population.get_person(uid)  # Locate chosen person.
	if person == null:  # Unknown id.
		return 0  # Assignment failed.
	person.job = job_id  # Store player's explicit choice.
	population.update_routines(world_sim)  # Immediately switch this resident's purposeful workplace schedule.
	status_message = "%s now works as %s." % [person.person_name, JobCatalog.job_label(job_id)] if not job_id.is_empty() else "%s is now unassigned." % person.person_name  # Readable confirmation.
	save_state()  # Persist assignment immediately.
	_refresh_visuals()  # Update person cards and detail panel.
	return 1  # Assignment succeeded.


# Lets the player choose or clear housing for one person or their entire family.
func assign_person_housing(uid: String, housing_uid: String, whole_family: int = 0) -> int:  # Player-driven housing assignment.
	if population == null:  # Population not initialized.
		return 0  # Assignment failed.
	var person: Person = population.get_person(uid)  # Locate selected resident.
	if person == null:  # Unknown id.
		return 0  # Assignment failed.
	if not housing_uid.is_empty():  # Non-empty homes must be completed player-owned residential buildings.
		var valid: int = 0  # Integer one when home found.
		for option: Dictionary in get_housing_options():  # Check available completed houses.
			if str(option["uid"]) == housing_uid:  # Exact uid.
				valid = 1  # Valid home.
				break  # Stop search.
		if valid == 0:  # Invalid, unfinished, or non-residential target.
			return 0  # Reject assignment.
	if whole_family == 1 and not person.family_id.is_empty():  # Entire family assignment is explicit player action.
		var members: Array[Person] = population.get_family_members(person.family_id)  # Shared family group.
		for member: Person in members:  # Apply same selected home to every relative.
			member.housing_id = housing_uid  # Player-selected residence.
		status_message = "Housed the %s family in %s." % [person.family_name, get_housing_label(housing_uid)] if not housing_uid.is_empty() else "Cleared housing for the %s family." % person.family_name  # Feedback.
	else:  # Individual housing assignment.
		person.housing_id = housing_uid  # Store explicit player choice only.
		status_message = "Housed %s in %s." % [person.person_name, get_housing_label(housing_uid)] if not housing_uid.is_empty() else "Cleared housing for %s." % person.person_name  # Feedback.
	population.update_routines(world_sim)  # Immediately switch this resident or family to housed/unhoused routine.
	save_state()  # Persist assignment immediately.
	_refresh_visuals()  # Update cards and open detail panel.
	return 1  # Assignment succeeded.


# Reports a compact diagnostic roster for live verification.
func get_population_snapshot() -> Dictionary:  # Live inspection helper; never used by gameplay rules.
	if population == null:  # Guard detached state.
		return {}  # Empty snapshot.
	var rows: Array = []  # Serialized people.
	for person: Person in population.get_people():  # Arrival order.
		rows.append({"uid": person.uid, "name": person.person_name, "age": person.age, "family": person.get_family_status(), "job": person.job, "housing": person.housing_id, "talent": person.talent, "passion": person.passion, "energy": person.energy, "hunger": person.hunger})  # Plain values for HUD driving.
	return {"count": population.people.size(), "next_arrival_in": population.time_until_next_arrival, "event_serial": population.event_serial, "last_event": population.last_event, "people": rows}  # Snapshot of persistent residents only.
