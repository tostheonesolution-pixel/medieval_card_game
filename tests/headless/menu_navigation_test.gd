extends SceneTree  # Regression for independent full-screen map, separate menus, and individual element cards.

var _checks: int = 0  # Completed assertions.
var _failures: int = 0  # Failed assertions.
var _world: WorldRoot = null  # Independent generated map.
var _manager: ConstructionManager = null  # Isolated construction/menu controller.
var _hud: BuildingHud = null  # Full-screen transparent navigation HUD.


# Defers asynchronous verification until the SceneTree root exists.
func _init() -> void:  # SceneTree entry callback.
	call_deferred("_run_all")  # Run after initialization.


# Records one named integer expectation.
func _check(state: int, label: String) -> void:  # Count pass/fail without aborting.
	_checks += 1  # Count assertion.
	if state == 0:  # Zero marks failure.
		_failures += 1  # Count failure.
		print("[FAIL] ", label)  # Print exact failure.


# Returns whether an inner rectangle is contained by an outer rectangle.
func _inside(inner: Rect2, outer: Rect2) -> int:  # Tolerance-aware containment.
	return int(inner.position.x >= outer.position.x - 0.01 and inner.position.y >= outer.position.y - 0.01 and inner.end.x <= outer.end.x + 0.01 and inner.end.y <= outer.end.y + 0.01)  # Compare all edges.


# Sends one mouse click to the HUD at a viewport-space point.
func _click(position: Vector2, button_index: MouseButton = MOUSE_BUTTON_LEFT) -> void:  # Drive actual HUD hit testing in headless mode.
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()  # Hover first.
	motion.position = position  # Same location as click.
	_hud._input(motion)  # Update hover.
	for press_step: int in range(2):  # Press then release.
		var button: InputEventMouseButton = InputEventMouseButton.new()  # Allocate pointer event.
		button.position = position  # Match hover position.
		button.button_index = button_index  # Requested mouse button.
		button.pressed = press_step == 0  # First event presses, second releases.
		_hud._input(button)  # Feed through real HUD input handler.


# Creates a pressed keyboard event for HUD shortcuts.
func _key(code: Key) -> InputEventKey:  # Helper for hotkey verification.
	var event: InputEventKey = InputEventKey.new()  # Allocate key event.
	event.keycode = code  # Assign logical key.
	event.pressed = 1 == 1  # Active press.
	return event  # Return event.


# Returns card entry ids visible in the current menu layout.
func _visible_entry_ids() -> Array[String]:  # Inspect non-building card identities without UI internals.
	var ids: Array[String] = []  # Result ids.
	for card: Dictionary in _hud._layout()["cards"] as Array:  # Walk visible cards.
		if card.has("entry"):  # Non-building entry card.
			ids.append((card["entry"] as MenuEntry).id)  # Collect stable id.
	return ids  # Return ids for expectations.


