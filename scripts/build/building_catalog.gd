extends RefCounted  # Data-driven registry of every building type available for construction.
class_name BuildingCatalog  # Global class name for the building definition catalog.

const CATEGORIES: Array[String] = ["Residential", "Agriculture", "Production", "Commerce", "Services", "Military"]  # Ordered menu category tabs.
const GRID_SIZE: float = 32.0  # World units per placement cell shared by every footprint.

var _by_id: Dictionary = {}  # O(1) lookup from building id to BuildingDefinition.
var _all: Array[BuildingDefinition] = []  # Ordered definitions for category browsing and expansion.


# Builds the initial test library while keeping all building data outside the UI.
func _init() -> void:  # Populate the small starter set for the complete construction system.
	_add("cottage", "Timber Cottage", "Residential", "A cozy timber home for a growing medieval family.", {"gold": 55, "wood": 35, "stone": 10}, Vector2i(2, 2), 1, "cottage", Color("b8583c"), Color("d2b48c"), 16.0, 0, 6)  # Starter Residential building.
	_add("manor", "Lord's Manor", "Residential", "A grand estate that raises the prestige of the realm.", {"gold": 160, "wood": 80, "stone": 60}, Vector2i(3, 3), 2, "manor", Color("426b8f"), Color("c7b299"), 38.0, 0, 14)  # Locked Residential expansion example.
	_add("farm", "Wheat Farm", "Agriculture", "Golden fields and a barn supplying the city with grain.", {"gold": 45, "wood": 25, "food": 10}, Vector2i(3, 2), 1, "farm", Color("c79a43"), Color("8b5e3c"), 18.0, 3, 0)  # Starter Agriculture building.
	_add("stonecutter", "Stonecutter", "Production", "A mason's workshop cutting quarry stone for construction.", {"gold": 60, "wood": 30, "stone": 15}, Vector2i(2, 2), 1, "stonecutter", Color("735f52"), Color("99958c"), 20.0, 2, 0)  # Starter Production building.
	_add("siege_workshop", "Siege Workshop", "Production", "Master engineers build engines of war for the realm.", {"gold": 220, "wood": 120, "stone": 90}, Vector2i(3, 3), 3, "siege", Color("5f4d3c"), Color("8b6b4a"), 42.0, 4, 0)  # Locked Production expansion example.
	_add("market", "Market Stall", "Commerce", "Bustling stalls where farmers and craftsmen trade their wares.", {"gold": 75, "wood": 40, "stone": 15}, Vector2i(3, 2), 1, "market", Color("b34a42"), Color("e0c699"), 22.0, 3, 0)  # Starter Commerce building.
	_add("healer", "Healer's Hut", "Services", "Herbalists tend the sick and keep the townsfolk healthy.", {"gold": 70, "wood": 30, "stone": 20, "food": 15}, Vector2i(2, 2), 1, "healer", Color("4b8b63"), Color("d9cfb3"), 24.0, 2, 0)  # Starter Services building.
	_add("watchtower", "Watchtower", "Military", "A stout stone tower guarding the roads and borders.", {"gold": 90, "wood": 20, "stone": 55}, Vector2i(2, 2), 1, "watchtower", Color("55606b"), Color("9a9da1"), 28.0, 2, 0)  # Starter Military building.
	_add("barracks", "Royal Barracks", "Military", "A fortified garrison for soldiers protecting the kingdom.", {"gold": 200, "wood": 100, "stone": 100, "food": 20}, Vector2i(3, 3), 3, "barracks", Color("8f3f3f"), Color("a79a86"), 40.0, 5, 0)  # Locked Military expansion example.


# Registers one readable catalog row as a reusable definition.
func _add(id: String, display_name: String, category: String, description: String, cost: Dictionary, size: Vector2i, unlock_level: int, style: String, roof: Color, wall: Color, build_seconds: float, workers_required: int = 0, population_capacity: int = 0) -> void:  # Create and index one building definition.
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
