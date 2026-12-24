extends RefCounted  # Reusable data record for one placeable building type.
class_name BuildingDefinition  # Global class name for building catalog entries.

var id: String  # Stable identifier stored in saves and referenced by UI and placement.
var display_name: String  # Player-facing building name shown on cards and status messages.
var description: String  # Short flavour and purpose text shown on the building card.
var category: String  # One of the six construction menu categories.
var cost: Dictionary  # O(1) map from resource name to required construction amount.
var size: Vector2i  # Unrotated footprint width and height measured in map grid cells.
var unlock_level: int  # Settlement level required before the building card can be used.
var style: String  # Art style key selecting the top-down procedural building illustration.
var roof_color: Color  # Primary roof colour used by card art and placed buildings.
var wall_color: Color  # Primary wall, yard, or stone colour used by the art renderer.
var build_seconds: float  # Real-time seconds required to progress this building from 0 to 100 percent.
var workers_required: int  # Workers needed to operate this building.
var population_capacity: int  # Number of residents this building can house; zero for workplaces.


# Copies one catalog data dictionary into a strongly described reusable definition.
func _init(data: Dictionary) -> void:  # Build a definition from a plain data row.
	id = str(data.get("id", ""))  # Read the stable identifier.
	display_name = str(data.get("name", "Unnamed"))  # Read the display name.
	description = str(data.get("description", ""))  # Read the card description.
	category = str(data.get("category", ""))  # Read the menu category.
	cost = (data.get("cost", {}) as Dictionary).duplicate()  # Copy the resource cost so callers cannot mutate catalog data.
	size = Vector2i(data.get("size", Vector2i(2, 2)))  # Read the unrotated grid footprint.
	unlock_level = int(data.get("unlock_level", 1))  # Read the required settlement level.
	style = str(data.get("style", "cottage"))  # Read the procedural illustration style.
	roof_color = data.get("roof_color", Color("a85b43"))  # Read the roof accent colour.
	wall_color = data.get("wall_color", Color("c9b18d"))  # Read the wall or ground accent colour.
	build_seconds = maxf(0.5, float(data.get("build_seconds", 16.0)))  # Read construction duration independently from art and cost.
	workers_required = maxi(0, int(data.get("workers_required", 0)))  # Read staffing requirement metadata.
	population_capacity = maxi(0, int(data.get("population_capacity", 0)))  # Read housing capacity metadata.
