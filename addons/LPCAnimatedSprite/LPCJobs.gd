@tool
extends RefCounted

# One reader per picker. The ZIP reader and the texture cache are never used by two jobs at once.
var _thread := Thread.new()
var _pending := {}
var _active := ""
var _finish: Callable
var _owner: Object

func submit(key: String, work: Callable, finish: Callable) -> void:
	cancel(key)
	_pending[key] = [work, finish, work.get_object()]
	_start_next()

func cancel(key: String) -> void:
	_pending.erase(key)
	if key == _active:
		_finish = Callable()

func clear() -> void:
	for key in _pending.keys():
		if key != "save":
			_pending.erase(key)
	if _active != "save":
		_finish = Callable()

func running() -> bool:
	return _thread.is_started() or not _pending.is_empty()

func busy() -> bool:
	return _finish.is_valid() or not _pending.is_empty()

func has(key: String) -> bool:
	return (_active == key and _finish.is_valid()) or _pending.has(key)

func poll() -> void:
	if _thread.is_alive():
		return
	_finish_current()
	_start_next()

func _finish_current() -> void:
	if _thread.is_started():
		var result: Variant = _thread.wait_to_finish()
		_owner = null
		var callback := _finish
		_finish = Callable()
		_active = ""
		if callback.is_valid():
			for texture in LPCCatalog.waiting(result):
				texture.upload()
			callback.call(result)

func _start_next() -> void:
	if _thread.is_started() or _pending.is_empty():
		return
	_active = _pending.keys()[0]
	var task: Array = _pending[_active]
	_pending.erase(_active)
	_finish = task[1]
	_owner = task[2]
	var error := _thread.start(task[0])
	if error != OK:
		push_error("LPC: " + error_string(error))
		_finish = Callable()
		_owner = null
		_active = ""

func close() -> void:
	clear()
	while running():
		_start_next()
		_finish_current()
	_owner = null
	_active = ""
