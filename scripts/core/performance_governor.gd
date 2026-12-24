extends RefCounted  # Runtime-only adaptive quality governor; never stored in saves or allowed to discard game data.
class_name PerformanceGovernor  # Global class name for automatic CPU, RAM and FPS safeguards.

const TIER_NORMAL: int = 0  # Full-quality cadence for normal load and healthy frame rate.
const TIER_BALANCED: int = 1  # Light throttling under moderate population, card or FPS pressure.
const TIER_SAVER: int = 2  # Reduced repaint/simulation cadence under substantial load.
const TIER_CRITICAL: int = 3  # Emergency throttling while preserving every resident, card and mechanic.
const EVALUATION_INTERVAL: float = 1.0  # Seconds between automatic load/FPS evaluations.
const RECOVERY_EVALUATIONS: int = 4  # Consecutive healthy evaluations before easing one tier back.
const POPULATION_BALANCED: int = 120  # Soft resident count that begins adaptive NPC scheduling.
const POPULATION_SAVER: int = 240  # Higher resident load; no people are removed.
const POPULATION_CRITICAL: int = 480  # Emergency simulation cadence; data remains complete.
const CARDS_BALANCED: int = 80  # Soft map-card load threshold.
const CARDS_SAVER: int = 160  # Heavy map-card load threshold.
const CARDS_CRITICAL: int = 320  # Emergency map-card load threshold.
const CONSTRUCTION_BALANCED: int = 6  # Simultaneous construction sites before light animation throttling.
const CONSTRUCTION_SAVER: int = 14  # Many active sites before stronger throttle.
const CONSTRUCTION_CRITICAL: int = 24  # Emergency animation cadence.

var tier: int = TIER_NORMAL  # Runtime-only current quality tier; changes dynamically without restart.
var smoothed_fps: float = 60.0  # Moving frame-rate estimate used for automatic optimization.
var reason: String = "normal load"  # Last measurable trigger for diagnostics.
var window_focused: int = 1  # Integer zero while the game is unfocused or backgrounded.
var _evaluation_elapsed: float = 0.0  # Time accumulated toward the next evaluation.
var _recovery_streak: int = 0  # Healthy evaluations accumulated before easing one tier.


# Resets runtime quality state without touching any saved gameplay data.
func reset() -> void:  # Start fresh normal cadence.
	tier = TIER_NORMAL  # Normal quality first.
	smoothed_fps = 60.0  # Neutral initial frame estimate.
	reason = "normal load"  # Default reason.
	_evaluation_elapsed = 0.0  # Reset evaluation clock.
	_recovery_streak = 0  # Reset recovery hysteresis.


# Evaluates smoothed FPS and live workload about once per second and changes tier safely.
func update(delta: float, observed_fps: float, population_count: int, card_count: int, construction_count: int) -> int:  # Automatic dynamic quality adjustment.
	if delta <= 0.0:  # Ignore zero-time frames.
		return tier  # Keep current cadence.
	_evaluation_elapsed += delta  # Advance evaluation clock.
	if _evaluation_elapsed < EVALUATION_INTERVAL:  # Evaluate only once per second to keep overhead low.
		return tier  # Wait for next sample window.
	_evaluation_elapsed = 0.0  # Reset evaluation window.
	if observed_fps > 0.0:  # Ignore uninitialized zero FPS readings.
		smoothed_fps = lerpf(smoothed_fps, observed_fps, 0.35)  # Smooth frame-rate spikes.
	var load_tier: int = TIER_NORMAL  # Workload-derived tier.
	if population_count >= POPULATION_CRITICAL or card_count >= CARDS_CRITICAL or construction_count >= CONSTRUCTION_CRITICAL:  # Emergency thresholds.
		load_tier = TIER_CRITICAL  # Highest workload tier.
	elif population_count >= POPULATION_SAVER or card_count >= CARDS_SAVER or construction_count >= CONSTRUCTION_SAVER:  # Heavy workload.
		load_tier = TIER_SAVER  # Strong throttle.
	elif population_count >= POPULATION_BALANCED or card_count >= CARDS_BALANCED or construction_count >= CONSTRUCTION_BALANCED:  # Moderate workload.
		load_tier = TIER_BALANCED  # Light throttle.
	var fps_tier: int = TIER_NORMAL  # Frame-rate-derived tier.
	if smoothed_fps < 24.0:  # Severe frame-rate drop.
		fps_tier = TIER_CRITICAL  # Drop animation/simulation cadence strongly.
	elif smoothed_fps < 38.0:  # Low frame rate.
		fps_tier = TIER_SAVER  # Strong repaint reduction.
	elif smoothed_fps < 52.0:  # Mild frame-rate pressure.
		fps_tier = TIER_BALANCED  # Light reductions first.
	var demand: int = maxi(load_tier, fps_tier)  # Follow the stronger of measured FPS and workload pressure.
	if window_focused == 0:  # Background or unfocused game should use fewer CPU/GPU cycles.
		demand = maxi(demand, TIER_SAVER)  # Throttle repaint/animation cadence while hidden.
	if demand >= TIER_CRITICAL:  # Emergency pressure reacts immediately.
		tier = TIER_CRITICAL  # Highest safeguard now.
		_recovery_streak = 0  # Reset recovery streak.
	elif demand > tier:  # Increasing pressure steps up gradually.
		tier += 1  # One tier per evaluation prevents oscillation.
		_recovery_streak = 0  # Reset recovery streak.
	elif demand < tier:  # Pressure reduced below current tier.
		_recovery_streak += 1  # Count consecutive healthy evaluations.
		if _recovery_streak >= RECOVERY_EVALUATIONS:  # Wait briefly before restoring quality.
			tier -= 1  # Ease down one tier.
			_recovery_streak = 0  # Restart recovery count.
	else:  # Steady pressure.
		_recovery_streak = 0  # No change needed.
	if fps_tier >= load_tier and fps_tier > TIER_NORMAL:  # Frame rate is primary pressure.
		reason = "low fps"  # Diagnostic reason.
	elif load_tier > TIER_NORMAL:  # Workload is primary pressure.
		reason = "high workload"  # Diagnostic reason.
	else:  # Healthy or recovering.
		reason = "normal load"  # Default reason.
	return tier  # Return current runtime tier.


