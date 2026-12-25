extends RefCounted  # Data-driven internal templates for rendered food, units and resource cards, separate from the HUD.
class_name MenuCatalog  # Global class name for non-building navigation card data.

var _by_menu: Dictionary = {}  # O(1) lookup from menu id to ordered MenuEntry array.
var _by_id: Dictionary = {}  # O(1) lookup from stable entry id to MenuEntry.
var _all: Array[MenuEntry] = []  # Ordered registry used by the unified all-card search index.


# Builds every non-building menu template from validated central database records.
func _init(database: CardDatabase = null) -> void:  # Populate purely from CardDatabase.
	if database == null:  # Safe empty fallback for direct construction.
		return  # No hardcoded fallback library.
	for record: Dictionary in database.get_all():  # Every validated central definition.
		if str(record.get("kind", "")) == "building":  # Buildings belong in BuildingCatalog.
			continue  # Do not duplicate building definitions here.
		_load_record(record)  # Convert all food, units, resources, animals and treasures.


# Converts one validated central record into a reusable non-building menu entry.
func _load_record(record: Dictionary) -> void:  # Data-driven conversion, no per-card branches.
	var kind: String = str(record["kind"])  # Validated kind.
	var menu_id: String = "people"  # Safe fallback menu bucket.
	if kind == "food":  # Food.
		menu_id = "food"  # Food templates.
	elif kind == "unit":  # Wandering military units.
		menu_id = "units"  # Internal unit menu bucket.
	elif kind == "resource":  # Resource cards.
		menu_id = "resources"  # Resource menu.
	elif kind == "animal":  # Future animal catalog cards.
		menu_id = "animals"  # Animal category bucket.
	elif kind == "treasure":  # Future treasure catalog cards.
		menu_id = "treasures"  # Treasure category bucket.
	var grid: Array = record.get("grid_size", [2, 2]) as Array  # Authored grid pair.
	var data: Dictionary = {"id": str(record["id"]), "menu": menu_id, "category": str(record["category"]), "name": str(record["name"]), "description": str(record.get("description", "")), "icon": str(record.get("icon", "grain")), "tint": Color(str(record.get("tint", "c7a35a"))), "action": str(record.get("action", "Inspect")), "quantity_key": str(record.get("quantity_key", "")), "quantity_label": str(record.get("quantity_label", "")), "status_text": str(record.get("status_text", "")), "detail": str(record.get("detail", "")), "placeable": int(record.get("placeable", 0)), "cost": record.get("cost", {}) as Dictionary, "grid_size": Vector2i(int(grid[0]), int(grid[1])), "tooltip_data": record.get("tooltip_data", {}) as Dictionary}  # Normalize central schema to MenuEntry schema.
	if _by_id.has(str(data["id"])):  # Duplicate runtime guard.
		return  # Keep first registered entry.
	_by_id[str(data["id"])] = MenuEntry.new(data)  # Reuse existing MenuEntry model.
	_all.append(_by_id[str(data["id"])] as MenuEntry)  # Ordered searchable registry.
	if not _by_menu.has(menu_id):  # Create menu bucket.
		_by_menu[menu_id] = []  # Ordered bucket.
	(_by_menu[menu_id] as Array).append(_by_id[str(data["id"])] as MenuEntry)  # Insert.


# Registers one data row under its owning menu and stable identifier.
func _add(id: String, menu: String, display_name: String, description: String, icon: String, tint: Color, action: String, quantity_key: String, quantity_label: String, status_text: String, detail: String, placeable: int = 0, cost: Dictionary = {}, tooltip_data: Dictionary = {}) -> void:  # Create and index one menu entry.
	if _by_id.has(id):  # Prevent duplicate runtime card registration.
		return  # Keep first definition.
	var entry: MenuEntry = MenuEntry.new({"id": id, "menu": menu, "category": CardCategory.from_menu(menu), "name": display_name, "description": description, "icon": icon, "tint": tint, "action": action, "quantity_key": quantity_key, "quantity_label": quantity_label, "status_text": status_text, "detail": detail, "placeable": placeable, "cost": cost, "grid_size": Vector2i(2, 2), "tooltip_data": tooltip_data})  # Build reusable record with unified card category and optional tooltip metadata.
	_by_id[id] = entry  # Index for O(1) lookup.
	_all.append(entry)  # Register every current and future entry for unified card search.
	if not _by_menu.has(menu):  # Create each menu bucket once.
		_by_menu[menu] = []  # Store ordered entries as a plain array.
	(_by_menu[menu] as Array).append(entry)  # Preserve authored card order.


# Returns ordered entries for one non-building menu.
func get_for_menu(menu: String) -> Array[MenuEntry]:  # Typed category slice for HUD layout.
	var result: Array[MenuEntry] = []  # Fresh typed result buffer.
	if not _by_menu.has(menu):  # Unknown menus are simply empty.
		return result  # Return empty typed list.
	for item: Variant in _by_menu[menu]:  # Copy stored records into typed array.
		result.append(item as MenuEntry)  # Preserve order.
	return result  # Return entries for display.


# Returns one entry by stable id or null for unknown ids.
func get_by_id(id: String) -> MenuEntry:  # O(1) lookup for selection feedback.
	return _by_id.get(id, null) as MenuEntry  # Return stored pointer or null safely.


# Returns every menu-backed card template in authored registration order.
func get_all() -> Array[MenuEntry]:  # Unified source list for CardIndex; new _add calls are automatically included.
	return _all.duplicate()  # Return stable copy without exposing registry storage.
