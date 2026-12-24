extends SceneTree  # Regression for type-aware card tooltips on every card category and actual UI hover.

var _checks: int = 0  # Completed assertions.
var _failures: int = 0  # Failed assertions.
var _manager: ConstructionManager = null  # Real live systems and data sources.
var _hud: BuildingHud = null  # Actual UI hover renderer.
var _world: WorldRoot = null  # Existing full-screen map.


# Defers tests until SceneTree root exists.
func _init() -> void:  # SceneTree callback.
	call_deferred("_run_all")  # Start after initialization.


# Records one named integer expectation.
func _check(state: int, label: String) -> void:  # Count pass/fail without aborting.
	_checks += 1  # Count assertion.
	if state == 0:  # Zero marks failure.
		_failures += 1  # Count failure.
		print("[FAIL] ", label)  # Show failed expectation.


# Collects row labels from one tooltip content dictionary.
func _labels(content: Dictionary) -> Array[String]:  # Verify required fields.
	var labels: Array[String] = []  # Result.
	for row: Variant in content.get("rows", []) as Array:  # Walk labeled rows.
		labels.append(str((row as Dictionary)["label"]))  # Collect label.
	return labels  # Return labels.


# Reads one row value by label.
func _value(content: Dictionary, label: String) -> String:  # Verify actual displayed information.
	for row: Variant in content.get("rows", []) as Array:  # Walk labeled rows.
		if str((row as Dictionary)["label"]) == label:  # Matching field.
			return str((row as Dictionary)["value"])  # Return value.
	return ""  # Missing.


# Whether a tooltip row label exists.
func _has_label(content: Dictionary, label: String) -> int:  # Required-field assertion helper.
	return int(_labels(content).has(label))  # Integer one when present.


# Hovers one card in the actual search menu and paints a frame.
func _show_search_hover(query: String, category_id: String = CardCategory.ALL) -> Dictionary:  # Render real tooltip through HUD draw.
	_hud.search_query = query  # Name search.
	_hud.search_category = category_id  # Category filter.
	_hud.scroll_row = 0  # Start at first result row.
	var cards: Array = _hud._layout()["cards"] as Array  # Matching individual cards.
	if cards.is_empty():  # No result to hover.
		return {}  # Failure marker.
	_hud._mouse_pos = ((cards[0] as Dictionary)["rect"] as Rect2).get_center()  # Pointer over actual card.
	_hud.queue_redraw()  # Request real _draw.
	await process_frame  # Paint tooltip and publish diagnostics.
	return {"drawn": _hud._tooltip_content, "rect": _hud._tooltip_rect, "card": cards[0] as Dictionary}  # Observed UI tooltip.


