extends RefCounted  # Persistent synchronized clock, calendar, seasons, temperature and weather state.
class_name WorldSimulation  # Global world-environment state independent of rendering and player controls.

const DAY_LENGTH_SECONDS: float = 7200.0  # Exactly two real-world hours per complete in-game day.
const SECONDS_PER_GAME_HOUR: float = 300.0  # Five real minutes per in-game hour.
const DAYS_PER_SEASON: int = 3  # Three complete days per season; a full year lasts twelve in-game days.
const START_SECONDS: float = 2250.0  # New games begin at 07:30 in gentle morning light.
const WEATHER_SUNNY: String = "sunny"  # Clear pleasant weather.
const WEATHER_CLOUDY: String = "cloudy"  # Grey overcast reduced sunlight.
const WEATHER_RAIN: String = "rain"  # Heavy rainfall and wet terrain.
const WEATHER_STORM: String = "storm"  # Dark storm with strong wind, lightning and thunder.
const WEATHER_SNOW: String = "snow"  # Cold snowfall with snow-covered ground.
const WEATHER_HEAT: String = "heat"  # Bright dry heatwave.
const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]  # Ordered yearly seasons.
const SEASON_LABELS: Dictionary = {"spring": "Spring", "summer": "Summer", "autumn": "Autumn", "winter": "Winter"}  # Player-facing names.
const WEATHER_ORDER: Array[String] = ["sunny", "cloudy", "rain", "storm", "snow", "heat"]  # Stable RNG outcome order.
const WEATHER_LABELS: Dictionary = {"sunny": "Sunny", "cloudy": "Cloudy", "rain": "Heavy Rain", "storm": "Thunderstorm", "snow": "Snowfall", "heat": "Extreme Heat"}  # Player-facing weather names.
const WEATHER_WEIGHTS: Dictionary = {"spring": {"sunny": 34, "cloudy": 24, "rain": 30, "storm": 8, "snow": 4, "heat": 0}, "summer": {"sunny": 35, "cloudy": 13, "rain": 10, "storm": 14, "snow": 0, "heat": 28}, "autumn": {"sunny": 20, "cloudy": 28, "rain": 31, "storm": 12, "snow": 9, "heat": 0}, "winter": {"sunny": 15, "cloudy": 21, "rain": 10, "storm": 6, "snow": 48, "heat": 0}}  # Seasonal probability weights.
const WEATHER_DURATIONS: Dictionary = {"sunny": Vector2(900.0, 1800.0), "cloudy": Vector2(600.0, 1200.0), "rain": Vector2(450.0, 1050.0), "storm": Vector2(300.0, 720.0), "snow": Vector2(600.0, 1320.0), "heat": Vector2(600.0, 1500.0)}  # Distinct random real-second duration ranges.
const SEASON_BASE_TEMPERATURE: Dictionary = {"spring": 12.0, "summer": 24.0, "autumn": 10.0, "winter": -2.0}  # Celsius baseline by season.
const WEATHER_TEMPERATURE_OFFSET: Dictionary = {"sunny": 3.0, "cloudy": -1.0, "rain": -3.0, "storm": -4.0, "snow": -5.0, "heat": 12.0}  # Weather contribution to felt temperature.

var day_index: int = 1  # Current numbered day beginning at one.
var seconds_today: float = START_SECONDS  # Real seconds elapsed since the current in-game midnight.
var weather_id: String = WEATHER_SUNNY  # Active weather condition.
var weather_elapsed: float = 0.0  # Real seconds spent in active weather.
var weather_duration: float = 1200.0  # Real duration selected for this weather condition.
var weather_serial: int = 0  # Counts weather transitions for notices and tests.
var _rng_state: int = 135792468  # Deterministic weather selection generator.


