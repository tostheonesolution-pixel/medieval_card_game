extends RefCounted  # Cross-platform persistent save-file store for the construction system.
class_name GameSaveStore  # Global class name for loading and saving settlement JSON.

const SAVE_FOLDER: String = "My Games/MedievalCardGame"  # Documents-relative folder shared by Windows, macOS and Linux.
const SAVE_FILE: String = "savegame.json"  # Save file storing economy and placed buildings.

var save_path: String = ""  # Absolute save-file path; tests may override with a temporary file.


# Resolves the default Documents/My Games path or accepts an explicit test path.
func _init(explicit_path: String = "") -> void:  # Choose where construction state is persisted.
	if not explicit_path.is_empty():  # Respect a caller-supplied path for isolated verification.
		save_path = explicit_path  # Use the explicit save location.
		return  # Skip system-folder resolution.
	var documents_root: String = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)  # Cross-platform Documents directory.
	save_path = documents_root.path_join(SAVE_FOLDER).path_join(SAVE_FILE)  # Documents/My Games/MedievalCardGame/savegame.json.


# Loads saved construction data and returns an empty dictionary when none is usable yet.
func load_data() -> Dictionary:  # Read persistent state without crashing on missing or corrupt files.
	if not FileAccess.file_exists(save_path):  # A fresh settlement has no save file yet.
		return {}  # Signal the caller to use starting defaults.
	var file: FileAccess = FileAccess.open(save_path, FileAccess.READ)  # Open the existing save file.
	if file == null:  # Handle unreadable files safely.
		return {}  # Fall back to defaults.
	var parsed: Variant = JSON.parse_string(file.get_as_text())  # Parse the complete JSON document.
	if parsed is Dictionary:  # Accept only object-rooted save data.
		return parsed as Dictionary  # Return the loaded state mapping.
	return {}  # Ignore malformed save roots safely.


# Writes the complete construction state to disk atomically for real-time persistence.
func save_data(data: Dictionary) -> int:  # Persist bank and placed buildings after a successful change.
	var directory: String = save_path.get_base_dir()  # Parent directory for the save file.
	DirAccess.make_dir_recursive_absolute(directory)  # Ensure Documents/My Games/... exists.
	var temp_path: String = save_path + ".tmp"  # Temporary sibling used for atomic replacement.
	var file: FileAccess = FileAccess.open(temp_path, FileAccess.WRITE)  # Open the staging file for writing.
	if file == null:  # Handle unwritable locations safely.
		return 0  # Report a failed save.
	file.store_string(JSON.stringify(data, "\t"))  # Serialize the save state as readable JSON.
	file.flush()  # Flush bytes before closing.
	file.close()  # Release the file handle before renaming.
	var rename_error: Error = DirAccess.rename_absolute(temp_path, save_path)  # Atomically replace the real save file.
	return int(rename_error == OK)  # Integer one marks a successful persisted save.
