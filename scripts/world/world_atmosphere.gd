extends Control  # Full-screen UI atmospheric renderer for synchronized day/night, seasons and weather.
class_name WorldAtmosphere  # Global visual layer above world art and beneath HUD/cards/cursor.

var _manager: ConstructionManager = null  # Simulation owner.
var _particles: Array[Dictionary] = []  # Lightweight deterministic weather particles in viewport space.
var _active_weather: String = ""  # Weather for which particles were initialized.
var _particle_seed: int = 77123  # Deterministic particle generation state.
var _animation_time: float = 0.0  # Total visual animation time.
var _draw_accumulator: float = 0.0  # Adaptive repaint accumulator.
var _cloud_drift: float = 0.0  # Moving cloud-shadow offset.
var _lightning_timer: float = 4.0  # Seconds until next storm strike.
var _lightning_flash: float = 0.0  # Current white flash intensity.
var _lightning_bolt: PackedVector2Array = PackedVector2Array()  # Current jagged lightning polygon.
var _thunder_player: AudioStreamPlayer = null  # Optional synthesized thunder audio player.


# Binds atmospheric renderer to live world manager.
func configure(manager: ConstructionManager) -> void:  # Called after adding Control to dedicated UI canvas.
	_manager = manager  # Keep synchronized simulation owner.
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # Never intercept clicks, drags or placement.
	set_process(1)  # Need continuous visual weather animation.
	queue_redraw()  # Initial paint.


# Creates synthesized thunder stream and player once on entering tree.
func _ready() -> void:  # Lifecycle initialization.
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # UI overlay never blocks input.
	_thunder_player = AudioStreamPlayer.new()  # Childless atmospheric audio source.
	_thunder_player.name = "SynthesizedThunder"  # Stable name.
	_thunder_player.volume_db = -9.0  # Distant rolling thunder, not loud shock.
	_thunder_player.stream = _make_thunder_stream()  # Generate rumbling WAV at runtime, no external asset.
	add_child(_thunder_player)  # Enter audio tree.


# Stops and releases runtime audio when atmosphere layer is removed.
func _exit_tree() -> void:  # Clean teardown during reload/exit.
	if _thunder_player != null and is_instance_valid(_thunder_player):  # Player still exists.
		_thunder_player.stop()  # Stop any synthesized thunder playback.
		_thunder_player.stream = null  # Release generated WAV resource.
	_particles.clear()  # Clear particle references promptly.


# Generates a short deterministic rumbling thunder sound as PCM data.
func _make_thunder_stream() -> AudioStreamWAV:  # Optional audio effect for storm lightning.
	var rate: int = 22050  # Standard mono sample rate.
	var sample_count: int = rate * 2  # Two-second rolling rumble.
	var bytes: PackedByteArray = PackedByteArray()  # PCM16 little-endian buffer.
	bytes.resize(sample_count * 2)  # Allocate stereo-free 16-bit samples.
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()  # Isolated deterministic audio noise.
	rng.seed = 64127  # Same thunder character each session.
	var low_pass: float = 0.0  # Brown-noise low-frequency state.
	for index: int in range(sample_count):  # Fill every sample.
		var t: float = float(index) / float(rate)  # Seconds.
		low_pass = low_pass * 0.975 + rng.randf_range(-1.0, 1.0) * 0.025  # Deep rolling noise.
		var envelope: float = minf(1.0, t * 15.0) * exp(-t * 2.3)  # Fast attack and long decay.
		var value: int = int(clampf(low_pass * envelope * 5.8, -1.0, 1.0) * 32767.0)  # Normalize gentle rumble.
		bytes.encode_s16(index * 2, value)  # Write one signed sample.
	var stream: AudioStreamWAV = AudioStreamWAV.new()  # Runtime-generated thunder resource.
	stream.format = AudioStreamWAV.FORMAT_16_BITS  # PCM16.
	stream.mix_rate = rate  # Sample rate.
	stream.stereo = 1 == 0  # Mono.
	stream.data = bytes  # Assign samples.
	return stream  # Ready for AudioStreamPlayer.


# Returns deterministic visual random value.
func _rand_unit() -> float:  # Particle placement and lightning shapes.
	_particle_seed = int((_particle_seed * 1103515245 + 12345) & 0x7fffffff)  # LCG.
	return float(_particle_seed) / 2147483648.0  # Normalized.


