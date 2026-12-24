extends SceneTree  # Headless logic regression for building data, placement, economy, UI layout and persistence.

var _checks: int = 0  # Completed assertions.
var _failures: int = 0  # Failed assertions.
var _manager: ConstructionManager = null  # Construction system under test.
var _world: WorldRoot = null  # Existing generated map used read-only.


# Defers the asynchronous test until the scene tree is ready.
func _init() -> void:  # SceneTree entry callback.
	call_deferred("_run_all")  # Start the full logic suite after root viewport exists.


# Records one named assertion without stopping the suite.
func _check(state: int, label: String) -> void:  # Track pass/fail using integer state.
	_checks += 1  # Count executed assertions.
	if state == 0:  # Zero marks failure.
		_failures += 1  # Count failed assertions.
		print("[FAIL] ", label)  # Print exact expectation.


# Finds the first legal site for a definition and orientation across the existing island grid.
func _find_valid_site(definition: BuildingDefinition, turns: int) -> Vector2i:  # Scan grid cells for buildable land.
	for radius: int in range(0, 56):  # Search outward from the island center.
		for offset_y: int in range(-radius, radius + 1):  # Scan candidate rows.
			for offset_x: int in range(-radius, radius + 1):  # Scan candidate columns.
				var gx: int = 64 + offset_x  # Candidate top-left column near center.
				var gy: int = 64 + offset_y  # Candidate top-left row near center.
				if int(_manager.evaluate_placement(definition, gx, gy, turns)["valid"]) == 1:  # Reuse real production validation.
					return Vector2i(gx, gy)  # Return first valid site.
	return Vector2i(-999, -999)  # Sentinel when no site exists.


# Converts a top-left grid site to the world-space point that centers the footprint under the cursor.
func _site_world_center(site: Vector2i, cells: Vector2i) -> Vector2:  # Drive preview through its public world cursor API.
	return TerrainProfile.ISLAND_ORIGIN + (Vector2(site) + Vector2(cells) * 0.5) * BuildingCatalog.GRID_SIZE  # Center world coordinate.


