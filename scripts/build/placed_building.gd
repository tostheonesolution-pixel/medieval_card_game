extends RefCounted  # Persistent instance of one successfully constructed building.
class_name PlacedBuilding  # Global class name for placed building records.

var uid: String  # Unique persistent instance identifier.
var definition_id: String  # Catalog id of the building type.
var grid_x: int  # Top-left footprint column on the island grid.
var grid_y: int  # Top-left footprint row on the island grid.
var rotation: int  # Quarter turns clockwise from the authored orientation.
var construction_progress: float = 1.0  # Normalized construction progress; legacy saved buildings start completed.
var construction_duration: float = 0.0  # Total real-time seconds for a newly placed building to reach full progress.


# Restores a placed building from one saved JSON object.
func _init(data: Dictionary = {}) -> void:  # Create a record from saved or newly placed data.
	uid = str(data.get("uid", ""))  # Read the persistent id.
	definition_id = str(data.get("definition_id", ""))  # Read the catalog id.
	grid_x = int(data.get("grid_x", 0))  # Read the top-left grid column.
	grid_y = int(data.get("grid_y", 0))  # Read the top-left grid row.
	rotation = posmod(int(data.get("rotation", 0)), 4)  # Normalize rotation into four legal quarter turns.
	construction_progress = clampf(float(data.get("construction_progress", 1.0)), 0.0, 1.0)  # Old saves without progress are already completed buildings.
	construction_duration = maxf(0.5, float(data.get("construction_duration", 0.0))) if construction_progress < 1.0 else maxf(0.0, float(data.get("construction_duration", 0.0)))  # Restore valid duration for active sites.


# Serializes the instance to the stable on-disk JSON shape.
func to_save_data() -> Dictionary:  # Export persistent placement fields.
	return {"uid": uid, "definition_id": definition_id, "grid_x": grid_x, "grid_y": grid_y, "rotation": rotation, "construction_progress": construction_progress, "construction_duration": construction_duration}  # Persist progress and duration alongside placement.
