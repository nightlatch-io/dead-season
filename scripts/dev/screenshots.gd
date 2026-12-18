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


## Dev runs render in a window parked past the right edge of the desktop, so
## they don't cover whatever the user is watching (--onscreen to see it).
func _offscreen() -> void:
	if "--onscreen" in OS.get_cmdline_user_args():
		return
	var w := get_window()
	w.mode = Window.MODE_WINDOWED
	w.unfocusable = true
	w.size = Vector2i(1920, 1080)
	var right := 0
	for i in DisplayServer.get_screen_count():
		right = maxi(right, DisplayServer.screen_get_position(i).x + DisplayServer.screen_get_size(i).x)
	w.position = Vector2i(right + 64, 0)
	# The window manager may pull it back on screen: also keep it under every
	# other window and out of the taskbar (wmctrl, when installed).
	await get_tree().process_frame
	var xid := DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE)
	if xid != 0 and OS.get_name() == "Linux":
		var hexid := "0x%x" % xid
		OS.execute("wmctrl", ["-i", "-r", hexid, "-b", "add,below,skip_taskbar"])
		OS.execute("wmctrl", ["-i", "-r", hexid, "-e", "0,%d,0,-1,-1" % (right + 64)])
		# hand focus back to the window the user had on top
		OS.execute("sh", ["-c", "for w in $(xprop -root _NET_CLIENT_LIST_STACKING | tr -d ',' | cut -d'#' -f2); do " +
			"[ \"$(xprop -id $w _NET_WM_NAME 2>/dev/null | grep -c 'Dead Season')\" = 0 ] && top=$w; done; " +
			"[ -n \"$top\" ] && wmctrl -i -a $top"])


func run(dir: String) -> void:
	out = dir
	DirAccess.make_dir_recursive_absolute(out)
	await _offscreen()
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
	if "--steam" in OS.get_cmdline_user_args():
		await _steam_tour(main)
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bench"):
			await load("res://scripts/dev/bench.gd").run(self, main, a)
			get_tree().quit()
			return
	if "--art" in OS.get_cmdline_user_args():
		await _art_tour(main)
		return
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
	if "--wall-tour" in OS.get_cmdline_user_args():
		await _wall_tour(main)
		get_tree().quit()
		return
	if "--gear-tour" in OS.get_cmdline_user_args():
		await _gear_tour(main)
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


## Fixed views for judging the art: the same spots every run, for before/after.
const ART_SPOTS := [
	["homestead", Vector3(-22, 0, 14), "a1_barn"],
	["homestead", Vector3(-2, 0, 36), "a2_lane_car"],
	["homestead", Vector3(20, 0, 10), "a3_watertower"],
	["market", Vector3(0, 0, 2), "a4_market"],
	["market", Vector3(-24, 0, 2), "a5_market_west"],
	["market", Vector3(-12, 0, -4), "a5b_shop_front"],
	["market", Vector3(20, 0, 14), "a5c_square"],
	["outskirts", Vector3(0, 0, 10), "a6_outskirts"],
	["outskirts", Vector3(-6, 0, -26), "a7_gas"],
	["chapel", Vector3(0, 0, 18), "a8_chapel"],
	["outskirts", Vector3(-22, 0, -20), "a13_containers"],
	["outskirts", Vector3(12, 0, -10), "a14_pickup"],
	["market", Vector3(-20, 0, -6), "a15_help_label"],
	["market", Vector3(-16, 0, -13.5), "a9_inside_shop"],
	["market", Vector3(-16, 0, -8.3), "a10_under_awning"],
	["outskirts", Vector3(-5.5, 0, 2), "a11_under_canopy"],
	["outskirts", Vector3(-14, 0, 2), "a12_inside_gas"],
	["outskirts", Vector3(22, 0, -16.5), "f1_garage"],
	["outskirts", Vector3(-32, 0, 22), "f2_home_9x8"],
	["market", Vector3(16, 0, -14.5), "f3_pharmacy"],
	["market", Vector3(36, 0, 15), "f4_hardware"],
	["market", Vector3(-16, 0, 14.5), "f5_pawn"],
	["market", Vector3(-36, 0, -15), "f6_bank"],
	["market", Vector3(12.5, 0, -32), "f7_bakery_ruin"],
	["market", Vector3(38, 0, -20.5), "f8_home_10x9"],
	["market", Vector3(-36, 0, 20.5), "f9_home_10x9b"],
	["chapel", Vector3(26, 0, 8), "f10_rectory"],
]


