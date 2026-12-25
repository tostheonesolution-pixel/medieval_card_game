extends RefCounted  # Data-driven registry of every building type available for construction.
class_name BuildingCatalog  # Global class name for the building definition catalog.

const CATEGORIES: Array[String] = ["Residential", "Agriculture", "Production", "Commerce", "Services", "Military"]  # Ordered menu category tabs.
const GRID_SIZE: float = 32.0  # World units per placement cell shared by every footprint.

var _by_id: Dictionary = {}  # O(1) lookup from building id to BuildingDefinition.
var _all: Array[BuildingDefinition] = []  # Ordered definitions for category browsing and expansion.


# Builds the building catalog from validated central database records.
func _init(database: CardDatabase = null) -> void:  # Populate purely from CardDatabase.
	if database == null:  # Safe empty fallback for direct construction.
		return  # No hardcoded fallback library.
	for record: Dictionary in database.get_by_kind("building"):  # Every validated building definition.
		_load_record(record)  # Convert central schema record into reusable definition.


# Converts one validated central card record into a building definition.
func _load_record(record: Dictionary) -> void:  # No gameplay data is hardcoded in the loader.
	var grid: Array = record.get("grid_size", [2, 2]) as Array  # Validated footprint pair.
	var footprint: Vector2i = Vector2i(int(grid[0]), int(grid[1]))  # Typed footprint.
	_add(str(record["id"]), str(record["name"]), str(record["subcategory"]), str(record["description"]), record.get("cost", {}) as Dictionary, footprint, int(record.get("unlock_level", 1)), str(record.get("style", "cottage")), Color(str(record.get("roof_color", "b8583c"))), Color(str(record.get("wall_color", "d2b48c"))), float(record.get("build_seconds", 16.0)), int(record.get("workers_required", 0)), int(record.get("population_capacity", 0)))  # Create definition from central record.


# Registers one readable catalog row as a reusable definition.
func _add(id: String, display_name: String, category: String, description: String, cost: Dictionary, size: Vector2i, unlock_level: int, style: String, roof: Color, wall: Color, build_seconds: float, workers_required: int = 0, population_capacity: int = 0) -> void:  # Create and index one building definition.
	if _by_id.has(id):  # Prevent duplicate runtime/database registration.
		return  # Keep first definition.
	var definition: BuildingDefinition = BuildingDefinition.new({"id": id, "name": display_name, "category": category, "description": description, "cost": cost, "size": size, "unlock_level": unlock_level, "style": style, "roof_color": roof, "wall_color": wall, "build_seconds": build_seconds, "workers_required": workers_required, "population_capacity": population_capacity})  # Build the reusable object.
	_by_id[id] = definition  # Index for O(1) lookup by id.
	_all.append(definition)  # Preserve catalog order for browsing.


# Returns a definition by its stable id, or null when the id is unknown.
func get_by_id(id: String) -> BuildingDefinition:  # O(1) definition lookup.
	return _by_id.get(id, null) as BuildingDefinition  # Return the stored pointer or null safely.


# Returns every definition belonging to one menu category in catalog order.
func get_for_category(category: String) -> Array[BuildingDefinition]:  # Filter the registry for one tab.
	var result: Array[BuildingDefinition] = []  # Temporary category list rebuilt from authoritative data.
	for definition: BuildingDefinition in _all:  # Visit each catalog entry once.
		if definition.category == category:  # Keep only entries in the requested category.
			result.append(definition)  # Preserve catalog order.
	return result  # Return the ordered category slice.


# Returns the number of definitions in the starter catalog.
func count() -> int:  # Expose catalog size for diagnostics and tests.
	return _all.size()  # Count all registered definitions.


# Returns every building definition in catalog order for the unified Build Menu.
func get_all() -> Array[BuildingDefinition]:  # Non-mutating ordered copy of the full construction library.
	var result: Array[BuildingDefinition] = []  # Fresh typed result buffer.
	for definition: BuildingDefinition in _all:  # Preserve authored catalog order.
		result.append(definition)  # Append reusable definition pointer.
	return result  # Return caller-safe ordered list.
