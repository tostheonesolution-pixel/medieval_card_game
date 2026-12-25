extends RefCounted  # Central startup loader, schema validator, registry and taxonomy index for static card definitions.
class_name CardDatabase  # One expandable source of truth for every database-backed card.

const DATABASE_PATH: String = "res://data/cards/card_database.json"  # Central card database file.
const SCHEMA_PATH: String = "res://data/cards/card_definition.schema.json"  # Card Definition Schema file.

var _records: Dictionary = {}  # O(1) unique id to validated immutable definition.
var _order: Array[String] = []  # Authored database order.
var _by_category: Dictionary = {}  # Category id to ordered definition records.
var _by_subcategory: Dictionary = {}  # "category/subcategory" key to ordered records.
var _by_kind: Dictionary = {}  # Card kind to ordered records.
var _subcategories: Dictionary = {}  # Category id to ordered unique subcategory labels.
var load_errors: Array[String] = []  # Human-readable missing/invalid/duplicate diagnostics.
var loaded_count: int = 0  # Number of successfully registered unique definitions.
var rejected_count: int = 0  # Number of invalid, malformed or duplicate cards skipped safely.


# Loads and validates the default central database and schema at startup.
func load_default() -> int:  # Startup entry point.
	return load_from_files(DATABASE_PATH, SCHEMA_PATH)  # Load res:// data safely.


# Loads central JSON and schema from explicit file paths, usually for tests/tools.
func load_from_files(database_path: String, schema_path: String = SCHEMA_PATH) -> int:  # Missing files are safe errors.
	_clear_registry()  # State-clear before loading.
	if not FileAccess.file_exists(database_path):  # Missing database.
		load_errors.append("Card database file is missing: %s" % database_path)  # Diagnostic.
		return 0  # No cards registered.
	if not FileAccess.file_exists(schema_path):  # Missing schema.
		load_errors.append("Card schema file is missing: %s" % schema_path)  # Diagnostic.
		return 0  # Cannot validate without schema.
	return load_from_text(FileAccess.get_file_as_string(database_path), FileAccess.get_file_as_string(schema_path))  # Shared parsing/validation path.


# Loads database and schema JSON strings through the single validation pipeline.
func load_from_text(database_text: String, schema_text: String) -> int:  # Testable pure loading entry.
	_clear_registry()  # Clear old registry/indexes.
	var schema_json: JSON = JSON.new()  # JSON parser instance with readable errors.
	var schema_error: int = schema_json.parse(schema_text)  # Parse without noisy engine errors.
	var schema_parsed: Variant = schema_json.data if schema_error == OK else null  # Parsed schema or safe null.
	if not (schema_parsed is Dictionary):  # Invalid/missing schema.
		load_errors.append("Card Definition Schema is missing or not a JSON object: %s" % schema_json.get_error_message())  # Diagnostic.
		return 0  # Register nothing without validated schema.
	var schema: Dictionary = schema_parsed as Dictionary  # Active schema root.
	var database_json: JSON = JSON.new()  # Separate database parser.
	var database_error: int = database_json.parse(database_text)  # Parse safely and retain line diagnostics.
	var parsed: Variant = database_json.data if database_error == OK else null  # Parsed root or safe null.
	if not (parsed is Dictionary):  # Invalid JSON/top-level.
		load_errors.append("Central card database is missing or not a JSON object: %s at line %d" % [database_json.get_error_message(), database_json.get_error_line()])  # Diagnostic.
		return 0  # Empty safe registry.
	var root: Dictionary = parsed as Dictionary  # Parsed root.
	if not root.has("cards") or not (root.get("cards") is Array):  # Missing cards array.
		load_errors.append("Central card database must contain a cards array")  # Diagnostic.
		return 0  # Empty safe registry.
	var rows: Array = root["cards"] as Array  # Candidate definitions.
	for index: int in range(rows.size()):  # Validate every candidate independently.
		var row_path: String = "cards[%d]" % index  # Source location.
		var candidate: Variant = rows[index]  # Raw candidate.
		if not (candidate is Dictionary):  # Non-object definition is invalid.
			_report_rejection(row_path, ["definition must be a JSON object"], index)  # Record safely.
			continue  # Keep loading remaining cards.
		var record: Dictionary = candidate as Dictionary  # Typed candidate.
		var validation_errors: Array[String] = []  # Per-card schema errors.
		_validate_against_schema(record, schema, row_path, validation_errors)  # Enforce JSON Card Definition Schema.
		validation_errors.append_array(_semantic_errors(record, row_path))  # Enforce kind/gameplay requirements beyond base JSON types.
		if not validation_errors.is_empty():  # Invalid definition.
			_report_rejection(row_path, validation_errors, index)  # Skip only bad definition.
			continue  # Preserve valid cards.
		_register(record, index)  # Duplicate guard + category/subcategory indexing.
	loaded_count = _records.size()  # Count unique valid definitions.
	return loaded_count  # Registered card count.


