extends SceneTree  # Regression for world clock, day/night, seasons, weather, atmosphere, routines and persistence.

var _checks: int = 0  # Completed assertions.
var _failures: int = 0  # Failed assertions.
var _world: WorldRoot = null  # Existing generated world.
var _manager: ConstructionManager = null  # Real systems under test.


# Defers tests until SceneTree root exists.
func _init() -> void:  # SceneTree callback.
	call_deferred("_run_all")  # Start.


# Records one named integer expectation.
func _check(state: int, label: String) -> void:  # Count pass/fail without aborting.
	_checks += 1  # Count assertion.
	if state == 0:  # Failure.
		_failures += 1  # Count failure.
		print("[FAIL] ", label)  # Show failed expectation.


# Sets a pure world simulation to one exact clock hour.
func _set_hour(sim: WorldSimulation, hour: float) -> void:  # Routine test helper.
	sim.seconds_today = hour * WorldSimulation.SECONDS_PER_GAME_HOUR  # Exact within-day time.


# Builds deterministic resident state without running a manager.
func _resident_state() -> PopulationState:  # Pure needs/routine setup.
	var state: PopulationState = PopulationState.new()  # Fresh simulator.
	state.advance(4.0)  # First solo resident arrives deterministically.
	return state  # State with one person.