# Verifies data rows for every card type and actual rendered UI panels.
func _run_all() -> void:  # Comprehensive tooltip coverage.
	var save_path: String = OS.get_environment("TEMP").path_join("medieval_card_tooltip_test_save.json")  # Isolated save.
	if FileAccess.file_exists(save_path):  # Clean prior artifact.
		DirAccess.remove_absolute(save_path)  # Remove only test save.
	_world = WorldRoot.new()  # Existing generated map.
	get_root().add_child(_world)  # Direct root.
	_manager = ConstructionManager.new()  # Real controller.
	_manager.auto_attach_state = 0  # Isolate script test.
	get_root().add_child(_manager)  # Enter tree.
	_manager.attach_to_world(_world, save_path)  # Install real HUD, catalog, bank and population.
	_hud = _manager._hud  # Actual interface.
	await process_frame  # Let layout settle.
	_hud.size = Vector2(3840.0, 2160.0)  # Explicit desktop-scale HUD.
	_manager.bank.resources = {"gold": 1000, "wood": 30, "stone": 50, "food": 95}  # Deterministic live quantities.
	_manager.bank.level = 3  # All definitions inspectable.
	_manager.population.advance(4.0)  # Generate first real human.
	var human: Person = _manager.population.get_people()[0]  # Real resident.
	_manager.assign_person_job(human.uid, "cook")  # Give an actual profession for tooltip.
	var building_ok: int = 1  # Verify every building definition.
	for definition: BuildingDefinition in _manager.catalog.get_all():  # Every catalog building.
		var content: Dictionary = CardTooltip.build({"definition": definition}, _manager)  # Pure shared tooltip builder.
		if content.get("kind", "") != "Building" or not _has_label(content, "Description") or not _has_label(content, "Construction cost") or not _has_label(content, "Workers required") or not _has_label(content, "Population capacity") or not _has_label(content, "Construction time") or _value(content, "Workers required") != str(definition.workers_required) or _value(content, "Construction time") != "%d seconds" % int(round(definition.build_seconds)):  # Required building fields.
			building_ok = 0  # Missing info.
	_check(int(building_ok == 1 and _manager.catalog.get_all().size() == 9), "every building tooltip includes description, construction cost, workers required, population capacity and construction time")  # Buildings all.
	var cottage_tip: Dictionary = CardTooltip.build({"definition": _manager.catalog.get_by_id("cottage")}, _manager)  # Specific housing values.
	_check(int(_value(cottage_tip, "Construction cost") == "55 gold, 35 wood, 10 stone" and _value(cottage_tip, "Workers required") == "0" and _value(cottage_tip, "Population capacity") == "6 residents" and _value(cottage_tip, "Construction time") == "16 seconds"), "cottage tooltip shows exact cost, staffing, six-resident capacity and sixteen-second build time")  # Building values.
	var human_tip: Dictionary = CardTooltip.build({"person": human}, _manager)  # Human data tooltip.
	var human_labels: Array[String] = _labels(human_tip)  # Required fields.
	_check(int(human_tip.get("kind", "") == "Human" and human_labels.has("Name") and human_labels.has("Age") and human_labels.has("Gender") and human_labels.has("Profession") and human_labels.has("Skills")), "human tooltip includes name, age, gender, profession and skills")  # Human fields.
	_check(int(_value(human_tip, "Name") == human.person_name and _value(human_tip, "Age") == "%d years" % human.age and _value(human_tip, "Gender") == human.gender and (human.gender == "Female" or human.gender == "Male") and _value(human_tip, "Profession") == JobCatalog.job_label("cook") and _value(human_tip, "Skills").contains(JobCatalog.skill_label(human.talent))), "human tooltip shows live identity, age, stored gender, assigned profession and strongest real skill values")  # Human values.
	var legacy_person: Person = Person.new({"name": "Edith Hartley", "age": 40})  # Old save row without gender.
	_check(int(legacy_person.gender == "Female" and Person.new({"name": "Aldric Ashford"}).gender == "Male" and legacy_person.to_save_data().has("gender")), "legacy residents infer stable gender and new saves persist it without losing fields")  # Gender persistence.
	var food_ok: int = 1  # Verify all food types.
	for entry: MenuEntry in _manager.menu_catalog.get_for_menu("food"):  # Three authored food cards.
		var food_tip: Dictionary = CardTooltip.build({"entry": entry}, _manager)  # Food tooltip data.
		if food_tip.get("kind", "") != "Food" or not _has_label(food_tip, "Food type") or not _has_label(food_tip, "Quantity") or not _has_label(food_tip, "Nutritional value") or not _value(food_tip, "Quantity").contains("95"):  # Required food fields.
			food_ok = 0  # Failure.
	_check(int(food_ok == 1 and _value(CardTooltip.build({"entry": _manager.menu_catalog.get_by_id("grain")}, _manager), "Food type") == "Grain" and _value(CardTooltip.build({"entry": _manager.menu_catalog.get_by_id("bread")}, _manager), "Nutritional value").begins_with("18")), "every food tooltip shows food type, live quantity and nutritional value")  # Food all.
	var resource_ok: int = 1  # Verify resource types.
	for entry: MenuEntry in _manager.menu_catalog.get_for_menu("resources"):  # Four resource cards.
		var resource_tip: Dictionary = CardTooltip.build({"entry": entry}, _manager)  # Resource tooltip.
		if resource_tip.get("kind", "") != "Resource" or not _has_label(resource_tip, "Resource type") or not _has_label(resource_tip, "Quantity") or not _has_label(resource_tip, "Usage") or not _value(resource_tip, "Quantity").contains(str(int(_manager.bank.resources[entry.quantity_key]))):  # Required resource fields and live amount.
			resource_ok = 0  # Failure.
	_check(int(resource_ok == 1 and _value(CardTooltip.build({"entry": _manager.menu_catalog.get_by_id("gold")}, _manager), "Quantity") == "1000 in treasury" and _value(CardTooltip.build({"entry": _manager.menu_catalog.get_by_id("stone")}, _manager), "Resource type") == "Masonry stone"), "every resource tooltip shows resource type, live quantity and usage")  # Resources all.
	var unit_ok: int = 1  # Verify all military units.
	for entry: MenuEntry in _manager.menu_catalog.get_for_menu("units"):  # Three random wandering units.
		var unit_tip: Dictionary = CardTooltip.build({"entry": entry}, _manager)  # Military tooltip.
		if unit_tip.get("kind", "") != "Military Unit" or not _has_label(unit_tip, "Unit type") or not _has_label(unit_tip, "Health") or not _has_label(unit_tip, "Damage") or not _has_label(unit_tip, "Abilities"):  # Required unit fields.
			unit_ok = 0  # Failure.
	_check(int(unit_ok == 1), "every military unit tooltip shows unit type, health, damage and abilities")  # Units all.
	var spearman_tip: Dictionary = CardTooltip.build({"entry": _manager.menu_catalog.get_by_id("spearman")}, _manager)  # Exact unit values.
	_check(int(_value(spearman_tip, "Unit type") == "Infantry" and _value(spearman_tip, "Health") == "120 HP" and _value(spearman_tip, "Damage") == "18 per attack" and _value(spearman_tip, "Abilities").contains("Shield Wall")), "infantry tooltip displays authored hit points, damage and abilities")  # Unit values.
	_manager.menu_catalog._add("silver_fox", "animals", "Silver Fox", "A clever silver-coated fox.", "grain", Color("b8c2ca"), "Inspect", "", "", "Animal", "Future animal.", 0, {}, {"species": "Red fox", "age": "3 years", "info": "Forages at dusk and improves morale."})  # Future animal card with metadata.
	var animal_tip: Dictionary = CardTooltip.build({"entry": _manager.menu_catalog.get_by_id("silver_fox")}, _manager)  # Animal builder automatically handles added card.
	_check(int(animal_tip.get("kind", "") == "Animal" and _value(animal_tip, "Name") == "Silver Fox" and _value(animal_tip, "Species") == "Red fox" and _value(animal_tip, "Age") == "3 years" and _value(animal_tip, "Useful information").contains("Forages")), "animal tooltip shows name, species, age and useful information, including future added animals")  # Animal.
	_manager.menu_catalog._add("sun_crown", "treasures", "Sun Crown", "A gilded ceremonial crown.", "gold", Color("e2b64f"), "Inspect", "", "", "Treasure", "Ancient treasure.", 0, {})  # Future treasure fallback.
	var treasure_tip: Dictionary = CardTooltip.build({"entry": _manager.menu_catalog.get_by_id("sun_crown")}, _manager)  # Generic fallback.
	_check(int(treasure_tip.get("kind", "") == "Card" and _has_label(treasure_tip, "Description") and _has_label(treasure_tip, "Details")), "future treasure cards receive a safe description/details tooltip automatically")  # Future.
	# Actual UI hover painting in existing drawers.
	_hud.toggle_menu("buildings")  # Buildings-only menu.
	var building_cards: Array = _hud._layout()["cards"] as Array  # Visible building cards.
	_hud._mouse_pos = ((building_cards[0] as Dictionary)["rect"] as Rect2).get_center()  # Hover first building card.
	_hud.queue_redraw()  # Paint hover card and tooltip.
	await process_frame  # Actual _draw executes.
	var building_rect: Rect2 = _hud._tooltip_rect  # Last painted panel.
	_check(int(_hud._tooltip_content.get("kind", "") == "Building" and building_rect.size.x > 0.0 and building_rect.size.y > 0.0 and building_rect.position.x >= 0.0 and building_rect.position.y >= 0.0 and building_rect.end.x <= _hud.size.x and building_rect.end.y <= _hud.size.y and not building_rect.intersects((building_cards[0] as Dictionary)["rect"] as Rect2)), "actual UI paints a small Building tooltip inside the screen without covering the hovered menu card")  # UI building.
	_hud.toggle_menu("search")  # Unified all-card menu.
	var human_show: Dictionary = await _show_search_hover(human.person_name)  # Actual hover painting.
	_check(int((human_show["drawn"] as Dictionary).get("kind", "") == "Human" and ((human_show["rect"] as Rect2).size.x > 0.0) and _hud.size.x >= (human_show["rect"] as Rect2).end.x and _hud.size.y >= (human_show["rect"] as Rect2).end.y), "hovering a real human card paints Human tooltip details inside the screen")  # UI human.
	var food_show: Dictionary = await _show_search_hover("Fresh Bread", CardCategory.FOOD)  # Food result.
	_check(int((food_show["drawn"] as Dictionary).get("kind", "") == "Food" and _value(food_show["drawn"] as Dictionary, "Food type") == "Bread"), "hovering a Food card paints food type, quantity and nutrition tooltip")  # UI food.
	var resource_show: Dictionary = await _show_search_hover("Quarried Stone", CardCategory.RESOURCES)  # Resource result.
	_check(int((resource_show["drawn"] as Dictionary).get("kind", "") == "Resource" and _value(resource_show["drawn"] as Dictionary, "Resource type") == "Masonry stone"), "hovering a Resource card paints resource type, quantity and usage tooltip")  # UI resource.
	var unit_show: Dictionary = await _show_search_hover("Militia Spearman", CardCategory.PEOPLE)  # Military wandering unit card.
	_check(int((unit_show["drawn"] as Dictionary).get("kind", "") == "Military Unit" and _value(unit_show["drawn"] as Dictionary, "Health") == "120 HP"), "hovering a military unit card paints unit type, health, damage and abilities tooltip")  # UI unit.
	var animal_show: Dictionary = await _show_search_hover("Silver Fox", CardCategory.ANIMALS)  # Future animal result.
	_check(int((animal_show["drawn"] as Dictionary).get("kind", "") == "Animal" and _value(animal_show["drawn"] as Dictionary, "Species") == "Red fox"), "hovering an animal card paints species, age and useful information tooltip")  # UI animal.
	_check(int(_hud._tooltip_rect.size.x > 0.0 and _hud._tooltip_rect.end.x <= _hud.size.x and _hud._tooltip_rect.end.y <= _hud.size.y), "tooltip layout stays contained on screen beside the existing hover preview")  # UI containment.
	_hud.close_menu()  # Return to independent world map.
	_hud.set_process(0)  # Keep deterministic world-hover test records while awaiting draw; real gameplay supplies these from the pointer.
	_hud._world_hover = {"entry": _manager.menu_catalog.get_by_id("knight")}  # Real placed-unit hover record shape.
	_hud._world_hover_key = "entry:knight"  # Stable hover identity.
	_hud._mouse_pos = Vector2(1500.0, 900.0)  # Hover over map unit card.
	_hud.queue_redraw()  # Paint actual world-card hover preview and tooltip.
	await process_frame  # Allow draw.
	_check(int(_hud._tooltip_content.get("kind", "") == "Military Unit" and _value(_hud._tooltip_content, "Unit type") == "Heavy cavalry" and _hud._tooltip_rect.size.x > 0.0 and _hud._tooltip_rect.end.x <= _hud.size.x and _hud._tooltip_rect.end.y <= _hud.size.y), "hovering a placed military unit on the independent map paints its type, health, damage and abilities tooltip on screen")  # World unit.
	var building_plot: PlacedBuilding = PlacedBuilding.new({"uid": "tooltip_plot", "definition_id": "cottage", "grid_x": 64, "grid_y": 67, "rotation": 0, "construction_progress": 0.4, "construction_duration": 16.0})  # Placed building with live construction state.
	_hud._world_hover = {"definition": _manager.catalog.get_by_id("cottage"), "plot": building_plot}  # Real placed-building hover shape.
	_hud._world_hover_key = "building:cottage"  # Stable hover identity.
	_hud.queue_redraw()  # Paint world building hover.
	await process_frame  # Allow draw.
	_check(int(_hud._tooltip_content.get("kind", "") == "Building" and _value(_hud._tooltip_content, "Workers required") == "0" and _value(_hud._tooltip_content, "Population capacity") == "6 residents" and _value(_hud._tooltip_content, "Construction time") == "16 seconds" and _value(_hud._tooltip_content, "Status").contains("40%") and _hud._tooltip_rect.end.x <= _hud.size.x and _hud._tooltip_rect.end.y <= _hud.size.y), "hovering a placed building on the map shows its construction stats and live forty-percent progress inside the screen")  # World building.
	_hud._world_hover = {}  # Cleanup map hover.
	_hud._world_hover_key = ""  # Cleanup identity.
	_hud.set_process(1)  # Restore normal hover processing.
	_manager._clear_runtime_nodes()  # Release HUD/layers.
	_manager.queue_free()  # Release controller.
	_world.queue_free()  # Release map.
	await process_frame  # Complete deferred frees.
	if FileAccess.file_exists(save_path):  # Clean isolated save.
		DirAccess.remove_absolute(save_path)  # Remove artifact.
	print("[CARD TOOLTIP TEST] checks=", _checks, " failures=", _failures)  # Report totals.
	quit(1 if _failures > 0 else 0)  # Non-zero on failure.