# Rebuilds lightweight particle pool when weather changes.
func _reset_particles(weather: String) -> void:  # Deterministic per weather transition.
	_active_weather = weather  # Remember initialized condition.
	_particles.clear()  # State-clear before rebuilding.
	var simulation: WorldSimulation = _manager.world_sim if _manager != null else null  # Current simulation.
	_particle_seed = (weather.hash() + (simulation.weather_serial if simulation != null else 0) * 97) & 0x7fffffff  # Deterministic seed.
	if _particle_seed == 0:  # Avoid stuck zero seed.
		_particle_seed = 7741  # Nonzero fallback.
	var count: int = 0  # Particle count for condition.
	if weather == WorldSimulation.WEATHER_RAIN:  # Heavy rainfall.
		count = 155  # Strong visible rain.
	elif weather == WorldSimulation.WEATHER_STORM:  # Storm downpour.
		count = 225  # Dense windy rain.
	elif weather == WorldSimulation.WEATHER_SNOW:  # Snowfall.
		count = 135  # Wide flakes.
	elif weather == WorldSimulation.WEATHER_HEAT:  # Heat shimmer motes.
		count = 34  # Few dry rising glimmers.
	var viewport_size: Vector2 = size  # Logical screen bounds.
	for index: int in range(count):  # Create compact particle dictionaries.
		var speed: float = 0.0  # Fall/rise speed.
		var drift: float = 0.0  # Horizontal wind/drift.
		var radius: float = 1.0  # Snowflake radius.
		if weather == WorldSimulation.WEATHER_RAIN:  # Rain streak speed.
			speed = 980.0 + _rand_unit() * 520.0  # Heavy fast rain.
			drift = -120.0  # Slight wind.
		elif weather == WorldSimulation.WEATHER_STORM:  # Storm wind.
			speed = 1250.0 + _rand_unit() * 600.0  # Driving rain.
			drift = -430.0  # Strong side wind.
		elif weather == WorldSimulation.WEATHER_SNOW:  # Snow drift.
			speed = 75.0 + _rand_unit() * 105.0  # Gentle flakes.
			drift = -18.0 + _rand_unit() * 50.0  # Variable drift.
			radius = 1.8 + _rand_unit() * 3.2  # Varying flake sizes.
		elif weather == WorldSimulation.WEATHER_HEAT:  # Rising heat motes.
			speed = 24.0 + _rand_unit() * 38.0  # Slow rise.
			drift = -10.0 + _rand_unit() * 20.0  # Shimmer drift.
			radius = 0.8 + _rand_unit() * 1.4  # Tiny glints.
		_particles.append({"x": _rand_unit() * maxf(1.0, viewport_size.x), "y": _rand_unit() * maxf(1.0, viewport_size.y), "speed": speed, "drift": drift, "phase": _rand_unit() * TAU, "radius": radius})  # Compact state.


