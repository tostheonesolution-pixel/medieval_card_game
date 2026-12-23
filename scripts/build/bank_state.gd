extends RefCounted  # Persistent resource bank and settlement level for construction.
class_name BankState  # Global class name for the building economy state.

const RESOURCE_ORDER: Array[String] = ["gold", "wood", "stone", "food"]  # Stable display and serialization order for resources.
const STARTING_RESOURCES: Dictionary = {"gold": 500, "wood": 260, "stone": 180, "food": 120}  # Starting bank values for a fresh settlement.
const STARTING_LEVEL: int = 1  # Settlement level for a new settlement.

var resources: Dictionary = {}  # O(1) lookup from resource name to current integer amount.
var level: int = STARTING_LEVEL  # Settlement level controlling card unlock status.


# Initializes a fresh resource bank with the readable starting values.
func _init() -> void:  # Create a new settlement economy state.
	reset_starting()  # Populate the fresh bank defaults.


# Clears all economic state first and restores the fresh-start values.
func reset_starting() -> void:  # Provide a deterministic initial bank.
	resources.clear()  # Clear old resource keys before rebuilding.
	for resource_name: String in RESOURCE_ORDER:  # Copy every known resource into the bank.
		resources[resource_name] = int(STARTING_RESOURCES[resource_name])  # Store integer resource amounts.
	level = STARTING_LEVEL  # Restore the starting settlement level.


# Reports whether every cost entry can be paid from the current bank.
func can_afford(cost: Dictionary) -> int:  # Return integer one when affordable, zero otherwise.
	for resource_name: String in cost:  # Check each required resource independently.
		if int(resources.get(resource_name, 0)) < int(cost[resource_name]):  # Reject when any balance falls short.
			return 0  # Mark the cost as unaffordable.
	return 1  # Every required amount is available.


# Computes the shortfall for each resource missing from a proposed construction cost.
func missing_cost(cost: Dictionary) -> Dictionary:  # Return resource name to missing amount for unavailable cards.
	var missing: Dictionary = {}  # O(1) shortfall dictionary.
	for resource_name: String in cost:  # Inspect every required resource.
		var shortfall: int = int(cost[resource_name]) - int(resources.get(resource_name, 0))  # Positive values are missing units.
		if shortfall > 0:  # Record only genuinely missing resources.
			missing[resource_name] = shortfall  # Store the readable shortfall amount.
	return missing  # Return missing resource entries.


# Deducts a construction cost only when the bank can pay it in full.
func deduct(cost: Dictionary) -> int:  # Atomically spend resources after a successful placement check.
	if can_afford(cost) == 0:  # Never partially deduct an unaffordable cost.
		return 0  # Report that no resources were spent.
	for resource_name: String in cost:  # Subtract each required amount.
		resources[resource_name] = int(resources.get(resource_name, 0)) - int(cost[resource_name])  # Store the remaining integer balance.
	return 1  # Report successful full payment.


# Serializes the economy to plain JSON-compatible data.
func to_save_data() -> Dictionary:  # Export persistent bank values.
	return {"version": 1, "level": level, "resources": resources.duplicate()}  # Return a detached data dictionary.


# Restores a saved economy while sanitizing missing or malformed values.
func apply_save_data(data: Dictionary) -> void:  # Load persistent bank values safely.
	reset_starting()  # Clear stale state before applying the saved values.
	level = maxi(1, int(data.get("level", STARTING_LEVEL)))  # Restore the settlement level safely.
	var saved_resources: Dictionary = data.get("resources", {}) as Dictionary  # Read the saved balances map.
	for resource_name: String in RESOURCE_ORDER:  # Restore only known resource keys.
		resources[resource_name] = maxi(0, int(saved_resources.get(resource_name, int(resources[resource_name]))))  # Keep balances valid integers.
