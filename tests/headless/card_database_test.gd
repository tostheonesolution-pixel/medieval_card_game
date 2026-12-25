extends SceneTree  # Regression for centralized loading, schema validation, duplicate protection, indexes and search.

var _checks: int = 0  # Completed assertions.
var _failures: int = 0  # Failed assertions.


# Runs synchronous database tests straight from the startup entry point.
func _init() -> void:  # SceneTree callback.
	call_deferred("_run_all")  # Defer until filesystem/global classes are ready.


# Records one named integer expectation.
func _check(state: int, label: String) -> void:  # Count pass/fail without aborting.
	_checks += 1  # Count assertion.
	if state == 0:  # Zero marks failure.
		_failures += 1  # Count failure.
		print("[FAIL] ", label)  # Show failed expectation.


# Collects ids in order for compact assertions.
func _ids(records: Array[Dictionary]) -> Array[String]:  # Registry/index inspection.
	var ids: Array[String] = []  # Result.
	for record: Dictionary in records:  # Authored order.
		ids.append(str(record["id"]))  # Collect id.
	return ids  # Return.


# Builds on-disk-style candidate JSON string for loader validation tests.
func _text(rows: Array) -> String:  # Database text fixture.
	return JSON.stringify({"version": 1, "cards": rows})  # Central database root shape.


# Builds one valid non-building fixture.
func _entry(card_id: String, name: String, category: String, subcategory: String, kind: String, icon: String = "gold") -> Dictionary:  # Valid flexible future card.
	return {"id": card_id, "name": name, "category": category, "subcategory": subcategory, "kind": kind, "description": "A validated future database card.", "icon": icon, "tint": "c7a35a", "action": "Inspect", "quantity_key": "", "quantity_label": "", "status_text": "Catalog card", "detail": "Loaded without changing the loader.", "placeable": 0, "cost": {}, "grid_size": [2, 2], "tooltip_data": {"species": "Future species", "usage": "Useful test information"}}  # Valid record.


