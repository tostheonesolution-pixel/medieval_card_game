extends RefCounted  # Data-driven definitions for food, people and resource menu cards, separate from the HUD.
class_name MenuCatalog  # Global class name for non-building navigation card data.

var _by_menu: Dictionary = {}  # O(1) lookup from menu id to ordered MenuEntry array.
var _by_id: Dictionary = {}  # O(1) lookup from stable entry id to MenuEntry.


# Builds the initial test entries for every non-building menu.
func _init() -> void:  # Populate small expansion-ready libraries.
	_add("grain", "food", "Golden Grain", "Threshed wheat from the harvest, stored against lean seasons.", "grain", Color("d8b458"), "Inspect", "food", "In storage", "", "Golden Grain is the settlement's staple food stock.")  # Food entry backed by live food balance.
	_add("bread", "food", "Fresh Bread", "Oven-baked loaves for the town table. No baker is supplying the settlement yet.", "bread", Color("cf995e"), "Inspect", "", "", "Not produced", "Fresh Bread will become available when a working bakery joins the settlement.")  # Future food entry.
	_add("cheese", "food", "Farmhouse Cheese", "Aged wheels of cheese from pasture farms, not yet produced in this settlement.", "cheese", Color("e1c65a"), "Inspect", "", "", "Not produced", "Farmhouse Cheese will arrive with dairy farms.")  # Future food entry.
	_add("aldric", "people", "Aldric the Mason", "A steady mason who reads stone and mortar like a map. Skilled in raising sturdy walls.", "mason", Color("92a4ae"), "Inspect", "", "", "Mason • Ready", "Aldric is a mason in the settlement roster.")  # Individual person card.
	_add("mira", "people", "Mira the Herbalist", "A gentle healer who gathers herbs for poultices and teas for the townsfolk.", "healer", Color("80b589"), "Inspect", "", "", "Healer • At work", "Mira tends the sick and keeps the herb gardens.")  # Individual person card.
	_add("tomas", "people", "Tomas the Farmer", "A patient ploughman who knows every furrow around the walls. His harvest fills the pantry.", "farmer", Color("d1a857"), "Inspect", "", "", "Farmer • Working", "Tomas raises grain on the settlement's fields.")  # Individual person card.
	_add("bryn", "people", "Bryn the Watchman", "A vigilant sentry keeping watch over roads and ramparts through the night.", "guard", Color("7f9bb4"), "Inspect", "", "", "Guard • On watch", "Bryn keeps watch from the tower and city gates.")  # Individual person card.
	_add("gold", "resources", "Gold Crowns", "Minted coin used to pay builders, artisans and traders throughout the realm.", "gold", Color("e2b64f"), "Inspect", "gold", "In treasury", "", "Gold pays for construction and trade.")  # Live treasury resource card.
	_add("wood", "resources", "Seasoned Timber", "Rough-cut planks and beams for homes, stalls and scaffolds.", "wood", Color("bd8050"), "Inspect", "wood", "In stock", "", "Timber is required by most buildings.")  # Live timber resource card.
	_add("stone", "resources", "Quarried Stone", "Dressed blocks for walls, towers and civic foundations.", "stone", Color("a9b3b8"), "Inspect", "stone", "In stock", "", "Stone is needed for durable masonry.")  # Live stone resource card.
	_add("food_stock", "resources", "Food Stores", "The settlement's edible reserves, counted as one common pantry stock.", "grain", Color("98c96b"), "Inspect", "food", "In storage", "", "Food feeds the settlement and supports construction.")  # Live food resource card.


# Registers one data row under its owning menu and stable identifier.
func _add(id: String, menu: String, display_name: String, description: String, icon: String, tint: Color, action: String, quantity_key: String, quantity_label: String, status_text: String, detail: String) -> void:  # Create and index one menu entry.
	var entry: MenuEntry = MenuEntry.new({"id": id, "menu": menu, "name": display_name, "description": description, "icon": icon, "tint": tint, "action": action, "quantity_key": quantity_key, "quantity_label": quantity_label, "status_text": status_text, "detail": detail})  # Build reusable record.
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
