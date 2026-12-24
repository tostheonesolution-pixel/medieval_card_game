extends RefCounted  # Persistent individual resident with identity, family, talents, skills, needs, job and home.
class_name Person  # Global class name for one kingdom person.

const FEMININE_NAMES: Array[String] = ["Mira", "Bryn", "Elara", "Isolde", "Maeve", "Willa", "Freya", "Tessa", "Maren", "Edith", "Sera", "Nessa", "Yvaine", "Petra", "Maud", "Rhea", "Sabine", "Liora", "Nora", "Alina"]  # Given names classified female; remaining authored names male.

var uid: String = ""  # Stable unique identifier across saves.
var person_name: String = ""  # Unique generated full name.
var age: int = 18  # Individual age in years.
var gender: String = "Male"  # Persistent gender shown in human tooltips and profiles.
var family_id: String = ""  # Empty when the person arrived alone; shared identifier for relatives.
var family_name: String = ""  # Surname shared by a family.
var arrived_with_family: int = 0  # Integer one when the original arrival included family.
var family_size: int = 1  # Number of people in the arriving family.
var passion: String = ""  # Job this person loves doing.
var talent: String = ""  # Natural talent whose skill is strongest.
var skills: Dictionary = {}  # O(1) map from job/skill id to integer proficiency 0..100.
var job: String = ""  # Player-assigned job; empty until the player chooses.
var housing_id: String = ""  # Player-assigned residential building uid; empty until player chooses.
var energy: float = 100.0  # Current energy level 0..100.
var hunger: float = 20.0  # Current hunger level 0..100.


# Restores one saved resident or builds an empty person record for controlled generation.
func _init(data: Dictionary = {}) -> void:  # Hydrate a resident from plain data.
	uid = str(data.get("uid", ""))  # Read stable identifier.
	person_name = str(data.get("name", ""))  # Read unique full name.
	age = maxi(1, int(data.get("age", 18)))  # Read age safely.
	gender = str(data.get("gender", ""))  # Restore saved gender when available.
	if gender.is_empty():  # Legacy saves predate stored gender.
		gender = gender_for_name(person_name)  # Infer stable gender from authored given name.
	family_id = str(data.get("family_id", ""))  # Read family id.
	family_name = str(data.get("family_name", ""))  # Read surname.
	arrived_with_family = int(data.get("arrived_with_family", 0))  # Read arrival type.
	family_size = maxi(1, int(data.get("family_size", 1)))  # Read arrival family count.
	passion = str(data.get("passion", "farmer"))  # Restore passion.
	talent = str(data.get("talent", "farmer"))  # Restore natural talent.
	var saved_skills: Dictionary = data.get("skills", {}) as Dictionary  # Read proficiency map.
	for job_id: String in JobCatalog.JOB_IDS:  # Restore every known skill as integer.
		skills[job_id] = clampi(int(saved_skills.get(job_id, 25)), 0, 100)  # Keep values valid.
	job = str(data.get("job", ""))  # Restore player-assigned job.
	housing_id = str(data.get("housing_id", ""))  # Restore player-assigned house.
	energy = clampf(float(data.get("energy", 100.0)), 0.0, 100.0)  # Restore energy.
	hunger = clampf(float(data.get("hunger", 20.0)), 0.0, 100.0)  # Restore hunger.


# Serializes every persistent personal field for the game save system.
func to_save_data() -> Dictionary:  # Export one resident.
	return {"uid": uid, "name": person_name, "age": age, "gender": gender, "family_id": family_id, "family_name": family_name, "arrived_with_family": arrived_with_family, "family_size": family_size, "passion": passion, "talent": talent, "skills": skills.duplicate(), "job": job, "housing_id": housing_id, "energy": energy, "hunger": hunger}  # Plain JSON-compatible dictionary.


# Infers a stable gender for generated and legacy residents from the authored given name.
static func gender_for_name(full_name: String) -> String:  # Legacy-compatible classification.
	var given_name: String = full_name.get_slice(" ", 0)  # First token of generated full name.
	return "Female" if FEMININE_NAMES.has(given_name) else "Male"  # Known feminine pool otherwise masculine default.


# Returns the family status wording shown on cards and in the detail panel.
func get_family_status() -> String:  # Distinguish alone arrivals from family arrivals.
	if arrived_with_family == 1:  # Arrived in a family group.
		return "With %s family (%d)" % [family_name, family_size]  # Shared surname and original arrival size.
	return "Alone"  # Single arrival.


# Returns job ids ranked from strongest skill to weakest without mutating saved data.
func get_ranked_jobs() -> Array[String]:  # Sorted copy used for best/weakest panels.
	var ranked: Array[String] = []  # Fresh result buffer.
	for job_id: String in JobCatalog.JOB_IDS:  # Include every skill.
		ranked.append(job_id)  # Preserve known ids.
	ranked.sort_custom(func(left: String, right: String) -> int: return int(skills.get(left, 0)) > int(skills.get(right, 0)))  # Descending proficiency order.
	return ranked  # Return ranked ids.
