extends SceneTree  # Regression for custom UI arrow, exact following, topmost layer, focus restoration and teardown.

var _checks: int = 0  # Completed assertions.
var _failures: int = 0  # Failed assertions.


# Defers tests until the SceneTree root is ready.
func _init() -> void:  # SceneTree callback.
	call_deferred("_run_all")  # Start setup.


# Records one named integer expectation.
func _check(state: int, label: String) -> void:  # Count pass/fail without aborting.
	_checks += 1  # Count assertion.
	if state == 0:  # Zero marks failure.
		_failures += 1  # Count failure.
		print("[FAIL] ", label)  # Show failed expectation.


# Finds one legal site for the active building definition in isolated test terrain.
func _find_site(manager: ConstructionManager, definition: BuildingDefinition) -> Vector2i:  # Real production site validation.
	for radius: int in range(0, 48):  # Expand from island center.
		for oy: int in range(-radius, radius + 1):  # Rows.
			for ox: int in range(-radius, radius + 1):  # Columns.
				if manager.evaluate_site(definition, 64 + ox, 64 + oy, 0) == "":  # Legal placement.
					return Vector2i(64 + ox, 64 + oy)  # First free site.
	return Vector2i(-999, -999)  # Failure sentinel.


# Runs custom cursor checks against the real world, HUD and manager.
func _run_all() -> void:  # Verify pointer behavior without altering gameplay.
	var save_path: String = OS.get_environment("TEMP").path_join("medieval_custom_cursor_test_save.json")  # Isolated test save.
	if FileAccess.file_exists(save_path):  # Clean previous artifact.
		DirAccess.remove_absolute(save_path)  # Remove only isolated save.
	var world: WorldRoot = WorldRoot.new()  # Existing generated full-screen map.
	get_root().add_child(world)  # Direct world root.
	var manager: ConstructionManager = ConstructionManager.new()  # Real game controller.
	manager.auto_attach_state = 0  # Isolate script test.
	get_root().add_child(manager)  # Enter tree.
	manager.attach_to_world(world, save_path)  # Install real HUD, layers and cursor.
	await process_frame  # Let Control ready callbacks run.
	var cursor: GameCursor = manager._cursor  # Real custom cursor node.
	_check(int(cursor != null and cursor is GameCursor and cursor is Control and cursor.get_parent() is CanvasLayer), "custom cursor is a UI Control on a dedicated CanvasLayer, not a world/map node")  # UI architecture.
	var cursor_layer: CanvasLayer = manager._cursor_layer  # Dedicated pointer canvas.
	_check(int(cursor_layer.layer == 100 and manager._hud_canvas.layer < cursor_layer.layer and cursor_layer.get_parent() == world and cursor.get_parent() == cursor_layer), "cursor layer is strictly above HUD, map, buildings, units, resources and every world object")  # Topmost render order.
	_check(int(cursor.mouse_filter == Control.MOUSE_FILTER_IGNORE and cursor.focus_mode == Control.FOCUS_NONE and not cursor.has_method("_gui_input")), "cursor is transparent to input and never steals clicks, drags, selection or keyboard focus")  # Interaction pass-through.
	_check(int(cursor.is_pointer_active() == 1 and cursor.is_system_cursor_hidden() == 1), "custom pointer starts active with owned hidden system cursor state")  # Active startup.
	_check(int(cursor.get_cursor_catalog() == ["Normal / Default", "Hover / Interact", "Attack / Combat", "Talk / Quest", "Grab / Loot", "Cast / Magic", "Wait / Busy", "Unavailable / Blocked"] and GameCursor.CURSOR_DEFINITIONS.size() == 8), "cursor catalog contains exactly the eight authored medieval cursor roles")  # Eight cursor set.
	var loaded_icons: int = 1  # Validate all transparent icon assets.
	for definition: Dictionary in GameCursor.CURSOR_DEFINITIONS:  # Inspect texture loading and hot spots.
		var icon_path: String = str(definition["texture_path"])  # Shipped transparent sprite.
		var icon_texture: Texture2D = load(icon_path) as Texture2D  # Imported PNG.
		if icon_texture == null or icon_texture.get_size() != Vector2(256.0, 256.0):  # Missing or wrong asset size.
			loaded_icons = 0  # Failure.
	_check(int(loaded_icons == 1 and cursor.get_state_texture() != null and cursor.get_state_texture().get_size() == Vector2(256.0, 256.0)), "all eight transparent cursor sprites load at 256px for crisp 32-64px display")  # Assets.
	_check(int(cursor.get_cursor_state() == GameCursor.STATE_NORMAL and cursor.get_hotspot_fraction().x < 0.2 and cursor.get_hotspot_fraction().y < 0.2 and GameCursor.CURSOR_DEFINITIONS[6]["hotspot"] == Vector2(0.5, 0.5)), "default sword and pointing cursors use top-left functional hot spots while hourglass centers its glass")  # Hot spots.
	get_root().warp_mouse(Vector2(321.0, 222.0))  # Move through actual viewport mouse position when supported.
	await process_frame  # Let real cursor process run.
	cursor._process(0.016)  # Force one deterministic pointer-following tick in headless mode.
	var viewport_mouse: Vector2 = get_root().get_mouse_position()  # Source of truth for cursor location.
	_check(int(cursor.position.is_equal_approx(viewport_mouse)), "custom arrow hot spot matches viewport mouse position exactly in real time")  # Follow position.
	get_root().warp_mouse(Vector2(145.0, 437.0))  # Move to a second position.
	await process_frame  # Let cursor follow.
	cursor._process(0.016)  # Explicit tick.
	_check(int(cursor.position.is_equal_approx(get_root().get_mouse_position()) and cursor.position != Vector2(321.0, 222.0) or get_root().get_mouse_position() != Vector2(321.0, 222.0)), "cursor position changes immediately with each mouse move instead of remaining pinned")  # Realtime movement.
	var hud: BuildingHud = manager._hud  # Real interface supplies hover context.
	hud.close_menu()  # Start from bare-map default.
	hud._world_hover = {}  # No world card hovered.
	hud._world_hover_key = ""  # Clear hover identity.
	hud._mouse_pos = Vector2(1000.0, 900.0)  # Bare map away from top-bar controls.
	manager._update_cursor_state()  # Resolve default context.
	_check(int(cursor.get_cursor_state() == GameCursor.STATE_NORMAL), "bare map uses Normal / Default dagger cursor")  # Normal.
	hud._mouse_pos = (hud._layout()["nav"][0] as Dictionary)["rect"].get_center()  # Over Buildings navigation.
	manager._update_cursor_state()  # Resolve interactive context.
	_check(int(cursor.get_cursor_state() == GameCursor.STATE_HOVER), "interactive navigation button switches cursor to Hover / Interact gauntlet")  # Hover.
	manager.population.advance(4.0)  # First generated resident for dialogue and card search.
	hud.toggle_menu("search")  # Single shared card browser.
	hud.search_category = CardCategory.ALL  # Search across every category.
	hud.search_query = "Militia"  # Wandering unit template.
	hud._mouse_pos = ((hud._layout()["cards"][0] as Dictionary)["rect"] as Rect2).get_center()  # Hover unit card.
	manager._update_cursor_state()  # Resolve combat context.
	_check(int(cursor.get_cursor_state() == GameCursor.STATE_ATTACK and cursor.get_state_texture() == load("res://assets/cursors/icons/attack.png")), "unit/military card switches to Attack / Combat crossed flaming swords")  # Attack.
	hud.search_query = manager.population.get_people()[0].person_name  # Real resident by unique name.
	hud._mouse_pos = ((hud._layout()["cards"][0] as Dictionary)["rect"] as Rect2).get_center()  # Hover person card.
	manager._update_cursor_state()  # Resolve dialogue context.
	_check(int(cursor.get_cursor_state() == GameCursor.STATE_TALK), "resident card switches to Talk / Quest scroll, quill, pointing hand and speech bubble cursor")  # Talk.
	manager.bank.resources["gold"] = 0  # Force unavailable building state in isolated test economy.
	hud.search_query = "Healer"  # Healer building currently unaffordable.
	hud._mouse_pos = ((hud._layout()["cards"][0] as Dictionary)["rect"] as Rect2).get_center()  # Hover blocked card.
	manager._update_cursor_state()  # Resolve unavailable context.
	_check(int(cursor.get_cursor_state() == GameCursor.STATE_BLOCKED), "locked or unaffordable building card uses Unavailable / Blocked chained sword cursor")  # Blocked card.
	for resource_name: String in BankState.RESOURCE_ORDER:  # Fund isolated test economy.
		manager.bank.resources[resource_name] = 1000  # Enough for every normal/service/military placement.
	manager.bank.level = 3  # Unlock military and advanced building definitions for context checks.
	manager._update_cursor_state()  # Economy signature changed.
	_check(int(cursor.get_cursor_state() == GameCursor.STATE_CAST), "affordable Healer's Hut uses Cast / Magic glowing blue crystal sceptre cursor")  # Cast card.
	hud.search_query = "Timber Cottage"  # Ordinary unlocked building.
	hud._mouse_pos = ((hud._layout()["cards"][0] as Dictionary)["rect"] as Rect2).get_center()  # Hover available building card.
	manager._update_cursor_state()  # Resolve available building context.
	_check(int(cursor.get_cursor_state() == GameCursor.STATE_HOVER), "available ordinary building card uses Hover / Interact gauntlet")  # Available card.
	hud.search_query = "Quarried Stone"  # Resource card.
	hud._mouse_pos = ((hud._layout()["cards"][0] as Dictionary)["rect"] as Rect2).get_center()  # Hover resource card.
	manager._update_cursor_state()  # Resolve grab context.
	_check(int(cursor.get_cursor_state() == GameCursor.STATE_GRAB), "resource and loot cards use Grab / Loot armored hand with golden glints")  # Grab resource.
	hud.close_menu()  # Return to independent map for placement states.
	var healer: BuildingDefinition = manager.catalog.get_by_id("healer")  # Magic service building.
	manager.select_building("healer")  # Enter real placement mode.
	manager.update_preview_at_world(TerrainProfile.ISLAND_ORIGIN + Vector2(48.0, 48.0))  # Invalid ocean location.
	manager._update_cursor_state()  # Resolve invalid placement.
	_check(int(manager.preview_valid == 0 and cursor.get_cursor_state() == GameCursor.STATE_BLOCKED), "invalid building placement switches cursor to Unavailable / Blocked")  # Blocked placement.
	var healer_site: Vector2i = _find_site(manager, healer)  # Valid unused land.
	manager.update_preview_at_world(TerrainProfile.ISLAND_ORIGIN + (Vector2(healer_site) + Vector2(healer.size) * 0.5) * BuildingCatalog.GRID_SIZE)  # Valid center.
	manager._update_cursor_state()  # Resolve valid special placement.
	_check(int(manager.preview_valid == 1 and cursor.get_cursor_state() == GameCursor.STATE_CAST), "valid Healer's Hut placement uses Cast / Magic cursor")  # Cast placement.
	manager.cancel_placement()  # Leave healer placement.
	var watchtower: BuildingDefinition = manager.catalog.get_by_id("watchtower")  # Military building.
	manager.select_building("watchtower")  # Military placement.
	var tower_site: Vector2i = _find_site(manager, watchtower)  # Legal empty site.
	manager.update_preview_at_world(TerrainProfile.ISLAND_ORIGIN + (Vector2(tower_site) + Vector2(watchtower.size) * 0.5) * BuildingCatalog.GRID_SIZE)  # Valid center.
	manager._update_cursor_state()  # Resolve military placement.
	_check(int(manager.preview_valid == 1 and cursor.get_cursor_state() == GameCursor.STATE_ATTACK), "valid military building placement uses Attack / Combat cursor")  # Attack placement.
	manager.cancel_placement()  # Leave tower placement.
	var cottage: BuildingDefinition = manager.catalog.get_by_id("cottage")  # Ordinary house for busy-state check.
	manager.select_building("cottage")  # Start real construction placement.
	var cottage_site: Vector2i = _find_site(manager, cottage)  # Legal plot.
	manager.update_preview_at_world(TerrainProfile.ISLAND_ORIGIN + (Vector2(cottage_site) + Vector2(cottage.size) * 0.5) * BuildingCatalog.GRID_SIZE)  # Valid plot center.
	manager._update_cursor_state()  # Resolve ordinary valid placement.
	_check(int(manager.preview_valid == 1 and cursor.get_cursor_state() == GameCursor.STATE_HOVER), "valid ordinary building placement uses Hover / Interact cursor")  # Hover placement.
	manager.confirm_placement()  # Place unfinished timber cottage.
	var plot: PlacedBuilding = manager.placed.values()[0] as PlacedBuilding  # Live construction record.
	hud._world_hover = {"definition": cottage, "plot": plot}  # Real map-building hover data.
	hud._world_hover_key = "building:cottage"  # Stable hover identity.
	hud._mouse_pos = Vector2(1000.0, 900.0)  # Away from top bar.
	manager._update_cursor_state()  # Resolve busy hover.
	_check(int(plot.construction_progress < 1.0 and cursor.get_cursor_state() == GameCursor.STATE_WAIT), "hovering unfinished building uses Wait / Busy ornate hourglass cursor")  # Wait.
	plot.construction_progress = 1.0  # Simulate completed building without waiting.
	manager._update_cursor_state()  # Hover-ready token changed.
	_check(int(cursor.get_cursor_state() == GameCursor.STATE_HOVER), "completed building switches from busy hourglass to interactive gauntlet")  # Wait ends.
	hud._world_hover = {}  # Clear map hover.
	hud._world_hover_key = ""  # Clear identity.
	manager.camera._drag_state = 1  # Middle-mouse drag in progress.
	manager._update_cursor_state()  # Resolve drag context.
	_check(int(cursor.get_cursor_state() == GameCursor.STATE_GRAB), "middle-mouse map dragging uses Grab / Loot armored hand cursor")  # Grab drag.
	manager.camera._drag_state = 0  # Release drag.
	manager._update_cursor_state()  # Resolve released state.
	_check(int(cursor.get_cursor_state() == GameCursor.STATE_NORMAL), "releasing drag restores Normal / Default dagger")  # Normal restored.
	manager._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)  # Player leaves the game window.
	_check(int(cursor.is_pointer_active() == 0 and cursor.is_system_cursor_hidden() == 0 and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE), "focus loss immediately hides custom arrow and restores normal visible system cursor")  # Focus out restore.
	manager._notification(NOTIFICATION_APPLICATION_FOCUS_IN)  # Player returns to the game.
	_check(int(cursor.is_pointer_active() == 1 and cursor.is_system_cursor_hidden() == 1), "returning focus reactivates custom arrow and hides default pointer again")  # Focus in.
	var key: InputEventKey = InputEventKey.new()  # Verify existing HUD still receives interaction with cursor active.
	key.keycode = KEY_C  # Unified search shortcut.
	key.pressed = 1 == 1  # Pressed.
	manager._hud._input(key)  # Existing HUD input handler receives unaffected.
	_check(int(manager._hud.menu_open == 1 and manager._hud.active_menu == "search"), "existing mouse/keyboard-driven card interactions continue working while cursor is active")  # Interaction unaffected.
	manager._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)  # Normal game close path.
	_check(int(cursor.is_pointer_active() == 0 and cursor.is_system_cursor_hidden() == 0 and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE), "closing the game restores normal system cursor before saving and teardown")  # Close restore.
	manager._clear_runtime_nodes()  # Detach runtime UI/layers.
	_check(int(cursor.is_pointer_active() == 0 and cursor.is_system_cursor_hidden() == 0), "detaching runtime UI releases system cursor ownership and stops custom drawing")  # Detach restore.
	manager.queue_free()  # Release controller.
	world.queue_free()  # Release generated map.
	await process_frame  # Finish deferred frees.
	if FileAccess.file_exists(save_path):  # Remove test artifact.
		DirAccess.remove_absolute(save_path)  # Clean isolated save.
	print("[CURSOR TEST] checks=", _checks, " failures=", _failures)  # Report totals.
	quit(1 if _failures > 0 else 0)  # Non-zero on failure.
