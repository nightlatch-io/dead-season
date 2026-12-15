extends Node
## Automated smoke test: `godot --headless -- --dev-test`. Walks through the
## core loop (build, night raid, travel, loot, rescue, nest, sleep, save/load)
## and prints PASS/FAIL lines. Exit code is the number of failures.

var fails := 0
var game: Node


func check(cond: bool, what: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + what)
	if not cond:
		fails += 1


func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func run() -> void:
	var main := get_tree().get_first_node_in_group("main")
	main.new_game("mara")
	await wait(1.0)
	game = get_tree().get_first_node_in_group("game_world")
	check(game != null, "game world started")
	check(game.local_player != null, "local player spawned")
	check(GameState.quests.has("first_walls"), "starting quests active")
	check(Content.errors.is_empty(), "content has no errors: %s" % str(Content.errors))
	await wait(2.0)
	check(game.nav_ready, "navigation mesh baked")
	# --- build the palisade
	GameState.add_to_stash("wood", 40)
	check(GameState.start_build("palisade"), "palisade construction starts")
	GameState.advance_minutes(60 * 9)
	check(GameState.building_level("palisade") == 1, "palisade finished after 9 hours")
	check(GameState.quests["first_walls"]["state"] == "done", "first quest completes")
	check(GameState.wall_hp > 0, "walls have hp")
	await wait(0.5)
	# --- nightfall raid
	var dusk := float(GameState.season().get("dusk", 19))
	GameState.set_time(GameState.day, dusk * 60.0 - 2.0)
	GameState.advance_minutes(5)
	check(GameState.is_night(), "night falls")
	check(game.raid_active, "raid starts at the homestead")
	game._raid_t = 0.0
	await wait(0.6)
	var zs := get_tree().get_nodes_in_group("zombies")
	check(zs.size() > 0, "raid zombies spawned (%d)" % zs.size())
	# zombies move
	if zs.size() > 0:
		var z: Node3D = zs[0]
		var p0 := z.global_position
		await wait(2.0)
		if is_instance_valid(z):
			check(z.global_position.distance_to(p0) > 0.3, "zombie moves toward the homestead")
		# kill one through the combat path
		var kills := int(GameState.stats["kills"])
		var zz = get_tree().get_nodes_in_group("zombies")[0]
		Net.damage_zombie(zz.name, 9999, Vector3.FORWARD, 1)
		check(int(GameState.stats["kills"]) == kills + 1, "killing a zombie registers")
	# --- melee + firearm code paths
	var pl: Player = game.local_player
	pl._melee_hit(Content.weapon("machete"))
	pl.state()["equipped"] = 1
	pl.refresh_weapon()
	pl.state()["pack"]["pistol_ammo"] = 12
	pl._attack()
	check(int(pl.state()["mags"].get("revolver", 0)) == 5, "revolver fires and uses a round")
	pl.start_reload()
	pl._finish_reload()
	check(int(pl.state()["mags"].get("revolver", 0)) == 6, "revolver reloads from the pack")
	# --- sleep through the night
	DevConsole.commands["killall"]["cb"].call([])
	var day_before := GameState.day
	game._try_sleep()
	await wait(3.0)
	check(GameState.day == day_before + 1 and not GameState.is_night(), "sleeping advances to dawn")
	check(not GameState.last_report.is_empty(), "dawn report generated")
	# --- travel to the outskirts
	game.travel_to("outskirts")
	await wait(2.0)
	check(game.area_id == "outskirts", "travelled to the outskirts")
	check(get_tree().get_nodes_in_group("zombies").size() > 0, "district has the dead")
	# --- loot a container
	var before := pl.pack_weight() if is_instance_valid(pl) else 0.0
	pl = game.local_player
	game.host_open_container("out_garage_bench", 1)
	check(game.builder.interactables["out_garage_bench"].used, "container marked looted")
	check(GameState.is_container_looted("outskirts", "out_garage_bench", 4), "looted state persists")
	# --- rescue
	var it: Interactable = game.builder.interactables.get(game.builder.interactables.keys().filter(func(k): return game.builder.interactables[k].kind == "rescue")[0])
	game.on_interact(it, pl)
	await wait(0.3)
	check(GameState.roster.has("jonah"), "rescued Jonah")
	check(GameState.quests["find_mechanic"]["state"] == "done", "rescue quest completes")
	# --- burn the nest
	for nid in game.builder.nests.keys():
		var body = game.builder.nests[nid].get_node("nest_" + nid)
		game.damage_zombie_host(body.name, 9999, Vector3.FORWARD, 0, 1)
	check(GameState.area_state("outskirts")["reclaimed"], "outskirts reclaimed after burning the nest")
	check(GameState.quests.get("market_day", {}).get("state", "") == "active", "next quest starts")
	# --- go home, save, load
	game.close_menus_for_test()
	game.travel_to("homestead")
	await wait(2.0)
	check(game.area_id == "homestead", "back home")
	check(SaveSystem.save_game("slot5"), "saved to slot 5")
	var meta := SaveSystem.read_meta("slot5")
	check(int(meta.get("day", 0)) == GameState.day, "save metadata correct")
	var stash_before := GameState.stash_count("wood")
	GameState.add_to_stash("wood", 99)
	main.load_and_start("slot5")
	await wait(2.0)
	game = get_tree().get_first_node_in_group("game_world")
	check(GameState.stash_count("wood") == stash_before, "load restores the stash")
	check(GameState.roster.has("jonah"), "load restores the roster")
	# --- winter + daily tick economics
	DevConsole.commands["season"]["cb"].call(["winter"])
	var rep := GameState.run_daily_tick(true)
	check(rep.get("lines", []).size() > 0, "winter daily tick runs: %s" % str(rep.get("lines", [])).left(200))
	# --- mod loading
	var dir := "user://mods/zz_test_mod"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var f := FileAccess.open(dir + "/items.json", FileAccess.WRITE)
	f.store_string('{"items": [{"id": "test_relic", "name": "Test Relic", "category": "misc"}, {"id": "jerky", "hunger": 99}]}')
	f.close()
	Content.load_all()
	check(Content.item("test_relic").get("name") == "Test Relic", "mod adds a new item")
	check(int(Content.item("jerky").get("hunger")) == 99 and Content.item("jerky").get("name") == "Smoked Jerky", "mod overrides a field and keeps the rest")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + "/items.json"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	Content.load_all()
	# --- every area builds
	for aid in Content.db["areas"].keys():
		game.load_area(aid, Vector2.INF)
		await wait(0.5)
		check(game.area_id == aid and game.local_player != null, "area builds: " + aid)
	print("SMOKE TEST DONE: %d failure(s)" % fails)
	get_tree().quit(fails)
