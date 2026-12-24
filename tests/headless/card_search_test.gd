extends SceneTree  # End-to-end regression for unified all-card search, category filters, future cards and layout.

var _checks: int = 0  # Completed assertions.
var _failures: int = 0  # Failed assertions.
var _world: WorldRoot = null  # Independent full-screen map.
var _manager: ConstructionManager = null  # Real live game systems.
var _hud: BuildingHud = null  # Actual drawer interface.


# Defers tests until SceneTree root exists.
func _init() -> void:  # SceneTree callback.
	call_deferred("_run_all")  # Start after initialization.


# Records one named integer expectation.
func _check(state: int, label: String) -> void:  # Count pass/fail without aborting.
	_checks += 1  # Count assertion.
	if state == 0:  # Zero marks failure.
		_failures += 1  # Count failure.
		print("[FAIL] ", label)  # Print exact failed expectation.


# Whether an inner rectangle is contained on screen.
func _inside(inner: Rect2, outer: Rect2) -> int:  # Tolerance-aware containment.
	return int(inner.position.x >= outer.position.x - 0.01 and inner.position.y >= outer.position.y - 0.01 and inner.end.x <= outer.end.x + 0.01 and inner.end.y <= outer.end.y + 0.01)  # Compare all edges.


# Builds one real pressed keyboard event.
func _key(code: Key) -> InputEventKey:  # Navigation/control key helper.
	var event: InputEventKey = InputEventKey.new()  # Allocate event.
	event.keycode = code  # Set logical key.
	event.pressed = 1 == 1  # Pressed.
	return event  # Return event.


# Types literal text through the real search input path using Unicode key events.
func _type(text: String) -> void:  # Drives actual search bar typing.
	for index: int in range(text.length()):  # One event per character.
		var event: InputEventKey = InputEventKey.new()  # Allocate key event.
		event.unicode = text.unicode_at(index)  # Printable character.
		event.pressed = 1 == 1  # Pressed.
		_hud._input(event)  # Forward to actual HUD input.


# Sends a real HUD-space mouse click.
func _click(position: Vector2) -> void:  # Uses actual hit testing.
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()  # Hover first.
	motion.position = position  # Match click point.
	_hud._input(motion)  # Update hover.
	for step: int in range(2):  # Press and release.
		var button: InputEventMouseButton = InputEventMouseButton.new()  # Allocate event.
		button.position = position  # Same point.
		button.button_index = MOUSE_BUTTON_LEFT  # Left button.
		button.pressed = step == 0  # First press then release.
		_hud._input(button)  # Forward to actual HUD.


# Clicks a category chip by stable id and returns fresh layout.
func _pick_category(category_id: String) -> Dictionary:  # Real category chip switching.
	for item: Variant in _hud._layout()["filters"] as Array:  # Walk current chip geometry.
		var chip: Dictionary = item as Dictionary  # Chip record.
		if str(chip["id"]) == category_id:  # Matching category.
			_click((chip["rect"] as Rect2).get_center())  # Click existing chip in shared drawer.
			break  # Found.
	return _hud._layout()  # Resulting layout updates synchronously.


# Returns normalized records backing currently visible cards.
func _visible_records(layout: Dictionary) -> Array[Dictionary]:  # Inspect search results in the real UI.
	var records: Array[Dictionary] = []  # Result list.
	for item: Variant in layout["cards"] as Array:  # Visible layouts only.
		var card: Dictionary = item as Dictionary  # Layout card record.
		if card.has("search_card"):  # Unified search result wrapper.
			records.append(card["search_card"] as Dictionary)  # Normalized card metadata.
	return records  # Visible records.


# Returns unique category ids in an arbitrary card record list.
func _categories_of(records: Array[Dictionary]) -> Dictionary:  # Summarize category coverage.
	var seen: Dictionary = {}  # Ordered uniqueness map.
	for record: Dictionary in records:  # Walk cards.
		seen[str(record["category"])] = 1  # Mark category.
	return seen  # Distinct category ids.


# Returns a named category count from the single index.
func _count(category_id: String) -> int:  # Count exact category matches.
	return _manager.card_index.search("", category_id).size()  # One query pipeline.