# Advances weather particles and lightning independently of gameplay input.
func _process(delta: float) -> void:  # Visual-only update; world clock is advanced by manager.
	if _manager == null or _manager.world_sim == null or _manager.camera == null:  # Wait until configured.
		return  # Nothing to render.
	var simulation: WorldSimulation = _manager.world_sim  # Synchronized world state.
	var weather: String = simulation.weather_id  # Active condition.
	if weather != _active_weather:  # Condition changed.
		_reset_particles(weather)  # Rebuild deterministic pool.
	_animation_time += delta  # Advance animation clock.
	var viewport_size: Vector2 = size  # Current logical screen.
	for particle: Dictionary in _particles:  # Move each lightweight particle.
		if weather == WorldSimulation.WEATHER_RAIN or weather == WorldSimulation.WEATHER_STORM:  # Falling diagonally.
			particle["y"] = float(particle["y"]) + float(particle["speed"]) * delta  # Fall.
			particle["x"] = float(particle["x"]) + float(particle["drift"]) * delta  # Wind.
			if float(particle["y"]) > viewport_size.y + 16.0:  # Wrapped below screen.
				particle["y"] = -16.0  # Restart above.
				particle["x"] = _rand_unit() * viewport_size.x  # New column.
			if float(particle["x"]) < -30.0:  # Wrapped left.
				particle["x"] = viewport_size.x + 20.0  # Reenter right.
		elif weather == WorldSimulation.WEATHER_SNOW:  # Floating flakes.
			particle["y"] = float(particle["y"]) + float(particle["speed"]) * delta  # Fall slowly.
			particle["x"] = float(particle["x"]) + (float(particle["drift"]) + sin(_animation_time * 1.8 + float(particle["phase"])) * 24.0) * delta  # Sway.
			if float(particle["y"]) > viewport_size.y + 8.0:  # Wrapped bottom.
				particle["y"] = -8.0  # Restart top.
				particle["x"] = _rand_unit() * viewport_size.x  # New column.
			if float(particle["x"]) < -12.0:  # Left wrap.
				particle["x"] = viewport_size.x + 12.0  # Right reentry.
			elif float(particle["x"]) > viewport_size.x + 12.0:  # Right wrap.
				particle["x"] = -12.0  # Left reentry.
		elif weather == WorldSimulation.WEATHER_HEAT:  # Rising dry motes.
			particle["y"] = float(particle["y"]) - float(particle["speed"]) * delta  # Heat rises.
			particle["x"] = float(particle["x"]) + (float(particle["drift"]) + sin(_animation_time * 2.1 + float(particle["phase"])) * 16.0) * delta  # Shimmer.
			if float(particle["y"]) < -8.0:  # Wrapped top.
				particle["y"] = viewport_size.y + 8.0  # Restart bottom.
				particle["x"] = _rand_unit() * viewport_size.x  # New column.
	var drift_speed: float = 5.0  # Cloud drift sunny.
	if weather == WorldSimulation.WEATHER_CLOUDY:  # Overcast clouds.
		drift_speed = 15.0  # Moderate wind.
	elif weather == WorldSimulation.WEATHER_RAIN:  # Rain clouds.
		drift_speed = 22.0  # Faster.
	elif weather == WorldSimulation.WEATHER_STORM:  # Storm clouds.
		drift_speed = 42.0  # Strong wind.
		_lightning_timer -= delta  # Count to next strike.
		if _lightning_timer <= 0.0:  # Lightning strike.
			_lightning_flash = 1.0  # Full flash.
			_lightning_timer = 3.4 + _rand_unit() * 4.8  # Irregular strikes.
			_make_lightning_bolt()  # Generate jagged visual bolt.
			if _thunder_player != null and _thunder_player.stream != null:  # Audio available.
				_thunder_player.pitch_scale = 0.84 + _rand_unit() * 0.28  # Slight natural variation.
				_thunder_player.play()  # Rolling thunder with lightning.
	else:  # Clear/cloud/rain/snow/heat storm timer reset.
		_lightning_timer = 2.2  # Next storm begins with early first strike.
	if _lightning_flash > 0.0:  # Decay flash.
		_lightning_flash = maxf(0.0, _lightning_flash - delta * 3.5)  # Quick double-flash decay.
	_cloud_drift = fposmod(_cloud_drift + drift_speed * delta, maxf(1.0, viewport_size.x + 500.0))  # Loop shadows seamlessly.
	_draw_accumulator += delta  # Accumulate repaint budget.
	var interval: float = _manager.performance.get_animation_interval() if _manager.performance != null else 0.0  # Existing adaptive safeguard.
	if _draw_accumulator >= interval:  # Full quality redraw every frame or throttled weather repaint.
		_draw_accumulator = 0.0  # Reset cadence.
		queue_redraw()  # Repaint atmosphere.


# Creates one jagged lightning bolt for the current flash.
func _make_lightning_bolt() -> void:  # Deterministic viewport-space shape.
	_lightning_bolt = PackedVector2Array()  # Clear previous bolt.
	var x: float = size.x * (0.16 + _rand_unit() * 0.68)  # Strike column.
	var bottom: float = size.y * (0.38 + _rand_unit() * 0.30)  # Reach into visible kingdom.
	var segments: int = 7  # Zigzag count.
	for index: int in range(segments + 1):  # Build path from sky top downward.
		var t: float = float(index) / float(segments)  # Progress.
		var jitter: float = (_rand_unit() - 0.5) * size.x * 0.055  # Jagged horizontal deviation.
		_lightning_bolt.append(Vector2(x + jitter * t, bottom * t - 10.0))  # Add segment vertex.


