class_name NoteView
extends GameMenu
## Shows a note, letter or story beat.

var text := ""


func _init(t := "") -> void:
	super()
	text = t


func min_size() -> Vector2:
	return Vector2(640, 0)


func build() -> void:
	var r := UIKit.rich(text)
	r.custom_minimum_size = Vector2(600, 0)
	body.add_child(r)
	body.add_child(UIKit.button("Close", close))
