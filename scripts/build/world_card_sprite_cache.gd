extends Node  # Runtime-only atlas cache that bakes repeated procedural world cards into reusable 2D textures.
class_name WorldCardSpriteCache  # Cuts thousands of repeated vector draw calls down to one textured quad per card.

const SUPERSAMPLE: float = 4.0  # Four texels per world unit gives crisp cards beyond the initial camera zoom.
const SETTLE_FRAMES: int = 2  # Let each off-screen render target settle before reading its texture.


# Tiny procedural canvas that paints exactly one complete card into a transparent SubViewport.
class CardPainter extends Node2D:  # Runtime-only drawing surface, never added to the playable world.
	var kind: String = ""  # entry or building.
	var entry: MenuEntry = null  # Menu-backed card definition.
	var definition: BuildingDefinition = null  # Building card definition.
	var footprint: Vector2 = Vector2(64.0, 64.0)  # Native card footprint in world units.
	var turns: int = 0  # Building quarter-turn orientation.

	# Stores one validated request before the canvas requests its single draw.
	func prepare_entry(info: MenuEntry, size: Vector2) -> void:  # Entry-backed human/animal/food/resource card.
		kind = "entry"  # Select entry art.
		entry = info  # Store reusable definition.
		footprint = size  # Native footprint at scale one.
		queue_redraw()  # Request paint after entering tree.

	# Stores one completed building request before drawing.
	func prepare_building(target: BuildingDefinition, size: Vector2, rotation_turns: int) -> void:  # Building card.
		kind = "building"  # Select building art.
		definition = target  # Store reusable definition.
		footprint = size  # Native footprint.
		turns = rotation_turns  # Preserve rotation in baked art.
		queue_redraw()  # Request paint after entering tree.

	# Reuses the existing procedural illustrations at full opacity; runtime modulates cached textures for ghosts.
	func _draw() -> void:  # Executes inside the transparent off-screen viewport.
		if kind == "entry" and entry != null:  # Entry-backed map card.
			WorldEntityArt.draw_entry_card(self, Vector2.ZERO, footprint, entry, 1.0)  # Paint text, icon and parchment backing.
		elif kind == "building" and definition != null:  # Completed building card.
			WorldEntityArt.draw_building_card(self, Vector2.ZERO, footprint, definition, turns, 1.0, 1.0)  # Paint complete building at native opacity.


var _layer: CanvasItem = null  # World layer that requests and consumes baked cards.
var _enabled: int = 1  # Disabled safely under the headless dummy renderer where viewport textures cannot bake.
var _baked: Dictionary = {}  # Stable card key to {"texture": Texture2D, "extent": float}.
var _pending: Array[Dictionary] = []  # Queued first-time cards awaiting a bake slot.
var _pending_keys: Dictionary = {}  # O(1) duplicate request prevention for queued/baking keys.
var _views: Array[SubViewport] = []  # Live render targets retained because ViewportTextures remain owned by them.
var _job: Dictionary = {}  # Current baking job.
var _job_key: String = ""  # Current job cache key.
var _job_age: int = 0  # Frames elapsed since current job entered tree.


# Binds cache redraw notifications to its owning world layer.
func configure(layer: CanvasItem) -> void:  # Called once when the world layer installs.
	_layer = layer  # Keep layer reference for redraw after a new texture is ready.
	if DisplayServer.get_name() == "headless":  # Dummy headless renderer cannot produce viewport pixels.
		_enabled = 0  # Keep plain procedural fallback for deterministic headless tests.
		set_process(0)  # No jobs will be queued.


# Returns a cached completed building texture, requesting its one-time bake on first use.
func get_building_texture(definition: BuildingDefinition, footprint: Vector2, turns: int) -> Texture2D:  # Completed buildings only.
	if _enabled == 0 or definition == null:  # Fallback path.
		return null  # Caller paints procedural art.
	var key: String = "building|%s|%s|%s|%s|%s|%s" % [definition.id, turns, footprint, definition.style, definition.roof_color.to_html(0), definition.wall_color.to_html(0)]  # Visual-identity cache key.
	return _request(key, "building", definition, footprint, turns)  # Queue or reuse.


# Returns a cached entry texture, requesting its one-time bake on first use.
func get_entry_texture(info: MenuEntry, footprint: Vector2) -> Texture2D:  # Human, animal, food, resource and wandering-unit cards.
	if _enabled == 0 or info == null:  # Fallback path.
		return null  # Caller paints procedural art.
	var key: String = "entry|%s|%s|%s|%s|%s" % [info.id, footprint, info.icon, info.tint.to_html(0), info.display_name]  # Visual-identity cache key.
	return _request(key, "entry", info, footprint, 0)  # Queue or reuse.


# Resolves a baked texture or queues one unique request.
func _request(key: String, kind: String, payload: Variant, footprint: Vector2, turns: int) -> Texture2D:  # Shared entry/building lookup.
	if _baked.has(key):  # Existing texture.
		return (_baked[key] as Dictionary)["texture"] as Texture2D  # Reuse with zero draw-call expansion.
	if not _pending_keys.has(key):  # Not already queued or baking.
		_pending_keys[key] = 1  # Mark unique pending identity.
		_pending.append({"key": key, "kind": kind, "payload": payload, "footprint": footprint, "turns": turns})  # Store immutable bake data.
	return null  # First frames use existing procedural fallback.