## Key-art renders for the Steam library images (tools/gen_steam_art.py
## crops and letters them): dusk light, no HUD, wide camera.
const STEAM_SPOTS := [
	["market", Vector3(-14, 0, -9), 26.0, 17.6, "k1_market_dusk"],
	["homestead", Vector3(-20, 0, 16), 28.0, 17.8, "k2_homestead_dusk"],
	["outskirts", Vector3(-4, 0, 6), 26.0, 17.7, "k3_outskirts_dusk"],
	["market", Vector3(-16, 0, -11), 15.0, 17.6, "k4_market_close"],
]


func _steam_tour(main: Node) -> void:
	main.new_game("mara")
	await wait(2.0)
	var game: Node = get_tree().get_first_node_in_group("game_world")
	game.hud.visible = false
	var cur := "homestead"
	for sp in STEAM_SPOTS:
		if sp[0] != cur:
			game.load_area(sp[0], Vector2.INF)
			cur = sp[0]
			await wait(3.0)
		GameState.set_time(GameState.day, float(sp[3]) * 60)
		GameState.set_weather("clear")
		game.local_player.global_position = sp[1]
		game.cam_dist = float(sp[2])
		Narrator.stop()
		await wait(3.0)
		await shot(sp[4])
	get_tree().quit()


func _art_tour(main: Node) -> void:
	main.new_game("mara")
	await wait(2.0)
	var game: Node = get_tree().get_first_node_in_group("game_world")
	game.hud.visible = false
	Narrator.stop()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--paint="):     # A/B the post filter (in memory only)
			Settings.data["painterly"] = int(a.get_slice("=", 1))
			game._apply_settings()
	var cur := "homestead"
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):     # just the spots whose name contains this
			only = a.get_slice("=", 1)
	for sp in ART_SPOTS:
		if only != "" and not str(sp[2]).contains(only):
			continue
		if sp[0] != cur:
			game.load_area(sp[0], Vector2.INF)
			cur = sp[0]
			await wait(3.0)
		GameState.set_time(GameState.day, 11.0 * 60)
		GameState.set_weather("clear")
		game.local_player.global_position = sp[1]
		game.cam_dist = 24.0
		Narrator.stop()
		# indoor spots: clear nearby zombies so the player survives the shot
		if str(sp[2]).begins_with("f"):
			for z in get_tree().get_nodes_in_group("zombies"):
				if (z as Node3D).global_position.distance_to(sp[1]) < 18.0:
					(z as Node3D).global_position += Vector3(0, -200, 0)
		await wait(2.5)
		await shot(sp[2])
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
	await shot("t3b_loot_window")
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
	# nameplates: take Sam along to the outskirts
	if game.open_menu and is_instance_valid(game.open_menu):
		game.open_menu.queue_free()
	await wait(0.5)
	if game.tutorial and is_instance_valid(game.tutorial):
		game.tutorial.finish()
	GameState.roster["sam"]["job"] = "expedition"
	GameState.roster["sam"]["hp"] = 60.0
	game.travel_to("outskirts")
	await wait(6.0)
	game.cam_dist = 14.0
	await wait(1.5)
	await shot("t10_nameplate")
	# tree chopping: walk up to the nearest tree and swing the axe at it
	var pl: Node3D = game.local_player
	var best: Node3D = null
	for tr in get_tree().get_nodes_in_group("choppable"):
		if best == null or tr.global_position.distance_to(pl.global_position) < best.global_position.distance_to(pl.global_position):
			best = tr
	if best:
		var off := Vector3(1.4, 0, 0)
		pl.global_position = best.global_position + off
		pl.look_at(best.global_position + Vector3(0, pl.global_position.y - best.global_position.y, 0), Vector3.UP)
		var wood0 := int(pl.state().get("pack", {}).get("wood", 0))
		for i in 3:
			pl.look_at(Vector3(best.global_position.x, pl.global_position.y, best.global_position.z), Vector3.UP)
			pl._melee_hit(pl.weapon())
			await wait(0.4)
		await wait(0.5)
		await shot("t11_tree_falling")
		await wait(2.5)
		print("TREE CHOP: felled=%s wood %d -> %d" % [GameState.area_state(game.area_id).get("felled", {}).size(), wood0, int(pl.state().get("pack", {}).get("wood", 0))])
	game.show_menu(HomesteadMenu.new())
	game.open_menu.tabs.current_tab = 1
	await wait(1.0)
	await shot("t12_survivors_tab")
	game.close_menus_for_test()
	await wait(0.5)
	# first blood after loading: should not stall now
	var t0 := Time.get_ticks_usec()
	game.play_fx("blood", game.local_player.global_position + Vector3(2, 1, 0), Vector3.RIGHT, false)
	await get_tree().process_frame
	await get_tree().process_frame
	print("FIRST BLOOD FRAME: %d ms" % ((Time.get_ticks_usec() - t0) / 1000))
	# a building between the camera and the player fades out of the way
	var house: Node3D = null
	for r in get_tree().get_nodes_in_group("roof"):
		var hn: Node3D = r.get_parent()
		if house == null or hn.global_position.distance_to(game.local_player.global_position) < house.global_position.distance_to(game.local_player.global_position):
			house = hn
	if house:
		var away: Vector3 = house.global_position - game.camera.global_position
		away.y = 0
		game.local_player.global_position = house.global_position + away.normalized() * 7.5
		await wait(1.5)
		await shot("t13_behind_building")
	# the homestead barn: its doorway and inside
	game.load_area("homestead", Vector2(-30 + 0.985 * 9.5, 12 + 0.174 * 9.5))
	await wait(6.0)
	game.cam_dist = 16.0
	game.local_player.look_at(Vector3(-30, game.local_player.global_position.y, 12), Vector3.UP)
	await wait(1.0)
	await shot("t14_barn_front")
	if OS.get_cmdline_user_args().has("--barn-inside"):
		game.local_player.global_position = Vector3(-30 + 0.985 * 2.0, 0.2, 12 + 0.174 * 2.0)
		await wait(1.5)
		await shot("t15_barn_inside")
	if OS.get_cmdline_user_args().has("--map"):   # building icons, named on the big map
		for bid in ["well", "garden", "workshop", "watchtower", "smokehouse"]:
			DevConsole.commands["build"]["cb"].call([bid, "1"])
		game.local_player.global_position = Vector3(0, 0.2, 2)
		await wait(1.5)
		await shot("t16_minimap_icons")
		game.open_map()
		await wait(1.0)
		await shot("t17_map_labels")
		game.close_menus_for_test()
		await wait(0.3)
	if OS.get_cmdline_user_args().has("--nest"):
		GameState.start_quest("reclaim_outskirts", true)
		game.load_area("outskirts", Vector2.INF)
		await wait(2.0)
		for nid in game.builder.nests.keys():
			var np: Vector3 = game.builder.nests[nid].global_position
			game.local_player.global_position = np + Vector3(0, 0.1, 6.5)
			game.local_player.look_at(np, Vector3.UP)
		game.cam_dist = 14.0
		await wait(3.0)
		await shot("t19_nest")
	if OS.get_cmdline_user_args().has("--progress"):   # building unlocks, workshop packs, construction tag
		var pm: Control = HomesteadMenu.new()
		game.show_menu(pm)
		await wait(1.0)
		await shot("t21_planner_buildings_start")
		pm.tabs.current_tab = 3
		pm._after_tab()
		await wait(0.5)
		await shot("t22_planner_workshop")
		game.close_menus_for_test()
		await wait(0.3)
		var pst: Dictionary = game.local_player.state()
		pst["pack"]["sturdy_pack"] = 1
		pst["backpack"] = "hiking_pack"
		game.show_menu(InventoryMenu.new())
		await wait(1.0)
		await shot("t23_pack_weight_line")
		game.close_menus_for_test()
		await wait(0.3)
		var gb: Dictionary = GameState.buildings["garden"]
		gb["target"] = int(gb["level"]) + 1
		gb["hours"] = 10.0
		gb["progress"] = 4.0
		GameState.buildings_changed.emit()
		if game.builder.plots.has("garden"):
			game.local_player.global_position = game.builder.plots["garden"].global_position + Vector3(0, 0.1, -5.0)
		await wait(3.0)
		await shot("t24_construction_tag")
	if OS.get_cmdline_user_args().has("--jobs"):   # the planner's job pop-out
		var hm: Control = HomesteadMenu.new()
		game.show_menu(hm)
		await wait(1.0)
		for jt in hm.tabs.get_tab_count():
			if hm.tabs.get_tab_title(jt) == "Survivors":
				hm.tabs.current_tab = jt
		hm._after_tab()
		await wait(0.4)
		var jl: Array = hm.tabs.get_current_tab_control().find_children("*", "Button", true, false).filter(
			func(c): return str(c.get_meta("fkey", "")).begins_with("job:"))
		if not jl.is_empty():
			jl[jl.size() - 1].grab_focus()
			await wait(0.2)
			jl[jl.size() - 1].pressed.emit()
			await wait(0.5)
			await shot("t20_job_popout")
		game.close_menus_for_test()
		await wait(0.3)
	if OS.get_cmdline_user_args().has("--ui"):   # options waiting for Apply, scroll bars, loot Eat, load list
		var uo: Control = OptionsPanel.new()
		game.hud.add_child(uo)
		await wait(0.5)
		uo.stage_preset("Ultra" if str(Settings.get_val("preset")) == "Low" else "Low")
		await wait(0.3)
		await shot("u1_options_staged")
		uo._go_tab(1)
		uo._on_tab_changed(2)
		await wait(0.4)
		await shot("u2_options_apply_prompt")
		uo.discard_pending()
		uo.queue_free()
		await wait(0.3)
		var ul: Control = load("res://scripts/ui/loot_menu.gd").new().setup("shot", {"canned_beans": 2, "bottled_water": 1, "bandage": 2, "cloth": 3,
			"scrap": 4, "wood": 6, "pistol_ammo": 9, "jerky": 1, "medkit": 1}, "Kitchen cupboard")
		game.show_menu(ul)
		await wait(1.0)
		await shot("u3_loot_eat")
		game.close_menus_for_test()
		await wait(0.3)
		var lp: Control = LoadPanel.new()
		game.hud.add_child(lp)
		await wait(0.6)
		await shot("u4_load_list")
		lp.queue_free()
		var cp: Control = CreditsPanel.new()
		game.hud.add_child(cp)
		await wait(0.6)
		await shot("u5_credits")
		cp.queue_free()
		await wait(0.3)
	if OS.get_cmdline_user_args().has("--stash"):
		var sm: Control = StashMenu.new()
		game.show_menu(sm)
		await wait(1.0)
		var rows: Array = sm.right.get_children()
		var row: Node = rows[min(3, rows.size() - 1)]
		row.get_child(0).grab_focus()
		await wait(0.2)
		row.get_child(0).pressed.emit()
		await wait(0.4)
		sm._pop_slider.value = 4
		await wait(0.3)
		await shot("t16_stash_how_many")
		game.close_menus_for_test()
		await wait(0.3)
		game.show_menu(HomesteadMenu.new())
		await wait(1.0)
		await shot("t17_planner")
		game.close_menus_for_test()
		await wait(0.3)
		var op: Control = OptionsPanel.new()
		game.hud.add_child(op)
		await wait(0.4)
		op.tabs.current_tab = op.tabs.get_tab_count() - 1
		await wait(0.5)
		await shot("t18_options_units")
		op.queue_free()
	get_tree().quit()