# Clears records, indexes and diagnostics before a fresh database load.
func _clear_registry() -> void:  # State-clear law.
	_records.clear()  # Clear ids.
	_order.clear()  # Clear order.
	_by_category.clear()  # Clear category index.
	_by_subcategory.clear()  # Clear subcategory index.
	_by_kind.clear()  # Clear kind index.
	_subcategories.clear()  # Clear label index.
	for item: Dictionary in CardCategory.FILTERS:  # Initialize every supported real category.
		if str(item["id"]) != CardCategory.ALL:  # All is a view not stored category.
			_by_category[str(item["id"])] = []  # Empty category bucket.
			_subcategories[str(item["id"])] = []  # Empty ordered subcategory labels.
	load_errors.clear()  # Clear diagnostics.
	loaded_count = 0  # Reset count.
	rejected_count = 0  # Reset rejected count.


# Registers one valid card exactly once and organizes it by category/subcategory/kind.
func _register(record: Dictionary, source_index: int) -> void:  # Duplicate protection.
	var card_id: String = str(record["id"])  # Validated unique identifier.
	if _records.has(card_id):  # Duplicate registration attempt.
		rejected_count += 1  # Reject duplicate.
		load_errors.append("cards[%d]: duplicate card id '%s' skipped" % [source_index, card_id])  # Diagnostic.
		return  # Preserve first registered definition.
	_records[card_id] = record  # Register once.
	_order.append(card_id)  # Preserve authored order.
	var category_id: String = str(record["category"])  # Validated category.
	var subcategory: String = str(record["subcategory"])  # Validated subcategory label.
	var kind: String = str(record["kind"])  # Validated kind.
	(_by_category[category_id] as Array).append(record)  # Category index.
	var sub_key: String = category_id + "/" + subcategory  # Stable compound key.
	if not _by_subcategory.has(sub_key):  # New subcategory bucket.
		_by_subcategory[sub_key] = []  # Create bucket.
	(_by_subcategory[sub_key] as Array).append(record)  # Index by subcategory.
	if not _subcategories[category_id].has(subcategory):  # First card in category/subcategory.
		(_subcategories[category_id] as Array).append(subcategory)  # Preserve first-seen order.
	if not _by_kind.has(kind):  # New kind bucket.
		_by_kind[kind] = []  # Create.
	(_by_kind[kind] as Array).append(record)  # Index by kind.


# Records one rejected card with every validation reason.
func _report_rejection(path: String, messages: Array[String], source_index: int) -> void:  # Safe skip diagnostics.
	rejected_count += 1  # Count invalid entry.
	for message: String in messages:  # Preserve each reason.
		load_errors.append("%s: %s" % [path, message])  # Readable path + reason.


# Enforces additional kind-specific requirements needed by live gameplay.
func _semantic_errors(record: Dictionary, path: String) -> Array[String]:  # Schema + semantic validation.
	var problems: Array[String] = []  # Result.
	var kind: String = str(record.get("kind", ""))  # Validated kind value.
	if kind == "building":  # Buildings need complete buildable definition.
		for field: String in ["style", "roof_color", "wall_color", "build_seconds", "unlock_level", "cost", "grid_size"]:  # Required building fields.
			if not record.has(field):  # Missing gameplay data.
				problems.append("%s: building requires '%s'" % [path, field])  # Diagnostic.
		if record.has("style") and int(record.get("placeable", 0)) > 0:  # Building records do not use menu placeable flag.
			problems.append("%s: building must not set menu placeable" % path)  # Impossible menu state.
	else:  # Food, units, resources, animals and treasures use menu-backed definitions.
		for field: String in ["icon", "tint"]:  # Art identity required for every non-building card.
			if not record.has(field):  # Missing art metadata.
				problems.append("%s: %s card requires '%s'" % [path, kind, field])  # Diagnostic.
		var expected_category: String = CardCategory.from_menu(str(record.get("kind", "")))  # Kind to canonical category.
		if kind == "unit":  # Units are individual people cards.
			expected_category = CardCategory.PEOPLE  # Correct category.
		elif kind == "food":  # Food category.
			expected_category = CardCategory.FOOD  # Correct.
		elif kind == "resource":  # Resources.
			expected_category = CardCategory.RESOURCES  # Correct.
		if str(record.get("category", "")) != expected_category:  # Wrong category for kind.
			problems.append("%s: kind '%s' belongs to category '%s'" % [path, kind, expected_category])  # Correct organization requirement.
	return problems  # Return semantic findings.


