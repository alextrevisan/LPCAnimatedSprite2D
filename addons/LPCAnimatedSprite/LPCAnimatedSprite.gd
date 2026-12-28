@tool
extends EditorPlugin

const Picker := preload("CharacterPicker.gd")
const Export := preload("LPCExport.gd")
var exporter := Export.new()
var inspector: Inspector
var picker: Picker
var target: LPCAnimatedSprite2D

class Inspector extends EditorInspectorPlugin:
	signal requested(node: LPCAnimatedSprite2D)

	func _can_handle(object: Object) -> bool:
		return object is LPCAnimatedSprite2D

	func _parse_begin(object: Object) -> void:
		var button := Button.new()
		button.text = "Build LPC Character"
		button.icon = EditorInterface.get_base_control().get_theme_icon("AnimatedSprite2D", "EditorIcons")
		button.pressed.connect(requested.emit.bind(object))
		add_custom_control(button)

func _has_main_screen() -> bool:
	return DisplayServer.get_name() != "headless"

func _get_plugin_name() -> String:
	return "LPC"

func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_editor_theme().get_icon("AnimatedSprite2D", "EditorIcons")

func _enter_tree() -> void:
	if not ProjectSettings.has_setting(LPC.SETTING):
		ProjectSettings.set_setting(LPC.SETTING, LPC.DOWNLOAD)
	ProjectSettings.set_initial_value(LPC.SETTING, LPC.DOWNLOAD)
	ProjectSettings.add_property_info({"name": LPC.SETTING, "type": TYPE_STRING, "hint": PROPERTY_HINT_GLOBAL_FILE, "hint_string": "*.zip"})
	add_export_plugin(exporter)
	if not _has_main_screen():
		return
	picker = Picker.new()
	picker.hide()
	EditorInterface.get_editor_main_screen().add_child(picker)
	picker.apply_requested.connect(_apply)
	picker.reset_requested.connect(_reload)
	inspector = Inspector.new()
	inspector.requested.connect(_open)
	add_inspector_plugin(inspector)
	EditorInterface.get_selection().selection_changed.connect(_selection)
	scene_changed.connect(_scene_changed)

func _exit_tree() -> void:
	remove_export_plugin(exporter)
	if inspector == null:
		return
	EditorInterface.get_selection().selection_changed.disconnect(_selection)
	remove_inspector_plugin(inspector)
	if is_instance_valid(picker):
		picker.queue_free()

func _make_visible(active: bool) -> void:
	if not is_instance_valid(picker):
		return
	picker.visible = active
	if active:
		_selection()

func _scene_changed(_root: Node) -> void:
	target = null
	if picker.visible:
		_selection()

func _selection() -> void:
	if not picker.visible:
		return
	var nodes := EditorInterface.get_selection().get_selected_nodes()
	var selected: LPCAnimatedSprite2D
	if nodes.size() == 1 and nodes[0] is LPCAnimatedSprite2D:
		selected = nodes[0]
	if selected != target or not picker.initialized:
		target = selected
		_reload()

func _open(node: LPCAnimatedSprite2D) -> void:
	EditorInterface.set_main_screen_editor("LPC")
	if target != node:
		target = node
		_reload()

func _reload() -> void:
	picker.open_character(target if is_instance_valid(target) else null)

func _apply(packed: LPCAppearance) -> void:
	if not is_instance_valid(target) or not target.is_inside_tree():
		return
	var undo := get_undo_redo()
	undo.create_action("Build LPC Character", UndoRedo.MERGE_DISABLE, target)
	undo.add_do_property(target, &"catalog_path", picker.catalog.root)
	undo.add_undo_property(target, &"catalog_path", target.catalog_path)
	undo.add_do_property(target, &"appearance", packed)
	undo.add_undo_property(target, &"appearance", target.appearance)
	undo.add_do_method(self, &"_sync_editor", target)
	undo.add_undo_method(self, &"_sync_editor", target)
	undo.commit_action()

func _sync_editor(node: LPCAnimatedSprite2D) -> void:
	if node == target and is_instance_valid(picker):
		picker.sync_node(node)