## --wall-tour: the homestead wall round the barn, the gate, the repair prompt,
## a breach, and the player standing behind a tall tree (canopy fades).
## Backpack sharing: the Give to... pop-out and a survivor's gear.
func _gear_tour(main: Node) -> void:
	Settings._set_pad(true)
	main.new_game("tobias")
	await wait(1.0)
	var game: Node = get_tree().get_first_node_in_group("game_world")
	if game.tutorial and is_instance_valid(game.tutorial):
		game.tutorial.finish()
	var p: Node = game.local_player
	p.add_to_pack("bandage", 2)
	p.add_to_pack("pistol_ammo", 10)
	p.add_to_pack("canned_beans", 2)
	var m: Control = InventoryMenu.new()
	game.show_menu(m)
	await wait(1.0)
	await shot("g1_backpack_give")
	m._open_give("bandage", false, null)
	await wait(0.8)
	await shot("g2_give_bandage")
	m._pop.close()
	m._open_give("pistol_ammo", false, null)
	await wait(0.8)
	await shot("g3_give_ammo")
	m._pop._give_to(load("res://scripts/ui/survivor_gear.gd").nearby(game, p)[0])
	await wait(0.5)
	m.tabs.current_tab = 3
	m._after_tab()
	await wait(0.8)
	await shot("g4_survivors_tab")
	m._open_gear(load("res://scripts/ui/survivor_gear.gd").nearby(game, p)[0])
	await wait(0.8)
	await shot("g5_gear_view")