# Verifies category taxonomy, all sources, live search, combined filters, empty results and future cards.
func _run_all() -> void:  # Full unified search verification.
	var save_path: String = OS.get_environment("TEMP").path_join("medieval_card_search_test_save.json")  # Isolated save.
	if FileAccess.file_exists(save_path):  # Clean previous test artifact.
		DirAccess.remove_absolute(save_path)  # Remove only isolated test save.
	_world = WorldRoot.new()  # Existing full-screen map.
	get_root().add_child(_world)  # Direct world root, never placed in a card.
	_manager = ConstructionManager.new()  # Real game controller.
	_manager.auto_attach_state = 0  # Script-test isolation.
	get_root().add_child(_manager)  # Enter tree.
	_manager.attach_to_world(_world, save_path)  # Attach real catalogs, HUD and save store.
	_hud = _manager._hud  # Inspect actual interface.
	await process_frame  # Let full-rect Control settle.
	_hud.size = Vector2(3840.0, 2160.0)  # Deterministic full-HD-scale layout.
	var labels: Array[String] = []  # Ordered filter captions.
	for item: Dictionary in CardCategory.FILTERS:  # Verify exact taxonomy.
		labels.append(str(item["label"]))  # Collect caption.
	_check(int(labels == ["All", "Buildings", "People", "Animals", "Food", "Treasures", "Resources"]), "search exposes All, Buildings, People, Animals, Food, Treasures, and Resources in order")  # Required categories.
	var initial_cards: Array[Dictionary] = _manager.card_index.collect_all()  # Every individual card definition/person/source at fresh start.
	_check(int(initial_cards.size() == 19 and _count(CardCategory.BUILDINGS) == 9 and _count(CardCategory.PEOPLE) == 3 and _count(CardCategory.FOOD) == 3 and _count(CardCategory.RESOURCES) == 4 and _count(CardCategory.ANIMALS) == 0 and _count(CardCategory.TREASURES) == 0), "fresh index covers all 9 buildings, 3 food, 3 wandering person cards, 4 resources, and empty future categories")  # Full source coverage.
	var unique_uids: Dictionary = {}  # Check every card identity.
	var schema_valid: int = 1  # Validate one normalized record schema.
	var valid_kinds: Dictionary = {"building": 1, "person": 1, "entry": 1}  # Only individual game items are indexed.
	var valid_categories: Dictionary = {}  # Exclude All as stored category.
	for filter_item: Dictionary in CardCategory.FILTERS:  # Real category ids.
		valid_categories[str(filter_item["id"])] = 1  # Mark.
	for record: Dictionary in initial_cards:  # Check all records.
		unique_uids[str(record["uid"])] = 1  # Deduplicate.
		if not valid_kinds.has(str(record["kind"])) or not valid_categories.has(str(record["category"])) or str(record["category"]) == CardCategory.ALL or str(record["name"]).is_empty() or str(record["description"]).is_empty():  # Schema guard.
			schema_valid = 0  # Invalid record.
		if str(record["uid"]).begins_with("world:") or str(record["uid"]).begins_with("map:") or str(record["name"]).to_lower() == "map":  # Reject map/panel/menu pseudo-items.
			schema_valid = 0  # Must only contain items.
	_check(int(unique_uids.size() == initial_cards.size() and schema_valid == 1), "every indexed record is one unique individual item with a real category, name and description; map/menu containers are excluded")  # Schema and uniqueness.
	var source_coverage: int = 1  # Check every source card is represented.
	for definition: BuildingDefinition in _manager.catalog.get_all():  # Building source.
		var found_building: Dictionary = _manager.card_index.search(definition.display_name, CardCategory.BUILDINGS)[0] if _manager.card_index.search(definition.display_name, CardCategory.BUILDINGS).size() > 0 else {}  # Find exact building card.
		if found_building.is_empty() or str(found_building.get("kind", "")) != "building" or (found_building.get("definition") as BuildingDefinition) != definition:  # Must map to same definition.
			source_coverage = 0  # Missing source.
	for entry: MenuEntry in _manager.menu_catalog.get_all():  # Food, unit and resource menu sources.
		var expected_category: String = CardCategory.from_menu(entry.menu_id)  # Expected category from owned type.
		var found_entry: Dictionary = {}  # Locate by id.
		for candidate: Dictionary in initial_cards:  # Index records.
			if str(candidate["uid"]) == "menu:" + entry.id:  # Stable identity.
				found_entry = candidate  # Found.
				break  # Done.
		if found_entry.is_empty() or str(found_entry["category"]) != expected_category or str(found_entry["category"]) != entry.card_category or (found_entry.get("entry") as MenuEntry) != entry:  # Category and source consistency.
			source_coverage = 0  # Failure.
	_check(int(source_coverage == 1), "all building and menu definitions belong to the correct unified category, including units as individual people cards")  # Automatic source classification.
	_check(int(CardCategory.from_menu("units") == CardCategory.PEOPLE and CardCategory.from_menu("animals") == CardCategory.ANIMALS and CardCategory.from_menu("treasures") == CardCategory.TREASURES and CardCategory.from_menu("food") == CardCategory.FOOD and CardCategory.from_menu("resources") == CardCategory.RESOURCES), "future source entries classify by their card type into the shared taxonomy")  # Future classification.
	_manager.population.advance(4.0)  # First real resident arrives.
	var resident: Person = _manager.population.get_people()[0]  # Real generated person.
	var after_arrival: Array[Dictionary] = _manager.card_index.collect_all()  # Fresh read without rebuilding index.
	var found_person: Array[Dictionary] = _manager.card_index.search(resident.person_name, CardCategory.PEOPLE)  # Search by actual resident name.
	_check(int(after_arrival.size() == initial_cards.size() + 1 and found_person.size() == 1 and str(found_person[0]["uid"]) == "person:" + resident.uid and (found_person[0].get("person") as Person) == resident), "newly arrived resident is automatically searchable by name under People without restart")  # Dynamic people.
	_hud._input(_key(KEY_C))  # Open unified search using its actual shortcut.
	_check(int(_hud.menu_open == 1 and _hud.active_menu == "search" and _hud.search_category == CardCategory.ALL and _hud.search_query.is_empty()), "C opens one shared search menu with All selected and an empty name query")  # Search menu open.
	var opened: Dictionary = _hud._layout()  # Search interface geometry.
	for item: Variant in opened["filters"] as Array:  # Every category chip must fit existing drawer.
		_check(_inside((item as Dictionary)["rect"] as Rect2, opened["panel"] as Rect2) == 1, "category chip stays inside existing right-side drawer")  # Layout containment.
	var all_matches: Array[Dictionary] = _manager.card_index.search("", CardCategory.ALL)  # Expected full All set.
	var all_view: Dictionary = _pick_category(CardCategory.ALL)  # Click All chip.
	var visible_all: Array[Dictionary] = _visible_records(all_view)  # Actual visible records.
	var visible_valid: int = int(visible_all.size() > 0)  # Non-empty results.
	for record: Dictionary in visible_all:  # Each visible card backed by real data and existing renderer.
		if not record.has("category") or record["category"] == CardCategory.ALL:  # Must have actual category.
			visible_valid = 0  # Invalid.
	_check(int(all_matches.size() == after_arrival.size() and visible_valid == 1 and (all_view["cards"] as Array).all(func(card): return card.has("search_card")) and (all_view["row_height"] as float) > 100.0), "All shows every matching card type through the existing card design and scrollable drawer")  # All filter.
	_type("stone")  # Real keyboard typing: includes shortcut letters s,t,o,n,e.
	_check(int(_hud.menu_open == 1 and _hud.active_menu == "search" and _hud.search_query == "stone" and _hud.search_category == CardCategory.ALL), "typing in search bar captures navigation letters without closing or switching the menu")  # Keyboard input.
	var stone_all: Array[Dictionary] = _manager.card_index.search("stone", CardCategory.ALL)  # Name matches across all categories.
	var stone_categories: Dictionary = _categories_of(stone_all)  # Cross-category coverage.
	_check(int(stone_all.size() >= 2 and stone_categories.has(CardCategory.BUILDINGS) and stone_categories.has(CardCategory.RESOURCES)), "one name search spans building and resource cards simultaneously")  # Cross-category search.
	var stone_building_view: Dictionary = _pick_category(CardCategory.BUILDINGS)  # Filter and query combined.
	var stone_building_visible: Array[Dictionary] = _visible_records(stone_building_view)  # Visible cards.
	_check(int(_hud.search_category == CardCategory.BUILDINGS and _hud.search_query == "stone" and stone_building_visible.size() == 1 and str(stone_building_visible[0]["name"]) == "Stonecutter" and str(stone_building_visible[0]["category"]) == CardCategory.BUILDINGS), "switching to Buildings immediately intersects the active name query and shows only Stonecutter")  # Combined filter building.
	var stone_resource_view: Dictionary = _pick_category(CardCategory.RESOURCES)  # Another category same query.
	var stone_resource_visible: Array[Dictionary] = _visible_records(stone_resource_view)  # Visible cards.
	_check(int(_hud.search_category == CardCategory.RESOURCES and stone_resource_visible.size() == 1 and str(stone_resource_visible[0]["name"]) == "Quarried Stone" and str(stone_resource_visible[0]["category"]) == CardCategory.RESOURCES), "switching to Resources instantly reuses the same query and shows only Quarried Stone")  # Combined filter resource.
	_hud._input(_key(KEY_DELETE))  # Clear query.
	_check(int(_hud.search_query.is_empty() and _visible_records(_hud._layout()).size() > 0), "Delete clears the search bar and instantly restores the active category")  # Clear query.
	_type("cottage")  # Resource category does not contain this building name.
	var empty_view: Dictionary = _hud._layout()  # Combined no-match layout.
	_check(int((empty_view["cards"] as Array).is_empty() and _hud._search_empty_message().contains("cottage") and _hud._search_empty_message().contains("Resources")), "category and name AND search reports a clear empty message containing both criteria")  # Combined empty.
	_pick_category(CardCategory.ALL)  # Same query across all categories.
	var cottage_all: Array[Dictionary] = _visible_records(_hud._layout())  # All matches.
	_check(int(cottage_all.size() == 1 and str(cottage_all[0]["name"]) == "Timber Cottage" and ( _hud._layout()["cards"] as Array)[0].has("definition")), "All exposes the matching building card immediately when active filter changes, with original building renderer data")  # All query.
	_hud._input(_key(KEY_DELETE))  # Reset query.
	var animals_empty: Dictionary = _pick_category(CardCategory.ANIMALS)  # Currently no animal cards.
	_check(int((animals_empty["cards"] as Array).is_empty() and _hud._search_empty_message() == "No cards in Animals yet."), "Animals category shows a clear no-cards message when none exist")  # Empty category.
	_manager.menu_catalog._add("silver_fox", "animals", "Silver Fox", "A future animal card ready for unified discovery.", "grain", Color("c7a35a"), "Inspect", "", "", "Wild animal", "Future animal card.", 0, {})  # Add a future animal only to the shared registry.
	var fox_matches: Array[Dictionary] = _manager.card_index.search("fox", CardCategory.ALL)  # Fresh automatic discovery.
	_check(int(fox_matches.size() == 1 and str(fox_matches[0]["name"]) == "Silver Fox" and str(fox_matches[0]["category"]) == CardCategory.ANIMALS), "future animal added to shared catalog is automatically indexed and searchable by name")  # Future animal search.
	_type("fox")  # Active Animals category empty state becomes matching card without reopening.
	var fox_view: Dictionary = _hud._layout()  # Fresh actual UI layout.
	var fox_visible: Array[Dictionary] = _visible_records(fox_view)  # Visible results.
	_check(int(_hud.search_category == CardCategory.ANIMALS and fox_visible.size() == 1 and str(fox_visible[0]["name"]) == "Silver Fox" and (fox_view["cards"][0] as Dictionary).has("entry")), "new animal appears automatically under its correct category using existing individual card renderer")  # Future animal view.
	_hud._input(_key(KEY_DELETE))  # Clear.
	var treasures_empty: Dictionary = _pick_category(CardCategory.TREASURES)  # No treasure cards yet.
	_check(int((treasures_empty["cards"] as Array).is_empty() and _hud._search_empty_message().contains("Treasures")), "Treasures category has its own clear empty state")  # Empty treasure category.
	_manager.menu_catalog._add("sun_crown", "treasures", "Sun Crown", "A future treasure card that joins the shared index.", "gold", Color("e2b64f"), "Inspect", "", "", "Royal treasure", "Future treasure card.", 0, {})  # Register future treasure.
	var treasure_view: Dictionary = _hud._layout()  # Same open category updates from live registry.
	var treasure_visible: Array[Dictionary] = _visible_records(treasure_view)  # Visible cards.
	_check(int(treasure_visible.size() == 1 and str(treasure_visible[0]["name"]) == "Sun Crown" and str(treasure_visible[0]["category"]) == CardCategory.TREASURES and _manager.card_index.search("crown", CardCategory.ALL).size() == 2), "future treasure joins Treasures and cross-category name search alongside Gold Crowns without any index rebuild")  # Future treasure.
	_hud._input(_key(KEY_ESCAPE))  # Close unified search.
	_hud._input(_key(KEY_B))  # Open Buildings-only menu as before.
	var building_menu: Dictionary = _hud._layout()  # Existing menu.
	_check(int(_hud.active_menu == "buildings" and (building_menu["filters"] as Array).is_empty() and building_menu["cards"].size() > 0 and (building_menu["cards"] as Array).all(func(card): return card.has("definition") and not card.has("search_card"))), "Buildings menu remains building-only and unchanged, with no search category controls leaked into it")  # Existing building menu.
	_check(int(_world.get_parent() == get_root() and _world is Node2D and _manager._layer.get_parent() == _world and _hud.get_parent() != _world), "map stays the full-screen independent world, never an indexed card or card-container")  # Map boundary.
	_manager._clear_runtime_nodes()  # Remove UI/layer.
	_manager.queue_free()  # Release controller.
	_world.queue_free()  # Release world.
	await process_frame  # Complete deferred frees.
	if FileAccess.file_exists(save_path):  # Remove test artifact.
		DirAccess.remove_absolute(save_path)  # Clean isolated save.
	print("[CARD SEARCH TEST] checks=", _checks, " failures=", _failures)  # Report totals.
	quit(1 if _failures > 0 else 0)  # Non-zero on failure.
