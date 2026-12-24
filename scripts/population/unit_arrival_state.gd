extends RefCounted  # Persistent random scheduler for free-roaming units that arrive on their own.
class_name UnitArrivalState  # Global class name for random unit arrivals.

const UNIT_TYPE_IDS: Array[String] = ["spearman", "archer", "knight"]  # Unit kinds that may appear at random.
const UNIT_SPAWN_INTERVAL_MIN: float = 22.0  # Shortest random wait between arriving units.
const UNIT_SPAWN_INTERVAL_SPAN: float = 26.0  # Extra random range yields twenty-two to forty-eight seconds.

var time_until_next_unit: float = 0.0  # Real seconds until the next random wandering unit.
var units_arrived: int = 0  # Lifetime count of automatically arriving units.
var _rng_state: int = 0  # Deterministic 31-bit generator for timing, type and map position.


# Initializes a fresh independent random schedule; units never enter the Build Menu.
func _init() -> void:  # Create scheduler for a new settlement.
	_reset_defaults()  # Establish random first arrival timer.


# Resets timer, count and random generator before fresh play or reload.
func _reset_defaults() -> void:  # Clear transient scheduler state.
	_rng_state = 654321987  # Stable initial seed for deterministic tests and saves.
	units_arrived = 0  # No random units have arrived yet.
	time_until_next_unit = _next_interval()  # Random first arrival delay within authored interval.


# Advances deterministic random generator and returns a normalized unit value.
func _rand_unit() -> float:  # Portable randomness for times, types and coordinates.
	_rng_state = int((_rng_state * 1103515245 + 12345) & 0x7fffffff)  # Keep value JSON-safe and exact.
	return float(_rng_state) / 2147483648.0  # Normalize into zero through below one.


# Returns an inclusive random integer for unit type or map grid choice.
func _rand_int(low: int, high: int) -> int:  # Random choice helper.
	return low + int(floor(_rand_unit() * float(high - low + 1)))  # Inclusive integer range.


# Chooses the next irregular wait between random unit arrivals.
func _next_interval() -> float:  # Random timer span independent of arrivals.
	return UNIT_SPAWN_INTERVAL_MIN + _rand_unit() * UNIT_SPAWN_INTERVAL_SPAN  # Random twenty-two to forty-eight seconds.


# Advances the random arrival timer and returns any unit types that should appear.
func advance(delta: float) -> Array[String]:  # Manager consumes returned types and places them on real terrain.
	var arrived_types: Array[String] = []  # Unit kinds scheduled this tick.
	if delta <= 0.0:  # No elapsed time.
		return arrived_types  # Empty schedule result.
	time_until_next_unit -= delta  # Count down real elapsed seconds.
	var groups: int = 0  # Bound huge catch-up ticks.
	while time_until_next_unit <= 0.0 and groups < 6:  # One or occasionally several arrivals after long elapsed time.
		var unit_id: String = UNIT_TYPE_IDS[_rand_int(0, UNIT_TYPE_IDS.size() - 1)]  # Random unit kind, not fixed cycling.
		arrived_types.append(unit_id)  # Report type to manager for terrain placement.
		units_arrived += 1  # Count random arrival.
		time_until_next_unit += _next_interval()  # Schedule next irregular wait.
		groups += 1  # Bound loop.
	if time_until_next_unit < 0.0:  # Avoid runaway backlog after extreme gaps.
		time_until_next_unit = 1.0  # Resume normally.
	return arrived_types  # Return unit kinds to spawn.


# Picks a random legal top-left grid coordinate range for a given footprint.
func random_grid_position(cells: Vector2i) -> Vector2i:  # Random location across the existing generated island.
	return Vector2i(_rand_int(0, 128 - cells.x), _rand_int(0, 128 - cells.y))  # Uniform top-left grid candidate.


# Serializes timer, lifetime count and random generator for save compatibility.
func save_data() -> Dictionary:  # Persist future random arrivals.
	return {"version": 1, "time_until_next_unit": time_until_next_unit, "units_arrived": units_arrived, "rng_state": _rng_state}  # Plain JSON-compatible state.


# Restores scheduler state, falling back to fresh random schedule when absent.
func load_data(data: Dictionary) -> void:  # Restore saved random unit schedule.
	_reset_defaults()  # Clear old state first.
	if data.is_empty():  # Old saves had no random scheduler.
		return  # Start with random fresh timer.
	time_until_next_unit = maxf(0.5, float(data.get("time_until_next_unit", time_until_next_unit)))  # Restore countdown safely.
	units_arrived = maxi(0, int(data.get("units_arrived", 0)))  # Restore lifetime total.
	_rng_state = int(data.get("rng_state", _rng_state)) & 0x7fffffff  # Restore random generator.
