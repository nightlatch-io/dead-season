class_name DeathScreen
extends GameMenu
## Shown when your survivor dies: carry on as someone else, or it's over.


func min_size() -> Vector2:
	return Vector2(640, 0)


func build() -> void:
	var dead_name: String = me().sdef.get("name", "Your survivor") if me() else "Your survivor"
	body.add_child(UIKit.heading("%s has fallen" % dead_name, 38))
	var free := []
	for sid in GameState.living_survivors():
		var owner := GameState.survivor_controlled_by(sid)
		if owner == 0 or owner == Net.my_id():
			if not (me() and sid == me().survivor_id):
				free.append(sid)
	if free.is_empty():
		body.add_child(UIKit.label("No one is left to carry on. The homestead falls silent.", 22))
		Narrator.say("No one is left to carry on. The homestead falls silent.", true)
		if SaveSystem.latest_slot() != "":
			body.add_child(UIKit.button("Load Last Save", func():
				get_tree().paused = false
				get_tree().get_first_node_in_group("main").load_and_start(SaveSystem.latest_slot())))
		body.add_child(UIKit.button("Return to Title", func():
			get_tree().paused = false
			get_tree().get_first_node_in_group("main").to_title()))
		return
	body.add_child(UIKit.label("Who carries on?", 24))
	Narrator.say("Their pack is lost. Choose who carries on from the homestead.", true)
	for sid in free:
		var sd := Content.get_entry("survivors", sid)
		var pick := func():
			var g := game
			queue_free()
			g.respawn_as(sid)
		var b := UIKit.button("%s  -  %s" % [sd.get("name", sid), sd.get("trait", {}).get("name", "")], pick, 560)
		body.add_child(b)


func close() -> void:
	pass  # must choose
