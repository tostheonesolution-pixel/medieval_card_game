extends RefCounted  # Persistent placed person, food item, or unit record.
class_name PlacedEntity  # Global class name for non-building map card instances.

var uid: String  # Unique persistent identifier.
var entry_id: String  # MenuEntry id used to redraw the card.
var category: String  # people, food, or units.
var grid_x: int  # Top-left footprint column on the island grid.
var grid_y: int  # Top-left footprint row on the island grid.


# Restores one placed entity from saved JSON data.
func _init(data: Dictionary = {}) -> void:  # Create record from saved or newly placed values.
	uid = str(data.get("uid", ""))  # Read persistent id.
	entry_id = str(data.get("entry_id", ""))  # Read menu entry id.
	category = str(data.get("category", ""))  # Read entity category.
	grid_x = int(data.get("grid_x", 0))  # Read top-left grid column.
	grid_y = int(data.get("grid_y", 0))  # Read top-left grid row.


# Exports stable fields for the existing JSON save store.
func to_save_data() -> Dictionary:  # Serialize one placed entity.
	return {"uid": uid, "entry_id": entry_id, "category": category, "grid_x": grid_x, "grid_y": grid_y}  # Plain JSON-compatible dictionary.
