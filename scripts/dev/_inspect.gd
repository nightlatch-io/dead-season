extends SceneTree
func _init():
	var lib := CharModel.library()
	var s := ""
	for n in lib.get_animation_list():
		s += "%s %.2f%s, " % [n, lib.get_animation(n).length, "L" if lib.get_animation(n).loop_mode != 0 else ""]
	print(s)
	quit()