# Restores fresh spring morning defaults without carrying old weather state.
func _reset_defaults() -> void:  # New-game initialization.
	day_index = 1  # First in-game day.
	seconds_today = START_SECONDS  # 07:30 morning.
	weather_id = WEATHER_SUNNY  # Pleasant first morning.
	weather_elapsed = 0.0  # Weather just began.
	weather_duration = 1200.0  # Twenty real minutes of opening sunshine.
	weather_serial = 0  # No transition yet.
	_rng_state = 135792468  # Stable deterministic seed.


# Advances clock and random weather continuously while the game is active.
func advance(delta: float) -> int:  # Returns integer one when day or weather changed.
	if delta <= 0.0:  # Ignore zero/negative elapsed time.
		return 0  # No state change.
	seconds_today += delta  # Clock advances at exact two real hours per day.
	weather_elapsed += delta  # Active weather ages alongside clock.
	var changed: int = 0  # Change marker.
	var day_rolled: int = 0  # Whether midnight passed.
	while seconds_today >= DAY_LENGTH_SECONDS:  # Carry completed game days.
		seconds_today -= DAY_LENGTH_SECONDS  # Preserve exact time within next day.
		day_index += 1  # Advance calendar.
		day_rolled = 1  # At least one dawn occurred.
		changed = 1  # Calendar visibly changed.
	if day_rolled == 1:  # New day gets fresh weather immediately.
		weather_elapsed = 0.0  # Start weather anew at dawn.
		_pick_next_weather()  # Different weather frequently greets each day.
		changed = 1  # Weather changed.
	else:  # Weather may still change during same day.
		var safety: int = 0  # Bound catch-up loops for enormous elapsed times.
		while weather_elapsed >= weather_duration and safety < 128:  # Random duration elapsed.
			weather_elapsed -= weather_duration  # Retain leftover elapsed real time.
			_pick_next_weather()  # Choose new condition for season.
			changed = 1  # Mark changed.
			safety += 1  # Bound loop.
	return changed  # Caller updates HUD/status if desired.


# Returns current [0,1) random value from persistent generator.
func _rand_unit() -> float:  # Deterministic weather variability.
	_rng_state = int((_rng_state * 1103515245 + 12345) & 0x7fffffff)  # Exact 31-bit LCG.
	return float(_rng_state) / 2147483648.0  # Normalize.


# Chooses weighted weather for current season, preferring a different condition.
func _choose_weather_for_season(exclude_current: int) -> String:  # Weighted random selection.
	var season_id: String = get_season_id()  # Current season.
	var weights: Dictionary = WEATHER_WEIGHTS[season_id] as Dictionary  # Seasonal weights.
	var total: int = 0  # Weight sum.
	for weather_key: String in WEATHER_ORDER:  # Stable order.
		total += int(weights.get(weather_key, 0))  # Sum positive weights.
	var roll: float = _rand_unit() * float(maxi(1, total))  # Random weighted roll.
	var chosen: String = WEATHER_SUNNY  # Fallback.
	var cursor: float = 0.0  # Cumulative weights.
	for weather_key: String in WEATHER_ORDER:  # Find selected bucket.
		cursor += float(int(weights.get(weather_key, 0)))  # Advance cumulative.
		if roll < cursor:  # Inside bucket.
			chosen = weather_key  # Select.
			break  # Done.
	if exclude_current == 1 and chosen == weather_id and total > int(weights.get(weather_id, 0)):  # Usually avoid repeating identical weather.
		for weather_key: String in WEATHER_ORDER:  # Find a valid alternative.
			if int(weights.get(weather_key, 0)) > 0 and weather_key != weather_id:  # Different possible condition.
				chosen = weather_key  # Switch to alternative.
		return chosen  # Alternative chosen.
	return chosen  # Selected condition.


# Picks the next weather, duration and serial while keeping elapsed remainder.
func _pick_next_weather() -> void:  # Random seasonal transition.
	weather_id = _choose_weather_for_season(1)  # Avoid repeating same condition.
	var duration_range: Vector2 = WEATHER_DURATIONS[weather_id] as Vector2  # Condition-specific duration range.
	weather_duration = lerpf(duration_range.x, duration_range.y, _rand_unit())  # Random duration within range.
	weather_serial += 1  # Announce transition count.