# Verifies map independence, separate navigation destinations, individual cards and responsive geometry.
func _run_all() -> void:  # Full headless test on existing generated map.
	var save_path: String = OS.get_environment("TEMP").path_join("medieval_menu_navigation_test_save.json")  # Isolated path; player save never touched.
	if FileAccess.file_exists(save_path):  # Clean only previous test artifact.
		DirAccess.remove_absolute(save_path)  # Remove artifact.
	_world = WorldRoot.new()  # Original independent world as main scene.
	get_root().add_child(_world)  # Render full-screen directly in root viewport.
	_manager = ConstructionManager.new()  # Isolated controller.
	_manager.auto_attach_state = 0  # Disable autoload discovery in script test.
	get_root().add_child(_manager)  # Enter tree.
	_manager.attach_to_world(_world, save_path)  # Attach world placement layer and direct transparent HUD.
	_hud = _manager._hud  # Inspect HUD.
	await process_frame  # Allow full-rect layout.
	_hud.size = Vector2(3840.0, 2160.0)  # Explicit 4K verification viewport.
	var camera: WorldCamera = _world.get_world_camera()  # Existing camera.
	_check(int(_world.get_viewport() == get_root() and not _world.get_viewport() is SubViewport and _world.get_parent() == get_root()), "map is the full-screen independent world, not inside a card, panel, box or SubViewport")  # Correct map host.
	_check(int(camera.get_viewport() == get_root() and camera._current_zoom == TerrainProfile.CAMERA_START_ZOOM and camera._max_zoom == TerrainProfile.CAMERA_MAX_ZOOM), "map retains original full-screen framing, zoom ceiling and world coordinates")  # Camera unchanged.
	_check(int(_manager._layer.get_viewport() == get_root() and _manager._layer.get_parent() == _world), "placed buildings and placement previews render directly in the independent world")  # World objects on map.
	_check(int(_hud.get_viewport() == get_root() and _hud.get_parent() == _manager._hud_canvas and _hud.size == Vector2(3840.0, 2160.0)), "HUD is a separate full-screen transparent overlay, not the map container")  # UI overlay only.
	_check(int(_manager._hud_canvas.get_child_count() == 1 and _manager._hud_canvas.get_child(0) == _hud), "no parchment overlay, map frame, or other container sits between map and menus")  # No giant card UI remains.
	var initial_layout: Dictionary = _hud._layout()  # Closed-menu HUD layout.
	var nav: Array = initial_layout["nav"] as Array  # Separate navigation buttons.
	_check(int(nav.size() == 4), "four separate navigation destinations exist")  # Buildings, Food, People, Resources.
	var nav_labels: Array[String] = []  # Collected button labels.
	for item: Variant in nav:  # Verify each button lies on screen.
		var record: Dictionary = item as Dictionary  # Navigation button record.
		nav_labels.append(str(record["label"]))  # Record label.
		_check(_inside(record["rect"] as Rect2, Rect2(Vector2.ZERO, _hud.size)) == 1, "navigation button stays inside screen: " + str(record["label"]))  # Responsive top HUD.
	_check(int(nav_labels == ["Buildings", "Food", "People", "Resources"]), "navigation is divided into Buildings, Food, People and Resources menus")  # Exact separate labels.
	_hud._input(_key(KEY_B))  # Open Buildings menu.
	_check(int(_hud.menu_open == 1 and _hud.active_menu == "buildings"), "B opens the separate Buildings navigation menu")  # Keyboard navigation.
	var building_layout: Dictionary = _hud._layout()  # Building menu layout.
	var building_content: Rect2 = building_layout["content"] as Rect2  # Dark interior of supplied building-menu card.
	_check(int(_hud._building_frame_texture != null and _hud._building_frame_texture.get_size() == Vector2(669.0, 1007.0)), "new supplied 669 by 1007 parchment is loaded as the separate Buildings menu surface")  # Artwork used only around building cards.
	_check(_inside(building_content, building_layout["panel"] as Rect2) == 1, "building menu dark interior lies fully inside parchment artwork")  # Safe inset rectangle.
	_check(int((building_layout["tabs"] as Array).size() == 6), "Buildings menu provides six category tabs")  # Categories.
	for tab_rect: Variant in building_layout["tabs"] as Array:  # Check every category control stays inside dark area.
		_check(_inside(tab_rect as Rect2, building_content) == 1, "building category tab remains inside dark card area")  # No tab overlap with parchment.
	var building_cards: Array = building_layout["cards"] as Array  # Residential building cards.
	_check(int(building_cards.size() == 2 and building_cards[0].has("definition")), "individual building cards appear inside Buildings menu")  # Building card records.
	for card: Variant in building_cards:  # Every building card is complete and contained.
		var record: Dictionary = card as Dictionary  # Card record.
		var def: BuildingDefinition = record["definition"] as BuildingDefinition  # Building data.
		_check(int(not def.display_name.is_empty() and not def.description.is_empty() and not def.style.is_empty() and def.cost.size() > 0 and def.size.x > 0 and _inside(record["rect"] as Rect2, building_content) == 1), "building card has own image data, name, description, cost, dimensions and sits wholly inside dark card area: " + def.id)  # Complete card contract and strict containment.
	_click((nav[1] as Dictionary)["rect"].get_center())  # Click Food navigation button.
	_check(int(_hud.menu_open == 1 and _hud.active_menu == "food"), "clicking Food switches to its own navigation menu")  # Pointer navigation.
	var food_layout: Dictionary = _hud._layout()  # Food menu layout.
	_check(int((food_layout["tabs"] as Array).is_empty() and _visible_entry_ids() == ["grain", "bread", "cheese"]), "Food menu displays its separate individual food cards")  # Food identities.
	for card: Variant in food_layout["cards"] as Array:  # Every food card has unique content.
		var record: Dictionary = card as Dictionary  # Card layout record.
		var info: MenuEntry = record["entry"] as MenuEntry  # Food data.
		_check(int(info.menu_id == "food" and not info.display_name.is_empty() and not info.description.is_empty() and not info.icon.is_empty() and not info.action_label.is_empty() and _inside(record["rect"] as Rect2, food_layout["panel"] as Rect2) == 1), "food card carries its own icon, name, information and action: " + info.id)  # Individual food card contract.
	var grain_card: Dictionary = (food_layout["cards"] as Array)[0] as Dictionary  # Grain entry card.
	_click((grain_card["rect"] as Rect2).get_center())  # Inspect grain.
	_check(int(_hud.selected_entry_id == "grain" and _manager.status_message.contains("In storage: 120") and _manager.placed.size() == 0), "clicking grain inspects its live stock without building or spending resources")  # Functional card action.
	_hud._input(_key(KEY_P))  # Switch to People shortcut.
	_check(int(_hud.menu_open == 1 and _hud.active_menu == "people"), "P switches to the separate People menu")  # People navigation.
	var people_layout: Dictionary = _hud._layout()  # People menu cards.
	_check(int(_visible_entry_ids() == ["aldric", "mira", "tomas", "bryn"]), "People menu contains individual person cards with their own data")  # People identities.
	for card: Variant in people_layout["cards"] as Array:  # People cards provide info and actions.
		var record: Dictionary = card as Dictionary  # Card layout.
		var info: MenuEntry = record["entry"] as MenuEntry  # Person data.
		_check(int(info.menu_id == "people" and not info.display_name.is_empty() and not info.description.is_empty() and not info.icon.is_empty() and not info.status_text.is_empty() and not info.action_label.is_empty()), "person card carries own portrait icon, name, information and action: " + info.id)  # Individual person card.
	var people_cards: Array = people_layout["cards"] as Array  # Select Mira's card.
	_click((people_cards[1]["rect"] as Rect2).get_center())  # Inspect second person.
	_check(int(_hud.selected_entry_id == "mira" and _manager.status_message.contains("Mira") and _manager.placed.size() == 0), "clicking individual person card shows their own inspection detail")  # People card action.
	_hud._input(_key(KEY_E))  # Switch to Resources shortcut.
	_check(int(_hud.menu_open == 1 and _hud.active_menu == "resources"), "E switches to the separate Resources menu")  # Resources navigation.
	var resource_layout: Dictionary = _hud._layout()  # Resources menu cards.
	_check(int(_visible_entry_ids() == ["gold", "wood", "stone", "food_stock"]), "Resources menu contains individual resource cards")  # Resource identities.
	var expected_values: Array[int] = [int(_manager.bank.resources["gold"]), int(_manager.bank.resources["wood"]), int(_manager.bank.resources["stone"]), int(_manager.bank.resources["food"])]  # Live bank values.
	for card_index: int in range((resource_layout["cards"] as Array).size()):  # Each resource card binds current amount and actions.
		var record: Dictionary = resource_layout["cards"][card_index] as Dictionary  # Card record.
		var info: MenuEntry = record["entry"] as MenuEntry  # Resource data.
		_check(int(info.menu_id == "resources" and _hud._entry_quantity(info) == expected_values[card_index] and not info.icon.is_empty() and not info.action_label.is_empty() and not info.description.is_empty()), "resource card shows its own icon, description, live balance and action: " + info.id)  # Individual resource card.
	_hud._input(_key(KEY_E))  # Same shortcut closes active menu without affecting map.
	_check(int(_hud.menu_open == 0), "repeating the active menu shortcut closes the menu")  # Toggle closed.
	_hud._input(_key(KEY_F))  # Open Food menu for outside-click test.
	_click(Vector2(300.0, 1400.0))  # Click visible map outside drawer.
	_check(int(_hud.menu_open == 0), "clicking the independent map dismisses the open menu without changing world")  # Map and menus separate.
	_hud._input(_key(KEY_B))  # Open building menu.
	var tab_one: Rect2 = (_hud._layout()["tabs"] as Array)[1] as Rect2  # Agriculture category.
	_click(tab_one.get_center())  # Select Agriculture.
	var farm_cards: Array = _hud._layout()["cards"] as Array  # Visible farm card.
	_click((farm_cards[0]["rect"] as Rect2).get_center())  # Select Wheat Farm building card.
	_check(int(_manager.placement_active == 1 and _manager.selected_definition.id == "farm" and _hud.menu_open == 0), "selecting an individual building card starts placement on the separate world map")  # Buildings remain functional.
	_hud._input(_key(KEY_B))  # Opening any menu cancels active preview.
	_check(int(_manager.placement_active == 0 and _hud.active_menu == "buildings"), "opening menu cancels preview without changing the map or resources")  # Clean modal behavior.
	for target_size: Vector2 in [Vector2(3840.0, 2160.0), Vector2(2560.0, 1440.0), Vector2(1920.0, 1080.0), Vector2(1152.0, 648.0), Vector2(2560.0, 1080.0), Vector2(800.0, 800.0), Vector2(100.0, 100.0)]:  # Wide, tall and squish checks.
		_hud.size = target_size  # Simulate outer screen size without altering map.
		var screen_space: Rect2 = Rect2(Vector2.ZERO, target_size)  # Entire available screen.
		for menu_item: Dictionary in BuildingHud.MENUS:  # Check each separate menu at this size.
			_hud.active_menu = str(menu_item["id"])  # Select menu.
			_hud.menu_open = 1  # Simulate open.
			var entry_layout: Dictionary = _hud._layout()  # Responsive layout.
			var panel: Rect2 = entry_layout["panel"] as Rect2  # Drawer bounds.
			var controls_fit: int = _inside(panel, screen_space)  # Panel stays on screen.
			var card_fit: int = 1  # Assume no overflow by cards.
			for nav_record: Variant in entry_layout["nav"] as Array:  # Nav controls stay on screen.
				controls_fit = mini(controls_fit, _inside((nav_record as Dictionary)["rect"] as Rect2, screen_space))  # Check each button.
			for pill_record: Variant in entry_layout["pills"] as Array:  # Resource pills stay on screen.
				controls_fit = mini(controls_fit, _inside((pill_record as Dictionary)["rect"] as Rect2, screen_space))  # Check each pill.
			if str(menu_item["id"]) == "buildings":  # Building fields must be clipped inside the dark artwork interior.
				var dark: Rect2 = entry_layout["content"] as Rect2  # Supplied card dark window.
				controls_fit = mini(controls_fit, _inside(dark, panel))  # Dark area lies inside parchment artwork.
				for tab_record: Variant in entry_layout["tabs"] as Array:  # Category buttons must stay in dark area.
					card_fit = mini(card_fit, _inside(tab_record as Rect2, dark))  # Check contained tab.
				for card_record: Variant in entry_layout["cards"] as Array:  # Individual building cards must never cross parchment.
					card_fit = mini(card_fit, _inside((card_record as Dictionary)["rect"] as Rect2, dark))  # Check strict interior containment.
			for card_record: Variant in entry_layout["cards"] as Array:  # Every visible card stays within its drawer.
				card_fit = mini(card_fit, _inside((card_record as Dictionary)["rect"] as Rect2, panel))  # Check containment.
			_check(int(controls_fit == 1 and card_fit == 1), "separate menu %s stays contained at %s" % [str(menu_item["id"]), str(target_size)])  # Responsive non-overflow.
	_hud.menu_open = 0  # Close UI during cleanup.
	_check(int(_manager.placed.size() == 0 and not FileAccess.file_exists(save_path)), "navigation and card inspection do not save or alter world state")  # No side effects.
	_manager._clear_runtime_nodes()  # Remove overlay and world placement layer.
	_manager.queue_free()  # Release controller.
	_world.queue_free()  # Release generated world.
	await process_frame  # Finish deferred frees.
	print("[MENU TEST] checks=", _checks, " failures=", _failures)  # Report totals.
	quit(1 if _failures > 0 else 0)  # Non-zero exit on failure.
