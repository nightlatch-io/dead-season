extends Node
## `godot -- --dev-shots=/out/dir` renders a set of screenshots for review.

var out := "user://shots"


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	print("shot ", name)


func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func run(dir: String) -> void:
	out = dir
	DirAccess.make_dir_recursive_absolute(out)
	var main := get_tree().get_first_node_in_group("main")
	await wait(6.0)
	await shot("01_title")
	var title := get_tree().get_first_node_in_group("title")
	if title == null:
		for n in get_tree().root.find_children("*", "", true, false):
			if n is TitleScreen:
				title = n
				break
	if title:
		var ng := NewGamePanel.new()
		title._sub(ng)
		await wait(1.0)
		await shot("01b_new_game")
		ng.queue_free()
		await wait(0.3)
		var up: Control = load("res://scripts/ui/update_panel.gd").new()
		title._sub(up)
		await wait(4.0)
		await shot("01c_updates")
		up.queue_free()
	if "--bar" in OS.get_cmdline_user_args():
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--size="):
				get_window().mode = Window.MODE_WINDOWED
				get_window().size = Vector2i(int(a.get_slice("=", 1).get_slice("x", 0)), int(a.get_slice("=", 1).get_slice("x", 1)))
		main.new_game("mara")
		await wait(6.0)
		await shot("bar_%dx%d" % [get_window().size.x, get_window().size.y])
		get_tree().quit()
		return
	if "--tutorial" in OS.get_cmdline_user_args():
		await _tutorial_tour(main)
		return
	main.new_game("tobias")
	await wait(1.0)
	var game: Node = get_tree().get_first_node_in_group("game_world")
	DevConsole.commands["build"]["cb"].call(["palisade", "2"])
	DevConsole.commands["build"]["cb"].call(["watchtower", "2"])
	DevConsole.commands["build"]["cb"].call(["garden", "2"])
	DevConsole.commands["build"]["cb"].call(["smokehouse", "1"])
	DevConsole.commands["build"]["cb"].call(["workshop", "1"])
	GameState.set_time(1, 10.0 * 60)
	GameState.set_weather("clear")
	await wait(5.0)
	await shot("02_homestead_day")
	var g0: Node = get_tree().get_first_node_in_group("game_world")
	g0.open_map()
	await wait(1.0)
	await shot("02b_map")
	g0.close_menus_for_test()
	await wait(0.3)
	GameState.set_time(1, 18.3 * 60)
	await wait(5.0)
	await shot("03_homestead_dusk")
	game.travel_to("outskirts")
	await wait(4.0)
	GameState.set_time(GameState.day, 11.0 * 60)
	await wait(4.0)
	await shot("04_outskirts")
	game.travel_to("market")
	await wait(2.0)
	GameState.set_time(GameState.day, 13.0 * 60)
	await wait(4.0)
	game.hud.loot_popup({"canned_beans": 2, "scrap": 3, "bandage": 1}, {})
	await wait(0.5)
	await shot("04b_market_day_loot")
	game.local_player.add_to_pack("canned_beans", 2)
	game.local_player.add_to_pack("bottled_water", 3)
	game.local_player.add_to_pack("bandage", 2)
	game.show_menu(InventoryMenu.new())
	await wait(1.0)
	await shot("04c_inventory")
	game.close_menus_for_test()
	GameState.set_time(GameState.day, 21.5 * 60)
	GameState.set_weather("rain")
	game.local_player.light_on = true
	await wait(6.0)
	await shot("05_market_night_rain")
	game.load_area("chapel", Vector2.INF)
	GameState.set_time(GameState.day, 16.0 * 60)
	GameState.set_weather("fog")
	await wait(5.0)
	await shot("06_chapel_fog")
	DevConsole.commands["season"]["cb"].call(["winter"])
	GameState.set_time(GameState.day, 12.0 * 60)
	GameState.set_weather("snow")
	game.load_area("homestead", Vector2.INF)
	await wait(10.0)
	await shot("07_homestead_winter")
	game.show_menu(HomesteadMenu.new())
	await wait(1.0)
	await shot("08_planning_table")
	game.close_menus_for_test()
	game.show_menu(JournalMenu.new())
	game.open_menu.tabs.current_tab = 1
	await wait(1.0)
	await shot("09_journal_seasons")
	game.close_menus_for_test()
	game.open_pause()
	await wait(0.5)
	game.open_menu.add_child(OptionsPanel.new())
	await wait(1.0)
	await shot("10_options")
	get_tree().quit()


func _tutorial_tour(main: Node) -> void:
	Settings._set_pad(true)  # show the controller icons
	main.new_game("tobias")
	await wait(1.0)
	var game: Node = get_tree().get_first_node_in_group("game_world")
	game.start_tutorial()
	await wait(6.0)
	await shot("t1_move")
	var t: Node = game.tutorial
	t._show(t.S_GOTO)
	await wait(1.5)
	await shot("t2_goto_marker")
	game.local_player.global_position = t._marker_pos
	await wait(1.0)
	t._show(t.S_SEARCH)
	await wait(1.5)
	await shot("t3_crate")
	game.on_interact(t._crate, game.local_player)
	await wait(4.0)
	t._show(t.S_USE)
	game.show_menu(InventoryMenu.new())
	await wait(1.0)
	await shot("t4_pack_use")
	game.close_menus_for_test()
	t._show(t.S_LISTEN)
	await wait(2.0)
	await shot("t5_listen")
	t._show(t.S_WALKER)
	await wait(3.0)
	await shot("t6_walker_far")
	if t._zombie and is_instance_valid(t._zombie) and t._zombie.name in game.npcs:
		game.damage_zombie_host(t._zombie.name, 999.0, Vector3.FORWARD, 0.0, 1)
	await wait(3.0)
	game.local_player.global_position = t._zombie_pos + Vector3(2.0, 0, 2.0)
	await wait(1.5)
	await shot("t7_bag")
	t._show(t.S_END)
	await wait(1.0)
	await shot("t8_end")
	game.close_menus_for_test()
	game.show_menu(TravelMenu.new())
	await wait(1.0)
	await shot("t9_crew")
	get_tree().quit()