# Current in-game clock hour as a float from zero to twenty-four.
func get_hour() -> float:  # Clock convenience.
	return seconds_today / SECONDS_PER_GAME_HOUR  # Convert real seconds to in-game hours.


# Current game clock formatted as 24-hour time.
func get_clock_text() -> String:  # HUD and deterministic tests.
	var total_minutes: int = int(floor(seconds_today / DAY_LENGTH_SECONDS * 1440.0)) % 1440  # In-game minute of day.
	return "%02d:%02d" % [total_minutes / 60, total_minutes % 60]  # HH:MM.


# Current season id derived from completed days.
func get_season_id() -> String:  # Seasonal weather and temperature driver.
	var season_number: int = int(floor(float(day_index - 1) / float(DAYS_PER_SEASON))) % SEASONS.size()  # Repeating year.
	return SEASONS[season_number]  # Season id.


# Player-facing season caption.
func get_season_label() -> String:  # HUD label.
	return str(SEASON_LABELS.get(get_season_id(), "Spring"))  # Readable season.


# Day number within current season from one through three.
func get_season_day() -> int:  # Calendar HUD.
	return ((day_index - 1) % DAYS_PER_SEASON) + 1  # Current position in season.


# Player-facing weather caption.
func get_weather_label() -> String:  # HUD and routine reactions.
	return str(WEATHER_LABELS.get(weather_id, "Sunny"))  # Readable weather.


# Named period of day using the shared daily routine boundaries.
func get_time_period() -> String:  # Morning, daytime, evening or night.
	var hour: float = get_hour()  # Current hour.
	if hour >= 5.0 and hour < 9.0:  # Dawn-through-morning work preparation.
		return "morning"  # Morning.
	if hour >= 9.0 and hour < 17.0:  # Main work period.
		return "daytime"  # Daytime.
	if hour >= 17.0 and hour < 21.0:  # Returning home and resting.
		return "evening"  # Evening.
	return "night"  # Sleep period.


# Player-facing time period label.
func get_period_label() -> String:  # Card routines and HUD.
	return get_time_period().capitalize()  # Morning, Daytime, Evening or Night.


# Smooth zero-to-one daylight factor for lighting and temperatures.
func get_daylight_strength() -> float:  # Gradual sunrise and sunset.
	var hour: float = get_hour()  # Current hour.
	var sunrise: float = smoothstep(5.0, 8.0, hour)  # Rises from night into morning.
	var sunset: float = 1.0 - smoothstep(17.0, 21.0, hour)  # Falls through evening.
	return clampf(sunrise * sunset, 0.0, 1.0)  # Full day between.


# Current felt temperature in degrees Celsius affected by season, weather and daylight.
func get_temperature_c() -> float:  # Human weather reactions.
	var base: float = float(SEASON_BASE_TEMPERATURE[get_season_id()])  # Seasonal baseline.
	var offset: float = float(WEATHER_TEMPERATURE_OFFSET.get(weather_id, 0.0))  # Weather deviation.
	var night_chill: float = lerpf(-4.0, 5.0, get_daylight_strength())  # Cooler nights and warmer afternoons.
	return base + offset + night_chill  # Degrees Celsius.


# Whole-number temperature for HUD display.
func get_temperature_text() -> String:  # Friendly caption.
	return "%d°C" % int(round(get_temperature_c()))  # Rounded temperature.