func _wall_tour(main: Node) -> void:
	main.new_game("tobias")
	await wait(1.0)
	var game: Node = get_tree().get_first_node_in_group("game_world")
	if game.tutorial and is_instance_valid(game.tutorial):
		game.tutorial.finish()
	DevConsole.commands["build"]["cb"].call(["palisade", "2"])
	GameState.set_time(1, 10.0 * 60)
	GameState.set_weather("clear")
	var pl: Node3D = game.local_player
	for spot in [["w0_overview", Vector3(0, 0, 0), 80.0], ["w1_barn", Vector3(-19, 0, 12), 30.0], ["w2_gate", Vector3(0, 0, 25), 22.0],
			["w3_east", Vector3(22, 0, 2), 30.0], ["w3b_north", Vector3(0, 0, -22), 30.0]]:
		pl.global_position = spot[1]
		game.cam_dist = spot[2]
		await wait(3.0)
		print("wall tour ", spot[0], " player at ", pl.global_position)
		await shot(spot[0])
	# damaged: the prompt shows at the wall
	GameState.add_to_stash("wood", 10)
	GameState.damage_wall_section(GameState.wall_section_at(Vector2(-24.5, -6.0)), 0.8)
	pl.global_position = Vector3(-23.0, 0, -6.0)
	game.cam_dist = 14.0
	await wait(2.5)
	await shot("w4_repair_prompt")
	if pl.interact_target:
		game.on_interact(pl.interact_target, pl)
	await wait(1.0)
	await shot("w5_repaired")
	# breached: a few stretches fall
	GameState.wall_hp = 0.0
	GameState.buildings_changed.emit()
	await wait(1.0)
	var b = game.builder
	if b.wall_gaps.size() > 1:
		var line: PackedVector2Array = AreaBuilder.palisade_line(b.area["palisade"])
		var at: Array = AreaBuilder._line_at(line, AreaBuilder._line_cum(line), (float(b.wall_gaps[1][0]) + float(b.wall_gaps[1][1])) / 2.0)
		pl.global_position = Vector3(at[0].x, 0, at[0].y)
	game.cam_dist = 20.0
	await wait(3.0)
	await shot("w6_breach")
	# tree cover: stand just behind a tall tree, as seen from the camera
	var best: Node3D = null
	var best_h := 0.0
	for tr in get_tree().get_nodes_in_group("choppable"):
		var t3: Node3D = tr
		var h := 0.0
		for mi in t3.find_children("*", "MeshInstance3D", true, false):
			h = maxf(h, ((mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()).end.y)
		if h > best_h and t3.global_position.length() < 50.0:
			best_h = h
			best = t3
	if best:
		var back: Vector3 = game.camera.global_transform.basis.z
		back.y = 0
		pl.global_position = best.global_position - back.normalized() * 1.2
		game.cam_dist = 18.0
		await wait(3.0)
		await shot("w7_tree_cover")
