extends RefCounted  # Shared card taxonomy used by every card source and the single search/filter pipeline.
class_name CardCategory  # Global category identifiers and ordered filter definitions.

const ALL: String = "all"  # Include every category in one search result.
const BUILDINGS: String = "buildings"  # Individual placed building card definitions.
const PEOPLE: String = "people"  # Residents and individual wandering unit cards.
const ANIMALS: String = "animals"  # Future animal cards automatically join this category.
const FOOD: String = "food"  # Individual food cards.
const TREASURES: String = "treasures"  # Future treasure cards automatically join this category.
const RESOURCES: String = "resources"  # Per-resource tracking cards.
const FILTERS: Array[Dictionary] = [{"id": ALL, "label": "All"}, {"id": BUILDINGS, "label": "Buildings"}, {"id": PEOPLE, "label": "People"}, {"id": ANIMALS, "label": "Animals"}, {"id": FOOD, "label": "Food"}, {"id": TREASURES, "label": "Treasures"}, {"id": RESOURCES, "label": "Resources"}]  # Exact category order shown in the single search menu.


# Normalizes source menu identifiers into the shared card category vocabulary.
static func from_menu(menu_id: String) -> String:  # Future menu entries are classified from their owning card type.
	var key: String = menu_id.strip_edges().to_lower()  # Case-insensitive source identifier.
	if key == "building" or key == "buildings":  # Building source alias.
		return BUILDINGS  # Building cards.
	if key == "person" or key == "people" or key == "unit" or key == "units":  # Unit cards depict individual people.
		return PEOPLE  # People category includes residents and wandering units.
	if key == "animal" or key == "animals":  # Animal source alias.
		return ANIMALS  # Animal cards.
	if key == "food":  # Food source alias.
		return FOOD  # Food cards.
	if key == "treasure" or key == "treasures":  # Treasure source alias.
		return TREASURES  # Treasure cards.
	if key == "resource" or key == "resources":  # Resource source alias.
		return RESOURCES  # Resource cards.
	return RESOURCES  # Safe legacy default for unknown pre-existing entries; new cards must supply a real category.


# Returns the selected category id, falling back to All for invalid external input.
static func normalize_filter(category_id: String) -> String:  # Filter ids are validated against the single category list.
	for item: Dictionary in FILTERS:  # Every supported filter.
		if str(item["id"]) == category_id:  # Exact stable category id.
			return category_id  # Valid filter.
	return ALL  # Unknown filters gracefully show everything.


# Returns a player-facing label for a category id.
static func label_for(category_id: String) -> String:  # Used by clear empty-state feedback.
	for item: Dictionary in FILTERS:  # Resolve from the same shared list.
		if str(item["id"]) == category_id:  # Exact stable id.
			return str(item["label"])  # Readable label.
	return "All"  # Safe fallback.