# Generic validator for the JSON Schema subset used by the Card Definition Schema.
func _validate_against_schema(value: Variant, schema: Dictionary, path: String, errors: Array[String]) -> int:  # Safe schema engine.
	var valid: int = 1  # Return status.
	if schema.has("type"):  # JSON-Schema type validation.
		var type_name: String = str(schema["type"])  # Expected type.
		var type_ok: int = 0  # Match marker.
		if type_name == "object":  # Dictionary.
			type_ok = int(value is Dictionary)  # Check.
		elif type_name == "array":  # Array.
			type_ok = int(value is Array)  # Check.
		elif type_name == "string":  # String.
			type_ok = int(typeof(value) == TYPE_STRING)  # Check.
		elif type_name == "integer" or type_name == "number":  # JSON number.
			type_ok = int((value is int or value is float) and (type_name != "integer" or is_equal_approx(float(value), round(float(value)))))  # Integer must be whole.
		elif type_name == "boolean":  # JSON boolean.
			type_ok = int(typeof(value) == TYPE_BOOL)  # Check.
		if type_ok == 0:  # Type mismatch.
			errors.append("%s must be %s" % [path, type_name])  # Diagnostic.
			return 0  # Cannot continue type-specific checks.
	if schema.has("enum"):  # Allowed values.
		var allowed: int = 0  # Membership marker.
		for option: Variant in schema["enum"] as Array:  # Compare typed values.
			if value == option or (typeof(value) == TYPE_FLOAT and typeof(option) == TYPE_FLOAT and is_equal_approx(float(value), float(option))):  # JSON numeric equality.
				allowed = 1  # Found.
				break  # Done.
		if allowed == 0:  # Not allowed.
			errors.append("%s is not an allowed value" % path)  # Diagnostic.
			valid = 0  # Mark invalid.
	if value is String:  # String constraints.
		var text: String = value as String  # Typed.
		if schema.has("minLength") and text.length() < int(schema["minLength"]):  # Too short.
			errors.append("%s must contain at least %d characters" % [path, int(schema["minLength"])])  # Diagnostic.
			valid = 0  # Invalid.
		if schema.has("maxLength") and text.length() > int(schema["maxLength"]):  # Too long.
			errors.append("%s must contain at most %d characters" % [path, int(schema["maxLength"])])  # Diagnostic.
			valid = 0  # Invalid.
		if schema.has("pattern"):  # Regex validation.
			var regex: RegEx = RegEx.new()  # Temporary compiled pattern.
			if regex.compile(str(schema["pattern"])) != OK or regex.search(text) == null:  # Match anywhere per JSON Schema.
				errors.append("%s does not match required pattern %s" % [path, str(schema["pattern"])])  # Diagnostic.
				valid = 0  # Invalid.
	if value is int or value is float:  # Numeric constraints.
		var number_value: float = float(value)  # Numeric view.
		if schema.has("minimum") and number_value < float(schema["minimum"]):  # Too small.
			errors.append("%s must be at least %s" % [path, str(schema["minimum"])])  # Diagnostic.
			valid = 0  # Invalid.
		if schema.has("maximum") and number_value > float(schema["maximum"]):  # Too large.
			errors.append("%s must be at most %s" % [path, str(schema["maximum"])])  # Diagnostic.
			valid = 0  # Invalid.
	if value is Dictionary:  # Object constraints.
		var object_value: Dictionary = value as Dictionary  # Typed.
		var properties: Dictionary = schema.get("properties", {}) as Dictionary  # Allowed props.
		for required_name: Variant in schema.get("required", []) as Array:  # Required keys.
			if not object_value.has(str(required_name)):  # Missing.
				errors.append("%s: missing required property '%s'" % [path, str(required_name)])  # Diagnostic.
				valid = 0  # Invalid.
		for property_name: Variant in object_value.keys():  # Validate present properties.
			var prop: String = str(property_name)  # Key.
			if properties.has(prop):  # Declared schema property.
				if _validate_against_schema(object_value[prop], properties[prop] as Dictionary, path + "." + prop, errors) == 0:  # Recurse.
					valid = 0  # Propagate.
			elif schema.has("additionalProperties"):  # Unknown key policy.
				var additional: Variant = schema["additionalProperties"]  # Policy.
				if typeof(additional) == TYPE_BOOL and int(additional) == 0:  # Strict object.
					errors.append("%s: unknown property '%s'" % [path, prop])  # Diagnostic.
					valid = 0  # Invalid.
				elif additional is Dictionary:  # Map-style typed dynamic properties (cost).
					if _validate_against_schema(object_value[prop], additional as Dictionary, path + "." + prop, errors) == 0:  # Validate each dynamic key.
						valid = 0  # Invalid.
	if value is Array:  # Array constraints.
		var array_value: Array = value as Array  # Typed.
		if schema.has("minItems") and array_value.size() < int(schema["minItems"]):  # Too few.
			errors.append("%s must have at least %d items" % [path, int(schema["minItems"])])  # Diagnostic.
			valid = 0  # Invalid.
		if schema.has("maxItems") and array_value.size() > int(schema["maxItems"]):  # Too many.
			errors.append("%s must have at most %d items" % [path, int(schema["maxItems"])])  # Diagnostic.
			valid = 0  # Invalid.
		if schema.has("items") and schema["items"] is Dictionary:  # Item schema.
			for index: int in range(array_value.size()):  # Validate each.
				if _validate_against_schema(array_value[index], schema["items"] as Dictionary, "%s[%d]" % [path, index], errors) == 0:  # Recurse.
					valid = 0  # Propagate.
	return valid  # Integer one only when all rules passed.


