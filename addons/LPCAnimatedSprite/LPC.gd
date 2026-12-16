@tool
class_name LPC extends RefCounted
## The whole LPC library, available to the running game.
##
## Every function can be called at any time. The first call opens the library in
## the background. Functions that return a value are coroutines: use `await`.
## They return in the same frame when the data is already in memory.

## Added to exported games by the plugin.
const BUNDLE := "res://lpc_library.zip"
const DOWNLOAD := "user://Universal-LPC.zip"
## Project setting for a library in another place.
const SETTING := "lpc/library_path"
## Colors that belong to the character and not to the piece.
const PERSONAL := ["body", "eye", "hair"]
## Time per frame to send textures to the GPU.
const UPLOAD_USEC := 4000
const Zip := preload("LPCZip.gd")

## Texture memory kept for pieces that nobody is wearing.
static var cache_mb := 256
## Limit the actions that are loaded, for example ["walk", "idle", "slash"].
## Empty loads every action. Set it before the first piece is loaded.
static var actions: Array = []

class Job extends RefCounted:
	var work: Callable
	var result: Variant
	var done := false

static var _catalogs := {}
static var _cache := {}
static var _cache_bytes := 0
static var _queue: Array[Job] = []
static var _mutex := Mutex.new()
static var _working := false
static var _task := -1

static func library_path() -> String:
	if FileAccess.file_exists(BUNDLE):
		return BUNDLE
	return str(ProjectSettings.get_setting(SETTING, DOWNLOAD))

## Open the library ahead of time, for example in a loading screen.
static func ready_library(body := "male") -> bool:
	return await _catalog(body) != null

## Pieces of a slot that fit the body: [{id, variant, label, slot, group}].
static func list(slot: String, body := "male") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var catalog := await _catalog(body)
	if catalog:
		for entry: Dictionary in catalog.items.get(slot, []):
			result.append({"id": entry.id, "variant": entry.variant, "label": entry.label, "slot": slot, "group": entry.group})
	return result

static func slots(body := "male") -> Array[String]:
	var result: Array[String] = []
	var catalog := await _catalog(body)
	if catalog:
		result.assign(catalog.items.keys())
	return result

## A small picture of the piece for inventories.
static func icon(slot: String, id: String, variant := "", body := "male") -> Texture2D:
	var catalog := await _catalog(body)
	var entry := catalog.find_item(slot, id, variant) if catalog else {}
	if entry.is_empty():
		return null
	return await _run(catalog.item_icon.bind(entry))

## Palettes accepted by a piece: {material: {name: Array[Color]}}.
static func colors(slot: String, id: String, body := "male") -> Dictionary:
	var result := {}
	var catalog := await _catalog(body)
	var entry := catalog.find_item(slot, id, "") if catalog else {}
	for material: String in entry.get("channels", {}):
		result[material] = catalog.palette.options(material, entry.channels[material])
	return result

## Load pieces ahead of time: preload_items({"weapon": ["id", ...]}).
static func preload_items(items: Dictionary, body := "male") -> bool:
	var catalog := await _catalog(body)
	if not catalog:
		return false
	var specs := []
	var complete := true
	for slot: String in items:
		for id: String in items[slot]:
			var entry := catalog.find_item(slot, id, "")
			if entry.is_empty():
				complete = false
			else:
				specs.append({"entry": entry, "colors": {}, "tint": Color.WHITE})
	await _build(catalog, specs)
	return complete

## Authors, licenses and links as Markdown. Without ids it covers the library.
static func credits(ids: Array = [], body := "male") -> String:
	var catalog := await _catalog(body)
	return await _run(catalog.credits.bind(ids)) if catalog else ""

## Forget everything, for example after replacing the library file.
static func close() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_catalogs.clear()
	_cache.clear()
	_cache_bytes = 0

## Slot -> parts for LPCAnimatedSprite2D.equip(). Unknown pieces are left out.
static func dress(requests: Dictionary, body := "male") -> Dictionary:
	var result := {}
	var catalog := await _catalog(body)
	if not catalog:
		return result
	var specs := {}
	for slot: String in requests:
		var request: Dictionary = requests[slot]
		var entry := catalog.find_item(slot, request.id, request.get("variant", ""))
		if entry.is_empty():
			push_warning("LPC: no piece %s for slot %s and body %s" % [request.id, slot, body])
			continue
		var colors := {}
		for source: Dictionary in [request.get("personal", {}), request.get("colors", {})]:
			for material: String in source:
				if entry.channels.has(material) and catalog.palette.materials.get(material, {}).has(source[material]):
					colors[material] = source[material]
		specs[slot] = {"entry": entry, "colors": colors, "tint": request.get("tint", Color.WHITE)}
	var built := await _build(catalog, specs.values())
	for i in built.size():
		if not built[i].is_empty():
			result[specs.keys()[i]] = built[i]
	return result

