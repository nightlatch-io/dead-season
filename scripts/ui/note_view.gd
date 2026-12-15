class_name NoteView
extends GameMenu
## Shows a note, letter or story beat in large type and reads it aloud.
## Closing stops the voice; R3 / N replays it.

var text := ""
var speak: Array = []
var portrait_id := ""
var portrait_def: Dictionary = {}


func _init(t := "", spoken = null, who := "", who_def := {}) -> void:
	super()
	text = t
	speak = spoken if spoken is Array else [t]
	portrait_id = who
	portrait_def = who_def


func min_size() -> Vector2:
	return Vector2(760, 0)


func build() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	body.add_child(row)
	if portrait_id != "":
		var tex := Portraits.get_tex(portrait_id, portrait_def)
		if tex:
			var t := TextureRect.new()
			t.texture = tex
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			t.custom_minimum_size = Vector2(180, 180)
			row.add_child(t)
	var r := UIKit.rich(text)
	r.custom_minimum_size = Vector2(540 if portrait_id != "" else 700, 0)
	r.add_theme_font_size_override("normal_font_size", 26)
	r.add_theme_font_size_override("bold_font_size", 30)
	r.add_theme_font_size_override("italics_font_size", 24)
	row.add_child(r)
	var hint := UIKit.label("%s replay voice" % Settings.prompt("narrate"), 17, UIKit.MUTED)
	body.add_child(hint)
	body.add_child(UIKit.button("Close", close))
	Narrator.say_all(speak, true)


func close() -> void:
	Narrator.stop()
	super()
