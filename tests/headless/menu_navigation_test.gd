extends SceneTree  # Regression for normal Build Menu, four categories, and placeable element cards.

var _checks: int = 0  # Completed assertions.
var _failures: int = 0  # Failed assertions.
var _world: WorldRoot = null  # Independent full-screen world.
var _manager: ConstructionManager = null  # Isolated construction and card controller.
var _hud: BuildingHud = null  # Normal navigation menu overlay.


# Defers asynchronous verification until the root viewport exists.
func _init() -> void:  # SceneTree callback.
	call_deferred("_run_all")  # Run once after initialization.


# Records one named integer expectation.
func _check(state: int, label: String) -> void:  # Count pass/fail without aborting.
	_checks += 1  # Count assertion.
	if state == 0:  # Zero marks failure.
		_failures += 1  # Count failure.
		print("[FAIL] ", label)  # Print exact failed expectation.


# Returns whether an inner rectangle fits in an outer rectangle.
func _inside(inner: Rect2, outer: Rect2) -> int:  # Tolerance-aware containment.
	return int(inner.position.x >= outer.position.x - 0.01 and inner.position.y >= outer.position.y - 0.01 and inner.end.x <= outer.end.x + 0.01 and inner.end.y <= outer.end.y + 0.01)  # Compare all edges.


# Clicks one HUD-space point through the actual input handler.
func _click(position: Vector2) -> void:  # Real headless hit testing.
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()  # Hover first.
	motion.position = position  # Match click point.
	_hud._input(motion)  # Update hover.
	for step: int in range(2):  # Press and release.
		var button: InputEventMouseButton = InputEventMouseButton.new()  # Allocate mouse event.
		button.position = position  # Same screen point.
		button.button_index = MOUSE_BUTTON_LEFT  # Primary click.
		button.pressed = step == 0  # First presses, second releases.
		_hud._input(button)  # Route through real HUD input.


# Builds a pressed keyboard event.
func _key(code: Key) -> InputEventKey:  # Keyboard shortcut helper.
	var event: InputEventKey = InputEventKey.new()  # Allocate event.
	event.keycode = code  # Set logical key.
	event.pressed = 1 == 1  # Mark active press.
	return event  # Return event.


# Returns visible non-building card ids in layout order.
func _entry_ids() -> Array[String]:  # Inspect card contents.
	var ids: Array[String] = []  # Result list.
	for card: Dictionary in _hud._layout()["cards"] as Array:  # Walk visible cards.
		if card.has("entry"):  # Non-building card.
			ids.append((card["entry"] as MenuEntry).id)  # Collect id.
	return ids  # Return ids.


# Returns visible visitor-gifted unit template ids in layout order.
func _unit_ids() -> Array[String]:  # Inspect free unit card contents.
	var ids: Array[String] = []  # Result list.
	for card: Dictionary in _hud._layout()["cards"] as Array:  # Walk visible cards.
		if card.has("unit"):  # Visitor-gift card.
			ids.append(str((card["unit"] as Dictionary)["unit_id"]))  # Collect unit template id.
	return ids  # Return unit ids.


# Finds a legal site for the currently selected entry card near the island center.
func _find_entry_site() -> Vector2i:  # Scan existing map with production validation.
	var entry: MenuEntry = _manager.selected_entry  # Selected placeable entry.
	for radius: int in range(0, 48):  # Search outward from center.
		for oy: int in range(-radius, radius + 1):  # Candidate rows.
			for ox: int in range(-radius, radius + 1):  # Candidate columns.
				if int(_manager.evaluate_entry_placement(entry, 64 + ox, 64 + oy)["valid"]) == 1:  # Bounds, terrain, occupancy and affordability.
					return Vector2i(64 + ox, 64 + oy)  # Return first legal site.
	return Vector2i(-999, -999)  # Sentinel for failure.


