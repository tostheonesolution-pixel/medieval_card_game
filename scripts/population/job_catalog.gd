extends RefCounted  # Data-driven jobs and matching skill labels for the population system.
class_name JobCatalog  # Global class name for jobs and skills.

const JOB_IDS: Array[String] = ["farmer", "cook", "mason", "carpenter", "healer", "guard", "merchant", "brewer"]  # Every skill and job available to every person.
const JOB_NAMES: Dictionary = {"farmer": "Farmer", "cook": "Cook", "mason": "Mason", "carpenter": "Carpenter", "healer": "Healer", "guard": "Guard", "merchant": "Merchant", "brewer": "Brewer"}  # Display names for jobs.
const SKILL_NAMES: Dictionary = {"farmer": "Farming", "cook": "Cooking", "mason": "Masonry", "carpenter": "Carpentry", "healer": "Healing", "guard": "Guarding", "merchant": "Trade", "brewer": "Brewing"}  # Display names for matching skills.
const JOB_COLORS: Dictionary = {"farmer": Color("d1a857"), "cook": Color("dbb27c"), "mason": Color("92a4ae"), "carpenter": Color("c69154"), "healer": Color("80b589"), "guard": Color("7f9bb4"), "merchant": Color("b58bc0"), "brewer": Color("c08c5a")}  # Portrait accent colour for each calling.
const WORKPLACES: Dictionary = {"farmer": "Wheat Farm", "cook": "Market Kitchen", "mason": "Stonecutter", "carpenter": "Siege Workshop", "healer": "Healer's Hut", "guard": "Watchtower", "merchant": "Market Stall", "brewer": "Brewery"}  # Purposeful assigned workplaces for daytime routines.
const WORK_TASKS: Dictionary = {"farmer": "Tending crops and gathering grain", "cook": "Preparing meals for the settlement", "mason": "Cutting and dressing stone", "carpenter": "Building and repairing workshops", "healer": "Tending the sick and mixing remedies", "guard": "Guarding roads and borders", "merchant": "Trading wares at the market", "brewer": "Brewing ale and tending casks"}  # Meaningful daytime work activities.


# Returns the player-facing job label or Unassigned for an empty id.
static func job_label(job_id: String) -> String:  # Readable job name.
	if job_id.is_empty():  # No assigned job.
		return "Unassigned"  # Clear unassigned wording.
	return str(JOB_NAMES.get(job_id, job_id.capitalize()))  # Return authored label or sensible fallback.


# Returns the player-facing skill label for a job id.
static func skill_label(job_id: String) -> String:  # Readable skill name.
	return str(SKILL_NAMES.get(job_id, job_id.capitalize()))  # Return authored skill label.


# Returns the accent colour associated with a skill or job.
static func job_color(job_id: String) -> Color:  # Stable icon tint per calling.
	return JOB_COLORS.get(job_id, Color("c7a35a")) as Color  # Fallback for future jobs.


# Checks whether a job id is a valid assignment.
static func is_valid_job(job_id: String) -> int:  # Validate player choice.
	return int(job_id.is_empty() or JOB_IDS.has(job_id))  # Empty unassigns; otherwise must be a known job.


# Returns the purposeful workplace for a profession; unassigned residents serve the common.
static func workplace_for(job_id: String) -> String:  # Daily routine destination.
	if job_id.is_empty():  # No chosen profession.
		return "Village Common"  # Assigned community duties rather than aimless wandering.
	return str(WORKPLACES.get(job_id, "Village Workshop"))  # Known trade or future-safe workplace.


# Returns the meaningful task performed at the assigned workplace.
static func task_for(job_id: String) -> String:  # Daily routine activity.
	if job_id.is_empty():  # Unassigned community contribution.
		return "Helping with community chores and gathering supplies"  # Purposeful default routine.
	return str(WORK_TASKS.get(job_id, "Performing assigned trade duties"))  # Known task or future-safe fallback.
