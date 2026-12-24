extends RefCounted  # Data-driven internal templates for rendered food, units and resource cards, separate from the HUD.
class_name MenuCatalog  # Global class name for non-building navigation card data.

var _by_menu: Dictionary = {}  # O(1) lookup from menu id to ordered MenuEntry array.
var _by_id: Dictionary = {}  # O(1) lookup from stable entry id to MenuEntry.
var _all: Array[MenuEntry] = []  # Ordered registry used by the unified all-card search index.


# Builds the initial test entries for every non-building menu.
func _init() -> void:  # Populate small expansion-ready libraries.
	_add("grain", "food", "Golden Grain", "Harvested wheat sheaves kept as an emergency grain store.", "grain", Color("d8b458"), "Stored", "", "", "Provisions", "Golden Grain is an internal world-card template for older saves; it is not sold in the Build Menu.", 0, {}, {"food_type": "Grain", "nutrition": "12 nourishment per portion • long-lasting staple"})  # Legacy food world card, never menu-selectable.
	_add("bread", "food", "Fresh Bread", "Warm loaves from the communal ovens, kept stocked for the settlement's workers.", "bread", Color("cf995e"), "Stored", "", "", "Provisions", "Fresh Bread is an internal world-card template for older saves; it is not sold in the Build Menu.", 0, {}, {"food_type": "Bread", "nutrition": "18 nourishment per loaf • filling daily fare"})  # Legacy food world card, never menu-selectable.
	_add("cheese", "food", "Farmhouse Cheese", "Aged wheels of cheese packed for storage, sturdy fare for a growing settlement.", "cheese", Color("e1c65a"), "Stored", "", "", "Provisions", "Farmhouse Cheese is an internal world-card template for older saves; it is not sold in the Build Menu.", 0, {}, {"food_type": "Cheese", "nutrition": "24 nourishment per wheel • rich and long-lasting"})  # Legacy food world card, never menu-selectable.
	_add("spearman", "units", "Militia Spearman", "A wandering foot soldier carrying a spear and round shield who settles in the realm.", "spearman", Color("a38b68"), "Stationed", "", "", "Wandering unit", "Militia Spearman is a wandering unit who may appear at random on the independent map.", 0, {}, {"unit_type": "Infantry", "health": 120, "damage": 18, "abilities": "Shield Wall • Brace • Formation Guard"})  # Random world unit template, never sold.
	_add("archer", "units", "Longbow Archer", "A wandering archer carrying a yew bow and a quiver of goose-fletched arrows across the kingdom.", "archer", Color("88a36f"), "Stationed", "", "", "Wandering unit", "Longbow Archer is a wandering unit who may appear at random on the independent map.", 0, {}, {"unit_type": "Ranged infantry", "health": 85, "damage": 24, "abilities": "Volley • Long Shot • Overwatch"})  # Random world unit template, never sold.
	_add("knight", "units", "Mounted Knight", "A wandering armoured rider on a barded warhorse travelling through the realm.", "knight", Color("8f9fbd"), "Stationed", "", "", "Wandering unit", "Mounted Knight is a wandering unit who may appear at random on the independent map.", 0, {}, {"unit_type": "Heavy cavalry", "health": 180, "damage": 32, "abilities": "Charge • Trample • Heavy Armour"})  # Random world unit template, never sold.
	_add("gold", "resources", "Gold Crowns", "Minted coin used to pay builders, artisans and traders throughout the realm.", "gold", Color("e2b64f"), "Inspect", "gold", "In treasury", "", "Gold pays for construction and trade.", 0, {}, {"resource_type": "Currency", "usage": "Pays construction costs, wages and trade."})  # Live treasury resource card.
	_add("wood", "resources", "Seasoned Timber", "Rough-cut planks and beams for homes, stalls and scaffolds.", "wood", Color("bd8050"), "Inspect", "wood", "In stock", "", "Timber is required by most buildings.", 0, {}, {"resource_type": "Timber", "usage": "Construction material for homes, workshops and scaffolds."})  # Live timber resource card.
	_add("stone", "resources", "Quarried Stone", "Dressed blocks for walls, towers and civic foundations.", "stone", Color("a9b3b8"), "Inspect", "stone", "In stock", "", "Stone is needed for durable masonry.", 0, {}, {"resource_type": "Masonry stone", "usage": "Builds durable walls, towers and foundations."})  # Live stone resource card.
	_add("food_stock", "resources", "Food Stores", "The settlement's edible reserves, counted as one common pantry stock.", "grain", Color("98c96b"), "Inspect", "food", "In storage", "", "Food feeds the settlement and supports construction.", 0, {}, {"resource_type": "Provisions", "usage": "Feeds residents and supplies construction provisions."})  # Live food resource card.


# Registers one data row under its owning menu and stable identifier.
func _add(id: String, menu: String, display_name: String, description: String, icon: String, tint: Color, action: String, quantity_key: String, quantity_label: String, status_text: String, detail: String, placeable: int = 0, cost: Dictionary = {}, tooltip_data: Dictionary = {}) -> void:  # Create and index one menu entry.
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
