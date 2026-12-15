class_name ContentBrowser
extends Control
## F2: browse every piece of content, edit its JSON, and save it as an
## override in user://mods/my_content/. Changes apply after "Save & Reload"
## without rebuilding the game.

var cats: ItemList
var ids: ItemList
var editor: TextEdit
var status: RichTextLabel
var cur_cat := ""
var cur_id := ""


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.015, 0.01, 0.9)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for s in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + s, 30)
	add_child(margin)
	var vb := VBoxContainer.new()
	margin.add_child(vb)
	vb.add_child(UIKit.heading("Content Browser", 32))
	vb.add_child(UIKit.label("Pick a category and entry, edit the JSON, then Save & Reload. Saved edits go to %s and override the built-in data. Esc closes." % ProjectSettings.globalize_path("user://mods/my_content"), 16, UIKit.MUTED))
	var hb := HBoxContainer.new()
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(hb)
	cats = ItemList.new()
	cats.custom_minimum_size = Vector2(220, 0)
	hb.add_child(cats)
	ids = ItemList.new()
	ids.custom_minimum_size = Vector2(300, 0)
	hb.add_child(ids)
	editor = TextEdit.new()
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	var hl := CodeHighlighter.new()
	hl.number_color = Color(0.85, 0.65, 0.45)
	hl.symbol_color = Color(0.6, 0.6, 0.6)
	hl.add_color_region("\"", "\"", Color(0.65, 0.8, 0.55))
	editor.syntax_highlighter = hl
	hb.add_child(editor)
	status = UIKit.rich("")
	vb.add_child(status)
	var bb := HBoxContainer.new()
	vb.add_child(bb)
	bb.add_child(UIKit.button("Save & Reload", _save, 220))
	bb.add_child(UIKit.button("Duplicate as new id", _duplicate, 260))
	bb.add_child(UIKit.button("Revert", func(): _show(cur_cat, cur_id), 160))
	bb.add_child(UIKit.button("Validate all", _validate, 200))
	bb.add_child(UIKit.button("Close", queue_free, 160))
	for c in Content.db.keys():
		cats.add_item(c)
	cats.item_selected.connect(func(i): _list(cats.get_item_text(i)))
	ids.item_selected.connect(func(i): _show(cur_cat, ids.get_item_text(i)))
	cats.select(0)
	_list(cats.get_item_text(0))
	cats.grab_focus()


func _list(cat: String) -> void:
	cur_cat = cat
	ids.clear()
	for id in Content.order.get(cat, []):
		ids.add_item(id)
	if ids.item_count > 0:
		ids.select(0)
		_show(cat, ids.get_item_text(0))


func _show(cat: String, id: String) -> void:
	cur_id = id
	var e: Dictionary = Content.db.get(cat, {}).get(id, {}).duplicate(true)
	var src: String = e.get("_source", "")
	e.erase("_source")
	editor.text = JSON.stringify(e, "  ", false)
	status.text = "[color=#8a8070]%s / %s  -  from %s[/color]" % [cat, id, src]


func _save() -> void:
	var j := JSON.new()
	if j.parse(editor.text) != OK:
		status.text = "[color=#e06040]JSON error line %d: %s[/color]" % [j.get_error_line(), j.get_error_message()]
		return
	if not (j.data is Dictionary) or not j.data.has("id"):
		status.text = "[color=#e06040]Entry must be an object with an \"id\".[/color]"
		return
	var path := Content.write_override(cur_cat, j.data)
	Content.load_all()
	cur_id = j.data["id"]
	_list(cur_cat)
	for i in ids.item_count:
		if ids.get_item_text(i) == cur_id:
			ids.select(i)
			_show(cur_cat, cur_id)
	status.text = "[color=#90c070]Saved to %s and reloaded.[/color] %s" % [ProjectSettings.globalize_path(path),
		"" if Content.errors.is_empty() else "[color=#e06040]%d content errors: %s[/color]" % [Content.errors.size(), Content.errors[0]]]
	if cur_cat == "areas":
		status.text += "  Use 'travel %s' in the console to visit it." % cur_id


func _duplicate() -> void:
	var j := JSON.new()
	if j.parse(editor.text) != OK:
		return
	var d: Dictionary = j.data
	d["id"] = str(d.get("id", "new")) + "_copy"
	if d.has("name"):
		d["name"] = str(d["name"]) + " (copy)"
	editor.text = JSON.stringify(d, "  ", false)
	status.text = "Edit the new id, then Save & Reload."


func _validate() -> void:
	Content.load_all()
	if Content.errors.is_empty():
		status.text = "[color=#90c070]All content valid. %s[/color]" % Content._summary()
	else:
		status.text = "[color=#e06040]%s[/color]" % "\n".join(Content.errors)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not editor.has_focus():
		queue_free()
		get_viewport().set_input_as_handled()