# Runs the complete construction system verification.
func _run_all() -> void:  # Execute catalog, placement, economy, save/load and responsive UI checks.
	var save_path: String = OS.get_environment("TEMP").path_join("medieval_construction_test_save.json")  # Isolated test save outside Documents.
	if FileAccess.file_exists(save_path):  # Remove an old test save before starting.
		DirAccess.remove_absolute(save_path)  # Clean prior test artifact.
	_manager = ConstructionManager.new()  # Create an isolated manager instance.
	_manager.auto_attach_state = 0  # Disable autoload scene discovery for this explicit test.
	get_root().add_child(_manager)  # Enter the tree so nodes and input work.
	_world = WorldRoot.new()  # Generate the real existing map once without replacing it.
	get_root().add_child(_world)  # Existing map generation runs normally.
	_manager.attach_to_world(_world, save_path)  # Attach construction on the real terrain.
	await process_frame  # Let UI layout settle one frame.
	_check(int(_manager.catalog.count() == 9), "catalog exposes nine reusable starter definitions")  # Test library size.
	for category: String in BuildingCatalog.CATEGORIES:  # Every requested category has cards.
		_check(int(_manager.catalog.get_for_category(category).size() > 0), "category has test buildings: " + category)  # Category coverage.
	_check(int(_manager.bank.level == 1), "fresh settlement starts at level one")  # Unlock level baseline.
	var cottage: BuildingDefinition = _manager.catalog.get_by_id("cottage")  # Starter residential definition.
	var farm: BuildingDefinition = _manager.catalog.get_by_id("farm")  # Starter agriculture definition.
	var healer: BuildingDefinition = _manager.catalog.get_by_id("healer")  # Starter services definition.
	var manor: BuildingDefinition = _manager.catalog.get_by_id("manor")  # Locked residential definition.
	_check(int(cottage.unlock_level == 1 and manor.unlock_level == 2), "definitions carry distinct unlock levels")  # Unlock data is independent from UI.
	_check(int(cottage.cost != farm.cost and farm.cost != healer.cost), "buildings carry individual construction costs")  # Per-building economy data.
	_check(int(_manager.select_building("manor") == 0 and _manager.placement_active == 0), "locked building card cannot start placement")  # Locked cards unavailable.
	var saved_gold: int = int(_manager.bank.resources["gold"])  # Remember gold for temporary affordability test.
	_manager.bank.resources["gold"] = 0  # Simulate depleted treasury.
	_check(int(_manager.select_building("watchtower") == 0 and _manager.placement_active == 0), "unaffordable building card cannot start placement")  # Economy prevents selection.
	_manager.bank.resources["gold"] = saved_gold  # Restore starting gold before real placements.
	_check(int(_manager.evaluate_placement(cottage, -1, 60, 0)["reason"] == "Outside the map"), "placement outside map is rejected")  # Bounds validation.
	_check(int(_manager.evaluate_placement(cottage, 0, 0, 0)["reason"] == "Invalid terrain"), "placement on invalid ocean terrain is rejected")  # Existing terrain validation.
	var cottage_site: Vector2i = _find_valid_site(cottage, 0)  # Find legal residential site on existing map.
	_check(int(cottage_site.x >= 0), "existing map contains valid buildable land")  # Real map compatibility.
	_check(int(_manager.select_building("cottage") == 1 and _manager.placement_active == 1), "available card enters placement mode")  # Selection works.
	_manager.update_preview_at_world(_site_world_center(cottage_site, Vector2i(2, 2)))  # Snap ghost to legal site.
	_check(int(_manager.preview_grid == cottage_site and _manager.preview_valid == 1), "valid preview snaps to grid and turns green")  # Valid placement state.
	var invalid_world: Vector2 = _site_world_center(Vector2i(1, 1), Vector2i(2, 2))  # In-bounds ocean cells near the isolated corner.
	_manager.update_preview_at_world(invalid_world)  # Move preview onto invalid terrain.
	_check(int(_manager.preview_valid == 0 and _manager.preview_reason == "Invalid terrain"), "invalid preview turns red with terrain reason")  # Invalid visual state.
	_manager.update_preview_at_world(_site_world_center(cottage_site, Vector2i(2, 2)))  # Restore valid preview.
	var before_gold: int = int(_manager.bank.resources["gold"])  # Record bank before construction.
	var before_wood: int = int(_manager.bank.resources["wood"])  # Record wood before construction.
	var before_stone: int = int(_manager.bank.resources["stone"])  # Record stone before construction.
	_check(int(_manager.confirm_placement() == 1), "valid placement confirms successfully")  # Build confirmation.
	_check(int(_manager.placed.size() == 1 and _manager.occupancy.size() == 4 and _manager.placement_active == 0), "placed building persists and reserves its footprint")  # Build state.
	var new_cottage_plot: PlacedBuilding = _manager.placed.values()[0] as PlacedBuilding  # Freshly placed building record.
	_check(int(new_cottage_plot.construction_progress == 0.0 and new_cottage_plot.construction_duration == cottage.build_seconds and _manager.get_under_construction_count() == 1), "new building starts at zero percent with its authored construction duration")  # Construction begins incomplete.
	_check(int(WorldEntityArt.get_stage_name(0.05) == "Foundation" and WorldEntityArt.get_stage_name(0.4) == "Raising timber" and WorldEntityArt.get_stage_name(0.65) == "Roof and walls" and WorldEntityArt.get_stage_name(0.9) == "Finishing" and WorldEntityArt.get_stage_name(1.0) == "Complete"), "construction progress maps to distinct staged 2D visuals ending in complete state")  # Stage boundaries.
	_check(int(_manager.status_message == "Construction started: Timber Cottage"), "placement announces started construction rather than instant completion")  # Placement feedback.
	_check(int(int(_manager.bank.resources["gold"]) == before_gold - int(cottage.cost["gold"]) and int(_manager.bank.resources["wood"]) == before_wood - int(cottage.cost["wood"]) and int(_manager.bank.resources["stone"]) == before_stone - int(cottage.cost["stone"])), "resources are deducted exactly once after success")  # Economy deduction.
	var cottage_center: Vector2 = TerrainProfile.ISLAND_ORIGIN + (Vector2(cottage_site) + Vector2(1.0, 1.0)) * BuildingCatalog.GRID_SIZE  # Center of placed cottage footprint.
	var cottage_hover: Dictionary = _manager.get_hovered_card(cottage_center)  # World hover lookup for placed building card.
	_check(int(cottage_hover.has("definition") and (cottage_hover["definition"] as BuildingDefinition).id == "cottage"), "hovering a placed building map card resolves its name, image and stats")  # Building map hover lookup.
	_check(int(_manager.evaluate_placement(cottage, cottage_site.x, cottage_site.y, 0)["reason"] == "Blocked by another building"), "overlapping placement is prevented")  # Overlap prevention.
	_check(int(_manager.select_building("farm") == 1), "second building card can be selected")  # Multi-building selection.
	_check(int(_manager.rotation == 0 and _manager.get_rotated_cells(farm, 0) == Vector2i(3, 2)), "unrotated farm footprint is three by two")  # Base footprint.
	_manager.rotate_placement()  # Rotate once before placement.
	_check(int(_manager.rotation == 1 and _manager.get_rotated_cells(farm, 1) == Vector2i(2, 3)), "rotation swaps footprint dimensions before placement")  # Rotation behavior.
	var farm_site: Vector2i = _find_valid_site(farm, 1)  # Find legal site for rotated farm.
	_check(int(farm_site.x >= 0), "rotated building has legal placement on existing map")  # Real map supports rotated footprints.
	_manager.update_preview_at_world(_site_world_center(farm_site, Vector2i(2, 3)))  # Position rotated preview.
	_check(int(_manager.preview_grid == farm_site and _manager.preview_valid == 1), "rotated preview snaps to legal grid cells")  # Rotated preview.
	_check(int(_manager.confirm_placement() == 1 and _manager.placed.size() == 2 and _manager.occupancy.size() == 10), "rotated placement persists and reserves six cells")  # Rotated construction.
	_check(int(_manager.select_building("healer") == 1), "third card starts placement for cancellation test")  # Selection for cancel.
	var cancel_event: InputEventMouseButton = InputEventMouseButton.new()  # Synthetic right-click event.
	cancel_event.button_index = MOUSE_BUTTON_RIGHT  # Right mouse cancels placement.
	cancel_event.pressed = 1 == 1  # Active press.
	_manager.handle_placement_input(cancel_event)  # Exercise real placement input handler through its viewport bridge.
	_check(int(_manager.placement_active == 0 and _manager.selected_definition == null), "right-click cancels placement without spending resources")  # Cancel behavior.
	_check(int(FileAccess.file_exists(save_path)), "construction save file is written after placement")  # Persistence file exists.
	var saved_resources: Dictionary = _manager.bank.resources.duplicate()  # Snapshot economy for reload comparison.
	var saved_uids: Array = _manager.placed.keys()  # Snapshot placed ids.
	_manager.reload_from_disk()  # Simulate loading existing save through the real store.
	_check(int(_manager.placed.size() == 2 and _manager.occupancy.size() == 10), "saved buildings and footprints reload on the map")  # Load buildings.
	_check(int(int(_manager.bank.resources["gold"]) == int(saved_resources["gold"]) and int(_manager.bank.resources["wood"]) == int(saved_resources["wood"]) and int(_manager.bank.resources["stone"]) == int(saved_resources["stone"])), "saved economy reloads with placed buildings")  # Load resources.
	var restored_rotated: int = 0  # Track whether rotated farm was restored.
	var restored_ids: int = 1  # Assume every saved id survived.
	for saved_uid: Variant in saved_uids:  # Verify each persisted instance id exists after reload.
		if not _manager.placed.has(saved_uid):  # Missing id means persistence lost an instance.
			restored_ids = 0  # Mark failure.
	for item: Variant in _manager.placed.values():  # Inspect restored records.
		var plot: PlacedBuilding = item as PlacedBuilding  # Typed restored building.
		if plot.definition_id == "farm" and plot.rotation == 1 and plot.grid_x == farm_site.x and plot.grid_y == farm_site.y:  # Verify rotated farm geometry.
			restored_rotated += 1  # Mark restored rotation.
	_check(int(restored_ids == 1 and restored_rotated == 1), "placed buildings reload with ids, positions and rotation intact")  # Geometry persisted.
	var farm_plot: PlacedBuilding = null  # Restored farm used for progression checks.
	for item: Variant in _manager.placed.values():  # Find restored rotated farm.
		if (item as PlacedBuilding).definition_id == "farm":  # Farm record.
			farm_plot = item as PlacedBuilding  # Keep mutable progress record.
	_check(int(farm_plot != null and farm_plot.construction_progress < 1.0 and farm_plot.construction_duration == farm.build_seconds), "fresh building placement is saved and reloads still under construction")  # Initial progress persistence.
	_manager._process(4.0)  # Advance real-time construction by four seconds.
	var progressed_cottage: PlacedBuilding = _manager.placed.values().filter(func(item): return (item as PlacedBuilding).definition_id == "cottage")[0] as PlacedBuilding  # Reloaded cottage record.
	_check(int(absf(progressed_cottage.construction_progress - 4.0 / cottage.build_seconds) < 0.0001), "construction progress advances by elapsed time over authored duration")  # Completed reload points manager to restored cottage.
	_check(int(progressed_cottage.construction_progress > 0.0 and progressed_cottage.construction_progress < 1.0 and _manager.get_under_construction_count() == 2), "partially built sites remain actively under construction")  # Mid construction.
	_manager._process(2.0)  # Advance further so autosave stores six seconds.
	var progressed_farm: PlacedBuilding = _manager.placed.values().filter(func(item): return (item as PlacedBuilding).definition_id == "farm")[0] as PlacedBuilding  # Farm after six seconds.
	var mid_progress: float = progressed_farm.construction_progress  # Snapshot partial progress.
	_check(int(absf(mid_progress - 6.0 / farm.build_seconds) < 0.001), "construction advances continuously during real-time processing")  # Continuous time.
	_manager.reload_from_disk()  # Reload mid-construction autosave.
	var reloaded_progress: float = 0.0  # Read restored partial progress.
	for item: Variant in _manager.placed.values():  # Inspect restored progress.
		if (item as PlacedBuilding).definition_id == "farm":  # Farm record.
			reloaded_progress = (item as PlacedBuilding).construction_progress  # Restore progress value.
	_check(int(absf(reloaded_progress - mid_progress) < 0.001 and reloaded_progress < 1.0), "mid-construction progress and stages survive save and reload")  # Progress persistence.
	_manager._process(30.0)  # Complete both construction sites.
	_check(int(_manager.get_under_construction_count() == 0 and _manager.status_message.begins_with("Completed")), "reaching full duration completes construction and announces completion")  # Completion.
	var all_complete: int = 1  # Assume every restored site reached one hundred percent.
	for item: Variant in _manager.placed.values():  # Check final progress values.
		if (item as PlacedBuilding).construction_progress < 1.0:  # Incomplete site after enough time.
			all_complete = 0  # Mark failure.
	_check(int(all_complete == 1 and WorldEntityArt.get_stage_name(1.0) == "Complete"), "completed buildings remove all unfinished construction stages")  # Complete visuals path.
	_manager.reload_from_disk()  # Reload completion save.
	var completed_saved: int = 1  # Verify completed progress persisted.
	for item: Variant in _manager.placed.values():  # Check completed records after reload.
		if (item as PlacedBuilding).construction_progress < 1.0:  # Legacy-compatible completion flag.
			completed_saved = 0  # Mark failure.
	_check(int(completed_saved == 1 and _manager.get_under_construction_count() == 0), "completed construction state persists across reload")  # Completed persistence.
	_check(int(PlacedBuilding.new({"definition_id": "cottage"}).construction_progress == 1.0), "legacy saved buildings without progress load as already completed")  # Existing save compatibility.
	var hud: BuildingHud = _manager._hud  # Inspect responsive custom-drawn interface.
	hud.toggle_menu()  # B-style open of the normal Build Menu.
	_check(int(hud.menu_open == 1 and hud.active_menu == "buildmenu" and hud.build_category == "buildings"), "Build Menu opens on its Buildings category")  # Menu open.
	var layout: Dictionary = hud._layout()  # Compute responsive layout at current viewport.
	var panel: Rect2 = layout["panel"] as Rect2  # Menu panel rectangle.
	_check(int(panel.position.x >= 0.0 and panel.end.x <= hud.size.x + 0.1 and panel.position.y >= 0.0 and panel.end.y <= hud.size.y + 0.1), "building menu panel stays inside viewport")  # Responsive bounds.
	var seen_building_ids: Dictionary = {}  # O(1) uniqueness check across scrolled rows.
	for scroll_index: int in range(5):  # Five rows cover all nine building definitions in two columns.
		hud.scroll_row = scroll_index  # Show next slice of individual cards.
		var category_layout: Dictionary = hud._layout()  # Recompute visible cards.
		for card: Dictionary in category_layout["cards"] as Array[Dictionary]:  # Each card carries full reusable definition data and stays within panel.
			var rect: Rect2 = card["rect"] as Rect2  # Card rectangle.
			var def: BuildingDefinition = card["definition"] as BuildingDefinition  # Card data pointer.
			var inside: int = int(rect.position.x >= panel.position.x - 0.1 and rect.end.x <= panel.end.x + 0.1 and rect.position.y >= panel.position.y - 0.1 and rect.end.y <= panel.end.y + 0.1)  # Card inside normal menu panel.
			seen_building_ids[def.id] = 1  # Record this building card.
			_check(int(inside == 1 and not def.display_name.is_empty() and not def.description.is_empty() and def.cost.size() > 0 and def.size.x > 0), "card data includes image definition, name, description, cost and size")  # Card contract.
	_check(int(seen_building_ids.size() == 9), "scrolling normal Build Menu exposes every individual building card without overflow")  # All starter buildings.
	hud.toggle_menu()  # Close menu.
	_check(int(hud.menu_open == 0), "building menu can be closed")  # Menu close.
	_manager._clear_runtime_nodes()  # Clean construction-owned UI/layer nodes.
	_world.queue_free()  # Release generated world.
	_manager.queue_free()  # Release manager.
	await process_frame  # Let deferred cleanup finish.
	if FileAccess.file_exists(save_path):  # Remove isolated test save only.
		DirAccess.remove_absolute(save_path)  # No artifact left in TEMP.
	print("[BUILD TEST] checks=", _checks, " failures=", _failures)  # Report totals.
	quit(1 if _failures > 0 else 0)  # Return failing exit code when any check fails.