# Verifies pure clock/calendar/weather/seasons/lighting and persistence.
func _run_all() -> void:  # Full regression.
	var sim: WorldSimulation = WorldSimulation.new()  # Fresh synchronized environment.
	_check(int(WorldSimulation.DAY_LENGTH_SECONDS == 7200.0 and WorldSimulation.SECONDS_PER_GAME_HOUR == 300.0 and WorldSimulation.DAYS_PER_SEASON == 3), "one complete day lasts exactly 7200 real seconds (two hours), with twelve in-game days per year")  # Time constants.
	_check(int(sim.day_index == 1 and sim.get_clock_text() == "07:30" and sim.get_season_id() == "spring" and sim.get_time_period() == "morning" and sim.weather_id == "sunny"), "new world starts day one spring 07:30 morning with pleasant weather")  # Defaults.
	sim.advance(300.0)  # Five real minutes equals one in-game hour.
	_check(int(sim.get_clock_text() == "08:30" and sim.day_index == 1), "clock runs continuously and five real minutes advances one in-game hour")  # Clock.
	var fresh: WorldSimulation = WorldSimulation.new()  # Separate rollover test.
	fresh.advance(7200.0)  # Exactly one full day.
	_check(int(fresh.day_index == 2 and fresh.get_clock_text() == "07:30" and fresh.get_season_id() == "spring" and fresh.weather_id != "sunny" and fresh.weather_elapsed < fresh.weather_duration), "exactly two real hours completes one day, keeps the clock position and rolls fresh weather at dawn")  # Rollover.
	for index: int in range(3):  # Cross into next season after three days each.
		fresh.advance(7200.0)  # Advance day.
	_check(int(fresh.day_index == 5 and fresh.get_season_id() == "summer" and fresh.get_season_label() == "Summer"), "seasons automatically advance from spring to summer after three complete days")  # Season change.
	fresh.advance(7200.0 * 8.0)  # Advance remaining eight days of year.
	_check(int(fresh.day_index == 13 and fresh.get_season_id() == "spring" and fresh.get_season_day() == 1), "four-season cycle repeats automatically across years")  # Year cycle.
	var winter: WorldSimulation = WorldSimulation.new()  # Seasonal weather test.
	winter.day_index = 10  # Winter days ten through twelve.
	var winter_weather: Dictionary = {}  # Observed winter conditions.
	var duration_valid: int = 1  # All durations in authored range.
	for index: int in range(32):  # Many deterministic transitions.
		winter._pick_next_weather()  # Weighted random pick.
		winter_weather[winter.weather_id] = 1  # Record condition.
		var range_pair: Vector2 = winter.WEATHER_DURATIONS[winter.weather_id] as Vector2  # Allowed range.
		if winter.weather_duration < range_pair.x - 0.01 or winter.weather_duration > range_pair.y + 0.01:  # Check.
			duration_valid = 0  # Failure.
	_check(int(winter_weather.has("snow") and not winter_weather.has("heat") and duration_valid == 1), "winter has probability of snowfall, never extreme heat, and weather lasts varying random durations")  # Winter.
	var summer: WorldSimulation = WorldSimulation.new()  # Summer test.
	summer.day_index = 4  # Summer day one.
	var summer_weather: Dictionary = {}  # Observed summer conditions.
	for index: int in range(32):  # Many transitions.
		summer._pick_next_weather()  # Weighted draw.
		summer_weather[summer.weather_id] = 1  # Record.
	_check(int(summer_weather.has("heat") and summer_weather.has("sunny") and not summer_weather.has("snow")), "summer supports heatwaves and sunshine but never snowfall")  # Summer.
	var cold: WorldSimulation = WorldSimulation.new()  # Temperature contrast.
	cold.day_index = 10  # Winter.
	cold.weather_id = "snow"  # Snow.
	_set_hour(cold, 12.0)  # Noon.
	var hot: WorldSimulation = WorldSimulation.new()  # Summer heat.
	hot.day_index = 4  # Summer.
	hot.weather_id = "heat"  # Heatwave.
	_set_hour(hot, 12.0)  # Noon.
	_check(int(cold.get_temperature_c() < 5.0 and hot.get_temperature_c() > 30.0 and cold.get_temperature_c() < hot.get_temperature_c()), "temperature combines season, weather and time; winter snow is cold and summer heat is very hot")  # Temperature.
	var light: WorldSimulation = WorldSimulation.new()  # Daylight curve.
	_set_hour(light, 0.0)  # Midnight.
	var night_alpha: float = light.get_ambient_overlay().a  # Night darkening.
	var night_daylight: float = light.get_daylight_strength()  # Zero.
	_set_hour(light, 12.0)  # Noon.
	var noon_alpha: float = light.get_ambient_overlay().a  # Daylight low overlay alpha.
	var noon_daylight: float = light.get_daylight_strength()  # Full daylight.
	_set_hour(light, 6.5)  # Sunrise between.
	var dawn: float = light.get_daylight_strength()  # Partial daylight.
	_set_hour(light, 19.0)  # Sunset between.
	var dusk: float = light.get_daylight_strength()  # Partial daylight.
	_check(int(night_daylight == 0.0 and noon_daylight == 1.0 and dawn > 0.0 and dawn < 1.0 and dusk > 0.0 and dusk < 1.0 and night_alpha > noon_alpha), "daylight factor and ambient tint change gradually from night through dawn and daytime to dusk and night")  # Lighting.
	var snowy: WorldSimulation = WorldSimulation.new()  # Snow cover test.
	snowy.day_index = 10  # Winter.
	snowy.weather_id = "snow"  # Active snow.
	var snowy_cover: float = snowy.get_snow_cover()  # Snow-covered map.
	light.day_index = 4  # Summer.
	light.weather_id = "sunny"  # Sunny.
	_check(int(snowy_cover > 0.4 and light.get_snow_cover() == 0.0 and snowy.get_weather_overlay().a > 0.0 and snowy.get_weather_overlay() != light.get_weather_overlay()), "winter snowfall covers terrain while sunny summer has no snow and all weather conditions have distinct overlays")  # Snow/weather visuals.
	sim.day_index = 7  # Autumn bookmark.
	sim.seconds_today = 1234.5  # Exact within-day time.
	sim.weather_id = "storm"  # Active storm.
	sim.weather_elapsed = 88.25  # Within storm.
	sim.weather_duration = 515.0  # Authored remainder.
	sim.weather_serial = 19  # Transition count.
	sim._rng_state = 24681357  # Generator state.
	var saved: Dictionary = sim.save_data()  # Serialize.
	var restored: WorldSimulation = WorldSimulation.new()  # Fresh restore target.
	restored.load_data(JSON.parse_string(JSON.stringify(saved)) as Dictionary)  # Actual JSON round-trip.
	_check(int(restored.day_index == 7 and restored.get_season_label() == "Autumn" and absf(restored.seconds_today - 1234.5) < 0.0001 and restored.weather_id == "storm" and absf(restored.weather_elapsed - 88.25) < 0.0001 and restored.weather_serial == 19), "exact time, calendar, season, weather, duration remainder and serial survive save/load")  # Persistence.
	var deterministic: int = 1  # Same RNG after load.
	for index: int in range(5):  # Compare future transitions.
		sim.advance(413.0)  # Original advances.
		restored.advance(413.0)  # Restored advances identically.
		if sim.get_clock_text() != restored.get_clock_text() or sim.weather_id != restored.weather_id or sim.day_index != restored.day_index or absf(sim.seconds_today - restored.seconds_today) > 0.0001:  # Compare.
			deterministic = 0  # Failure.
	_check(int(deterministic == 1), "restored clock and weather random generator continue identically after loading")  # Deterministic save.

	# Population schedules and weather reactions in pure simulation.
	var clock: WorldSimulation = WorldSimulation.new()  # Controlled environment for all residents.
	clock.weather_id = "sunny"  # Clear weather.
	var population: PopulationState = _resident_state()  # One real generated resident.
	var person: Person = population.get_people()[0]  # Resident with personal routine.
	_set_hour(clock, 7.5)  # Morning commute.
	population.update_routines(clock)  # Apply automatic routine.
	_check(int(person.routine_phase == "morning" and person.routine_activity == "Travelling to community duties" and person.routine_location == "Road to Village Common" and person.routine_home == "Makeshift camp" and person.routine_workplace == "Village Common" and person.routine_sleeping == 0), "unassigned unhoused resident gets explicit purposeful morning community routine rather than wandering")  # Defaults.
	person.job = "farmer"  # Player profession assignment equivalent.
	_set_hour(clock, 10.0)  # Daytime work.
	population.update_routines(clock)  # Apply schedule.
	_check(int(person.routine_phase == "daytime" and person.routine_activity == "Tending crops and gathering grain" and person.routine_location == "Wheat Farm" and person.routine_workplace == "Wheat Farm" and person.routine_sleeping == 0), "daytime resident performs the task for their own assigned job at the correct workplace")  # Day work.
	_set_hour(clock, 5.5)  # Breakfast.
	population.update_routines(clock)  # Apply.
	_check(int(person.routine_phase == "morning" and person.routine_activity == "Eating breakfast" and person.routine_location == "Makeshift camp" and person.routine_sleeping == 0), "morning starts with breakfast at the resident's effective home or makeshift camp")  # Breakfast.
	_set_hour(clock, 17.5)  # Returning.
	population.update_routines(clock)  # Apply.
	_check(int(person.routine_phase == "evening" and person.routine_activity == "Returning home" and person.routine_location == "Road to Makeshift camp"), "evening routine finishes work and returns the resident home or to camp")  # Return.
	_set_hour(clock, 20.5)  # Resting.
	population.update_routines(clock)  # Apply.
	_check(int(person.routine_phase == "evening" and person.routine_activity == "Resting at makeshift camp" and person.routine_sleeping == 0), "unhoused resident has a distinct resting routine outside an assigned home")  # Unhoused.
	_set_hour(clock, 22.0)  # Night.
	population.update_routines(clock)  # Apply.
	_check(int(person.routine_phase == "night" and person.routine_activity == "Sleeping rough at makeshift camp" and person.routine_location == "Makeshift camp" and person.routine_sleeping == 0), "resident without a home sleeps rough at camp instead of inside a house")  # Unhoused night.
	person.housing_id = "building_0001"  # Player assigns completed home.
	population.update_routines(clock)  # Automatic housed routine.
	_check(int(person.routine_home == "Assigned home" and person.routine_location == "Assigned home" and person.routine_activity == "Sleeping at home" and person.routine_sleeping == 1), "same resident automatically sleeps at the assigned home once housed")  # Housed night.
	var schedule: Array[Dictionary] = person.get_daily_schedule()  # Personal routine table.
	var schedule_valid: int = int(schedule.size() == 7)  # Seven explicit daily blocks.
	var schedule_text: String = ""  # Joined routines.
	for block: Dictionary in schedule:  # Every block has purpose & destination.
		if str(block["activity"]).is_empty() or str(block["location"]).is_empty() or not block.has("period") or not block.has("start") or not block.has("end"):  # Check.
			schedule_valid = 0  # Failure.
		schedule_text += str(block["activity"]) + "|"  # Collect.
	_check(int(schedule_valid == 1 and schedule_text.contains("Sleep at home") and not schedule_text.to_lower().contains("wander")), "every resident owns an explicit full-day schedule with purposeful activities and valid home/work destinations")  # Schedule.
	person.job = "healer"  # Different profession.
	var other_schedule: Array[Dictionary] = person.get_daily_schedule()  # Should differ by workplace/task.
	var work_block: Dictionary = schedule[2]  # Farmer daytime block.
	var other_work_block: Dictionary = other_schedule[2]  # Healer daytime block.
	_check(int(str(other_work_block["location"]) == "Healer's Hut" and str(other_work_block["activity"]) == JobCatalog.task_for("healer") and str(other_work_block["activity"]) != str(work_block["activity"]) and str(other_work_block["location"]) != str(work_block["location"])), "daily schedule automatically reflects each person's own profession and workplace")  # Individual schedule.
	clock.weather_id = "rain"  # Heavy rain.
	_set_hour(clock, 10.0)  # Exposed daytime work.
	population.update_routines(clock)  # Update reaction.
	_check(int(person.routine_weather_reaction.contains("Soaked") and person.routine_weather_reaction.contains("rain")), "exposed worker reacts to heavy rain in their routine")  # Rain reaction.
	_set_hour(clock, 22.0)  # Housed at night.
	population.update_routines(clock)  # Update.
	_check(int(person.routine_weather_reaction.contains("Sheltered indoors") and person.routine_weather_reaction.contains("rain")), "housed sleeping resident is sheltered from bad weather")  # Shelter reaction.
	person.housing_id = ""  # Homeless.
	clock.weather_id = "snow"  # Snow.
	_set_hour(clock, 22.0)  # Night.
	population.update_routines(clock)  # Update.
	_check(int(person.routine_weather_reaction.contains("Shivering") and person.routine_weather_reaction.contains("snow") and person.routine_sleeping == 0), "unhoused person reacts to cold snowfall while remaining in distinct rough-sleep routine")  # Snow reaction.
	clock.weather_id = "heat"  # Heatwave.
	_set_hour(clock, 12.0)  # Day.
	population.update_routines(clock)  # Update.
	_check(int(person.routine_weather_reaction.contains("extreme heat") and person.routine_weather_reaction.contains("°C")), "heatwave and actual temperature appear in exposed resident reaction")  # Heat reaction.

	# Needs actually change because of routines/weather without discarding people.
	var base_state: PopulationState = _resident_state()  # Dry baseline copy.
	var rainy_state: PopulationState = _resident_state()  # Identical resident exposed to rain.
	var base_person: Person = base_state.get_people()[0]  # Baseline.
	var rainy_person: Person = rainy_state.get_people()[0]  # Rain-exposed.
	base_person.job = "farmer"  # Same work assignment.
	rainy_person.job = "farmer"  # Same work assignment.
	var rain_clock: WorldSimulation = WorldSimulation.new()  # Environment.
	rain_clock.weather_id = "rain"  # Rain.
	_set_hour(rain_clock, 10.0)  # Working outdoors.
	base_state.advance(20.0)  # Base needs only.
	rainy_state.advance(20.0, rain_clock)  # Routine/weather-aware needs.
	_check(int(absf(base_person.energy - rainy_person.energy) > 0.05 and rainy_person.energy < base_person.energy and rainy_person.hunger > base_person.hunger and rainy_person.comfort < base_person.comfort), "rain exposure measurably drains more energy, increases hunger and lowers comfort while preserving the person")  # Weather effect.
	var sleeper: PopulationState = _resident_state()  # Sleep recovery test.
	var sleeper_person: Person = sleeper.get_people()[0]  # Person.
	sleeper_person.job = "farmer"  # Worker.
	sleeper_person.housing_id = "building_0009"  # Assigned home.
	sleeper_person.energy = 40.0  # Tired.
	var night_clock: WorldSimulation = WorldSimulation.new()  # Environment.
	_set_hour(night_clock, 22.0)  # Night.
	sleeper.advance(100.0, night_clock)  # Four-ish in-game hours represented by 100 real seconds.
	_check(int(sleeper_person.routine_sleeping == 1 and sleeper_person.energy > 45.0), "night sleep in an assigned home restores energy instead of draining it")  # Sleep recovery.
	var eater: PopulationState = _resident_state()  # Breakfast test.
	var eater_person: Person = eater.get_people()[0]  # Person.
	eater_person.energy = 70.0  # Observe energy.
	eater_person.hunger = 70.0  # Partial hunger.
	var breakfast_clock: WorldSimulation = WorldSimulation.new()  # Morning environment.
	_set_hour(breakfast_clock, 5.5)  # Breakfast block.
	eater.advance(60.0, breakfast_clock)  # Simulated minute.
	_check(int(eater_person.routine_activity == "Eating breakfast" and eater_person.energy > 70.0 and eater_person.hunger < 70.0), "morning breakfast restores energy and reduces hunger automatically")  # Breakfast needs.
	var route_clock: WorldSimulation = WorldSimulation.new()  # Compare purposeful movement choices.
	_set_hour(route_clock, 10.0)  # Work.
	base_person.job = "merchant"  # Different job.
	base_state.update_routines(route_clock)  # Update.
	_check(int(base_person.routine_location == "Market Stall" and base_person.routine_workplace == "Market Stall" and rainy_person.routine_location != base_person.routine_location), "residents with different jobs follow different purposeful workplaces, never random walking")  # Purposeful routes.

	# Real game integration, atmosphere renderer and persistence.
	var save_path: String = OS.get_environment("TEMP").path_join("medieval_world_simulation_test_save.json")  # Isolated save.
	if FileAccess.file_exists(save_path):  # Clean previous artifact.
		DirAccess.remove_absolute(save_path)  # Remove.
	_world = WorldRoot.new()  # Real generated world.
	get_root().add_child(_world)  # Direct root.
	_manager = ConstructionManager.new()  # Real controller.
	_manager.auto_attach_state = 0  # Isolate test.
	get_root().add_child(_manager)  # Enter tree.
	_manager.attach_to_world(_world, save_path)  # Install integrated environment.
	await process_frame  # Let full-rect overlays size.
	_manager._hud.size = Vector2(3840.0, 2160.0)  # Explicit UI scale.
	var atmosphere: WorldAtmosphere = _manager._atmosphere  # Real lighting/weather overlay.
	_check(int(_manager.world_sim != null and atmosphere != null and _manager._atmosphere_layer.layer == 10 and _manager._atmosphere_layer.get_parent() == _world and _manager._hud_canvas.layer == 20 and _manager._cursor_layer.layer == 100), "full-screen atmosphere layer is UI above the map and below HUD twentieth and cursor one-hundredth layers")  # Layer architecture.
	_check(int(atmosphere.size.x >= 1920.0 and atmosphere.size.y >= 1080.0 and atmosphere.mouse_filter == Control.MOUSE_FILTER_IGNORE), "atmosphere covers the entire game viewport and never intercepts mouse interactions")  # Full map effect.
	var particle_counts: Dictionary = {}  # Verify condition effects.
	for weather: String in ["sunny", "cloudy", "rain", "storm", "snow", "heat"]:  # All authored conditions.
		atmosphere._reset_particles(weather)  # Build visuals for condition.
		particle_counts[weather] = atmosphere._particles.size()  # Count.
	_check(int(particle_counts["sunny"] == 0 and particle_counts["cloudy"] == 0 and particle_counts["rain"] > 100 and particle_counts["storm"] > particle_counts["rain"] and particle_counts["snow"] > 100 and particle_counts["heat"] > 0), "heavy rain, dense storm rain, snowfall and dry heat particles have distinct world-covering visual effects while sunny/cloudy use lighting overlays")  # Effects.
	_manager.world_sim.weather_id = "storm"  # Storm integration.
	atmosphere._reset_particles("storm")  # Storm particles.
	atmosphere._lightning_timer = 0.01  # Trigger strike on next tick.
	atmosphere._process(0.02)  # Advance visual simulation.
	_check(int(atmosphere._lightning_flash > 0.0 and atmosphere._lightning_bolt.size() >= 2 and atmosphere._thunder_player.stream is AudioStreamWAV and (atmosphere._thunder_player.stream as AudioStreamWAV).data.size() > 1000), "storm triggers actual lightning flash/bolt and synthesized thunder audio without external assets")  # Storm.
	_manager.world_sim.day_index = 5  # Save/load bookmark.
	_manager.world_sim.seconds_today = 5460.0  # Evening 18:12.
	_manager.world_sim.weather_id = "storm"  # Weather.
	_manager.world_sim.weather_elapsed = 123.0  # Mid-storm.
	_manager.world_sim.weather_duration = 600.0  # Duration.
	_manager.world_sim.weather_serial = 11  # Serial.
	_manager.population.advance(4.0, _manager.world_sim)  # Real resident with routine.
	_manager.save_state()  # Actual JSON save.
	var expected_world: Dictionary = _manager.world_sim.save_data()  # Exact pre-reload environment.
	_manager.reload_from_disk()  # Actual load path.
	var loaded_world: Dictionary = _manager.world_sim.save_data()  # Restored state.
	_check(int(str(loaded_world) == str(expected_world) and loaded_world["weather_id"] == "storm" and absf(float(loaded_world["seconds_today"]) - 5460.0) < 0.0001 and int(loaded_world["day_index"]) == 5), "manager save/load restores exact time, season, weather, duration remainder and deterministic generator")  # Save integration.
	var active_person: Person = _manager.population.get_people()[0] if _manager.population.people.size() > 0 else null  # Routine persisted person.
	_check(int(active_person != null and active_person.routine_phase == "evening" and active_person.routine_activity == "Returning home"), "restored residents automatically synchronize their schedule to restored load time")  # Routine restore.
	var before_seconds: float = _manager.world_sim.seconds_today  # Clock integration.
	_manager._process(1.0)  # One real second active frame.
	_check(int(absf(_manager.world_sim.seconds_today - before_seconds - 1.0) < 0.001), "manager advances game clock continuously every active frame independent of performance quality tier")  # Continuous integration.
	_manager.world_sim.day_index = 4  # Summer day.
	_manager.world_sim.seconds_today = 0.0  # Midnight.
	atmosphere.queue_redraw()  # Paint dark night overlay.
	await process_frame  # Let draw run headless.
	_check(int(atmosphere.size.x == 3840.0 or atmosphere.size.x == float(_manager._hud.size.x)), "atmosphere remains full viewport after redraw during night/weather transitions")  # Redraw.
	_manager._clear_runtime_nodes()  # Release HUD/layers/atmosphere.
	_manager.queue_free()  # Release manager.
	_world.queue_free()  # Release world.
	await process_frame  # Complete frees.
	if FileAccess.file_exists(save_path):  # Remove isolated save.
		DirAccess.remove_absolute(save_path)  # Clean artifact.
	print("[WORLD SIMULATION TEST] checks=", _checks, " failures=", _failures)  # Report totals.
	quit(1 if _failures > 0 else 0)  # Non-zero on failure.