# Draws one cached entry as a single textured quad with runtime opacity for translucent drag ghosts.
func draw_entry(canvas: CanvasItem, center: Vector2, footprint: Vector2, info: MenuEntry, opacity: float) -> int:  # Integer one when cached draw succeeded.
	var texture: Texture2D = get_entry_texture(info, footprint)  # Reuse/request baked card.
	if texture == null:  # Not ready yet.
		return 0  # Caller uses procedural fallback.
	var record: Dictionary = _baked[_entry_key(info, footprint)] if _baked.has(_entry_key(info, footprint)) else {}  # Resolve stored extent.
	var extent: float = float(record.get("extent", maxf(footprint.x, footprint.y)))  # Square world canvas represented by the texture.
	canvas.draw_texture_rect(texture, Rect2(center - Vector2(extent, extent) * 0.5, Vector2(extent, extent)), 1 == 0, Color(1.0, 1.0, 1.0, opacity))  # One draw command, runtime alpha modulation.
	return 1  # Successfully drawn.


# Draws one cached completed building card as a single textured quad.
func draw_building(canvas: CanvasItem, center: Vector2, footprint: Vector2, definition: BuildingDefinition, turns: int, opacity: float, progress: float) -> int:  # Unfinished buildings stay procedural for exact stage art.
	if progress < 0.9999:  # Construction stages/progress are continuous and should not be baked.
		return 0  # Caller draws live construction illustration.
	var texture: Texture2D = get_building_texture(definition, footprint, turns)  # Reuse/request completed building.
	if texture == null:  # Not ready yet.
		return 0  # Caller uses procedural fallback.
	var key: String = "building|%s|%s|%s|%s|%s|%s" % [definition.id, turns, footprint, definition.style, definition.roof_color.to_html(0), definition.wall_color.to_html(0)]  # Same key as request.
	var extent: float = float((_baked[key] as Dictionary).get("extent", maxf(footprint.x, footprint.y)))  # Stored square canvas extent.
	canvas.draw_texture_rect(texture, Rect2(center - Vector2(extent, extent) * 0.5, Vector2(extent, extent)), 1 == 0, Color(1.0, 1.0, 1.0, opacity))  # Single quad with alpha modulation.
	return 1  # Successfully drawn.


# Builds an entry key separately for draw lookup without allocating a duplicate request.
func _entry_key(info: MenuEntry, footprint: Vector2) -> String:  # Matches get_entry_texture key.
	return "entry|%s|%s|%s|%s|%s" % [info.id, footprint, info.icon, info.tint.to_html(0), info.display_name]  # Stable visual key.


# Runs one small card bake at a time to avoid startup hitches.
func _process(_delta: float) -> void:  # Amortized texture preparation.
	if _enabled == 0:  # Headless or detached.
		return  # Nothing to bake.
	if _job.is_empty():  # Ready for the next queued card.
		if _pending.is_empty():  # No work remains.
			return  # Idle with zero overhead.
		_start_job(_pending.pop_front() as Dictionary)  # Begin one bake.
	_job_age += 1  # Advance settle counter.
	if _job_age < SETTLE_FRAMES:  # Let viewport render its transparent target.
		return  # Wait for next frame.
	var viewport: SubViewport = _job["viewport"] as SubViewport  # Active render target.
	var texture: Texture2D = viewport.get_texture()  # Resulting viewport texture.
	if texture != null and texture.get_width() > 0:  # Valid render target.
		_baked[_job_key] = {"texture": texture, "extent": float(_job["extent"])}  # Publish cached quad.
	_pending_keys.erase(_job_key)  # Clear request marker.
	_job = {}  # Finish current job.
	_job_key = ""  # Clear job key.
	_job_age = 0  # Reset settle count.
	if _layer != null and is_instance_valid(_layer):  # Layer still live.
		_layer.queue_redraw()  # Switch this frame to the compact cached draw path.


# Creates one transparent, input-free off-screen viewport containing the procedural painter.
func _start_job(job: Dictionary) -> void:  # Called from _process only.
	_job = job  # Track current work.
	_job_key = str(job["key"])  # Cache destination key.
	_job_age = 0  # Start settle count.
	var footprint: Vector2 = job["footprint"] as Vector2  # Native card size.
	var resolution: int = int(ceil(maxf(footprint.x, footprint.y) * SUPERSAMPLE))  # Crisp square bake resolution.
	var viewport: SubViewport = SubViewport.new()  # Off-screen GPU target.
	viewport.name = "CardBake"  # Readable scene-tree helper name.
	viewport.size = Vector2i(resolution, resolution)  # Crisp enough for close zoom.
	viewport.transparent_bg = 1 == 1  # Transparent card background.
	viewport.disable_3d = 1 == 1  # Strictly 2D bake.
	viewport.gui_disable_input = 1 == 1  # Never receives input.
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE  # Render exactly once, zero per-frame GPU cost afterwards.
	viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS  # Clear transparent first.
	add_child(viewport)  # Enter runtime cache subtree.
	_views.append(viewport)  # Retain target for its lifetime because texture is viewport-owned.
	var painter: CardPainter = CardPainter.new()  # Temporary vector paint canvas.
	painter.position = Vector2(float(resolution), float(resolution)) * 0.5  # Center native 64–96 unit drawing in viewport.
	painter.scale = Vector2(SUPERSAMPLE, SUPERSAMPLE)  # Supersample text and outlines uniformly.
	viewport.add_child(painter)  # Build painter inside viewport.
	if str(job["kind"]) == "building":  # Building card request.
		painter.prepare_building(job["payload"] as BuildingDefinition, footprint, int(job["turns"]))  # Paint completed building.
	else:  # Entry-backed card request.
		painter.prepare_entry(job["payload"] as MenuEntry, footprint)  # Paint human/animal/food/resource/unit card.
	_job["viewport"] = viewport  # Store for completion.
	_job["extent"] = float(resolution) / SUPERSAMPLE  # World-space square represented by full texture.