# Returns adaptive accumulated-time step for resident needs and arrival scheduling.
func get_population_tick_interval() -> float:  # Larger accumulation still advances full elapsed gameplay time.
	if tier == TIER_CRITICAL:  # Emergency.
		return 1.0  # One aggregate simulation tick per second.
	if tier == TIER_SAVER:  # Heavy.
		return 0.5  # Two aggregate ticks per second.
	if tier == TIER_BALANCED:  # Moderate.
		return 0.25  # Four aggregate ticks per second.
	return 0.10  # Ten cheap aggregate ticks per second at full quality.


# Returns adaptive cadence for resident roster and need-bar repainting.
func get_population_ui_interval() -> float:  # Never discards values, only repaints less often under load.
	if tier == TIER_CRITICAL:  # Emergency.
		return 6.0  # Repaint details every six seconds.
	if tier == TIER_SAVER:  # Heavy.
		return 3.5  # Repaint details every three and a half seconds.
	if tier == TIER_BALANCED:  # Moderate.
		return 2.0  # Repaint details every two seconds.
	return 1.0  # Once per second at normal quality.


# Returns adaptive cadence for periodic background saves.
func get_save_interval() -> float:  # Important events still save immediately.
	if tier == TIER_CRITICAL:  # Emergency.
		return 60.0  # Reduce periodic disk writes.
	if tier == TIER_SAVER:  # Heavy.
		return 40.0  # Less frequent periodic snapshots.
	if tier == TIER_BALANCED:  # Moderate.
		return 25.0  # Moderate disk cadence.
	return 15.0  # Normal background cadence.


# Returns minimum seconds between construction animation redraws; zero draws every frame.
func get_animation_interval() -> float:  # Construction math still advances every frame.
	if tier == TIER_CRITICAL:  # Emergency.
		return 0.10  # Maximum ten animation repaints per second.
	if tier == TIER_SAVER:  # Heavy.
		return 1.0 / 15.0  # Fifteen animation repaints per second.
	if tier == TIER_BALANCED:  # Moderate.
		return 1.0 / 30.0  # Thirty animation repaints per second.
	return 0.0  # Full frame-synced animation redraw at normal quality.


# Returns minimum seconds between placement-preview updates while the cursor/camera changes.
func get_preview_interval() -> float:  # Confirmation still validates at exact click time.
	return get_animation_interval()  # Reuse adaptive repaint budget.


# Exposes runtime quality measurements for HUD diagnostics and verification.
func get_state() -> Dictionary:  # Read-only performance snapshot.
	return {"tier": tier, "smoothed_fps": smoothed_fps, "reason": reason}  # Runtime-only values.
