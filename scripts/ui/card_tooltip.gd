extends RefCounted  # Unified data builder for compact type-aware card tooltips.
class_name CardTooltip  # Turns any individual card into labeled information rows.


# Adds one labeled tooltip row for the shared renderer.
static func _row(label: String, value: String) -> Dictionary:  # Consistent label/value schema.
	return {"label": label, "value": value}  # One information row.


# Formats a resource cost dictionary for building tooltips.
static func _cost_text(cost: Dictionary) -> String:  # Stable resource order and friendly wording.
	if cost.is_empty():  # Zero-cost or free object.
		return "No resources"  # Clear free cost.
	var parts: Array[String] = []  # Ordered readable fragments.
	for resource_name: String in BankState.RESOURCE_ORDER:  # Canonical economy order.
		if cost.has(resource_name):  # Only charged resources.
			parts.append("%d %s" % [int(cost[resource_name]), resource_name])  # Amount and resource name.
	return ", ".join(parts)  # Readable construction cost.


# Returns tooltip content for any menu or world card, or an empty dictionary when no item exists.
static func build(card: Dictionary, manager: ConstructionManager) -> Dictionary:  # Single tooltip pipeline for every card type.
	if card.has("definition"):  # Individual building, menu or placed.
		var definition: BuildingDefinition = card["definition"] as BuildingDefinition  # Building data.
		var plot: PlacedBuilding = card.get("plot", null) as PlacedBuilding  # Optional live placed record.
		var rows: Array[Dictionary] = []  # Building information rows.
		rows.append(_row("Description", definition.description))  # Purpose and flavour.
		rows.append(_row("Construction cost", _cost_text(definition.cost)))  # Resource cost.
		rows.append(_row("Workers required", str(definition.workers_required)))  # Staffing requirement.
		rows.append(_row("Population capacity", "%d residents" % definition.population_capacity if definition.population_capacity > 0 else "None"))  # Housing capacity.
		var seconds: float = definition.build_seconds  # Construction duration.
		var duration_text: String = "%d seconds" % int(round(seconds)) if is_equal_approx(seconds, round(seconds)) else "%.1f seconds" % seconds  # Friendly duration.
		rows.append(_row("Construction time", duration_text))  # Time to completion.
		if plot != null:  # World card live construction status.
			if plot.construction_progress < 1.0:  # Still being built.
				rows.append(_row("Status", "Under construction • %d%% • %s" % [int(floor(plot.construction_progress * 100.0)), WorldEntityArt.get_stage_name(plot.construction_progress)]))  # Live stage.
			else:  # Finished building.
				rows.append(_row("Status", "Complete"))  # Ready for use.
		return {"kind": "Building", "title": definition.display_name, "rows": rows}  # Complete building tooltip.
	if card.has("person"):  # Individual resident/human.
		var person: Person = card["person"] as Person  # Live NPC data.
		var rows: Array[Dictionary] = []  # Human information rows.
		rows.append(_row("Name", person.person_name))  # Identity.
		rows.append(_row("Age", "%d years" % person.age))  # Age.
		rows.append(_row("Gender", person.gender))  # Persistent gender.
		rows.append(_row("Profession", JobCatalog.job_label(person.job) if not person.job.is_empty() else "Unassigned"))  # Player-assigned profession.
		var ranked: Array[String] = person.get_ranked_jobs()  # Strongest skills first.
		var skill_parts: Array[String] = []  # Readable skill values.
		for index: int in range(mini(3, ranked.size())):  # Show strongest three skills compactly.
			var skill_id: String = ranked[index]  # Skill key.
			skill_parts.append("%s %d" % [JobCatalog.skill_label(skill_id), int(person.skills.get(skill_id, 0))])  # Label and proficiency.
		rows.append(_row("Skills", " • ".join(skill_parts)))  # Strongest skills.
		rows.append(_row("Talent", JobCatalog.skill_label(person.talent)))  # Natural aptitude adds useful context.
		rows.append(_row("Current routine", "%s • %s • %s" % [person.routine_activity, person.routine_location, person.routine_weather_reaction]))  # Live daily routine and weather reaction.
		return {"kind": "Human", "title": person.person_name, "rows": rows}  # Complete human tooltip.
	if card.has("entry"):  # Menu-backed food, animal, resource, unit or future treasure template.
		var entry: MenuEntry = card["entry"] as MenuEntry  # Entry data.
		var details: Dictionary = entry.tooltip_data  # Type-specific metadata.
		var rows: Array[Dictionary] = []  # Card information rows.
		if entry.menu_id == "units":  # Military wandering unit.
			rows.append(_row("Unit type", str(details.get("unit_type", "Military unit"))))  # Role classification.
			rows.append(_row("Health", "%d HP" % int(details.get("health", 100))))  # Durability.
			rows.append(_row("Damage", "%d per attack" % int(details.get("damage", 10))))  # Attack strength.
			rows.append(_row("Abilities", str(details.get("abilities", entry.description))))  # Combat abilities.
			return {"kind": "Military Unit", "title": entry.display_name, "rows": rows}  # Military tooltip.
		if entry.card_category == CardCategory.FOOD:  # Food card.
			rows.append(_row("Food type", str(details.get("food_type", entry.display_name))))  # Kind of provisions.
			rows.append(_row("Quantity", "%d in settlement stores" % int(manager.bank.resources.get("food", 0)) if manager != null else "Unknown"))  # Live pantry quantity.
			rows.append(_row("Nutritional value", str(details.get("nutrition", "Wholesome daily provisions"))))  # Food value.
			rows.append(_row("Description", entry.description))  # Flavour and use.
			return {"kind": "Food", "title": entry.display_name, "rows": rows}  # Food tooltip.
		if entry.card_category == CardCategory.RESOURCES:  # Resource card.
			rows.append(_row("Resource type", str(details.get("resource_type", entry.display_name))))  # Resource classification.
			var quantity: int = int(manager.bank.resources.get(entry.quantity_key, 0)) if manager != null and not entry.quantity_key.is_empty() else 0  # Live stock amount.
			rows.append(_row("Quantity", "%d %s" % [quantity, entry.quantity_label.to_lower() if not entry.quantity_label.is_empty() else "in stock"]))  # Current quantity and wording.
			rows.append(_row("Usage", str(details.get("usage", entry.detail))))  # How it is used.
			return {"kind": "Resource", "title": entry.display_name, "rows": rows}  # Resource tooltip.
		if entry.card_category == CardCategory.ANIMALS:  # Animal card, present or future.
			rows.append(_row("Name", entry.display_name))  # Animal name.
			rows.append(_row("Species", str(details.get("species", "Unknown species"))))  # Species metadata.
			rows.append(_row("Age", str(details.get("age", "Unknown"))))  # Animal age metadata.
			rows.append(_row("Useful information", str(details.get("info", entry.description))))  # Care, produce or behaviour.
			return {"kind": "Animal", "title": entry.display_name, "rows": rows}  # Animal tooltip.
		rows.append(_row("Description", entry.description))  # Generic entry purpose.
		rows.append(_row("Details", entry.detail))  # Generic useful information.
		return {"kind": "Card", "title": entry.display_name, "rows": rows}  # Future treasure/generic fallback.
	return {}  # No individual item to describe.