# Draws snow cover, ambient day/night tint, weather effects, particles and world status badge.
func _draw() -> void:  # All atmospheric visuals are UI screen-space overlays above map.
	if _manager == null or _manager.world_sim == null:  # Not configured.
		return  # Nothing to paint.
	var simulation: WorldSimulation = _manager.world_sim  # Clock/weather authority.
	var viewport: Vector2 = size  # Logical screen size.
	var screen: Rect2 = Rect2(Vector2.ZERO, viewport)  # Entire game map view.
	var snow_cover: float = simulation.get_snow_cover()  # Winter/snow ground covering.
	if snow_cover > 0.0:  # Ground snow beneath night lighting.
		draw_rect(screen, Color(0.82, 0.90, 1.0, snow_cover * 0.72))  # Transparent cold snow mantle.
	var weather: String = simulation.weather_id  # Active condition.
	if weather == WorldSimulation.WEATHER_CLOUDY or weather == WorldSimulation.WEATHER_RAIN or weather == WorldSimulation.WEATHER_STORM:  # Drifting cloud shadows.
		var s: float = clampf(minf(viewport.x / 1920.0, viewport.y / 1080.0), 0.5, 2.0)  # Shadow scale.
		var clouds: int = 4  # Cloud shadow count.
		for index: int in range(clouds):  # Large soft dark patches crossing terrain.
			var cx: float = fposmod(float(index) * viewport.x * 0.34 + _cloud_drift, viewport.x + 520.0 * s) - 260.0 * s  # Wrap.
			var cy: float = viewport.y * (0.18 + float(index % 3) * 0.24)  # Spread rows.
			draw_circle(Vector2(cx, cy), viewport.x * 0.15, Color(0.06, 0.075, 0.095, 0.085))  # Cloud shadow.
			draw_circle(Vector2(cx + 140.0 * s, cy + 30.0 * s), viewport.x * 0.11, Color(0.06, 0.075, 0.095, 0.07))  # Secondary lobe.
	draw_rect(screen, simulation.get_ambient_overlay())  # Whole-map day/night lighting.
	draw_rect(screen, simulation.get_weather_overlay())  # Whole-map weather mood tint.
	var s2: float = clampf(minf(viewport.x / 1920.0, viewport.y / 1080.0), 0.5, 2.0)  # Particle scale.
	var quality_cut: int = 1 if _manager.performance == null or _manager.performance.tier < PerformanceGovernor.TIER_SAVER else 2  # Reduce particle draw under heavy load while preserving weather.
	if weather == WorldSimulation.WEATHER_HEAT:  # Warm sun haze and rising dry shimmer.
		var sun_center: Vector2 = Vector2(viewport.x * 0.79, viewport.y * 0.19)  # High sun location.
		draw_circle(sun_center, 130.0 * s2, Color(1.0, 0.88, 0.48, 0.045))  # Broad sun glow.
		draw_circle(sun_center, 68.0 * s2, Color(1.0, 0.94, 0.66, 0.07))  # Bright hot sun disc.
	for index: int in range(_particles.size()):  # Draw active weather particles.
		if quality_cut == 2 and index % 2 == 1:  # Skip alternate particles in low-performance tiers.
			continue  # Still visibly raining/snowing.
		var particle: Dictionary = _particles[index]  # Particle state.
		var px: float = float(particle["x"])  # X position.
		var py: float = float(particle["y"])  # Y position.
		if weather == WorldSimulation.WEATHER_RAIN or weather == WorldSimulation.WEATHER_STORM:  # Rain streaks.
			var streak: float = 24.0 if weather == WorldSimulation.WEATHER_RAIN else 33.0  # Longer storm streaks.
			var wind_ratio: float = float(particle["drift"]) / maxf(1.0, float(particle["speed"]))  # Slant with wind.
			draw_line(Vector2(px, py), Vector2(px - streak * wind_ratio, py - streak), Color(0.69, 0.84, 1.0, 0.48 if weather == WorldSimulation.WEATHER_RAIN else 0.60), maxf(1.0, 1.1 * s2))  # Streak.
		elif weather == WorldSimulation.WEATHER_SNOW:  # Snowflakes.
			draw_circle(Vector2(px, py), float(particle["radius"]) * s2, Color(0.96, 0.98, 1.0, 0.78))  # White soft dot.
		elif weather == WorldSimulation.WEATHER_HEAT:  # Dry heat glints.
			draw_circle(Vector2(px, py), float(particle["radius"]) * s2, Color(1.0, 0.85, 0.45, 0.20))  # Shimmer mote.
	if _lightning_flash > 0.0:  # Lightning flash whitens sky/map briefly.
		draw_rect(screen, Color(0.84, 0.91, 1.0, _lightning_flash * 0.46))  # Lightning flash.
		if _lightning_bolt.size() >= 2:  # Draw branching bolt.
			draw_polyline(_lightning_bolt, Color(0.62, 0.80, 1.0, _lightning_flash * 0.30), 11.0 * s2, 1 == 1)  # Soft glow.
			draw_polyline(_lightning_bolt, Color(0.94, 0.98, 1.0, minf(1.0, _lightning_flash * 1.5)), 3.2 * s2, 1 == 1)  # White core.
	_draw_world_status_badge(simulation, viewport)  # Compact synchronized clock/season/weather badge.


