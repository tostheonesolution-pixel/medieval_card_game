extends RefCounted  # One unified card index and search pipeline for every card type; never indexes the map itself.
class_name CardIndex  # Global search/filter service used by the HUD and available to future card menus.

var _manager: ConstructionManager = null  # Live game state that owns all card sources.


# Binds the index to the manager whose live catalogs and rosters it reads.
func _init(manager: ConstructionManager = null) -> void:  # Optional binding for standalone tests.
	_manager = manager  # Keep owner reference; cards are collected fresh so new entries appear automatically.


# Collects every individual card in the game in stable category order.
func collect_all() -> Array[Dictionary]:  # This is the only collection path used by search and category filters.
	var cards: Array[Dictionary] = []  # Result records use one normalized schema.
	if _manager == null:  # Unconfigured index has no card sources.
		return cards  # Empty safe result.
	var menu_entries: Array[MenuEntry] = _manager.menu_catalog.get_all() if _manager.menu_catalog != null else []  # Every data-driven card definition, including future animals/treasures.
	for category_item: Dictionary in CardCategory.FILTERS:  # Emit categories in the exact player-facing filter order.
		var category_id: String = str(category_item["id"])  # Current canonical category.
		if category_id == CardCategory.ALL:  # All is a view, never a stored card category.
			continue  # Move to real categories.
		if category_id == CardCategory.BUILDINGS and _manager.catalog != null:  # Every building definition is an individual building card.
			for definition_item: BuildingDefinition in _manager.catalog.get_all():  # Catalog additions are automatically indexed.
				cards.append({"uid": "building:" + definition_item.id, "category": category_id, "kind": "building", "name": definition_item.display_name, "description": definition_item.description, "definition": definition_item})  # Reuse existing card design and data.
		if category_id == CardCategory.PEOPLE and _manager.population != null:  # Every resident is one distinct person card.
			for person_item: Person in _manager.population.get_people():  # Live roster additions are automatically indexed.
				cards.append({"uid": "person:" + person_item.uid, "category": category_id, "kind": "person", "name": person_item.person_name, "description": "Age %d • %s" % [person_item.age, person_item.get_family_status()], "person": person_item})  # Existing person card renderer will draw this record.
		for entry_item: MenuEntry in menu_entries:  # Menu catalog entries are data-driven and future-proof.
			var entry_category: String = entry_item.card_category  # Use explicit shared classification stored on the entry.
			if entry_category != category_id:  # Emit only under its correct assigned category.
				continue  # Move to next entry.
			cards.append({"uid": "menu:" + entry_item.id, "category": category_id, "kind": "entry", "name": entry_item.display_name, "description": entry_item.description, "entry": entry_item})  # Existing entry renderer draws food, resource and unit cards unchanged.
	return cards  # Complete live card universe.


# Checks whether a card name satisfies every word in the player's query.
func matches_name(card_name: String, query: String) -> int:  # Case-insensitive name-only search with word-order tolerance.
	var needle: String = query.strip_edges().to_lower()  # Normalize user input once.
	if needle.is_empty():  # Empty search matches every name.
		return 1  # No filtering.
	var haystack: String = card_name.to_lower()  # Card name is the only searched field.
	for token: String in needle.split(" ", 0):  # Every entered word must occur in the name.
		if not haystack.contains(token):  # Missing word means no match.
			return 0  # Reject card.
	return 1  # All words found in card name.


# Applies one category filter and one name query together across all card types.
func search(query: String = "", category_id: String = CardCategory.ALL) -> Array[Dictionary]:  # Single pipeline for every category.
	var selected_category: String = CardCategory.normalize_filter(category_id)  # Invalid filters safely become All.
	var matches: Array[Dictionary] = []  # Ordered filtered results.
	for card: Dictionary in collect_all():  # Read fresh sources so newly added cards appear immediately.
		if selected_category != CardCategory.ALL and str(card["category"]) != selected_category:  # Category filter is an AND condition.
			continue  # Excluded by category.
		if matches_name(str(card["name"]), query) == 0:  # Search query is the other AND condition.
			continue  # Excluded by name.
		matches.append(card)  # Card matches both category and search.
	return matches  # Single unified result list.