# Exercises default database, taxonomy, schema/error handling and expandable new records.
func _run_all() -> void:  # No game world needed for loader unit tests.
	var database: CardDatabase = CardDatabase.new()  # Startup loader instance.
	var loaded: int = database.load_default()  # Exact startup entry point.
	_check(int(loaded == 19 and database.loaded_count == 19 and database.rejected_count == 0 and database.load_errors.is_empty()), "startup loads and validates all 19 migrated central card definitions without errors")  # Default load.
	var all_cards: Array[Dictionary] = database.get_all()  # Registered records.
	var unique: Dictionary = {}  # Duplicate identity check.
	for record: Dictionary in all_cards:  # Valid schema records.
		unique[str(record["id"])] = 1  # Track ids.
	_check(int(unique.size() == 19 and database.get_by_id("cottage").get("name", "") == "Timber Cottage" and database.get_by_id("spearman").get("category", "") == "people" and database.get_by_id("spearman").get("subcategory", "") == "Military Units"), "every static card is registered once under its unique id with validated category and subcategory")  # Registry uniqueness.
	_check(int(database.get_by_category(CardCategory.BUILDINGS).size() == 9 and database.get_by_category(CardCategory.PEOPLE).size() == 3 and database.get_by_category(CardCategory.FOOD).size() == 3 and database.get_by_category(CardCategory.RESOURCES).size() == 4 and database.get_by_category(CardCategory.ANIMALS).is_empty() and database.get_by_category(CardCategory.TREASURES).is_empty()), "category indexes contain exact expected static card totals")  # Category indexes.
	_check(int(database.get_subcategories(CardCategory.BUILDINGS) == ["Residential", "Agriculture", "Production", "Commerce", "Services", "Military"] and database.get_subcategories(CardCategory.FOOD) == ["Grain", "Baked Goods", "Dairy"] and database.get_subcategories(CardCategory.RESOURCES) == ["Currency", "Materials", "Provisions"] and database.get_subcategories(CardCategory.PEOPLE) == ["Military Units"]), "subcategory indexes organize every card into its authored building trade, food type, resource role or military role")  # Subcategory indexes.
	_check(int(_ids(database.get_by_subcategory(CardCategory.BUILDINGS, "Production")) == ["stonecutter", "siege_workshop"] and _ids(database.get_by_subcategory(CardCategory.RESOURCES, "Materials")) == ["wood", "stone"] and database.get_by_kind("building").size() == 9 and database.get_by_kind("unit").size() == 3), "category plus subcategory and kind queries return the correct unique definitions")  # Filtering.
	_check(int(database.search("stone", CardCategory.BUILDINGS).size() == 1 and database.get_by_id(database.search("stone", CardCategory.BUILDINGS)[0]["id"])["name"] == "Stonecutter" and database.search("stone", CardCategory.RESOURCES, "Materials").size() == 1 and database.search("quarried stone").size() == 1 and database.search("militia", CardCategory.PEOPLE, "Military Units").size() == 1), "database search spans categories and combines name, category and subcategory filters")  # Search.
	_check(int(database.search("stone").size() == 2 and database.search("STONE", CardCategory.ALL, "Currency").is_empty() and database.search("a", CardCategory.FOOD).size() == 3 and CardDatabase.matches_name("Fresh Bread", "bread fresh") == 1 and CardDatabase.matches_name("Fresh Bread", "gold") == 0), "name search is case-insensitive, word-order independent and respects combined filters")  # Search semantics.
	var schema_text: String = FileAccess.get_file_as_string(CardDatabase.SCHEMA_PATH)  # Actual Card Definition Schema.
	var rows: Array = []  # Candidate fixture rows.
	var fox: Dictionary = _entry("silver_fox", "Silver Fox", "animals", "Wild Canines", "animal", "grain")  # Future animal.
	fox["tooltip_data"] = {"species": "Red fox", "age": "3 years", "info": "Useful future metadata"}  # Future tooltip fields.
	rows.append(fox)  # Valid.
	rows.append(_entry("sun_crown", "Sun Crown", "treasures", "Regalia", "treasure"))  # Future treasure.
	rows.append(_entry("gold_ingot", "Gold Ingot", "resources", "Metals", "resource"))  # New resource card/subcategory.
	var missing_description: Dictionary = _entry("bad_missing", "Missing Description", "animals", "Birds", "animal")  # Invalid fixture.
	missing_description.erase("description")  # Violate required.
	rows.append(missing_description)  # Reject.
	rows.append(_entry("bad_category", "Bad Category", "clothes", "Hats", "treasure"))  # Category outside central enum.
	var bad_tint: Dictionary = _entry("bad_tint", "Bad Tint", "animals", "Birds", "animal")  # Invalid fixture.
	bad_tint["tint"] = "not-hex"  # Violate pattern.
	rows.append(bad_tint)  # Reject.
	var bad_grid: Dictionary = _entry("bad_grid", "Bad Grid", "animals", "Birds", "animal")  # Invalid fixture.
	bad_grid["grid_size"] = [1]  # Too short.
	rows.append(bad_grid)  # Reject.
	var unknown_property: Dictionary = _entry("bad_extra", "Unknown Property", "animals", "Birds", "animal")  # Invalid fixture.
	unknown_property["unexpected"] = "schema does not allow this"  # Additional properties are disallowed.
	rows.append(unknown_property)  # Reject.
	rows.append({"id": "bad_building", "name": "Bad Building", "category": "buildings", "subcategory": "Residential", "kind": "building", "description": "Missing gameplay fields", "cost": {}, "grid_size": [2, 2]})  # Schema types valid but semantic building fields missing.
	var duplicate: Dictionary = _entry("silver_fox", "Duplicate Fox", "animals", "Wild Canines", "animal", "grain")  # Same id later.
	rows.append(duplicate)  # Reject duplicate.
	rows.append("not-a-card-object")  # Malformed primitive.
	var future_db: CardDatabase = CardDatabase.new()  # Fresh loader.
	var future_count: int = future_db.load_from_text(_text(rows), schema_text)  # Validate entire mixed fixture.
	_check(int(future_count == 3 and future_db.loaded_count == 3 and future_db.rejected_count == 8 and not future_db.load_errors.is_empty()), "valid future animal, treasure and resource cards load while eight invalid/duplicate candidates are safely skipped and reported")  # Invalid safe skip.
	_check(int(future_db.get_by_id("silver_fox").get("name", "") == "Silver Fox" and future_db.get_by_id("duplicate_fox").is_empty() and future_db.get_by_id("bad_missing").is_empty() and future_db.get_by_id("bad_category").is_empty() and future_db.get_by_id("bad_tint").is_empty() and future_db.get_by_id("bad_grid").is_empty() and future_db.get_by_id("bad_extra").is_empty() and future_db.get_by_id("bad_building").is_empty()), "duplicate never overwrites first registration and missing, malformed or schema-invalid definitions never enter the registry")  # Rejection results.
	_check(int(future_db.search("fox").size() == 1 and future_db.search("fox").size() == 1 and _ids(future_db.get_by_category(CardCategory.ANIMALS)) == ["silver_fox"] and _ids(future_db.get_by_category(CardCategory.TREASURES)) == ["sun_crown"] and _ids(future_db.get_by_subcategory(CardCategory.RESOURCES, "Metals")) == ["gold_ingot"]), "new cards and brand-new subcategories are automatically classified, indexed and searchable with zero loader code changes")  # Expandability.
	var error_text: String = "\n".join(future_db.load_errors)  # Readable diagnostics.
	_check(int(error_text.contains("duplicate card id 'silver_fox'") and error_text.contains("missing required property 'description'") and error_text.contains("not an allowed value") and error_text.contains("building requires 'style'")), "loader diagnostics identify duplicate ids and concrete schema/semantic failure reasons")  # Diagnostics.
	var bad_json: CardDatabase = CardDatabase.new()  # Malformed JSON source.
	bad_json.load_from_text("not-json", schema_text)  # Safe failure.
	var missing_file: CardDatabase = CardDatabase.new()  # Missing file source.
	missing_file.load_from_files("res://data/cards/does_not_exist.json", CardDatabase.SCHEMA_PATH)  # Safe failure.
	var missing_schema: CardDatabase = CardDatabase.new()  # Missing schema source.
	missing_schema.load_from_files(CardDatabase.DATABASE_PATH, "res://data/cards/no_schema.json")  # Safe failure.
	var no_cards_array: CardDatabase = CardDatabase.new()  # Malformed root source.
	no_cards_array.load_from_text("{\"version\":1}", schema_text)  # Safe failure.
	_check(int(bad_json.loaded_count == 0 and missing_file.loaded_count == 0 and missing_schema.loaded_count == 0 and no_cards_array.loaded_count == 0 and not bad_json.load_errors.is_empty() and not missing_file.load_errors.is_empty() and not missing_schema.load_errors.is_empty() and not no_cards_array.load_errors.is_empty()), "malformed JSON, missing files, missing schema and missing cards array all return an empty safe registry with readable errors")  # Safe failures.
	var building_catalog: BuildingCatalog = BuildingCatalog.new(database)  # Catalog constructed purely from central records.
	var menu_catalog: MenuCatalog = MenuCatalog.new(database)  # Menu templates constructed purely from central records.
	_check(int(building_catalog.count() == 9 and building_catalog.get_by_id("cottage").population_capacity == 6 and building_catalog.get_by_id("healer").workers_required == 2 and menu_catalog.get_for_menu("food").size() == 3 and menu_catalog.get_for_menu("units").size() == 3 and menu_catalog.get_for_menu("resources").size() == 4), "existing gameplay catalogs now derive all 19 static definitions from the validated central database")  # Catalogs migrated.
	building_catalog._add("cottage", "Duplicate Cottage", "Residential", "Duplicate", {}, Vector2i(2, 2), 1, "cottage", Color("b8583c"), Color("d2b48c"), 16.0)  # Attempt direct duplicate.
	menu_catalog._add("grain", "food", "Duplicate Grain", "Duplicate", "grain", Color("d8b458"), "Stored", "", "", "Provisions", "Duplicate", 0, {})  # Attempt direct duplicate.
	_check(int(building_catalog.count() == 9 and building_catalog.get_by_id("cottage").display_name == "Timber Cottage" and menu_catalog.get_for_menu("food").size() == 3 and menu_catalog.get_by_id("grain").display_name == "Golden Grain" and menu_catalog.get_all().size() == 10), "catalog guards also block duplicate runtime registration and keep first definitions intact")  # Runtime duplicate.
	var titles: Array[String] = []  # Card definitions retain exact existing names/metadata.
	for record: Dictionary in all_cards:  # All records loaded.
		titles.append(str(record["name"]))  # Collect names.
	_check(int(titles.has("Timber Cottage") and titles.has("Militia Spearman") and titles.has("Gold Crowns") and titles.has("Fresh Bread") and database.get_by_id("gold").get("tooltip_data", {}).get("resource_type", "") == "Currency" and database.get_by_id("spearman").get("tooltip_data", {}).get("health", 0) == 120), "migrated database preserves gameplay names, tooltip metadata and statistics")  # Migration fidelity.
	print("[CARD DATABASE TEST] checks=", _checks, " failures=", _failures)  # Report totals.
	quit(1 if _failures > 0 else 0)  # Exit status.