# Draws readable top-right time, season, weather and temperature attached to environment UI.
func _draw_world_status_badge(simulation: WorldSimulation, viewport: Vector2) -> void:  # Player-facing world clock.
	var s: float = clampf(minf(viewport.x / 1920.0, viewport.y / 1080.0), 0.6, 2.0)  # Badge scale bounded for readability.
	var badge_width: float = minf(420.0 * s, viewport.x - 48.0 * s)  # Responsive compact width.
	if badge_width < 150.0:  # Tiny viewport fallback.
		return  # Omit decorative badge when unreadable.
	var badge_height: float = 76.0 * s  # Two text lines.
	var badge: Rect2 = Rect2(viewport.x - 24.0 * s - badge_width, 24.0 * s, badge_width, badge_height)  # Top-right clear of left nav/resources and right drawer.
	var style: StyleBoxFlat = StyleBoxFlat.new()  # Draw themed panel.
	style.bg_color = Color(0.065, 0.052, 0.043, 0.90)  # Dark translucent UI wood.
	style.border_color = Color("b29362")  # Brass border.
	style.set_border_width_all(maxi(1, int(round(1.4 * s))))  # Crisp.
	style.set_corner_radius_all(maxi(2, int(round(9.0 * s))))  # Rounded.
	draw_style_box(style, badge)  # Paint panel.
	var font: Font = ThemeDB.fallback_font  # Existing default game font.
	var fs: int = maxi(10, int(round(17.0 * s)))  # Readable badge text.
	var time_text: String = "%s  •  %s  •  %s" % [simulation.get_clock_text(), simulation.get_period_label(), simulation.get_season_label()]  # Clock & period & season.
	var weather_text: String = "%s  •  %s  •  Day %d" % [simulation.get_weather_label(), simulation.get_temperature_text(), simulation.day_index]  # Weather & temperature & day.
	var accent: Color = Color("f2e4c8")  # Default parchment text.
	if simulation.weather_id == WorldSimulation.WEATHER_STORM:  # Storm accent.
		accent = Color("9cc7f2")  # Electric blue.
	elif simulation.weather_id == WorldSimulation.WEATHER_SNOW:  # Snow accent.
		accent = Color("d8f1ff")  # Frost.
	elif simulation.weather_id == WorldSimulation.WEATHER_HEAT:  # Heat accent.
		accent = Color("ffd27a")  # Sun gold.
	elif simulation.weather_id == WorldSimulation.WEATHER_RAIN:  # Rain accent.
		accent = Color("b2d6eb")  # Rain blue.
	draw_string(font, Vector2(badge.position.x + 16.0 * s, badge.position.y + 31.0 * s), time_text, HORIZONTAL_ALIGNMENT_LEFT, badge.size.x - 32.0 * s, fs, accent)  # First line.
	draw_string(font, Vector2(badge.position.x + 16.0 * s, badge.position.y + 59.0 * s), weather_text, HORIZONTAL_ALIGNMENT_LEFT, badge.size.x - 32.0 * s, fs, Color("decba8"))  # Second line.
