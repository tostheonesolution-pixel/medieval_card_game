extends RefCounted  # Data record for one selectable food, person, or resource card.
class_name MenuEntry  # Global class name for non-building navigation card content.

var id: String  # Stable identifier for this menu entry.
var menu_id: String  # Owning navigation menu: food, people, or resources.
var card_category: String  # Unified search category derived from the owning card type.
var display_name: String  # Player-facing card title.
var description: String  # Short informational text shown on the card.
var icon: String  # Procedural icon style drawn inside this card.
var tint: Color  # Accent colour for icon and card details.
var action_label: String  # Short relevant action caption shown on the card.
var quantity_key: String  # Resource key for a live numeric stock value, or empty for status-only entries.
var quantity_label: String  # Human wording placed before a live quantity.
var status_text: String  # Static status shown when no dynamic quantity applies.
var detail: String  # Inspection feedback shown when the card is selected.
var placeable: int  # Integer one when this entry can be placed on the map as an individual card.
var cost: Dictionary  # O(1) construction or deployment resource requirements for placing this entry.
var grid_size: Vector2i  # Footprint width and height in map grid cells once placed.
var tooltip_data: Dictionary  # Type-specific details for compact card tooltips.


# Copies one plain data row into a reusable menu entry definition.
func _init(data: Dictionary) -> void:  # Build an entry independently from UI drawing code.
	id = str(data.get("id", ""))  # Read stable identifier.
	menu_id = str(data.get("menu", ""))  # Read owning menu identifier.
	card_category = str(data.get("category", CardCategory.from_menu(menu_id)))  # Read explicit category or classify legacy entries automatically.
	display_name = str(data.get("name", "Unnamed"))  # Read display title.
	description = str(data.get("description", ""))  # Read card description.
	icon = str(data.get("icon", "grain"))  # Read procedural icon type.
	tint = data.get("tint", Color("c7a35a"))  # Read accent colour.
	action_label = str(data.get("action", "Inspect"))  # Read relevant action caption.
	quantity_key = str(data.get("quantity_key", ""))  # Read live resource binding if any.
	quantity_label = str(data.get("quantity_label", ""))  # Read quantity wording.
	status_text = str(data.get("status_text", ""))  # Read static status wording.
	detail = str(data.get("detail", ""))  # Read inspection feedback.
	placeable = int(data.get("placeable", 0))  # Read placement availability flag.
	cost = (data.get("cost", {}) as Dictionary).duplicate()  # Copy deployment cost independently from catalog data.
	grid_size = Vector2i(data.get("grid_size", Vector2i(2, 2)))  # Read footprint for map card placement.
	tooltip_data = (data.get("tooltip_data", {}) as Dictionary).duplicate()  # Copy optional metadata for labels, stats and usage.
