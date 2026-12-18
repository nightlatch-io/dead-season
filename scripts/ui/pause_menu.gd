class_name PauseMenu
extends GameMenu
## Pause: resume, save to a slot, load, options, journal, open co-op, quit.

var slots_box: VBoxContainer


func min_size() -> Vector2:
	return Vector2(560, 0)


func build() -> void:
	body.add_child(UIKit.heading("Paused", 40))
	body.add_child(UIKit.label("Day %d · %s · %s" % [GameState.day, GameState.season().get("name", ""), GameState.clock_text()], 18, UIKit.MUTED))
	body.add_child(UIKit.button("Resume", close))
	var save_btn := UIKit.button("Save Game", _toggle_slots)
	save_btn.disabled = not Net.is_host()
	body.add_child(save_btn)
	slots_box = VBoxContainer.new()
	slots_box.visible = false
	body.add_child(slots_box)
	var load_btn := UIKit.button("Load Game", func(): add_child(LoadPanel.new()))
	load_btn.disabled = Net.is_online() and not Net.is_host()
	body.add_child(load_btn)
	body.add_child(UIKit.button("Journal", func():
		var g := game
		queue_free()
		g.show_menu(JournalMenu.new())))
	body.add_child(UIKit.button("Options", func(): add_child(OptionsPanel.new())))
	if game and is_instance_valid(game.tutorial) and game.tutorial.is_inside_tree():
		body.add_child(UIKit.button("Skip Tutorial", func():
			game.tutorial.finish()
			close()))
	if Net.is_host() and not Net.is_online():
		body.add_child(UIKit.button("Open Game to Co-op", _open_coop))
	elif Net.is_online():
		var who := ", ".join(Net.peers.values().map(func(p): return p["name"]))
		body.add_child(UIKit.label("Co-op: %s" % (who if who != "" else "waiting for players..."), 18, UIKit.MUTED))
	body.add_child(UIKit.button("Quit to Title", func():
		get_tree().paused = false
		get_tree().get_first_node_in_group("main").to_title()))
	body.add_child(UIKit.button("Quit to Desktop", func():
		if Net.is_host() and GameState.active:
			SaveSystem.autosave("quit")
		get_tree().quit()))
	# down from Quit wraps to Resume and back
	UIKit.wrap_column(body.get_children().filter(func(c): return c is Button))


func _toggle_slots() -> void:
	slots_box.visible = not slots_box.visible
	UIKit.clear(slots_box)
	if not slots_box.visible:
		return
	for slot in ["quicksave"] + SaveSystem.SLOTS:
		var m := SaveSystem.read_meta(slot)
		var label := "%s  -  %s" % [SaveSystem.slot_label(slot), ("Day %s %s, %s" % [m.get("day", "?"), m.get("season", ""), m.get("survivor", "")]) if not m.is_empty() else "empty"]
		var do_save := func():
			SaveSystem.save_game(slot)
			_toggle_slots()
		var b := UIKit.button(label, do_save, 520)
		b.add_theme_font_size_override("font_size", 16)
		slots_box.add_child(b)
	UIKit.focus_first(slots_box)


func _open_coop() -> void:
	var err := Net.host_game(Net.DEFAULT_PORT, true)
	if err != "":
		GameState.notify.emit(err, "danger")
		return
	GameState.notify.emit("Hosting on UDP port %d. LAN players will see you in Join Game." % Net.DEFAULT_PORT, "net")
	Net.upnp_result.connect(func(t): GameState.notify.emit(t, "net"), CONNECT_ONE_SHOT)
	close()