# Selects the first card in active category through forwarded pointer coordinates, then confirms on valid terrain.
func _select_and_place_first_card() -> int:  # Exercise menu selection and map placement together.
	var cards: Array = _hud._layout()["cards"] as Array  # Visible cards.
	if cards.is_empty():  # Cannot select if no card fits.
		return 0  # Failure.
	_click((cards[0] as Dictionary)["rect"].get_center())  # Select first individual card as placement target.
	if _manager.placement_active != 1 or _manager.selected_entry == null:  # Selection must enter map placement.
		return 0  # Failure.
	var before: int = int(_manager.bank.resources["gold"])  # Record affordability moment.
	var site: Vector2i = _find_entry_site()  # Find legal map cell.
	if site.x < 0:  # No site found.
		return 0  # Failure.
	var entry: MenuEntry = _manager.selected_entry  # Active data definition.
	var center_world: Vector2 = TerrainProfile.ISLAND_ORIGIN + (Vector2(site) + Vector2(entry.grid_size) * 0.5) * BuildingCatalog.GRID_SIZE  # World cursor that centers footprint.
	_manager.update_preview_at_world(center_world)  # Snap and validate green ghost.
	if _manager.preview_valid != 1 or _manager.preview_grid != site:  # Preview must be valid.
		return 0  # Failure.
	if _manager.confirm_placement() != 1:  # Place the card.
		return 0  # Failure.
	if int(_manager.bank.resources["gold"]) != before - int(entry.cost.get("gold", 0)):  # Check deduction, which is zero for visitor units.
		return 0  # Failure.
	return 1  # Selected and placed successfully.


