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
var comfort: float = 82.0  # Current comfort influenced by weather, shelter and routine.
var routine_phase: String = "morning"  # Current time-of-day phase.
var routine_activity: String = "Eating breakfast"  # Current purposeful scheduled activity.
var routine_location: String = "Makeshift camp"  # Current routine destination.
var routine_home: String = "Makeshift camp"  # Assigned home or temporary camp for unhoused residents.
var routine_workplace: String = "Village Common"  # Assigned workplace or community common for unassigned work.
var routine_sleeping: int = 0  # Integer one only when sleeping in an assigned home.
var routine_weather_reaction: String = "Comfortable"  # Current reaction to weather and temperature.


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
	comfort = clampf(float(data.get("comfort", 82.0)), 0.0, 100.0)  # Restore comfort.
	routine_phase = str(data.get("routine_phase", "morning"))  # Restore current routine phase.
	routine_activity = str(data.get("routine_activity", "Eating breakfast"))  # Restore scheduled activity.
	routine_location = str(data.get("routine_location", "Makeshift camp"))  # Restore current destination.
	routine_home = str(data.get("routine_home", "Makeshift camp"))  # Restore effective home.
	routine_workplace = str(data.get("routine_workplace", "Village Common"))  # Restore effective workplace.
	routine_sleeping = int(data.get("routine_sleeping", 0))  # Restore sleep state.
	routine_weather_reaction = str(data.get("routine_weather_reaction", "Comfortable"))  # Restore weather reaction.


# Serializes every persistent personal field for the game save system.
func to_save_data() -> Dictionary:  # Export one resident.
	return {"uid": uid, "name": person_name, "age": age, "gender": gender, "family_id": family_id, "family_name": family_name, "arrived_with_family": arrived_with_family, "family_size": family_size, "passion": passion, "talent": talent, "skills": skills.duplicate(), "job": job, "housing_id": housing_id, "energy": energy, "hunger": hunger, "comfort": comfort, "routine_phase": routine_phase, "routine_activity": routine_activity, "routine_location": routine_location, "routine_home": routine_home, "routine_workplace": routine_workplace, "routine_sleeping": routine_sleeping, "routine_weather_reaction": routine_weather_reaction}  # Plain JSON-compatible dictionary.


# Infers a stable gender for generated and legacy residents from the authored given name.
static func gender_for_name(full_name: String) -> String:  # Legacy-compatible classification.
	var given_name: String = full_name.get_slice(" ", 0)  # First token of generated full name.
	return "Female" if FEMININE_NAMES.has(given_name) else "Male"  # Known feminine pool otherwise masculine default.


# Returns this individual's purposeful daily schedule based on assigned profession and home.
func get_daily_schedule() -> Array[Dictionary]:  # Every resident has an explicit routine; no aimless wandering.
	var home: String = "Assigned home" if not housing_id.is_empty() else "Makeshift camp"  # Housed or temporary camp.
	return [{"period": "Morning", "start": "05:00", "end": "06:30", "activity": "Wake up and eat breakfast", "location": home}, {"period": "Morning", "start": "06:30", "end": "08:00", "activity": "Travel to assigned duties", "location": JobCatalog.workplace_for(job)}, {"period": "Daytime", "start": "08:00", "end": "17:00", "activity": JobCatalog.task_for(job), "location": JobCatalog.workplace_for(job)}, {"period": "Evening", "start": "17:00", "end": "18:30", "activity": "Finish work and return home", "location": home}, {"period": "Evening", "start": "18:30", "end": "20:00", "activity": "Evening meal and rest", "location": home}, {"period": "Evening", "start": "20:00", "end": "21:00", "activity": "Rest before bed", "location": home}, {"period": "Night", "start": "21:00", "end": "05:00", "activity": "Sleep at home" if not housing_id.is_empty() else "Sleep rough at makeshift camp", "location": home}]  # Explicit routine schedule.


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