# Returns all validated records in authored order.
func get_all() -> Array[Dictionary]:  # Registry view.
	var result: Array[Dictionary] = []  # Copy list.
	for card_id: String in _order:  # Authored order.
		result.append(_records[card_id] as Dictionary)  # Append pointer (records are read-only by convention).
	return result  # All valid definitions.


# Looks up one registered record or an empty dictionary.
func get_by_id(card_id: String) -> Dictionary:  # O(1) lookup.
	return _records.get(card_id, {}) as Dictionary  # Empty safe result.


# Returns records belonging to one real category.
func get_by_category(category_id: String) -> Array[Dictionary]:  # Category index.
	var result: Array[Dictionary] = []  # Result.
	for item: Variant in _by_category.get(category_id, []) as Array:  # Stored records.
		result.append(item as Dictionary)  # Append.
	return result  # Ordered category definitions.


# Returns records belonging to one kind.
func get_by_kind(kind: String) -> Array[Dictionary]:  # Kind index.
	var result: Array[Dictionary] = []  # Result.
	for item: Variant in _by_kind.get(kind, []) as Array:  # Stored records.
		result.append(item as Dictionary)  # Append.
	return result  # Ordered kind definitions.


# Returns ordered subcategory labels for one category.
func get_subcategories(category_id: String) -> Array[String]:  # Subcategory index.
	var result: Array[String] = []  # Result.
	for item: Variant in _subcategories.get(category_id, []) as Array:  # Stored labels.
		result.append(str(item))  # Copy.
	return result  # Subcategory names in first-seen order.


# Returns records indexed under a category and subcategory.
func get_by_subcategory(category_id: String, subcategory: String) -> Array[Dictionary]:  # Subcategory filter.
	var result: Array[Dictionary] = []  # Result.
	for item: Variant in _by_subcategory.get(category_id + "/" + subcategory, []) as Array:  # Matched records.
		result.append(item as Dictionary)  # Append.
	return result  # Ordered matches.


# Checks every word of a name query against a card name.
static func matches_name(card_name: String, query: String) -> int:  # Shared search logic for database and dynamic index.
	var needle: String = query.strip_edges().to_lower()  # Normalize query.
	if needle.is_empty():  # Empty query matches all.
		return 1  # Match.
	var haystack: String = card_name.to_lower()  # Case-insensitive card name.
	for token: String in needle.split(" ", 0):  # All words required.
		if not haystack.contains(token):  # Missing token.
			return 0  # No match.
	return 1  # Match.


# Searches static database definitions by name with category/subcategory filters.
func search(query: String = "", category_id: String = CardCategory.ALL, subcategory: String = "all") -> Array[Dictionary]:  # Single database query API.
	var result: Array[Dictionary] = []  # Matches.
	var selected_category: String = CardCategory.normalize_filter(category_id)  # Invalid -> All.
	for record: Dictionary in get_all():  # Authored order.
		if selected_category != CardCategory.ALL and str(record["category"]) != selected_category:  # Category AND.
			continue  # Exclude.
		if subcategory != "all" and str(record["subcategory"]) != subcategory:  # Optional subcategory AND.
			continue  # Exclude.
		if matches_name(str(record["name"]), query) == 0:  # Name AND.
			continue  # Exclude.
		result.append(record)  # Match.
	return result  # Complete static search results.


# Returns startup/load diagnostics for logs, tests and tools.
func get_load_report() -> Dictionary:  # Observable loading result.
	return {"loaded": loaded_count, "rejected": rejected_count, "errors": load_errors.duplicate(), "categories": _by_category.keys(), "subcategories": _subcategories.duplicate()}  # Safe copy.