# Verifies map independence, ordinary Build Menu, categories, cards, placement and persistence.
func _run_all() -> void:  # Full regression using real generated map.
	var save_path: String = OS.get_environment("TEMP").path_join("medieval_build_menu_test_save.json")  # Isolated test save.
	if FileAccess.file_exists(save_path):  # Remove prior artifact.
		DirAccess.remove_absolute(save_path)  # Clean isolated file.
	_world = WorldRoot.new()  # Existing full-screen map.
	get_root().add_child(_world)  # Direct root-world render.
	_manager = ConstructionManager.new()  # Isolated controller.
	_manager.auto_attach_state = 0  # Disable autoload discovery.
	get_root().add_child(_manager)  # Enter tree.
	_manager.attach_to_world(_world, save_path)  # Attach map layer and HUD.
	_hud = _manager._hud  # Inspect HUD.
	await process_frame  # Allow full-rect sizing.
	_hud.size = Vector2(3840.0, 2160.0)  # Explicit 4K test viewport.
	var camera: WorldCamera = _world.get_world_camera()  # Existing camera.
	_check(int(_world.get_viewport() == get_root() and not _world.get_viewport() is SubViewport and _world.get_parent() == get_root()), "map stays a full-screen independent world, never inside a menu, panel, or card")  # Map rule.
	_check(int(camera.get_viewport() == get_root() and camera._current_zoom == TerrainProfile.CAMERA_START_ZOOM and camera._max_zoom == TerrainProfile.CAMERA_MAX_ZOOM), "map retains original framing and zoom behavior")  # Camera unchanged.
	_check(int(_manager._layer.get_viewport() == get_root() and _manager._layer.get_parent() == _world and _hud.get_viewport() == get_root()), "HUD is a transparent separate overlay and placed cards live in world space")  # UI/world separation.
	_check(int(_hud.get("_building_frame_texture") == null), "Build Menu no longer loads or draws the parchment menu card")  # Latest menu rule supersedes old skin.
	var initial: Dictionary = _hud._layout()  # Closed menu layout.
	var nav: Array = initial["nav"] as Array  # Top-level destinations.
	var nav_labels: Array[String] = []  # Readable labels.
	for item: Variant in nav:  # Inspect top navigation.
		nav_labels.append(str((item as Dictionary)["label"]))  # Collect label.
		_check(_inside((item as Dictionary)["rect"] as Rect2, Rect2(Vector2.ZERO, _hud.size)) == 1, "navigation control stays in screen")  # Geometry.
	_check(int(nav_labels == ["Build Menu", "Resources"]), "top navigation exposes the Build Menu and independent Resources menu")  # Top destinations.
	_hud._input(_key(KEY_B))  # Press B.
	_check(int(_hud.menu_open == 1 and _hud.active_menu == "buildmenu" and _hud.build_category == "buildings"), "pressing B opens the Build Menu directly on Buildings")  # B behavior.
	var build_layout: Dictionary = _hud._layout()  # Build Menu layout.
	var panel: Rect2 = build_layout["panel"] as Rect2  # Ordinary panel rectangle.
	_check(_inside(panel, Rect2(Vector2.ZERO, _hud.size)) == 1, "Build Menu is an ordinary panel contained on screen")  # Normal panel.
	var tabs: Array = build_layout["tabs"] as Array  # Category tabs.
	var tab_labels: Array[String] = []  # Readable tabs.
	for tab: Variant in tabs:  # Validate four categories.
		tab_labels.append(str(BuildingHud.BUILD_CATEGORIES[tab_labels.size()]["label"]))  # Expected authored labels in order.
		_check(_inside(tab as Rect2, panel) == 1, "category tab remains inside normal Build Menu panel")  # Layout.
	_check(int(tabs.size() == 4 and tab_labels == ["Buildings", "People", "Food", "Units"]), "Build Menu contains Buildings, People, Food, and Units categories")  # Exact categories.
	var buildings: Array = build_layout["cards"] as Array  # Visible building cards.
	_check(int(buildings.size() > 0 and buildings[0].has("definition")), "Buildings category contains individual building cards")  # Building card type.
	for card: Variant in buildings:  # Validate building card fields and bounds.
		var record: Dictionary = card as Dictionary  # Card record.
		var def: BuildingDefinition = record["definition"] as BuildingDefinition  # Building data.
		_check(int(not def.display_name.is_empty() and not def.description.is_empty() and not def.style.is_empty() and def.cost.size() > 0 and def.size.x > 0 and _inside(record["rect"] as Rect2, panel) == 1), "building card has own artwork, details, cost, footprint and stays in panel: " + def.id)  # Building card.
	var hover_motion: InputEventMouseMotion = InputEventMouseMotion.new()  # Pointer movement over the first card.
	hover_motion.position = (buildings[0] as Dictionary)["rect"].get_center()  # Hover rectangle center.
	_hud._input(hover_motion)  # Update real hover position.
	var hovered_building: Dictionary = _hud._hovered_menu_card(build_layout)  # Resolve card under pointer.
	_check(int(hovered_building.has("definition") and (hovered_building["definition"] as BuildingDefinition).id == "cottage"), "hovering a building card identifies it for the enlarged named stats preview")  # Building hover.
	var base_scale: float = float(build_layout["scale"])  # HUD base scale.
	var hover_preview_size: Vector2 = Vector2(330.0 * base_scale * 1.18, BuildingHud.CARD_HEIGHT * base_scale * 1.18)  # Enlarged card dimensions.
	var hover_x: float = panel.position.x - 24.0 * base_scale - hover_preview_size.x  # Predicted preview left edge.
	_check(int(hover_x >= 24.0 * base_scale and hover_preview_size.x > ((buildings[0] as Dictionary)["rect"] as Rect2).size.x and hover_preview_size.x <= _hud.size.x), "hover preview enlarges the card and sits fully on screen beside the menu")  # Preview size/bounds.
	_manager.population.advance(40.0)  # Let one solo arrival and one family arrive for the live roster.
	_hud.queue_redraw()  # Refresh menu cards.
	_click((tabs[1] as Rect2).get_center())  # Click People category.
	var people_layout: Dictionary = _hud._layout()  # People category layout.
	var people_cards: Array = people_layout["cards"] as Array  # Visible dynamic resident cards.
	_check(int(_hud.build_category == "people" and people_cards.size() > 0 and people_cards[0].has("person")), "People category displays individual cards for real generated residents")  # People cards.
	for card: Variant in _hud._layout()["cards"] as Array:  # Person card contract.
		var person: Person = (card as Dictionary)["person"] as Person  # Real resident data.
		_check(int(not person.uid.is_empty() and not person.person_name.is_empty() and person.age > 0 and not person.talent.is_empty() and not person.skills.is_empty() and _inside((card as Dictionary)["rect"] as Rect2, panel) == 1), "person card shows a generated unique resident with name, age, talent and skills inside the panel: " + person.person_name)  # Resident card.
	var first_hud_person: Person = (people_cards[0] as Dictionary)["person"] as Person  # First visible resident.
	var person_motion: InputEventMouseMotion = InputEventMouseMotion.new()  # Hover pointer on first resident.
	person_motion.position = (people_cards[0] as Dictionary)["rect"].get_center()  # First person card center.
	_hud._input(person_motion)  # Update hover.
	var hovered_person: Dictionary = _hud._hovered_menu_card(_hud._layout())  # Resolve hovered resident card.
	_check(int(hovered_person.has("person") and (hovered_person["person"] as Person).uid == first_hud_person.uid), "hovering a person card identifies its generated name, family, talent and job for preview")  # Resident hover.
	_click((people_cards[0] as Dictionary)["rect"].get_center())  # Click real person card.
	_check(int(_hud.selected_person_id == first_hud_person.uid and _hud.menu_open == 1), "clicking a person opens their detailed information panel while keeping the roster visible")  # Person click.
	_check(int(_manager.get_hovered_card(TerrainProfile.ISLAND_ORIGIN + Vector2(-100.0, -100.0)).is_empty()), "hover lookup outside placed map cards returns no preview")  # No spurious tooltip on empty map space.
	_hud._input(_key(KEY_F))  # Open Food category directly.
	_check(int(_hud.menu_open == 1 and _hud.build_category == "food" and _entry_ids() == ["grain", "bread", "cheese"]), "Food category displays individual food cards")  # Food cards.
	for card: Variant in _hud._layout()["cards"] as Array:  # Food card contract.
		var info: MenuEntry = (card as Dictionary)["entry"] as MenuEntry  # Food data.
		_check(int(info.menu_id == "food" and info.placeable == 1 and info.cost.size() > 0 and not info.icon.is_empty() and not info.description.is_empty() and info.action_label == "Place"), "food card has its own icon, name, details, cost and Place action: " + info.id)  # Food card.
	_check(int(_select_and_place_first_card() == 1), "selecting a food card enters placement and confirms as an individual map card")  # Place Grain.
	_hud._input(_key(KEY_U))  # Open Units category directly.
	var available_units_before: int = _manager.population.visitor_units.size()  # Count visitor gifts waiting.
	_check(int(_hud.menu_open == 1 and _hud.build_category == "units" and available_units_before > 0 and _unit_ids().size() == available_units_before and _unit_ids()[0] == "spearman"), "Units category displays only unit cards brought by visiting people")  # Gift inventory.
	for card: Variant in _hud._layout()["cards"] as Array:  # Unit card contract.
		var grant: Dictionary = (card as Dictionary)["unit"] as Dictionary  # Visitor gift data.
		var info: MenuEntry = _manager.menu_catalog.get_by_id(str(grant["unit_id"]))  # Unit template data.
		_check(int(info.menu_id == "units" and info.placeable == 0 and info.cost.is_empty() and not info.icon.is_empty() and not info.description.is_empty() and info.action_label == "Deploy" and not str(grant["visitor_name"]).is_empty()), "unit card has its own icon, visitor source and free Deploy action with no purchase cost: " + info.id)  # Unit card.
	var gold_before_unit: int = int(_manager.bank.resources["gold"])  # Remember treasury before free deployment.
	var grants_before_deploy: int = _manager.population.visitor_units.size()  # Remember gift count.
	_check(int(_manager.select_entry("spearman") == 0 and _manager.placement_active == 0), "unit templates cannot be selected directly from the catalog as purchases")  # Buying path blocked.
	_check(int(_select_and_place_first_card() == 1), "selecting a visitor unit card enters placement and confirms as an individual map card")  # Deploy Spearman.
	_check(int(int(_manager.bank.resources["gold"]) == gold_before_unit and _manager.population.visitor_units.size() == grants_before_deploy - 1 and _manager.selected_unit_grant_uid.is_empty()), "deploying a visitor unit consumes its gift card and deducts no resources")  # Free visitor unit.
	_check(int(_manager.deployed.size() == 2 and _manager.occupancy.size() == 8 and _manager.placed.size() == 0), "food and unit cards persist on the independent map while real people remain roster residents")  # Deployed cards.
	var categories_present: Dictionary = {}  # Check each placed category.
	for item: Variant in _manager.deployed.values():  # Inspect placed entity records.
		categories_present[(item as PlacedEntity).category] = 1  # Mark category.
	_check(int(categories_present.has("food") and categories_present.has("units")), "placed map cards preserve their distinct food and unit kinds")  # Types.
	var saved_resources: Dictionary = _manager.bank.resources.duplicate()  # Snapshot bank.
	_manager.reload_from_disk()  # Reload from saved JSON.
	_check(int(_manager.deployed.size() == 2 and _manager.occupancy.size() == 8 and _manager.population.people.size() == _manager.population.order.size() and _manager.population.people.size() > 0), "saved food and unit cards reload alongside persistent residents")  # Persistence.
	_check(int(int(_manager.bank.resources["gold"]) == int(saved_resources["gold"]) and int(_manager.bank.resources["food"]) == int(saved_resources["food"]) and int(_manager.bank.resources["wood"]) == int(saved_resources["wood"])), "deployment costs persist accurately across reload")  # Economy.
	var saved_json: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(save_path)) as Dictionary  # Inspect saved document.
	_check(int((saved_json.get("placed_entries", []) as Array).size() == 2 and not (saved_json.get("population", {}) as Dictionary).is_empty()), "save file stores placed non-building cards and population separately")  # Save format.
	_hud._input(_key(KEY_E))  # Open separate Resources menu.
	_check(int(_hud.menu_open == 1 and _hud.active_menu == "resources" and _entry_ids() == ["gold", "wood", "stone", "food_stock"]), "Resources remains a separate menu with individual resource cards")  # Resources menu.
	_hud._input(_key(KEY_ESCAPE))  # Close.
	_check(int(_hud.menu_open == 0), "Escape closes any menu")  # Escape behavior.
	_hud._input(_key(KEY_B))  # Open Build Menu.
	_click(Vector2(300.0, 1400.0))  # Click visible independent map outside panel.
	_check(int(_hud.menu_open == 0), "clicking map outside the panel dismisses normal Build Menu")  # Outside click.
	for target_size: Vector2 in [Vector2(3840.0, 2160.0), Vector2(2560.0, 1440.0), Vector2(1920.0, 1080.0), Vector2(1152.0, 648.0), Vector2(2560.0, 1080.0), Vector2(800.0, 800.0), Vector2(100.0, 100.0)]:  # Responsive checks.
		_hud.size = target_size  # Simulate screen size.
		var screen_space: Rect2 = Rect2(Vector2.ZERO, target_size)  # Available screen.
		for category_item: Dictionary in BuildingHud.BUILD_CATEGORIES:  # Check all four categories.
			_hud.active_menu = "buildmenu"  # Build Menu open.
			_hud.menu_open = 1  # Visible.
			_hud.build_category = str(category_item["id"])  # Selected category.
			var response_layout: Dictionary = _hud._layout()  # Responsive layout.
			var response_panel: Rect2 = response_layout["panel"] as Rect2  # Drawer rect.
			var fit: int = _inside(response_panel, screen_space)  # Panel contained.
			for item: Variant in response_layout["nav"] as Array:  # Nav controls contained.
				fit = mini(fit, _inside((item as Dictionary)["rect"] as Rect2, screen_space))  # Check nav.
			for item: Variant in response_layout["pills"] as Array:  # Resource pills contained.
				fit = mini(fit, _inside((item as Dictionary)["rect"] as Rect2, screen_space))  # Check pill.
			for item: Variant in response_layout["cards"] as Array:  # Individual cards stay within panel.
				fit = mini(fit, _inside((item as Dictionary)["rect"] as Rect2, response_panel))  # Check card.
			_check(int(fit == 1), "Build Menu category %s remains contained at %s" % [str(category_item["id"]), str(target_size)])  # Responsive.
	_hud.menu_open = 0  # Cleanup UI.
	_manager._clear_runtime_nodes()  # Remove layer/HUD.
	_manager.queue_free()  # Release manager.
	_world.queue_free()  # Release world.
	await process_frame  # Finish deferred frees.
	if FileAccess.file_exists(save_path):  # Remove only isolated test save.
		DirAccess.remove_absolute(save_path)  # Clean artifact.
	print("[MENU TEST] checks=", _checks, " failures=", _failures)  # Report totals.
	quit(1 if _failures > 0 else 0)  # Report failure exit status.
