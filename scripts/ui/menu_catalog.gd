extends RefCounted  # Data-driven definitions for food, people and resource menu cards, separate from the HUD.
class_name MenuCatalog  # Global class name for non-building navigation card data.

var _by_menu: Dictionary = {}  # O(1) lookup from menu id to ordered MenuEntry array.
var _by_id: Dictionary = {}  # O(1) lookup from stable entry id to MenuEntry.


# Builds the initial test entries for every non-building menu.
func _init() -> void:  # Populate small expansion-ready libraries.
	_add("grain", "food", "Golden Grain", "Harvested wheat sheaves ready to be stationed as an emergency grain store.", "grain", Color("d8b458"), "Place", "", "", "Provisions", "Golden Grain can be placed as a ration store card on the map.", 1, {"gold": 10})  # Placeable food card.
	_add("bread", "food", "Fresh Bread", "Warm loaves from the communal ovens, ready to feed workers near the building site.", "bread", Color("cf995e"), "Place", "", "", "Provisions", "Fresh Bread can be placed as a field kitchen ration card.", 1, {"gold": 18})  # Placeable food card.
	_add("cheese", "food", "Farmhouse Cheese", "Aged wheels of cheese packed for storage, sturdy fare for a growing settlement.", "cheese", Color("e1c65a"), "Place", "", "", "Provisions", "Farmhouse Cheese can be placed as a provision store card.", 1, {"gold": 24})  # Placeable food card.
	_add("aldric", "people", "Aldric the Mason", "A steady mason who reads stone and mortar like a map. Hire him to raise sturdy walls.", "mason", Color("92a4ae"), "Place", "", "", "Mason", "Aldric can be placed as a mason card to work at a building site.", 1, {"gold": 30, "food": 5})  # Placeable person card.
	_add("mira", "people", "Mira the Herbalist", "A gentle healer who gathers herbs for poultices and teas. She tends the townsfolk nearby.", "healer", Color("80b589"), "Place", "", "", "Healer", "Mira can be placed as a healer card to tend the settlement.", 1, {"gold": 30, "food": 8})  # Placeable person card.
	_add("tomas", "people", "Tomas the Farmer", "A patient ploughman who knows every furrow around the walls. He raises the settlement's grain.", "farmer", Color("d1a857"), "Place", "", "", "Farmer", "Tomas can be placed as a farmer card near the fields.", 1, {"gold": 25, "food": 10})  # Placeable person card.
	_add("bryn", "people", "Bryn the Watchman", "A vigilant sentry who keeps watch over the roads and ramparts through the night.", "guard", Color("7f9bb4"), "Place", "", "", "Guard", "Bryn can be placed as a watchman card beside the roads.", 1, {"gold": 35, "food": 8})  # Placeable person card.
	_add("spearman", "units", "Militia Spearman", "A dependable foot soldier with a spear and round shield, ready to defend the walls.", "spearman", Color("a38b68"), "Place", "", "", "Foot unit", "Militia Spearman can be placed as a defender card on the map.", 1, {"gold": 40, "food": 10, "wood": 10})  # Placeable military unit card.
	_add("archer", "units", "Longbow Archer", "A sharp-eyed archer carrying a yew bow and a quiver of goose-fletched arrows.", "archer", Color("88a36f"), "Place", "", "", "Ranged unit", "Longbow Archer can be placed as a ranged unit card on the map.", 1, {"gold": 45, "food": 8, "wood": 20})  # Placeable military unit card.
	_add("knight", "units", "Mounted Knight", "An armoured rider on a barded warhorse, ready to charge in defence of the realm.", "knight", Color("8f9fbd"), "Place", "", "", "Cavalry", "Mounted Knight can be placed as a cavalry unit card on the map.", 1, {"gold": 80, "food": 20, "stone": 10})  # Placeable military unit card.
	_add("gold", "resources", "Gold Crowns", "Minted coin used to pay builders, artisans and traders throughout the realm.", "gold", Color("e2b64f"), "Inspect", "gold", "In treasury", "", "Gold pays for construction and trade.")  # Live treasury resource card.
	_add("wood", "resources", "Seasoned Timber", "Rough-cut planks and beams for homes, stalls and scaffolds.", "wood", Color("bd8050"), "Inspect", "wood", "In stock", "", "Timber is required by most buildings.")  # Live timber resource card.
	_add("stone", "resources", "Quarried Stone", "Dressed blocks for walls, towers and civic foundations.", "stone", Color("a9b3b8"), "Inspect", "stone", "In stock", "", "Stone is needed for durable masonry.")  # Live stone resource card.
	_add("food_stock", "resources", "Food Stores", "The settlement's edible reserves, counted as one common pantry stock.", "grain", Color("98c96b"), "Inspect", "food", "In storage", "", "Food feeds the settlement and supports construction.")  # Live food resource card.


# Registers one data row under its owning menu and stable identifier.
func _add(id: String, menu: String, display_name: String, description: String, icon: String, tint: Color, action: String, quantity_key: String, quantity_label: String, status_text: String, detail: String, placeable: int = 0, cost: Dictionary = {}) -> void:  # Create and index one menu entry.
	var entry: MenuEntry = MenuEntry.new({"id": id, "menu": menu, "name": display_name, "description": description, "icon": icon, "tint": tint, "action": action, "quantity_key": quantity_key, "quantity_label": quantity_label, "status_text": status_text, "detail": detail, "placeable": placeable, "cost": cost, "grid_size": Vector2i(2, 2)})  # Build reusable record.
	_by_id[id] = entry  # Index for O(1) lookup.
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