# Returns full-screen ambient light and sky tint for the current hour.
func get_ambient_overlay() -> Color:  # Gradual time-of-day lighting.
	var hour: float = get_hour()  # Current hour.
	var night_color: Color = Color(0.035, 0.065, 0.17, 0.62)  # Deep blue night shade.
	var dawn_color: Color = Color(0.48, 0.28, 0.26, 0.32)  # Warm rose sunrise.
	var day_color: Color = Color(1.0, 0.97, 0.86, 0.025)  # Clear warm daylight.
	var evening_color: Color = Color(0.46, 0.24, 0.22, 0.33)  # Amber-violet sunset.
	if hour < 5.0:  # Deep night.
		return night_color  # Dark.
	if hour < 8.0:  # Dawn to morning.
		var morning_t: float = smoothstep(5.0, 8.0, hour)  # Blend sunrise into daylight.
		return night_color.lerp(dawn_color, smoothstep(5.0, 6.6, hour)).lerp(day_color, morning_t)  # Progressive brightening.
	if hour < 17.0:  # Daytime.
		return day_color  # Bright clear.
	if hour < 21.0:  # Evening to night.
		var evening_t: float = smoothstep(17.0, 21.0, hour)  # Darkening curve.
		return day_color.lerp(evening_color, smoothstep(17.0, 18.8, hour)).lerp(night_color, evening_t)  # Sunset into darkness.
	return night_color  # Night.


# Weather-specific screen tint layered over ambient time lighting.
func get_weather_overlay() -> Color:  # Appropriate sky/terrain mood.
	if weather_id == WEATHER_CLOUDY:  # Grey overcast.
		return Color(0.34, 0.38, 0.42, 0.20)  # Reduced sunlight.
	if weather_id == WEATHER_RAIN:  # Heavy rain.
		return Color(0.18, 0.28, 0.39, 0.22)  # Cool wet darker.
	if weather_id == WEATHER_STORM:  # Storm.
		return Color(0.10, 0.16, 0.25, 0.38)  # Dark storm skies.
	if weather_id == WEATHER_SNOW:  # Snowfall.
		return Color(0.74, 0.86, 0.95, 0.17)  # Cold pale wash.
	if weather_id == WEATHER_HEAT:  # Heatwave.
		return Color(1.0, 0.68, 0.27, 0.11)  # Bright dry golden heat.
	return Color(1.0, 0.93, 0.72, 0.025)  # Gentle sunlight.


# How strongly snow covers the visible terrain from winter season and active snowfall.
func get_snow_cover() -> float:  # Zero normal ground to one heavy winter covering.
	var season_snow: float = 0.20 if get_season_id() == "winter" else 0.0  # Winter ground frost.
	var snowfall: float = 0.25 if weather_id == WEATHER_SNOW else 0.0  # Fresh snow layer.
	return clampf(season_snow + snowfall, 0.0, 0.50)  # Subtle transparent covering preserves map readability.


# Serializes clock, calendar, weather condition, duration, remainder and RNG.
func save_data() -> Dictionary:  # Persistent synchronized world state.
	return {"version": 1, "day_index": day_index, "seconds_today": seconds_today, "weather_id": weather_id, "weather_elapsed": weather_elapsed, "weather_duration": weather_duration, "weather_serial": weather_serial, "rng_state": _rng_state}  # Plain JSON-compatible state.


# Restores exact world time and active weather from saved data, defaulting legacy saves gracefully.
func load_data(data: Dictionary) -> void:  # Persistent state loading.
	_reset_defaults()  # Clear previous state first.
	if data.is_empty():  # Legacy save has no world clock.
		return  # Start at spring morning.
	day_index = maxi(1, int(data.get("day_index", 1)))  # Restore calendar day.
	seconds_today = clampf(float(data.get("seconds_today", START_SECONDS)), 0.0, DAY_LENGTH_SECONDS - 0.001)  # Exact clock position within day.
	weather_id = str(data.get("weather_id", WEATHER_SUNNY))  # Restore weather.
	if not WEATHER_LABELS.has(weather_id):  # Unknown future/legacy weather.
		weather_id = WEATHER_SUNNY  # Safe fallback.
	weather_elapsed = maxf(0.0, float(data.get("weather_elapsed", 0.0)))  # Restore elapsed weather.
	weather_duration = maxf(60.0, float(data.get("weather_duration", 1200.0)))  # Restore duration safely.
	weather_serial = maxi(0, int(data.get("weather_serial", 0)))  # Restore transition count.
	_rng_state = int(data.get("rng_state", _rng_state)) & 0x7fffffff  # Restore generator.
