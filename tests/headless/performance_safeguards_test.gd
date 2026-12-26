extends SceneTree  # Regression for dynamic, data-preserving CPU/FPS safeguards.

var _checks: int = 0  # Completed assertions.
var _failures: int = 0  # Failed assertions.


# Defers asynchronous checks until SceneTree root exists.
func _init() -> void:  # SceneTree callback.
	call_deferred("_run_all")  # Start after engine setup.


# Records one named integer expectation.
func _check(state: int, label: String) -> void:  # Count assertion result.
	_checks += 1  # Count check.
	if state == 0:  # Zero marks failure.
		_failures += 1  # Count failure.
		print("[FAIL] ", label)  # Print expectation.


# Verifies pure adaptive policies and real manager batching preserve all gameplay data.
func _run_all() -> void:  # Performance safeguards are runtime-only and self-adjusting.
	var governor: PerformanceGovernor = PerformanceGovernor.new()  # Fresh governor.
	_check(int(governor.tier == PerformanceGovernor.TIER_NORMAL and is_equal_approx(governor.get_population_tick_interval(), 0.10) and is_zero_approx(governor.get_animation_interval()) and is_equal_approx(governor.get_save_interval(), 15.0)), "healthy game starts at full-quality NPC, animation and save cadence")  # Normal defaults.
	governor.update(1.0, 60.0, 0, 0, 0)  # Healthy evaluation.
	_check(int(governor.tier == PerformanceGovernor.TIER_NORMAL), "healthy frames and low workload keep full quality without intervention")  # No unnecessary throttling.
	for sample: int in range(12):  # Sustained FPS pressure.
		governor.update(1.0, 20.0, 0, 0, 0)  # Low observed FPS.
	_check(int(governor.tier == PerformanceGovernor.TIER_CRITICAL and governor.get_population_tick_interval() > 0.5 and is_zero_approx(governor.get_animation_interval()) and governor.get_population_ui_interval() > 3.5 and governor.get_save_interval() > 40.0), "sustained low FPS automatically activates stronger NPC, repaint and disk safeguards while keeping visible animation frame-synchronized")  # FPS tier.
	for recovery: int in range(24):  # Restore healthy frame rate.
		governor.update(1.0, 60.0, 0, 0, 0)  # Healthy sample.
	_check(int(governor.tier == PerformanceGovernor.TIER_NORMAL), "sustained recovered FPS dynamically restores full quality without restart")  # Hysteresis recovery.
	var load_governor: PerformanceGovernor = PerformanceGovernor.new()  # Workload-driven policy.
	load_governor.update(1.0, 60.0, PerformanceGovernor.POPULATION_CRITICAL + 50, 0, 0)  # Huge but preserved NPC roster.
	_check(int(load_governor.tier == PerformanceGovernor.TIER_NORMAL and is_equal_approx(load_governor.smoothed_fps, 60.0) and load_governor.reason == "high workload, full speed"), "large preserved resident workload never throttles visuals when measured FPS is healthy")  # Healthy load.
	var focused_governor: PerformanceGovernor = PerformanceGovernor.new()  # Background focus policy.
	focused_governor.window_focused = 0  # Simulate unfocused window.
	focused_governor.update(1.0, 60.0, 0, 0, 0)  # First focused-out evaluation.
	focused_governor.update(1.0, 60.0, 0, 0, 0)  # Reach stronger background tier.
	_check(int(focused_governor.tier >= PerformanceGovernor.TIER_SAVER and is_zero_approx(focused_governor.get_animation_interval()) and focused_governor.get_save_interval() >= 40.0), "unfocused background work lowers simulation/save cadence without chopping visible animation")  # Focus tier.
	focused_governor.window_focused = 1  # Return to game.
	for focused_recovery: int in range(16):  # Allow healthy hysteresis recovery.
		focused_governor.update(1.0, 60.0, 0, 0, 0)  # Foreground healthy sample.
	_check(int(focused_governor.tier == PerformanceGovernor.TIER_NORMAL), "returning focus restores full quality when load is healthy")  # Focus recovery.
	_check(int(not PopulationState.new().save_data().has("performance") and not UnitArrivalState.new().save_data().has("performance")), "adaptive quality is runtime-only and never enters gameplay save data")  # No schema pollution.

	var world: WorldRoot = WorldRoot.new()  # Real generated world for integration.
	get_root().add_child(world)  # Enter world tree.
	var save_path: String = OS.get_environment("TEMP").path_join("medieval_performance_safeguards_test_save.json")  # Isolated save path.
	if FileAccess.file_exists(save_path):  # Clean prior artifact.
		DirAccess.remove_absolute(save_path)  # Remove old isolated file.
	var manager: ConstructionManager = ConstructionManager.new()  # Real controller.
	manager.auto_attach_state = 0  # Isolated mode.
	get_root().add_child(manager)  # Enter controller tree.
	manager.attach_to_world(world, save_path)  # Attach real systems and terrain.
	await process_frame  # Allow setup.
	manager.population.advance(4.0)  # Create first real resident without discarding anything.
	var resident: Person = manager.population.get_people()[0]  # Real NPC for continuity checks.
	var identity_before: Dictionary = resident.to_save_data()  # Full original NPC record snapshot.
	manager.performance.tier = PerformanceGovernor.TIER_NORMAL  # Full simulation cadence.
	manager.performance._evaluation_elapsed = -100.0  # Hold requested test tier without real-time FPS override.
	var energy_start: float = resident.energy  # Energy before full-quality tick.
	manager._process(0.25)  # One simulated frame window.
	_check(int(resident.energy < energy_start and manager.population.people.has(resident.uid)), "normal cadence updates real NPC needs by full elapsed time")  # Normal simulation.
	_check(int(resident.person_name == str(identity_before["name"]) and resident.age == int(identity_before["age"]) and resident.skills == identity_before["skills"] and resident.family_id == str(identity_before["family_id"])), "NPC identity, family and skill data remain intact during batched updates")  # Identity preservation.
	manager.performance.tier = PerformanceGovernor.TIER_CRITICAL  # Emergency CPU safeguard while preserving data.
	manager.performance._evaluation_elapsed = -100.0  # Keep forced tier for test.
	var snapshot_before_wait: String = JSON.stringify(manager.population.save_data())  # Exact state before waiting within one aggregate tick.
	manager._process(0.25)  # First quarter of aggregate simulation second.
	manager._process(0.25)  # Second quarter.
	manager._process(0.25)  # Third quarter; no NPC pass should have run yet.
	_check(int(JSON.stringify(manager.population.save_data()) == snapshot_before_wait and manager.population.people.size() == 1), "critical tier batches NPC passes without deleting people or changing stored data mid-tick")  # No data loss.
	var expected_population: PopulationState = PopulationState.new()  # Reference simulation at normal cadence.
	expected_population.load_data(JSON.parse_string(snapshot_before_wait) as Dictionary)  # Same exact saved NPC state.
	var expected_environment: WorldSimulation = WorldSimulation.new()  # Same synchronized clock/weather context as manager tick.
	expected_environment.load_data(manager.world_sim.save_data())  # Copy exact deterministic environment snapshot.
	expected_population.advance(1.0, expected_environment)  # Reference full one-second elapsed simulation with same routines and weather.
	var expected_resident: Person = expected_population.get_person(resident.uid)  # Expected resident values.
	manager._process(0.25)  # Fourth quarter completes one aggregate second.
	_check(int(manager.population.people.size() == expected_population.people.size() and resident.family_id == expected_resident.family_id and resident.job == expected_resident.job and resident.housing_id == expected_resident.housing_id and resident.skills == expected_resident.skills), "aggregate critical-tier NPC tick preserves population mechanics, families, jobs and housing")  # Mechanics preservation.
	_check(int(absf(resident.energy - expected_resident.energy) < 0.0001 and absf(resident.hunger - expected_resident.hunger) < 0.0001), "aggregate NPC simulation produces the same energy and hunger result as full-quality elapsed time")  # Exact progression.
	var snapshot: Dictionary = manager.get_state_snapshot()  # Runtime diagnostics.
	_check(int((snapshot.get("performance", {}) as Dictionary).get("tier", -1) == PerformanceGovernor.TIER_CRITICAL and is_equal_approx(float(snapshot.get("population_tick_interval", 0.0)), 1.0) and is_zero_approx(float(snapshot.get("animation_interval", 0.0)))), "live manager exposes automatic tier, simulation cadence and frame-synchronized animation cadence for diagnostics")  # Observability.
	_check(int(not manager.performance.get_state().has("people") and manager.population.people.has(resident.uid)), "governor keeps no gameplay payload and therefore cannot discard NPC progress")  # Runtime-only.
	manager._clear_runtime_nodes()  # Remove HUD/layer.
	manager.queue_free()  # Release controller.
	world.queue_free()  # Release world.
	await process_frame  # Finish deferred frees.
	if FileAccess.file_exists(save_path):  # Remove isolated test save.
		DirAccess.remove_absolute(save_path)  # Clean artifact.
	print("[PERFORMANCE TEST] checks=", _checks, " failures=", _failures)  # Report totals.
	quit(1 if _failures > 0 else 0)  # Non-zero on failure.