static func _catalog(body: String) -> LPCCatalog:
	if not _catalogs.has(body):
		var path := library_path()
		if body not in LPCCatalog.BODIES:
			push_error("LPC: unknown body type " + body)
			return null
		if not FileAccess.file_exists(path):
			push_error("LPC: library not found at %s. Click \"Download LPC\" in the LPC tab." % path)
			return null
		var source: LPCCatalog = null if _catalogs.is_empty() else _catalogs.values()[0]
		var opened: LPCCatalog = await _run(_open.bind(path, body, source))
		# Only the main thread writes here. Two requests may open the same body.
		if opened.items.is_empty():
			push_error("LPC: no pieces found in " + path)
		elif not _catalogs.has(body):
			_catalogs[body] = opened
	return _catalogs.get(body)

# Runs in the worker. Catalogs of other bodies share the file index.
static func _open(path: String, body: String, source: LPCCatalog) -> LPCCatalog:
	var catalog := LPCCatalog.new()
	catalog.runtime = true
	if not actions.is_empty():
		catalog.actions = actions
	if source:
		catalog.scan_body(source, body)
	else:
		catalog.scan(path, body)
	return catalog

static func _key(catalog: LPCCatalog, spec: Dictionary) -> String:
	var colors := {}
	for material: String in spec.colors:
		if catalog.palette.defaults.get(material) != spec.colors[material] or spec.entry.bases.has(material):
			colors[material] = spec.colors[material]
	return str([catalog.body_type, spec.entry.slot, spec.entry.id, spec.entry.variant, colors])

# Returns one array of parts per spec.
static func _build(catalog: LPCCatalog, specs: Array) -> Array:
	var missing := {}
	var found := {}
	for spec: Dictionary in specs:
		var key := _key(catalog, spec)
		if _cache.has(key):
			found[key] = _cache[key][0]
			# Most recently used pieces stay at the end.
			var item: Array = _cache[key]
			_cache.erase(key)
			_cache[key] = item
		else:
			missing[key] = spec
	if not missing.is_empty():
		var built: Dictionary = await _run(_build_all.bind(catalog, missing))
		for key: String in built:
			found[key] = built[key]
			_remember(key, built[key])
	var result := []
	for spec: Dictionary in specs:
		var parts: Array = found[_key(catalog, spec)].duplicate(true)
		for part: Dictionary in parts:
			if spec.tint != Color.WHITE:
				part.tint = spec.tint
			if not spec.colors.is_empty():
				part.colors = spec.colors.duplicate()
		result.append(parts)
	return result

static func _build_all(catalog: LPCCatalog, specs: Dictionary) -> Dictionary:
	var result := {}
	for key: String in specs:
		result[key] = catalog.resolve(specs[key].entry.slot, specs[key].entry, specs[key].colors)
	return result

static func _remember(key: String, parts: Array) -> void:
	if _cache.has(key):
		return
	var bytes := 0
	for part: Dictionary in parts:
		for texture: Texture2D in part.sheets.values() if part.has("sheets") else [part.texture]:
			bytes += texture.get_width() * texture.get_height() * 4
	_cache[key] = [parts, bytes]
	_cache_bytes += bytes
	while _cache_bytes > cache_mb * 1048576 and not _cache.is_empty():
		var oldest: String = _cache.keys()[0]
		_cache_bytes -= int(_cache[oldest][1])
		_cache.erase(oldest)

# One worker drains the queue, so the file and the catalogs are never shared
# by two jobs at once.
static func _run(work: Callable) -> Variant:
	var job := Job.new()
	job.work = work
	_mutex.lock()
	_queue.append(job)
	var start := not _working
	_working = true
	_mutex.unlock()
	if start:
		if _task >= 0:
			WorkerThreadPool.wait_for_task_completion(_task)
		_task = WorkerThreadPool.add_task(_drain, false, "LPC library")
	while not job.done:
		await (Engine.get_main_loop() as SceneTree).process_frame
	# Spread large uploads over several frames.
	var start_time := Time.get_ticks_usec()
	for texture in LPCCatalog.waiting(job.result):
		texture.upload()
		if Time.get_ticks_usec() - start_time > UPLOAD_USEC:
			await (Engine.get_main_loop() as SceneTree).process_frame
			start_time = Time.get_ticks_usec()
	return job.result

static func _drain() -> void:
	while true:
		_mutex.lock()
		var job: Job = _queue.pop_front() if not _queue.is_empty() else null
		if not job:
			_working = false
		_mutex.unlock()
		if not job:
			return
		job.result = job.work.call()
		job.done = true
