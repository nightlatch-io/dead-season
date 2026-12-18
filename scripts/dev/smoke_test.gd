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


## Presses up/down (and left/right where safe) like a controller and checks that
## focus never leaves the panel on top: focus escaping to the menu behind is
## the bug players notice most.
func focus_trap(panel: Node, what: String, sideways := false) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var vp := get_viewport()
	var escaped := ""
	var focused_any := false
	var keys := ["ui_down", "ui_down", "ui_down", "ui_down", "ui_down", "ui_down", "ui_up", "ui_up", "ui_up", "ui_up", "ui_up", "ui_up", "ui_up", "ui_up"]
	if sideways:
		keys += ["ui_right", "ui_left"]
	for k in keys:
		var e := InputEventAction.new()
		e.action = k
		e.pressed = true
		Input.parse_input_event(e)
		await get_tree().process_frame
		e = InputEventAction.new()
		e.action = k
		e.pressed = false
		Input.parse_input_event(e)
		await get_tree().process_frame
		var f := vp.gui_get_focus_owner()
		if f:
			focused_any = true
			if not panel.is_ancestor_of(f):
				escaped = str(f.get_path())
	check(focused_any and escaped == "", "%s keeps controller focus%s" % [what, ("" if escaped == "" else " (escaped to %s)" % escaped)])


func _title_focus() -> void:
	var title: Node = null
	for n in get_tree().root.find_children("*", "", true, false):
		if n is TitleScreen:
			title = n
	if title == null:
		return
	for pair in [["update window", load("res://scripts/ui/update_panel.gd")], ["character select", NewGamePanel],
			["load panel", LoadPanel], ["credits", CreditsPanel]]:
		var panel: Control = pair[1].new()
		title._sub(panel)
		await focus_trap(panel, "title: " + pair[0])
		if panel is NewGamePanel:
			# D-pad right walks across every survivor, then wraps
			await get_tree().process_frame
			var bs: Array = panel.choice_buttons
			bs[0].grab_focus()
			var seen := {}
			for i in bs.size():
				seen[get_viewport().gui_get_focus_owner()] = true
				await _pad(JOY_BUTTON_DPAD_RIGHT)
			check(seen.size() == bs.size() and bs.size() >= 4, "character select: the D-pad reaches all %d survivors (%d)" % [bs.size(), seen.size()])
			check(get_viewport().gui_get_focus_owner() == bs[0], "character select: right from the last survivor wraps to the first")
		panel.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	var f := get_viewport().gui_get_focus_owner()
	check(f != null and title.menu.is_ancestor_of(f), "title menu gets focus back after panels close")


## The update window follows a download through to the end and shows its
## full size (the updater itself isn't touched: its state is faked here).
func _update_progress() -> void:
	var up: Control = load("res://scripts/ui/update_panel.gd").new()
	get_tree().root.add_child(up)
	await get_tree().process_frame
	up.set_process(false)
	up._manifest = {"build": Updater.current_build + 1, "version": "9.9.9"}
	up._expected = 9.6 * 1048576.0
	up._phase = ""
	var keep_status: String = Updater.status
	var keep_ready: bool = Updater.update_ready
	Updater.status = "Downloading update..."
	up._process(0.1)
	check(up._lines[-1].contains("of 9.6 MB"), "update window shows the full download size: " + up._lines[-1])
	Updater.status = "Checking update..."
	up._process(0.1)
	Updater.status = ""
	Updater.update_ready = true
	up._process(0.1)
	var all := "\n".join(up._lines)
	check(all.contains("Downloaded 9.6 MB of 9.6 MB (100%)") and all.contains("Checked") and up._phase == "ready", "update window shows when the download is done and checked")
	Updater.status = keep_status
	Updater.update_ready = keep_ready
	up.queue_free()
	await get_tree().process_frame


func _game_focus() -> void:
	for pair in [["pack", InventoryMenu], ["stash", StashMenu], ["planning table", HomesteadMenu], ["journal", JournalMenu],
			["road", TravelMenu], ["pause", PauseMenu]]:
		var m: Control = pair[1].new()
		game.show_menu(m)
		await focus_trap(m, "menu: " + pair[0])
		game.close_menus_for_test()
		await get_tree().process_frame


## Click-to-move and the action bar.
func _mouse_controls() -> void:
	var p: Node = game.local_player
	Settings.using_pad = false
	await wait(0.2)
	check(p.click_mover != null, "click-to-move is set up for the local player")
	if p.click_mover == null:
		return
	var start: Vector3 = p.global_position
	var goal := start + Vector3(-6, 0, -4)   # clear ground (the road cart sits to the east)
	p.click_mover._click(goal)
	await wait(3.0)
	var d: float = Vector2(p.global_position.x - goal.x, p.global_position.z - goal.z).length()
	check(d < 1.2, "clicking the ground walks there (%.1f m off)" % d)
	check(p.click_mover.goal == null, "click-to-move stops on arrival")
	# walking around a building: the path goes round, not into the wall
	var bar: Control = game.hud.action_bar
	check(bar != null and bar.visible, "action bar is on screen")
	var no_focus := true
	for b in bar.find_children("*", "Button", true, false):
		if b.focus_mode != Control.FOCUS_NONE:
			no_focus = false
	check(no_focus, "action bar buttons never take controller focus")
	bar._pack()
	await wait(0.3)
	check(game.open_menu is InventoryMenu, "action bar opens the pack")
	game.close_menus_for_test()
	await wait(0.2)
	bar._map()
	await wait(0.3)
	check(game.open_menu is JournalMenu and game.open_menu.tabs.current_tab == JournalMenu.MAP_TAB, "action bar opens the map")
	game.close_menus_for_test()
	await wait(0.2)


## Walks the tutorial's world steps (crate, pack, weapon, walker, bag) for real.
## Roofs and overhangs fade out while the player stands under them.
func _roof_fade() -> void:
	var roofs := get_tree().get_nodes_in_group("roof")
	check(roofs.size() > 0, "the homestead has roofs that can fade (%d)" % roofs.size())
	if roofs.is_empty():
		return
	var r: Node3D = roofs[0]
	var p: Node3D = game.local_player
	var start := p.global_position
	var parent: Node3D = r.get_parent()
	p.global_position = parent.to_global(r.get_meta("centre", Vector3.ZERO)) * Vector3(1, 0, 1)
	await wait(0.6)
	check(r.visible and float(r.get_meta("fade", 0.0)) > 0.8, "the roof fades to a faint ghost while the player is under it")
	p.global_position = start
	await wait(0.6)
	check(r.visible and float(r.get_meta("fade", 1.0)) < 0.01, "the roof comes back once the player walks out")


## Solid things are solid, the barn can be entered, and only what really
## covers the character fades.
func _collision_and_fade() -> void:
	var p: CharacterBody3D = game.local_player
	var home := p.global_position
	var space := p.get_world_3d().direct_space_state
	var solid_kinds := ["container", "plan_table", "stash", "bed", "note"]
	var n := 0
	for it in game.builder.interactables.values():
		if not is_instance_valid(it) or not (it.kind in solid_kinds) or str(it.data.get("kind", "")) in ["car", "bag"]:
			continue
		n += 1
		var q := PhysicsShapeQueryParameters3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.35
		q.shape = sph
		q.transform = Transform3D(Basis(), it.global_position + Vector3(0, 0.5, 0))
		q.collision_mask = 1
		check(not space.intersect_shape(q, 1).is_empty(), "%s %s is solid" % [it.kind, it.id])
		# walking straight at it stops at it
		var from: Vector3 = it.global_position + Vector3(2.5, 0.05, 0)
		check(p.test_move(Transform3D(p.global_basis, from + Vector3(0, 0.0, 0)), Vector3(-2.5, 0, 0)), "can't walk through %s %s" % [it.kind, it.id])
	check(n >= 3, "homestead has solid interactables to check (%d)" % n)
	# the barn: a path leads in through the doorway; its side wall blocks
	var c := Vector3(-30, 0, 12)
	var fwd := Vector3(sin(deg_to_rad(80.0)), 0, cos(deg_to_rad(80.0)))
	var side := Vector3(fwd.z, 0, -fwd.x)
	var m: RID = game.builder.nav.get_navigation_map()
	var path := NavigationServer3D.map_get_path(m, c + fwd * 10.0, c + fwd * 1.0, true)
	var end: Vector3 = path[path.size() - 1] if path.size() > 0 else Vector3.INF
	check(end.distance_to(c + fwd * 1.0) < 1.0, "the barn can be walked into (path ends %.1f m from inside)" % end.distance_to(c + fwd * 1.0))
	check(p.test_move(Transform3D(p.global_basis, c + side * 9.0 + Vector3(0, 0.05, 0)), -side * 6.0), "the barn's side wall is solid")
	# fading: nothing fades in the open; the farmhouse fades when behind it
	p.global_position = Vector3(20, 0.1, 12)
	await wait(1.2)
	var faded := 0
	for mi in game.area_node.find_children("*", "MeshInstance3D", true, false):
		if mi.transparency > 0.05 and not mi.get_parent().is_in_group("roof"):
			faded += 1
	check(faded == 0, "standing in the open nothing is faded (%d faded)" % faded)
	var fh: Node3D = game.builder.plots["farmhouse"]
	var away: Vector3 = fh.global_position - game.camera.global_position
	away.y = 0
	p.global_position = fh.global_position + away.normalized() * 7.5 + Vector3(0, 0.1, 0)
	await wait(1.2)
	var fh_faded := 0
	for mi in fh.find_children("*", "MeshInstance3D", true, false):
		if mi.transparency > 0.3:
			fh_faded += 1
	check(fh_faded > 0, "the farmhouse fades when the player stands behind it")
	p.global_position = home
	await wait(1.0)


## Graphics pass: no screen noise by default, the laptop-friendly preset is
## the default, old untouched High settings migrate, new textures load and the
## homestead ground gets its trodden paths.
func _gfx_checks() -> void:
	var fresh: Node = load("res://scripts/autoload/settings.gd").new()
	check(is_equal_approx(float(fresh.data["film_grain"]), 0.0), "gfx: film grain is off by default")
	check(int(fresh.data["painterly"]) == 0 and not bool(fresh.data["taa"]), "gfx: no painterly/temporal screen filter on by default")
	check(str(fresh.data["preset"]) == "Balanced" and fresh.DEFAULT_PRESET == "Balanced", "gfx: default preset is Balanced")
	var bal_ok := true
	for k in fresh.PRESETS["Balanced"]:
		if str(fresh.data[k]) != str(fresh.PRESETS["Balanced"][k]):
			bal_ok = false
			print("  default differs from Balanced: ", k)
	check(bal_ok, "gfx: default graphics values are exactly the Balanced preset")
	var b: Dictionary = fresh.PRESETS["Balanced"]
	check(not b["ssil"] and not b["sdfgi"] and not b["volumetric_fog"] and not b["ssr"] and int(b["msaa"]) == 0 and int(b["shadows"]) <= 2,
		"gfx: Balanced leaves out SSIL, SDFGI, volumetric fog, SSR and MSAA")
	# migration: an old untouched High config (v4) becomes Balanced with no grain
	var old := ConfigFile.new()
	for k in fresh.PRESETS["High"]:
		old.set_value("settings", k, fresh.PRESETS["High"][k])
	old.set_value("settings", "preset", "High")
	old.set_value("settings", "film_grain", 0.35)
	old.set_value("settings", "settings_version", 4)
	old.save("user://_gfx_migrate_test.cfg")
	fresh.load_settings("user://_gfx_migrate_test.cfg")
	check(str(fresh.data["preset"]) == "Balanced" and float(fresh.data["film_grain"]) == 0.0 and int(fresh.data["settings_version"]) == 5,
		"gfx: v4 settings on the old default (High) move to Balanced, grain off")
	# a hand-tuned High stays the player's choice
	old.set_value("settings", "shadows", 4)
	old.save("user://_gfx_migrate_test.cfg")
	fresh.load_settings("user://_gfx_migrate_test.cfg")
	check(str(fresh.data["preset"]) == "High" and int(fresh.data["shadows"]) == 4, "gfx: customised High settings are kept")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://_gfx_migrate_test.cfg"))
	fresh.free()
	var post: Shader = load("res://shaders/painterly_post.gdshader")
	check(not post.code.contains("sin(dot(floor(FRAGCOORD"), "gfx: post shader has no sin-hash screen noise")
	check(post.code.contains("uniform float grain = 0.0;"), "gfx: post shader grain defaults to 0")
	var tex_ok := true
	for slug in ["grass004", "ground037", "ground003", "dirt"]:
		for kind in ["albedo", "normal"]:
			if Mats.tex(slug, kind) == null:
				tex_ok = false
				print("  missing texture ", slug, "/", kind)
	check(tex_ok, "gfx: new ground textures load")
	if game and game.builder and str(game.builder.area.get("id", "")) == "homestead":
		check(game.builder._wear_img != null, "gfx: homestead has a trodden-paths wear mask")
		var sp: Vector2 = AreaBuilder._v2(game.builder.area.get("player_spawn", [0, 0]))
		check(game.builder.worn(sp) > 0.3 and game.builder.worn(Vector2(50, -50)) < 0.05, "gfx: paths are worn at the farmhouse, not out in the field")


## Every focusable control in every menu (and every tab of it) can be reached
## with the d-pad from where the menu puts focus, and focus never walks out of
## the menu onto what's behind it.
func _focus_audit() -> void:
	var p: Node = game.local_player
	p.state()["pack"]["bandage"] = 3
	p.state()["pack"]["cloth"] = 2
	var makers := {
		"backpack": func(): return InventoryMenu.new(),
		"journal": func(): return JournalMenu.new(),
		"planner": func(): return HomesteadMenu.new(),
		"stash": func(): return StashMenu.new(),
		"travel": func(): return TravelMenu.new(),
		"pause": func(): return PauseMenu.new(),
		"loot": func(): return load("res://scripts/ui/loot_menu.gd").new().setup("focus_test", {"bandage": 2, "cloth": 1, "canned_beans": 1}, "Crate"),
		"note": func(): return NoteView.new("A note."),
	}
	for nm in makers:
		var m: Control = makers[nm].call()
		game.show_menu(m)
		await wait(0.5)
		var pages := [-1]
		if m.get("tabs") != null and m.tabs:
			pages = range(m.tabs.get_tab_count())
		for t in pages:
			var label: String = nm
			if t >= 0:
				m.tabs.current_tab = t
				m._after_tab()
				await wait(0.3)
				label = "%s / %s" % [nm, m.tabs.get_tab_title(t)]
			var res := _focus_reach(m)
			check(res == "", "controller reaches every button: %s %s" % [label, res])
		game.close_menus_for_test()
		await wait(0.3)
	# the options screen, every tab
	var op: Control = OptionsPanel.new()
	game.hud.add_child(op)
	await wait(0.5)
	for t in op.tabs.get_tab_count():
		op.tabs.current_tab = t
		UIKit.focus_first(op.tabs.get_current_tab_control())
		await wait(0.3)
		var res := _focus_reach(op)
		check(res == "", "controller reaches every button: options / %s %s" % [op.tabs.get_tab_title(t), res])
	op.queue_free()
	await wait(0.2)


## Planning table job pop-out, focus kept across refreshes, the expedition
## limit, and followers who get a home job leaving.
func _jobs_checks() -> void:
	var vp := get_viewport()
	var keep_jobs := {}
	for id in GameState.roster.keys():
		keep_jobs[id] = GameState.roster[id].get("job", "idle")
		if GameState.roster[id]["alive"]:
			GameState.roster[id]["job"] = "guard"   # mid-list, so "focused the current one" isn't just "the top"
	var m: Control = HomesteadMenu.new()
	game.show_menu(m)
	await wait(0.5)
	for t in m.tabs.get_tab_count():
		if m.tabs.get_tab_title(t) == "Survivors":
			m.tabs.current_tab = t
	m._after_tab()
	await wait(0.3)
	var jbs := []
	for c in m.tabs.get_current_tab_control().find_children("*", "Button", true, false):
		if str(c.get_meta("fkey", "")).begins_with("job:") and not c.is_queued_for_deletion():
			jbs.append(c)
	check(jbs.size() >= 2, "planner lists a job button for each survivor at home (%d)" % jbs.size())
	if jbs.is_empty():
		game.close_menus_for_test()
		return
	var jb: Button = jbs[jbs.size() - 1]
	var sid: String = str(jb.get_meta("fkey")).trim_prefix("job:")
	var cur: String = GameState.roster[sid].get("job", "idle")
	jb.grab_focus()
	await wait(0.1)
	_press("ui_accept")
	await wait(0.4)
	check(m.jobs_open(), "pressing A on a job button opens the job pop-out")
	if not m.jobs_open():
		game.close_menus_for_test()
		return
	var fo := vp.gui_get_focus_owner()
	check(fo != null and m._pop.is_ancestor_of(fo) and str(fo.get_meta("job", "")) == cur,
		"job pop-out focuses the current job (%s), not the top" % cur)
	check(_focus_reach(m._pop) == "", "controller reaches every job in the pop-out %s" % _focus_reach(m._pop))
	for i in 12:
		_press("ui_down")
		await get_tree().process_frame
	fo = vp.gui_get_focus_owner()
	check(fo != null and m.jobs_open() and m._pop.is_ancestor_of(fo), "d-pad stays inside the job pop-out")
	# B closes only the pop-out
	_press("ui_cancel")
	await wait(0.3)
	fo = vp.gui_get_focus_owner()
	check(not m.jobs_open() and m.is_inside_tree() and not m.is_queued_for_deletion(), "B closes the job pop-out but not the planner")
	check(fo != null and str(fo.get_meta("fkey", "")) == "job:" + sid, "after B, focus is back on that survivor's job button")
	# choose a job
	var want := "farm" if cur != "farm" else "rest"
	if fo == null or not str(fo.get_meta("fkey", "")).begins_with("job:"):
		fo = jb if is_instance_valid(jb) and not jb.is_queued_for_deletion() else null
	if fo == null:
		game.close_menus_for_test()
		return
	fo.grab_focus()
	await wait(0.1)
	_press("ui_accept")
	await wait(0.3)
	var pick: Button = m._pop.find_child("Job_" + want, true, false) if m.jobs_open() else null
	check(pick != null, "job pop-out has a %s choice" % want)
	if pick:
		pick.grab_focus()
		await wait(0.1)
		_press("ui_accept")
		await wait(0.5)
	fo = vp.gui_get_focus_owner()
	check(GameState.roster[sid].get("job") == want, "choosing a job in the pop-out assigns it (%s)" % GameState.roster[sid].get("job"))
	check(not m.jobs_open(), "job pop-out closes after choosing")
	check(fo != null and not fo.is_queued_for_deletion() and str(fo.get_meta("fkey", "")) == "job:" + sid,
		"after choosing, focus is on the same survivor's job button, not the top (%s)" % (str(fo.get_meta("fkey", "")) if fo else "none"))
	# a planner refresh (stash tick) keeps focus where it was
	GameState.stash_changed.emit()
	await wait(0.4)
	fo = vp.gui_get_focus_owner()
	check(fo != null and not fo.is_queued_for_deletion() and str(fo.get_meta("fkey", "")) == "job:" + sid, "a planner refresh keeps focus on the same button")
	game.close_menus_for_test()
	await wait(0.2)
	# no more than two on the road
	var free_ids := []
	for id in GameState.roster.keys():
		if GameState.roster[id]["alive"] and GameState.survivor_controlled_by(id) == 0:
			free_ids.append(id)
	if free_ids.size() >= 3:
		for id in free_ids:
			GameState.assign_job(id, "idle")
		GameState.assign_job(free_ids[0], "expedition")
		GameState.assign_job(free_ids[1], "expedition")
		GameState.assign_job(free_ids[2], "expedition")
		check(GameState.roster[free_ids[2]]["job"] != "expedition" and GameState.expedition_count() == 2, "only two survivors can be set to come along")
		check(GameState.followers_for(1).size() == 2, "both chosen survivors follow")
		for id in free_ids:
			GameState.assign_job(id, "idle")
	# a follower given a home job stops following and walks off to it
	if not free_ids.is_empty():
		var fid: String = free_ids[0]
		GameState.assign_job(fid, "expedition")
		var lp: Node3D = game.local_player
		game._spawn_follower(fid, lp, Vector2(lp.global_position.x + 2, lp.global_position.z + 2), 0)
		await wait(0.5)
		var f: Node = game.npcs.get("F_" + fid)
		check(f != null and f.is_in_group("followers") and not f.leaving, "a survivor on expedition follows you")
		GameState.assign_job(fid, "farm")
		await wait(0.6)
		check(f == null or not is_instance_valid(f) or f.leaving, "a follower given a home job stops following")
		var gone := false
		for i in 60:
			if f == null or not is_instance_valid(f):
				gone = true
				print("      (follower reached the garden and went inside after %.1f s)" % (i * 0.5 + 0.6))
				break
			await wait(0.5)
		check(gone and not game.npcs.has("F_" + fid), "the follower walks off to the job and leaves the area")
		check(not (fid in GameState.followers_for(1)), "a survivor with a home job is not a follower after an area change")
	for id in keep_jobs:
		if GameState.roster.has(id):
			GameState.roster[id]["job"] = keep_jobs[id]
	GameState.roster_changed.emit()


## Sharing with other survivors: Backpack > "Give to..." and a survivor's gear.
func _gear_checks() -> void:
	var p: Node = game.local_player
	var gear = load("res://scripts/ui/survivor_gear.gd")
	var people: Array = gear.nearby(game, p)
	check(not people.is_empty(), "gear: at the homestead the other survivors can be given things (%d)" % people.size())
	if people.is_empty():
		return
	var sid: String = people[0]
	var r: Dictionary = GameState.roster[sid]
	var pack: Dictionary = p.state()["pack"]
	pack["bandage"] = 3
	pack["bottled_water"] = 2
	pack["canned_beans"] = 2
	pack["pistol_ammo"] = 12
	r["hp"] = 30.0
	r["thirst"] = 20.0
	r["hunger"] = 20.0
	var m: Control = InventoryMenu.new()
	game.show_menu(m)
	await wait(0.5)
	var gb: Button = null
	for row in m.pack_box.get_children():
		for c in row.get_children():
			if c is Button and c.get_meta("give", "") == "bandage":
				gb = c
	check(gb != null, "gear: backpack items have a Give to... button")
	if gb == null:
		game.close_menus_for_test()
		return
	gb.grab_focus()
	await wait(0.1)
	gb.pressed.emit()
	await wait(0.4)
	check(m._pop != null, "gear: Give to... opens the pop-out")
	if m._pop:
		var res := _focus_reach(m._pop)
		check(res == "", "controller reaches every button: give pop-out %s" % res)
		_press("ui_cancel")
		await wait(0.3)
		check(m._pop == null and is_instance_valid(m) and m.is_inside_tree(), "gear: B closes just the give pop-out, not the backpack")
		check(get_viewport().gui_get_focus_owner() == gb, "gear: after closing it the controller is back on the Give button (%s)" % get_viewport().gui_get_focus_owner())
	# consumables are used on them at once, exactly one leaves your pack
	for t in [["bandage", "hp", 25.0], ["bottled_water", "thirst", 35.0], ["canned_beans", "hunger", 30.0]]:
		var it: String = t[0]
		var key: String = t[1]
		var before := float(r[key])
		var had := int(pack.get(it, 0))
		var n: int = gear.give(p, sid, it, 1)
		var got := float(GameState.roster[sid][key]) - before
		check(n == 1 and int(p.state()["pack"].get(it, 0)) == had - 1 and is_equal_approx(got, float(t[2])),
			"gear: giving %s to a hurt survivor uses it on them (%s %+d) and takes exactly one from your pack (%d -> %d)" % [it, key, int(got), had, int(p.state()["pack"].get(it, 0))])
	# a weapon: they pick it up and fight with it if it's better
	r["weapons"] = ["kitchen_knife"]
	r["mags"] = {"kitchen_knife": 0}
	r["equipped"] = 0
	r.erase("gear_set")
	var best := ""
	for w in ["machete", "wood_axe", "revolver", "hunting_rifle", "baseball_bat"]:
		if best == "" or GameState.weapon_score(sid, w) > GameState.weapon_score(sid, best):
			best = w
	pack[best] = 1
	gear.give(p, sid, best, 1)
	check(r["weapons"].has(best) and GameState.held_weapon(sid) == best and not p.state()["pack"].has(best),
		"gear: giving a better weapon (%s) equips it on them (holds %s)" % [best, GameState.held_weapon(sid)])
	game._spawn_follower(sid, p, Vector2(p.global_position.x + 3, p.global_position.z), 0)
	var f: Node = game.npcs.get("F_" + sid)
	await wait(0.2)
	check(f != null and f.weapon().get("id", "") == best and f._shown_weapon == best, "gear: their follower fights with the weapon you gave (%s)" % (f.weapon().get("id", "") if f else "none"))
	if f:
		game.npcs.erase(f.name)
		f.queue_free()
	# ammo: choose how many, it goes into their pack
	m._open_give("pistol_ammo", false, gb)
	await wait(0.4)
	check(m._pop != null and m._pop._slider != null, "gear: giving ammo asks how many")
	if m._pop:
		var res2 := _focus_reach(m._pop)
		check(res2 == "", "controller reaches every button: give pop-out with amount %s" % res2)
		m._pop._slider.value = 5
		m._pop._give_to(sid)
		await wait(0.3)
	check(int(p.state()["pack"].get("pistol_ammo", 0)) == 7 and int(r["pack"].get("pistol_ammo", 0)) == 5,
		"gear: 5 rounds moved to their pack (you %d, them %d)" % [int(p.state()["pack"].get("pistol_ammo", 0)), int(r["pack"].get("pistol_ammo", 0))])
	# their gear: see it, take things back, pick their weapon
	m.tabs.current_tab = 3
	m._after_tab()
	await wait(0.3)
	m._open_gear(sid)
	await wait(0.4)
	check(m._pop != null, "gear: the Survivors tab opens a survivor's gear")
	if m._pop:
		var res3 := _focus_reach(m._pop)
		check(res3 == "", "controller reaches every button: gear view %s" % res3)
		m._pop._take("pistol_ammo", 5, false)
		await wait(0.2)
		check(int(p.state()["pack"].get("pistol_ammo", 0)) == 12 and not r["pack"].has("pistol_ammo"), "gear: taking their ammo back puts it in your pack")
		m._pop._equip("kitchen_knife")
		await wait(0.2)
		check(GameState.held_weapon(sid) == "kitchen_knife", "gear: picking a weapon in their gear makes them fight with it")
		var res4 := _focus_reach(m._pop)
		check(res4 == "", "controller reaches every button: gear view after changes %s" % res4)
		_press("ui_cancel")
		await wait(0.3)
		var fo := get_viewport().gui_get_focus_owner()
		check(m._pop == null and m.is_inside_tree() and fo != null and m.is_ancestor_of(fo), "gear: B closes the gear view and the controller is back in the backpack (%s)" % fo)
	game.close_menus_for_test()
	await wait(0.3)


## Buildings open up step by step (starter set, unlock order, HUD notice, old
## saves keep what they built), craftable backpacks raise how much you carry,
## and the construction tag shows a green bar that fills as the hours pass.
func _progression_checks() -> void:
	game.close_menus_for_test()
	await wait(0.3)
	var keep_b: Dictionary = GameState.buildings.duplicate(true)
	var keep_q: Dictionary = GameState.quests.duplicate(true)
	var keep_f: Dictionary = GameState.flags.duplicate(true)
	var keep_stash: Dictionary = GameState.stash.duplicate(true)
	var offered := func() -> Array:
		var out := []
		for b in Content.list("buildings"):
			if GameState.building_unlocked(b["id"]):
				out.append(b["id"])
		out.sort()
		return out
	# a brand-new game: only the wall and the garden
	GameState.buildings = {}
	for b in Content.list("buildings"):
		var lv := int(b.get("start_level", 0))
		GameState.buildings[b["id"]] = {"level": lv, "target": lv, "progress": 0.0, "hours": 0.0}
	GameState.quests = {"first_walls": {"state": "active", "progress": [0]}}
	GameState.flags = {}
	GameState._check_unlocks(true)
	check(offered.call() == ["garden", "palisade"], "new game offers only the starter buildings: %s" % str(offered.call()))
	check(not GameState.start_build("bunkhouse"), "a locked building can't be started")
	var hm: Control = HomesteadMenu.new()
	game.show_menu(hm)
	await wait(0.5)
	var soon: Array = hm._coming_up()
	check(soon.size() >= 1 and soon.size() <= 2 and soon.has("woodshed"), "planner hints at the next one or two buildings: %s" % str(soon))
	var shown := []
	for c in hm.pages["Buildings"].find_children("*", "Button", true, false):
		if str(c.get_meta("fkey", "")).begins_with("build:"):
			shown.append(str(c.get_meta("fkey")).trim_prefix("build:"))
	shown.sort()
	check(shown == ["garden", "palisade"], "planner Buildings tab lists only unlocked buildings: %s" % str(shown))
	check(hm.pages["Buildings"].find_child("ComingUp", true, false) != null, "planner shows a short Coming up note")
	for t in [0, 3]:
		hm.tabs.current_tab = t
		hm._after_tab()
		await wait(0.3)
		var res := _focus_reach(hm)
		check(res == "", "controller reaches every button (new game): planner / %s %s" % [hm.tabs.get_tab_title(t), res])
	game.close_menus_for_test()
	await wait(0.3)
	# unlocks come in order, each with a HUD notice
	var notes := []
	var grab := func(text: String, _kind: String): notes.append(text)
	GameState.notify.connect(grab)
	var step := func(id: String, lv: int) -> void:
		GameState.buildings[id]["level"] = lv
		GameState.buildings[id]["target"] = lv
		GameState._check_unlocks()
	step.call("palisade", 1)
	check(offered.call() == ["garden", "palisade", "smokehouse", "woodshed"], "the Timber Wall unlocks the smokehouse and woodshed: %s" % str(offered.call()))
	check(notes.any(func(n): return "Woodshed" in str(n)), "a HUD notice says a building unlocked: %s" % str(notes))
	step.call("woodshed", 1)
	check(GameState.building_unlocked("watchtower") and GameState.building_unlocked("farmhouse") and not GameState.building_unlocked("workshop"),
		"the woodshed unlocks the watchtower and farmhouse, not yet the workshop")
	GameState.quests["find_mechanic"] = {"state": "done", "progress": [1]}
	GameState._check_unlocks()
	check(GameState.building_unlocked("workshop") and not GameState.building_unlocked("well"), "rescuing the mechanic unlocks the workshop")
	step.call("workshop", 1)
	check(GameState.building_unlocked("well") and GameState.building_unlocked("infirmary") and not GameState.building_unlocked("bunkhouse"),
		"the workshop unlocks the well pump and infirmary")
	step.call("farmhouse", 2)
	check(offered.call().size() == Content.list("buildings").size(), "every building is open by the end: %s" % str(offered.call()))
	var n_before := notes.size()
	GameState._check_unlocks()
	check(notes.size() == n_before, "each unlock is announced only once")
	GameState.notify.disconnect(grab)
	# an old save: what's already built (or going up) stays on offer
	for b in Content.list("buildings"):
		var lv := int(b.get("start_level", 0))
		GameState.buildings[b["id"]] = {"level": lv, "target": lv, "progress": 0.0, "hours": 0.0}
	GameState.quests = {}
	GameState.buildings["bunkhouse"] = {"level": 1, "target": 1, "progress": 0.0, "hours": 0.0}
	GameState.buildings["infirmary"] = {"level": 0, "target": 1, "progress": 2.0, "hours": 6.0}
	check(GameState.building_unlocked("bunkhouse") and GameState.building_unlocked("infirmary") and not GameState.building_unlocked("well"),
		"old saves keep buildings already built or going up")
	# --- craftable backpacks
	var p: Node = game.local_player
	var sid: String = p.survivor_id
	var st: Dictionary = p.state()
	var keep_pack: Dictionary = st["pack"].duplicate(true)
	var keep_bp: String = str(st.get("backpack", ""))
	st.erase("backpack")
	st["pack"] = {}
	var ids := GameState.recipes().map(func(r): return r[0])
	check(ids.has("bandage") and ids.has("rifle_ammo") and ids.has("hiking_pack") and ids.has("frame_pack"), "workshop keeps old recipes and adds backpacks: %s" % str(ids))
	var base: float = p.pack_capacity()
	GameState.buildings["workshop"] = {"level": 1, "target": 1, "progress": 0.0, "hours": 0.0}
	for it in ["cloth", "scrap", "parts", "wood"]:
		GameState.stash[it] = 60
	GameState.craft("hiking_pack", sid)
	check(GameState.backpack_of(sid) == "hiking_pack", "a crafted Hiking Pack goes on the crafter's back")
	check(is_equal_approx(p.pack_capacity(), base + float(Content.item("hiking_pack")["capacity"])), "the Hiking Pack raises carry capacity (%.0f -> %.0f kg)" % [base, p.pack_capacity()])
	GameState.craft("sturdy_pack", sid)
	check(GameState.backpack_of(sid) == "hiking_pack" and GameState.stash_count("sturdy_pack") == 1, "a smaller pack goes to the stash instead")
	GameState.craft("frame_pack", sid)
	check(GameState.backpack_of(sid) == "hiking_pack", "the Frame Pack needs the Machine Shop")
	GameState.buildings["workshop"] = {"level": 2, "target": 2, "progress": 0.0, "hours": 0.0}
	GameState.craft("frame_pack", sid)
	check(GameState.backpack_of(sid) == "frame_pack" and int(st["pack"].get("hiking_pack", 0)) == 1, "the Frame Pack goes on, the old pack into the bag")
	var inv: Control = InventoryMenu.new()
	game.show_menu(inv)
	await wait(0.5)
	var wline := false
	for l in inv.find_children("*", "Label", true, false):
		if str(l.text).begins_with("Frame Pack: "):
			wline = true
	check(wline, "the Backpack screen's weight line names the pack")
	game.close_menus_for_test()
	await wait(0.3)
	check(p.use_item("hiking_pack") and GameState.backpack_of(sid) == "hiking_pack" and int(st["pack"].get("frame_pack", 0)) == 1, "using a pack from the bag wears it")
	st["pack"] = keep_pack
	if keep_bp != "":
		st["backpack"] = keep_bp
	else:
		st.erase("backpack")
	# --- the construction tag: small warm text, green bar that fills
	GameState.buildings = keep_b.duplicate(true)
	GameState.quests = keep_q
	GameState.flags = keep_f
	GameState.stash = keep_stash
	var keep_garden: Dictionary = GameState.buildings["garden"].duplicate(true)
	var gl := int(keep_garden["level"])
	GameState.buildings["garden"] = {"level": gl, "target": gl + 1, "progress": 0.0, "hours": 10.0}
	GameState.buildings_changed.emit()
	await wait(0.6)
	var tag: Node = null
	if game.builder and game.builder.plots.has("garden"):
		tag = game.builder.plots["garden"].find_child("BuildTag", true, false)
	check(tag != null, "a building going up has a construction tag")
	if tag != null:
		var lab: Label3D = tag.get_node("Text")
		var fill: Sprite3D = tag.get_node("Fill")
		check(lab.font_size <= 24 and lab.outline_size > 0 and lab.modulate.b < 0.9 and lab.modulate.r > 0.85, "the construction text is small, outlined and warm off-white")
		check(fill.modulate.g > fill.modulate.r * 1.5, "the construction bar is green")
		var w0: float = fill.scale.x if fill.visible else 0.0
		GameState.buildings["garden"]["progress"] = 5.0
		await wait(0.5)
		check(fill.visible and fill.scale.x > w0 + 20.0 and "%" in lab.text, "the construction bar advances (%s)" % lab.text)
	GameState.buildings["garden"] = keep_garden
	GameState.buildings_changed.emit()
	await wait(0.3)


## "" if every focusable control under root can be reached from the focused
## one with up/down/left/right, else what can't be (or where focus escapes to).
## Menus: the world runs behind them, graphics options wait for Apply, brass
## scroll bars on long lists, eating from a container, and every title-screen
## window reachable by controller.
func _ui_checks() -> void:
	var vp := get_viewport()
	var p: Node = game.local_player
	var frozen := GameState.clock_frozen
	GameState.clock_frozen = false
	# --- the clock and needs keep going with a menu open (single player)
	var m0: float = GameState.minute
	var d0: int = GameState.day
	var h0 := float(p.state().get("hunger", 80))
	game.show_menu(InventoryMenu.new())
	await wait(2.2)
	check(not get_tree().paused, "ui: an open backpack doesn't pause the game")
	check(GameState.day > d0 or GameState.minute > m0 + 1.0, "ui: the clock keeps running with a menu open (%.1f -> %.1f)" % [m0, GameState.minute])
	check(float(p.state().get("hunger", 80)) < h0 or h0 <= 0.0, "ui: needs keep ticking with a menu open (hunger %.2f -> %.2f)" % [h0, float(p.state().get("hunger", 80))])
	game.close_menus_for_test()
	await wait(0.2)
	# --- the pause menu still stops time
	game.show_menu(PauseMenu.new())
	await wait(0.3)
	var m1: float = GameState.minute
	await wait(1.0)
	check(get_tree().paused and is_equal_approx(GameState.minute, m1), "ui: the pause menu still stops the clock")
	# options from the pause menu, then back: focus returns to the Options button
	var ob: Button = null
	for c in game.open_menu.body.get_children():
		if c is Button and c.text == "Options":
			ob = c
	if ob:
		ob.grab_focus()
		await wait(0.1)
		ob.pressed.emit()
		await wait(0.4)
		var opp: Node = null
		for c in game.open_menu.get_children():
			if c is OptionsPanel:
				opp = c
		check(opp != null, "ui: Options opens over the pause menu")
		if opp:
			for i in 10:   # up off the top row (left / right would change a setting)
				_press("ui_up")
				await get_tree().process_frame
			var fo := vp.gui_get_focus_owner()
			check(fo != null and opp.is_ancestor_of(fo), "ui: the controller can't walk out of Options onto the pause menu behind (%s)" % (_cname(fo) if fo else "none"))
			opp.close()
			await wait(0.3)
			fo = vp.gui_get_focus_owner()
			check(fo == ob, "ui: closing Options puts focus back on the pause menu's Options button (%s)" % (_cname(fo) if fo else "none"))
	game.close_menus_for_test()
	await wait(0.2)
	# --- a walker coming close closes the menu
	var was_god: bool = DevConsole.god
	DevConsole.god = true
	game.show_menu(InventoryMenu.new())
	await wait(0.3)
	var z: Node3D = game.spawn_zombie("walker", p.global_position + Vector3(2.5, 0, 0))
	await wait(0.6)
	check(z != null and not game.ui_blocking(), "ui: a walker coming close closes the menu")
	if z and is_instance_valid(z):
		game.npcs.erase(z.name)
		z.queue_free()
	DevConsole.god = was_god
	game.close_menus_for_test()
	await wait(0.2)
	# --- graphics options are tried only on Apply
	var keep: Dictionary = Settings.data.duplicate(true)
	var op: Control = OptionsPanel.new()
	game.hud.add_child(op)
	await wait(0.4)
	var psel: OptSelector = op.find_child("Opt_preset", true, false)
	var pre0: String = str(Settings.get_val("preset"))
	var sh0 = Settings.get_val("shadows")
	check(psel != null, "options: has a preset picker")
	if psel:
		psel.grab_focus()
		await wait(0.1)
		var target := "Low" if pre0 != "Low" else "Ultra"
		for i in 6:
			if str(op.val("preset")) == target:
				break
			_press("ui_right")
			await wait(0.1)
		check(str(op.val("preset")) == target, "options: browsing presets shows %s" % target)
		check(str(Settings.get_val("preset")) == pre0 and Settings.get_val("shadows") == sh0, "options: browsing presets changes nothing until Apply (still %s)" % Settings.get_val("preset"))
		check(not op.apply_btn.disabled, "options: Apply lights up with changes waiting")
		# leaving the Graphics tab asks
		_press("tab_next")
		await wait(0.2)
		check(op.tabs.current_tab == 1, "options: Graphics -> Display keeps the changes waiting, no question yet")
		_press("tab_next")
		await wait(0.3)
		check(op.prompt_open() and op.tabs.current_tab == 1, "options: leaving Graphics/Display with changes not applied asks Apply or Discard")
		if op.prompt_open():
			var res := _focus_reach(op._prompt)
			check(res == "", "controller reaches every button: options apply question %s" % res)
			_press("ui_cancel")
			await wait(0.2)
			check(not op.prompt_open() and op.is_inside_tree() and op.tabs.current_tab == 1 and not op.pending.is_empty(), "options: B on the question keeps editing")
			_press("tab_next")
			await wait(0.3)
			var pa: Button = op._prompt.find_child("PromptApply", true, false) if op.prompt_open() else null
			if pa:
				pa.pressed.emit()
				await wait(0.3)
			check(str(Settings.get_val("preset")) == target and op.pending.is_empty() and op.tabs.current_tab == 2, "options: Apply on the question applies %s and moves on to Audio (%s, tab %d)" % [target, Settings.get_val("preset"), op.tabs.current_tab])
		# a single setting, then Back: asks, Discard keeps the old value
		op.tabs.current_tab = 0
		await wait(0.2)
		var ssel: OptSelector = op.find_child("Opt_shadows", true, false)
		var sh1 = Settings.get_val("shadows")
		ssel.step(1)
		await wait(0.1)
		check(Settings.get_val("shadows") == sh1 and op.pending.has("shadows") and str(op.val("preset")) == "Custom", "options: changing one setting waits for Apply and shows Custom")
		op.close()
		await wait(0.2)
		check(op.is_inside_tree() and op.prompt_open(), "options: Back with changes waiting asks first")
		var pdis: Button = op._prompt.find_child("PromptDiscard", true, false) if op.prompt_open() else null
		if pdis:
			pdis.pressed.emit()
			await wait(0.3)
		check(not is_instance_valid(op) or not op.is_inside_tree(), "options: Discard closes Options")
		check(Settings.get_val("shadows") == sh1, "options: Discard leaves the setting as it was")
	if is_instance_valid(op) and op.is_inside_tree():
		op.queue_free()
	Settings.data = keep
	Settings.changed.emit()
	await wait(0.2)
	# --- brass scroll bars on a long list
	op = OptionsPanel.new()
	game.hud.add_child(op)
	await wait(0.5)
	var sc: ScrollContainer = op.tabs.get_child(0)
	var bar := sc.get_v_scroll_bar()
	var st := bar.get_theme_stylebox("grabber")
	check(bar.visible and bar.size.x >= 8 and bar.size.x <= 20 and st is StyleBoxTexture, "ui: the long Graphics list shows a thin brass scroll bar (%.0f px, %s)" % [bar.size.x, st.get_class()])
	var content: Control = sc.get_child(0)
	check(content.size.x + bar.size.x <= sc.size.x + 0.5 and bar.position.x >= content.size.x, "ui: the scroll bar sits on the right, clear of the rows (rows %.0f, bar at %.0f, box %.0f)" % [content.size.x, bar.position.x, sc.size.x])
	var page: float = bar.page
	check(page > 0.0 and page < bar.max_value, "ui: the bar's thumb shows how much of the list is on screen (%.0f of %.0f)" % [page, bar.max_value])
	op.queue_free()
	await wait(0.2)
	# --- eat / drink / use straight from a container
	var s: Dictionary = p.state()
	s["hunger"] = 40.0
	var beans_pack := int(s["pack"].get("canned_beans", 0))
	var lm: Control = load("res://scripts/ui/loot_menu.gd").new().setup("ui_test", {"canned_beans": 2, "cloth": 1, "bottled_water": 1}, "Crate")
	game.show_menu(lm)
	await wait(0.5)
	var eat: Button = null
	for b in lm.list.find_children("*", "Button", true, false):
		if b.get_meta("fkey", "") == "use:canned_beans":
			eat = b
	check(eat != null and eat.text == "Eat", "loot: food in a container has an Eat button")
	var nouse := true
	for b in lm.list.find_children("*", "Button", true, false):
		if b.get_meta("fkey", "") == "use:cloth":
			nouse = false
	check(nouse, "loot: cloth has no Eat/Use button")
	if eat:
		var hb := float(s["hunger"])
		eat.grab_focus()
		await wait(0.1)
		_press("ui_accept")
		await wait(0.3)
		check(float(p.state()["hunger"]) > hb and int(lm.items.get("canned_beans", 0)) == 1 and int(p.state()["pack"].get("canned_beans", 0)) == beans_pack,
			"loot: Eat uses one from the crate on you (hunger %.0f -> %.0f, %d left in the crate, pack unchanged)" % [hb, float(p.state()["hunger"]), int(lm.items.get("canned_beans", 0))])
		var fo := vp.gui_get_focus_owner()
		check(fo != null and fo.get_meta("fkey", "") == "use:canned_beans", "loot: after eating, focus stays on the same Eat button (%s)" % (_cname(fo) if fo else "none"))
		var res := _focus_reach(lm)
		check(res == "", "controller reaches every button: loot with Eat buttons %s" % res)
		# the last one: the row goes and focus moves on, inside the window
		_press("ui_alt2")
		await wait(0.3)
		fo = vp.gui_get_focus_owner()
		check(not lm.items.has("canned_beans") and fo != null and lm.is_ancestor_of(fo), "loot: eating the last one removes it and focus stays in the window (%s)" % (_cname(fo) if fo else "none"))
	game.close_menus_for_test()
	await wait(0.3)
	# --- every title-screen window: all buttons reachable, nothing escapes
	var title_panels := {
		"new game": func(): return NewGamePanel.new(),
		"load": func(): return LoadPanel.new(),
		"join co-op": func(): return LobbyPanel.new(),
		"mods": func(): return ModsPanel.new(),
		"credits": func(): return CreditsPanel.new(),
		"updates": func(): return load("res://scripts/ui/update_panel.gd").new(),
	}
	for nm in title_panels:
		var tp: Control = title_panels[nm].call()
		game.hud.add_child(tp)
		await wait(0.4)
		var res := _focus_reach(tp)
		check(res == "", "controller reaches every button: title / %s %s" % [nm, res])
		await focus_trap(tp, "title / %s" % nm, true)
		if tp.has_method("_close"):
			tp._close()
		else:
			tp.queue_free()
		await wait(0.2)
	GameState.clock_frozen = frozen


func _focus_reach(root: Control) -> String:
	var all := {}
	var mouse_only := []
	for c in root.find_children("*", "Control", true, false):
		var cc: Control = c
		if not cc.is_visible_in_tree() or cc.is_queued_for_deletion():
			continue
		# disabled buttons count too: the controller must be able to land on
		# them to read what they'd do and why they can't yet
		if cc.focus_mode == Control.FOCUS_ALL:
			all[cc] = true
		elif cc is BaseButton and cc.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			mouse_only.append(_cname(cc))
	if not mouse_only.is_empty():
		return "(mouse-only buttons: %s)" % ", ".join(mouse_only.slice(0, 6))
	var start := get_viewport().gui_get_focus_owner()
	if all.is_empty():
		# nothing to select: fine if it all fits, else the pad can't scroll it
		for sc in root.find_children("*", "ScrollContainer", true, false):
			var scc: ScrollContainer = sc
			if scc.is_visible_in_tree() and scc.get_child_count() > 0 and scc.get_child(0).size.y > scc.size.y + 4:
				return "(nothing to select and the page doesn't fit: the controller can't scroll it)"
		return ""
	if start == null or not root.is_ancestor_of(start):
		return "(nothing in the menu has focus: %s)" % start
	var seen := {start: true}
	var todo := [start]
	var escapes := []
	while not todo.is_empty():
		var c: Control = todo.pop_back()
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			var n: Control = c.find_valid_focus_neighbor(side)
			if n == null or seen.has(n):
				continue
			seen[n] = true
			if not root.is_ancestor_of(n):
				escapes.append("%s -> %s" % [_cname(c), _cname(n)])
				continue
			todo.append(n)
	var missing := []
	for c in all:
		if not seen.has(c):
			missing.append(_cname(c))
	if missing.is_empty() and escapes.is_empty():
		return ""
	return "(unreachable %d: %s; escapes: %s)" % [missing.size(), ", ".join(missing.slice(0, 6)), ", ".join(escapes.slice(0, 3))]


## Nests stay out of the way until the story introduces them, then wake up
## right where you are; the quest chain runs in order.
## The homestead is a safe place: ordinary nights never touch the wall or let
## the dead in; nothing hits through the wall; repairs happen at the damaged
## part with carried wood first; the gate shuts at night, opens by day, and
## lets the dead through cleanly when it stands open.
func _raid_checks() -> void:
	var p: CharacterBody3D = game.local_player
	var home := p.global_position
	var saved_b: Dictionary = GameState.buildings.duplicate(true)
	var saved_dmg: Array = GameState.wall_dmg.duplicate()
	var saved_flags: Dictionary = GameState.flags.duplicate(true)
	var saved_stash: Dictionary = GameState.stash.duplicate(true)
	var saved_fresh: Array = GameState.fresh.duplicate(true)
	var saved_roster: Dictionary = GameState.roster.duplicate(true)
	var saved_day := GameState.day
	var saved_min := GameState.minute
	var saved_god: bool = DevConsole.god
	DevConsole.god = false
	var restore_roster := func() -> void:
		for id in saved_roster.keys():
			if GameState.roster.has(id):
				(GameState.roster[id] as Dictionary).merge(saved_roster[id], true)
	# a whole timber wall, broad daylight
	GameState.buildings["palisade"] = {"level": 1, "target": 1, "progress": 0.0, "hours": 0.0}
	GameState.wall_hp = GameState.max_wall_hp()
	GameState.flags.erase("gate_manual")
	GameState.set_time(GameState.day, 10.0 * 60.0)
	GameState.buildings_changed.emit()
	await wait(0.3)
	while game.builder.nav.is_baking():
		await wait(0.1)
	await get_tree().physics_frame
	var b = game.builder
	var n := GameState.wall_section_count()
	check(n >= 8, "raid: the wall is split into %d sections" % n)
	var segs := GameState.wall_segments_damage()
	check(segs.size() >= n and segs[0].has("a") and segs[0].has("b") and float(segs[0]["frac"]) == 0.0,
		"raid: wall_segments_damage lists %d pieces for the minimap" % segs.size())
	# an old save's single total turns into damage on a few sections
	GameState.wall_hp = GameState.max_wall_hp() * 0.7
	var spread := GameState.wall_damaged_sections().size()
	check(spread >= 1 and spread <= n / 2 and absf(GameState.wall_hp - GameState.max_wall_hp() * 0.7) < 2.0 and GameState.wall_breach_key() == "",
		"raid: older wall damage spreads over %d sections, none broken (total %d of %d)" % [spread, int(GameState.wall_hp), int(GameState.max_wall_hp())])
	GameState.wall_hp = GameState.max_wall_hp()
	# ordinary nights: no raid, the wall untouched
	GameState.flags["next_raid_day"] = GameState.day + 50
	var quiet := true
	var said_quiet := false
	for k in 3:
		var rep: Dictionary = GameState.run_daily_tick(false, 0)
		quiet = quiet and GameState.wall_damaged_sections().is_empty()
		said_quiet = said_quiet or str(rep.get("lines", [])).contains("quiet night")
	check(quiet and said_quiet, "raid: ordinary nights leave the wall untouched and say so")
	# a horde is announced the day before, with a reason
	GameState.flags["next_raid_day"] = GameState.day + 1
	var rep2: Dictionary = GameState.run_daily_tick(false, 0)
	check(str(rep2.get("lines", [])).contains("horde") and GameState.days_until_raid() == 1, "raid: the morning report warns of tomorrow's horde")
	GameState.stash = saved_stash.duplicate(true)
	GameState.fresh = saved_fresh.duplicate(true)
	restore_roster.call()
	# nightfall on an ordinary night: no raid, the gate shuts
	GameState.flags["next_raid_day"] = GameState.day + 50
	var gate: Node3D = b.palisade.get_node("Gate")
	GameState.set_time(GameState.day, float(GameState.season().get("dusk", 19)) * 60.0 + 30.0)
	game._on_nightfall()
	await wait(0.3)
	var shut := func() -> bool:
		return bool(gate.get_meta("closed", false)) and not (gate.get_node("Shape") as CollisionShape3D).disabled
	check(not game.raid_active, "raid: an ordinary night brings no raid")
	check(shut.call(), "raid: the gate shuts by itself at night")
	# the player can open it by hand, and it says so
	check(b.gate_switch != null and b.gate_switch.prompt() == "Open the gate", "raid: the gate offers 'Open the gate' at night")
	game.on_interact(b.gate_switch, p)
	await wait(0.3)
	check(not shut.call() and b.gate_switch.prompt() == "Close the gate", "raid: the player can open the gate by hand")
	GameState.set_time(GameState.day, 10.0 * 60.0)
	GameState.flags.erase("gate_manual")
	game._update_gate()
	await wait(0.3)
	check(not shut.call(), "raid: the gate stands open by day")
	# a horde stronger than the defenses can't break a well-kept wall
	GameState.flags["raids_done"] = 0
	var pr := GameState.raid_pressure()
	game.raid_active = true
	game._raid_pressure = pr
	var s0 := 2
	for k in 400:
		game.damage_wall_near(Vector3(GameState.wall_section_point(s0)[0].x, 0, GameState.wall_section_point(s0)[0].y), 12.0)
	game.raid_active = false
	check(pr < 1.0 and GameState.wall_section_frac(s0) <= 0.9 and GameState.wall_breach_key() == "",
		"raid: the first horde can't break a whole timber wall (pressure %.2f, section at %.2f)" % [pr, GameState.wall_section_frac(s0)])
	GameState.wall_hp = GameState.max_wall_hp()
	await wait(0.2)
	# repair: the prompt shows only along the damaged section and uses the
	# backpack's wood first, then the stash
	var sec := n / 2
	GameState.damage_wall_section(sec, 0.6)
	await wait(0.2)
	var wrong := 0
	var spot: Interactable = null
	var whole_spot: Interactable = null
	for it in b.wall_repairs:
		if not is_instance_valid(it):
			continue
		if it.is_visible_in_tree():
			if int(it.data.get("section", -1)) != sec:
				wrong += 1
			elif spot == null:
				spot = it
		elif whole_spot == null and absi(int(it.data.get("section", -1)) - sec) > 1:
			whole_spot = it
	check(spot != null and wrong == 0, "raid: repair prompts only at the damaged section (%d elsewhere)" % wrong)
	if whole_spot:
		p.global_position = whole_spot.global_position + Vector3(0, home.y, 0)
		await wait(0.3)
		check(p.interact_target == null or p.interact_target.kind != "wall_repair", "raid: no repair prompt at a whole stretch of wall")
	if spot:
		p.global_position = spot.global_position + Vector3(0, home.y, 0)
		await wait(0.3)
		var pack: Dictionary = p.state()["pack"]
		var pack_wood0 := int(pack.get("wood", 0))
		pack["wood"] = 1
		GameState.add_to_stash("wood", 10)
		var st0 := GameState.stash_count("wood")
		var need := GameState.wall_section_wood(sec)
		var tgt: Interactable = p.interact_target
		check(tgt != null and tgt.kind == "wall_repair" and int(tgt.data.get("section", -1)) == sec, "raid: standing at the damaged part offers '%s'" % (tgt.prompt() if tgt else "nothing"))
		if tgt:
			game.on_interact(tgt, p)
		await wait(0.2)
		check(need >= 2 and int(pack.get("wood", 0)) == 0 and GameState.stash_count("wood") == st0 - (need - 1) and GameState.wall_section_frac(sec) == 0.0,
			"raid: repair used 1 wood from the backpack, then %d from the stash" % (need - 1))
		pack["wood"] = pack_wood0
		if pack_wood0 <= 0:
			pack.erase("wood")
	# nothing hits through the wall
	var ws := 3
	var at := GameState.wall_section_point(ws)
	var w2: Vector2 = at[0]
	var out := GameState.wall_section_outward(ws)
	p.global_position = Vector3(w2.x - out.x * 0.75, home.y, w2.y - out.y * 0.75)
	p.velocity = Vector3.ZERO
	var z = game.spawn_zombie("walker", Vector3(w2.x + out.x * 0.75, home.y + 0.1, w2.y + out.y * 0.75))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var hp0 := float(p.state().get("hp", 100))
	var inside_twin := Vector3(w2.x - out.x * 1.6, home.y, w2.y - out.y * 1.6)
	var reach_ctl := false
	if z:
		z.target = p
		z.state = Zombie.S.CHASE
		var keep: Vector3 = z.global_position
		z.global_position = inside_twin + Vector3(out.x, 0, out.y) * 0.1
		await get_tree().physics_frame
		reach_ctl = z.can_reach(p)
		z.global_position = keep
		await get_tree().physics_frame
	var blocked: bool = z != null and not z.can_reach(p)
	for k in 30:
		if z and is_instance_valid(z):
			z.target = p
		p.global_position = Vector3(w2.x - out.x * 0.75, home.y, w2.y - out.y * 0.75)
		await wait(0.1)
	check(reach_ctl and blocked, "raid: a zombie can't reach through the wall (same side: %s)" % str(reach_ctl))
	check(float(p.state().get("hp", 100)) >= hp0, "raid: a zombie pressed to the wall can't hurt the player inside (hp %d -> %d)" % [int(hp0), int(float(p.state().get("hp", 100)))])
	if z and is_instance_valid(z):
		check(not game.inside_wall(z.global_position), "raid: the zombie stays outside the wall")
		game.npcs.erase(z.name)
		z.queue_free()
	p.state()["hp"] = maxf(float(p.state().get("hp", 100)), hp0)
	# ordinary dead at an open gate by day: they never come in, and drift off
	var gate_p := AreaBuilder.palisade_gate(b.area["palisade"])
	p.global_position = Vector3(gate_p.x, home.y, gate_p.y - 9.0)
	var walkers: Array = []
	for k in 4:
		# one right in the gateway, the rest a little way out
		var zp := Vector3(gate_p.x, home.y + 0.1, gate_p.y + 1.2) if k == 0 else Vector3(gate_p.x - 6.0 + k * 3.0, home.y + 0.1, gate_p.y + 6.0 + (k % 2) * 2.0)
		var zw = game.spawn_zombie("walker", zp)
		if zw:
			zw.alert_to(p.global_position)
			walkers.append(zw)
	var got_in := 0
	for k in 70:
		for zw in walkers:
			if is_instance_valid(zw) and game.inside_wall(zw.global_position):
				got_in += 1
		await wait(0.1)
	var drifted := 0
	for zw in walkers:
		if is_instance_valid(zw) and Vector2(zw.global_position.x - gate_p.x, zw.global_position.z - gate_p.y).length() > 3.0:
			drifted += 1
	check(walkers.size() == 4 and got_in == 0, "raid: the ordinary dead never step through the open gate")
	check(drifted >= 3, "raid: the dead don't jam at the gate (%d of 4 drifted off)" % drifted)
	for zw in walkers:
		if is_instance_valid(zw):
			game.npcs.erase(zw.name)
			zw.queue_free()
	# a raider outside the open gate walks straight through it: paths go round
	# the open leaves, and it doesn't snag on them
	var m: RID = b.nav.get_navigation_map()
	var leaves: Array = []
	gate = b.palisade.get_node("Gate")   # the wall was rebuilt by the repair
	for side in [-1, 1]:
		for c in gate.get_node("Door%d" % side).get_children():
			if c is StaticBody3D:
				for cs in c.get_children():
					if cs is CollisionShape3D:
						leaves.append(cs)
	var snag := 0
	for from in [Vector3(gate_p.x + 9.0, 0, gate_p.y + 10.0), Vector3(gate_p.x - 9.0, 0, gate_p.y + 10.0)]:
		var path := NavigationServer3D.map_get_path(m, from, Vector3(gate_p.x, 0, gate_p.y - 12.0), true)
		for i in path.size() - 1:
			var steps := maxi(1, ceili(path[i].distance_to(path[i + 1]) / 0.2))
			for k in steps + 1:
				var pt: Vector3 = path[i].lerp(path[i + 1], float(k) / steps)
				for cs in leaves:
					var loc: Vector3 = (cs as CollisionShape3D).global_transform.affine_inverse() * Vector3(pt.x, 1.6, pt.z)
					var sz: Vector3 = ((cs as CollisionShape3D).shape as BoxShape3D).size
					if absf(loc.x) < sz.x / 2.0 + 0.3 and absf(loc.z) < sz.z / 2.0 + 0.3:
						snag += 1
	check(leaves.size() == 2 and snag == 0, "raid: paths through the open gate keep clear of the gate leaves (%d close points)" % snag)
	p.global_position = Vector3(-18, home.y, -18)
	var rz = game.spawn_zombie("walker", Vector3(gate_p.x + 8.0, home.y + 0.1, gate_p.y + 9.0), true)
	var entered := false
	if rz:
		rz.alert_to(Vector3(gate_p.x, 0, gate_p.y - 10.0))
		for k in 200:
			if not is_instance_valid(rz):
				break
			if game.inside_wall(rz.global_position) and rz.global_position.z < gate_p.y - 2.0:
				entered = true
				break
			await wait(0.1)
	check(entered, "raid: one of the dead outside the open gate walks through it without jamming (%s)" % (str(rz.global_position) if rz and is_instance_valid(rz) else "gone"))
	if rz and is_instance_valid(rz):
		game.npcs.erase(rz.name)
		rz.queue_free()
	# restore
	GameState.buildings = saved_b
	GameState.wall_dmg = saved_dmg
	GameState.flags = saved_flags
	GameState.stash = saved_stash
	GameState.fresh = saved_fresh
	restore_roster.call()
	GameState.set_time(saved_day, saved_min)
	DevConsole.god = saved_god
	p.global_position = home
	GameState.buildings_changed.emit()
	await wait(0.3)
	while game.builder.nav.is_baking():
		await wait(0.1)


## The homestead wall: solid where it stands, clear of every building, a way
## in through the gate, the repair prompt at the wall, and tree canopies that
## clear when they hide the player.
func _wall_checks() -> void:
	var p: CharacterBody3D = game.local_player
	var home := p.global_position
	var saved_b: Dictionary = GameState.buildings.duplicate(true)
	var saved_hp := GameState.wall_hp
	var saved_hint: bool = GameState.flags.get("wall_repair_hint", false)
	var wood0 := GameState.stash_count("wood")
	# every building at its top level, the wall up and whole
	for id in GameState.buildings.keys():
		var top: int = maxi(0, (GameState.building_def(id).get("levels", []) as Array).size() - 1)
		GameState.buildings[id] = {"level": top, "target": top}
	GameState.wall_hp = GameState.max_wall_hp()
	GameState.buildings_changed.emit()
	await wait(0.5)
	while game.builder.nav.is_baking():
		await wait(0.1)
	await get_tree().physics_frame
	var b = game.builder
	var body: StaticBody3D = b.palisade_body
	check(body != null and is_instance_valid(body) and body.get_parent() == b.nav, "wall: built wall has colliders under the navmesh")
	var segs: Array = []
	for cs in (body.get_children() if body else []):
		if cs is CollisionShape3D and (cs as CollisionShape3D).shape is BoxShape3D:
			segs.append(cs)
	check(segs.size() >= 10, "wall: %d wall pieces" % segs.size())
	# each piece stops the player, from both sides
	var space := p.get_world_3d().direct_space_state
	var leaks: Array = []
	var overlaps: Array = []
	for cs in segs:
		var g: Transform3D = (cs as CollisionShape3D).global_transform
		var nrm := g.basis.z.normalized()
		nrm.y = 0
		var ctr := Vector3(g.origin.x, home.y + 0.05, g.origin.z)
		for sgn in [1.0, -1.0]:
			var kc := KinematicCollision3D.new()
			var from: Vector3 = ctr + nrm * float(sgn) * 1.2
			if not p.test_move(Transform3D(p.global_basis, from), -nrm * sgn * 2.4, kc) or kc.get_collider() != body:
				leaks.append("%.1f,%.1f" % [ctr.x, ctr.z])
		# nothing else (barn, buildings, props) inside the wall
		var q := PhysicsShapeQueryParameters3D.new()
		var sh: BoxShape3D = (cs as CollisionShape3D).shape.duplicate()
		sh.size.y -= 0.4
		q.shape = sh
		q.transform = g.translated(Vector3(0, 0.2, 0))
		q.collision_mask = 1
		q.exclude = [body.get_rid()]
		for hit in space.intersect_shape(q, 8):
			var o: Node = hit["collider"]
			if o.is_in_group("palisade") or o.get_parent().name.begins_with("Door"):
				continue
			overlaps.append("%s at %.1f,%.1f" % [o.get_parent().name, g.origin.x, g.origin.z])
	check(leaks.is_empty(), "wall: every piece blocks the player both ways (leaks: %s)" % str(leaks))
	check(overlaps.is_empty(), "wall: no piece runs through a building or prop (%s)" % str(overlaps))
	# the ends that meet the barn leave no gap to slip through
	var cfg: Dictionary = b.area["palisade"]
	var line: PackedVector2Array = AreaBuilder.palisade_line(cfg)
	var c2 := AreaBuilder._v2(cfg.get("center", [0, 0]))
	if line[0].distance_to(line[line.size() - 1]) > 0.01:
		for e in [[line[0], line[1]], [line[line.size() - 1], line[line.size() - 2]]]:
			var dir: Vector2 = (e[1] - e[0]).normalized()
			var tip: Vector2 = e[0] - dir * 0.15
			var out := Vector2(dir.y, -dir.x)
			if (tip - c2).dot(out) < 0.0:
				out = -out
			var from := Vector3(tip.x + out.x * 1.0, home.y + 0.05, tip.y + out.y * 1.0)
			check(p.test_move(Transform3D(p.global_basis, from), Vector3(-out.x, 0, -out.y) * 2.0), "wall: no gap where the wall meets the barn (%.1f, %.1f)" % [tip.x, tip.y])
	# the way in is the gate: a path from the road and one from behind the barn
	var m: RID = b.nav.get_navigation_map()
	var gate := AreaBuilder.palisade_gate(cfg)
	var gate3 := Vector3(gate.x, 0, gate.y)
	for pair in [[Vector3(0, 0, 42), Vector3(0, 0, 8)], [Vector3(-44, 0, 12), Vector3(-18, 0, 12)]]:
		var path := NavigationServer3D.map_get_path(m, pair[0], pair[1], true)
		var end: Vector3 = path[path.size() - 1] if path.size() > 0 else Vector3.INF
		var via := INF
		for pt in path:
			via = minf(via, Vector2(pt.x - gate3.x, pt.z - gate3.z).length())
		check(end.distance_to(pair[1]) < 1.5 and via < float(cfg.get("gate_width", 7)) / 2.0 + 0.5,
			"wall: path from %s to %s goes in by the gate (ends %.1f m off, passes %.1f m from gate)" % [pair[0], pair[1], end.distance_to(pair[1]), via])
	# zombies at the wall still count as at the wall
	var on_wall := Vector3(line[2].x, 0, line[2].y).lerp(Vector3(line[3].x, 0, line[3].y), 0.5)
	check(game.near_palisade(on_wall + Vector3(0.8, 0, 0), 3.0) and not game.near_palisade(Vector3(0, 0, 2), 3.0), "wall: raiders know when they're at the wall")
	# repairing: no prompt while whole; damaged, the prompt shows at the wall
	var shown := func() -> int:
		var k := 0
		for it in b.wall_repairs:
			if is_instance_valid(it) and it.is_visible_in_tree():
				k += 1
		return k
	check(b.wall_repairs.size() > 10 and shown.call() == 0, "wall: no repair prompt while the wall is whole")
	GameState.flags.erase("wall_repair_hint")
	GameState.damage_walls(GameState.max_wall_hp() * 0.2)
	await wait(0.2)
	check(GameState.flags.get("wall_repair_hint", false), "wall: first damage tells the player how to repair")
	check(shown.call() > 0 and shown.call() < b.wall_repairs.size(), "wall: repair prompts only along the damaged parts (%d of %d)" % [shown.call(), b.wall_repairs.size()])
	var spot: Interactable = null
	for it in b.wall_repairs:
		if spot == null and is_instance_valid(it) and it.is_visible_in_tree():
			spot = it
	p.global_position = (spot.global_position if spot else home) + Vector3(0, home.y, 0)
	await wait(0.3)
	var tgt: Interactable = p.interact_target
	check(tgt != null and tgt.kind == "wall_repair" and tgt.prompt().begins_with("Repair wall"),
		"wall: walking up to the wall offers '%s'" % (tgt.prompt() if tgt else "nothing"))
	(p.state()["pack"] as Dictionary).erase("wood")
	GameState.add_to_stash("wood", 30)
	var w0 := GameState.stash_count("wood")
	var sec0 := int(tgt.data.get("section", -1)) if tgt else -1
	var need := GameState.wall_section_wood(sec0)
	if tgt:
		game.on_interact(tgt, p)
	await wait(0.2)
	check(sec0 >= 0 and GameState.wall_section_frac(sec0) == 0.0 and GameState.stash_count("wood") == w0 - need,
		"wall: repair at the wall mends that part with %d wood from the stash (wood %d -> %d)" % [need, w0, GameState.stash_count("wood")])
	var left_on := 0
	for it in b.wall_repairs:
		if is_instance_valid(it) and it.is_visible_in_tree() and int(it.data.get("section", -1)) == sec0:
			left_on += 1
	check(left_on == 0, "wall: its prompts go away once that part is repaired")
	# breached: some stretches fall and stop blocking, the rest still stands
	GameState.wall_hp = 0.0
	GameState.buildings_changed.emit()
	await wait(0.3)
	while b.nav.is_baking():
		await wait(0.1)
	await get_tree().physics_frame
	body = b.palisade_body
	var cum := AreaBuilder._line_cum(line)
	var gap_ok: bool = b.wall_gaps.size() > 1
	for gp in b.wall_gaps.slice(1):
		var at: Array = AreaBuilder._line_at(line, cum, (float(gp[0]) + float(gp[1])) / 2.0)
		var d2: Vector2 = at[1]
		var nrm := Vector3(d2.y, 0, -d2.x)
		var ctr := Vector3(at[0].x, home.y + 0.05, at[0].y)
		var kc := KinematicCollision3D.new()
		if p.test_move(Transform3D(p.global_basis, ctr + nrm * 1.2), -nrm * 2.4, kc) and kc.get_collider() == body:
			gap_ok = false
	check(gap_ok and body.get_child_count() > segs.size() / 2.0, "wall: a breach opens real gaps (%d) and the rest still stands" % (b.wall_gaps.size() - 1))
	# restore
	GameState.buildings = saved_b
	GameState.wall_hp = saved_hp
	GameState.flags["wall_repair_hint"] = saved_hint
	GameState.remove_from_stash("wood", maxi(0, GameState.stash_count("wood") - wood0))
	GameState.buildings_changed.emit()
	await wait(0.3)
	# tall trees: a canopy between the camera and the player clears; one off
	# to the side stays
	var best: Node3D = null
	var best_h := 0.0
	for tr in get_tree().get_nodes_in_group("tree"):
		var t3: Node3D = tr
		if not t3.is_inside_tree() or t3.global_position.length() > 48.0:
			continue
		var h := 0.0
		for mi in t3.find_children("*", "MeshInstance3D", true, false):
			h = maxf(h, ((mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()).end.y)
		if h > best_h:
			best_h = h
			best = t3
	check(best != null and best_h > 5.0, "trees: found a tall tree (%.1f m)" % best_h)
	if best:
		var unit := -1
		for i in game._occ_units.size():
			if game._occ_units[i]["node"] == best:
				unit = i
		var back: Vector3 = game.camera.global_transform.basis.z
		back.y = 0
		back = back.normalized()
		var right: Vector3 = game.camera.global_transform.basis.x
		right.y = 0
		right = right.normalized()
		p.global_position = best.global_position - back * 1.2 + Vector3(0, home.y, 0)
		await wait(3.0)   # a canopy waits OCC_TREE_DELAY before it fades
		var alpha := 0.0
		for pt in (game._occ_units[unit]["parts"] if unit >= 0 else []):
			alpha = maxf(alpha, (pt[0] as MeshInstance3D).transparency)
		check(unit >= 0 and game._occ_faded.has(unit) and alpha > 0.8, "trees: the canopy over the player fades clear (%.2f)" % alpha)
		p.global_position = best.global_position + right * 9.0 + Vector3(0, home.y, 0)
		await wait(2.0)
		check(unit >= 0 and not game._occ_faded.has(unit), "trees: a tree beside the player stays solid")
	p.global_position = home


func _nest_checks() -> void:
	var fw: Dictionary = Content.get_entry("quests", "first_walls")
	check(Content.get_entry("quests", "take_back_wrenfield").get("auto_start", false) == false and Content.get_entry("quests", "find_mechanic").get("auto_start", false) == false,
		"quests: only the wall task starts a new game")
	check("find_mechanic" in fw.get("rewards", {}).get("start", []), "quests: building the wall leads to the Route 9 rescue")
	var saved := GameState.quests.duplicate(true)
	var saved_area := GameState.area_state("outskirts").duplicate(true)
	GameState.areas["outskirts"]["reclaimed"] = false
	GameState.areas["outskirts"]["nests"] = []
	for qid in ["reclaim_outskirts", "take_back_wrenfield"]:
		GameState.quests.erase(qid)
	game.load_area("outskirts", Vector2.INF)
	await wait(0.8)
	check(not GameState.nests_active("outskirts") and game.builder.nests.is_empty() and get_tree().get_nodes_in_group("nests").is_empty(),
		"nests: none on Route 9 before the story brings them up (%d)" % get_tree().get_nodes_in_group("nests").size())
	GameState.start_quest("reclaim_outskirts", true)
	await wait(0.3)
	var awake := get_tree().get_nodes_in_group("nests")
	check(not game.builder.nests.is_empty() and not awake.is_empty() and (awake[0] as Node3D).is_visible_in_tree(),
		"nests: the Route 9 nest appears as soon as the task to burn it begins (%d)" % awake.size())
	check(str(Content.get_entry("quests", "reclaim_outskirts").get("desc", "")).contains("reclaimed"), "quests: the burn-the-nest task says what reclaiming does")
	GameState.quests = saved
	GameState.areas["outskirts"] = saved_area
	game.load_area("homestead", Vector2.INF)
	await wait(0.5)


## Rescued survivors walk with you, nests burn by holding interact, the map
## names the buildings, a tree you're chopping stays solid, and inside the
## barn only the roof fades.
func _rescue_nest_map_checks() -> void:
	game.close_menus_for_test()
	var saved_roster := GameState.roster.duplicate(true)
	var saved_quests := GameState.quests.duplicate(true)
	var saved_out := GameState.area_state("outskirts").duplicate(true)
	var saved_b := GameState.buildings.duplicate(true)
	var saved_god: bool = DevConsole.god
	DevConsole.god = true
	# --- rescue: the survivor joins the party beside you
	for sid in GameState.roster.keys():
		if GameState.roster[sid].get("job", "") == "expedition":
			GameState.roster[sid]["job"] = "idle"
	for sid in ["jonah", "mike"]:
		GameState.roster.erase(sid)
	GameState.areas["outskirts"]["rescued"] = []
	GameState.areas["outskirts"]["reclaimed"] = false
	GameState.areas["outskirts"]["nests"] = []
	GameState.start_quest("reclaim_outskirts", true)
	game.load_area("outskirts", Vector2.INF)
	await wait(1.0)
	var pl: Player = game.local_player
	var resc: Interactable = null
	for iid in game.builder.interactables.keys():
		var it: Interactable = game.builder.interactables[iid]
		if it.kind == "rescue" and it.data.get("survivor", "") == "jonah":
			resc = it
	check(resc != null, "rescue: Jonah waits on Route 9")
	if resc:
		for z in get_tree().get_nodes_in_group("zombies"):
			z.global_position += Vector3(200, 0, 200)   # a follower goes after the dead nearby
		pl.global_position = resc.global_position + Vector3(1.5, 0.1, 0)
		game.on_interact(resc, pl)
		await wait(0.6)
		game.close_menus_for_test()
		var f: Node3D = game.npcs.get("F_jonah")
		check(GameState.roster.get("jonah", {}).get("job", "") == "expedition", "rescue: Jonah joins the party (job: %s)" % GameState.roster.get("jonah", {}).get("job", "-"))
		check(f != null and is_instance_valid(f) and f.is_in_group("followers"), "rescue: Jonah follows you as a party member")
		await wait(2.5)
		check(f != null and is_instance_valid(f) and f.global_position.distance_to(pl.global_position) < 6.0,
			"rescue: Jonah stays beside you (%.1f m)" % (f.global_position.distance_to(pl.global_position) if f and is_instance_valid(f) else -1.0))
		check(not is_instance_valid(resc) or resc.is_queued_for_deletion(), "rescue: the HELP! spot is gone once rescued")
		# a full party: the next one heads home instead
		var others: Array = GameState.roster.keys().filter(func(k): return k != "jonah" and GameState.survivor_controlled_by(k) == 0 and GameState.roster[k]["alive"])
		if not others.is_empty():
			GameState.roster[others[0]]["job"] = "expedition"
			GameState.rescue_survivor("mike", "outskirts")
			await wait(0.3)
			check(GameState.roster.get("mike", {}).get("job", "") == "idle" and not game.npcs.has("F_mike"), "rescue: with the party full, the survivor heads home")
	# --- nests: hold interact about 5 s to burn; letting go early doesn't
	var nid: String = game.builder.nests.keys()[0] if not game.builder.nests.is_empty() else ""
	check(nid != "", "nests: Route 9 has a nest to burn")
	if nid != "":
		var nest: Interactable = game.builder.nests[nid]
		for z in get_tree().get_nodes_in_group("zombies"):
			z.global_position += Vector3(200, 0, 200)   # keep the dead out of the way
		pl.global_position = nest.global_position + Vector3(0, 0.1, 3.0)
		await wait(0.4)
		check(pl.interact_target == nest, "nests: standing next to a nest offers to burn it")
		check(nest.prompt().to_lower().contains("hold"), "nests: the prompt says to hold the button (%s)" % nest.prompt())
		var lbl := ""
		for c in nest.get_children():
			if c is Label3D:
				lbl = (c as Label3D).text
		check(lbl.contains("hold") and lbl.contains(Settings.prompt("interact")), "nests: the label names the button to hold (%s)" % lbl)
		Input.action_press("interact")
		await wait(2.0)
		check(pl.searching_t > 1.0 and float(pl.get_meta("search_len", 0.0)) >= 4.5, "nests: holding interact fills the burn bar (%.1f s)" % pl.searching_t)
		Input.action_release("interact")
		await wait(0.3)
		check(pl.searching_t < 0.0 and game.builder.nests.has(nid) and not nid in GameState.area_state("outskirts")["nests"], "nests: letting go early doesn't burn it")
		pl.global_position = nest.global_position + Vector3(0, 0.1, 3.0)
		await wait(0.2)
		Input.action_press("interact")
		await wait(5.6)
		Input.action_release("interact")
		await wait(0.2)
		check(nid in GameState.area_state("outskirts")["nests"] and not game.builder.nests.has(nid), "nests: holding interact for 5 s burns it")
	# --- the homestead: icons per building, names on the map, trees, barn
	for bid in ["well", "garden", "workshop", "watchtower", "smokehouse", "woodshed", "infirmary", "bunkhouse", "palisade"]:
		DevConsole.commands["build"]["cb"].call([bid, "1"])
	game.load_area("homestead", Vector2.INF)
	await wait(1.0)
	pl = game.local_player
	var marks: Array = game.hud.minimap.building_marks()
	var ids := {}
	for m in marks:
		ids[m["id"]] = m["name"]
	var missing := []
	for bid in ["farmhouse", "well", "garden", "barn", "workshop", "watchtower", "bunkhouse", "smokehouse", "woodshed", "infirmary", "plan_table", "stash", "gate"]:
		if not ids.has(bid) or Minimap._icon(bid) == null:
			missing.append(bid)
	check(missing.is_empty(), "minimap: every homestead building has its own icon (missing: %s)" % ", ".join(missing))
	game.open_map()
	await wait(0.5)
	var big: Array = []
	if game.open_menu:
		big = game.open_menu.find_children("*", "Control", true, false).filter(func(n): return n is Minimap)
	check(not big.is_empty() and big[0].show_labels and str(ids.get("plan_table", "")) != "", "map: the full map names the buildings")
	game.close_menus_for_test()
	await wait(0.2)
	# a tree you're chopping never fades, even when it covers you
	var back: Vector3 = game.camera.global_transform.basis.z
	back.y = 0
	back = back.normalized()
	var tu := -1
	for i in game._occ_units.size():
		var u: Dictionary = game._occ_units[i]
		if u.get("tree", false) and is_instance_valid(u["node"]) and u["node"].is_in_group("choppable") and (u["box"] as AABB).end.y > 4.0 \
				and (u["node"] as Node3D).global_position.length() < 45.0:
			tu = i
			break
	check(tu >= 0, "trees: found a tall tree to chop")
	if tu >= 0:
		var t3: Node3D = game._occ_units[tu]["node"]
		pl.global_position = t3.global_position - back * 1.2 + Vector3(0, 0.1, 0)
		await wait(0.6)
		var a0 := 0.0
		for pt in game._occ_units[tu]["parts"]:
			a0 = maxf(a0, (pt[0] as MeshInstance3D).transparency)
		check(a0 < 0.05, "trees: a canopy doesn't fade the moment it covers you (%.2f)" % a0)
		for k in 5:
			game.chop_tree(t3, 0.01, pl)
			await wait(0.6)
		var a1 := 0.0
		for pt in game._occ_units[tu]["parts"]:
			a1 = maxf(a1, (pt[0] as MeshInstance3D).transparency)
		check(a1 < 0.05, "trees: the tree you're chopping stays solid (%.2f)" % a1)
		t3.set_meta("chop_hp", TREE_CHOPS_FULL)
		t3.remove_meta("chopped_ms")
	# inside the barn only the roof fades
	pl.global_position = Vector3(-30 + 0.985 * 2.0, 0.2, 12 + 0.174 * 2.0)
	await wait(1.5)
	var broof: Node3D = null
	for r in get_tree().get_nodes_in_group("roof"):
		if r.has_meta("walls_view"):
			broof = r
	check(broof != null, "barn: the roof is its own piece")
	if broof:
		var barn_root: Node3D = broof.get_parent()
		var rm := broof.get_node_or_null("RoofMesh") as GeometryInstance3D
		var fl := barn_root.get_node_or_null("BarnFloor") as GeometryInstance3D
		var solid := 0
		var far_d := -1.0
		var far_solid := false
		for i in 4:
			var w := barn_root.get_node_or_null("BarnWall%d" % i) as GeometryInstance3D
			if w and w.transparency < 0.05:
				solid += 1
			if w:
				var wd: float = (w.global_transform * (w as VisualInstance3D).get_aabb()).get_center().distance_to(game.camera.global_position)
				if wd > far_d:
					far_d = wd
					far_solid = w.transparency < 0.05
		check(far_solid, "barn: inside, the far wall stays solid")
		check(rm != null and rm.transparency > 0.5, "barn: inside, the roof fades (%.2f)" % (rm.transparency if rm else -1.0))
		check(fl != null and fl.transparency < 0.01, "barn: inside, the floor stays")
		check(solid >= 2, "barn: inside, the walls not in the way stay solid (%d of 4)" % solid)
	# put everything back
	DevConsole.god = saved_god
	GameState.roster = saved_roster
	GameState.quests = saved_quests
	GameState.areas["outskirts"] = saved_out
	GameState.buildings = saved_b
	GameState.buildings_changed.emit()
	game.load_area("homestead", Vector2.INF)
	await wait(0.8)


const TREE_CHOPS_FULL := 3.0


## Walk every menu tab to the bottom with the d-pad and the mouse wheel,
## rebuilding the planner on the way (the crash report: scrolling to the bottom
## of the building list).
func _menu_scroll_checks() -> void:
	GameState.add_to_stash("wood", 200)
	GameState.add_to_stash("cloth", 50)
	GameState.add_to_stash("scrap", 50)
	var m: Control = HomesteadMenu.new()
	game.show_menu(m)
	await wait(0.5)
	for t in m.tabs.get_tab_count():
		m.tabs.current_tab = t
		m._after_tab()
		await wait(0.25)
		for i in 40:
			_press("ui_down")
			await get_tree().process_frame
			if i % 10 == 5:
				m.refresh(true)
				await get_tree().process_frame
		var sc: ScrollContainer = m.tabs.get_current_tab_control()
		for i in 30:
			var wheel := InputEventMouseButton.new()
			wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
			wheel.pressed = true
			wheel.position = sc.get_global_rect().get_center()
			wheel.global_position = wheel.position
			Input.parse_input_event(wheel)
			await get_tree().process_frame
		await wait(0.2)
		check(is_instance_valid(m) and m.is_inside_tree(), "planner: tab %s scrolled to the bottom without trouble" % m.tabs.get_tab_title(t))
	# start a build at the bottom of the list and keep scrolling while it refreshes
	m.tabs.current_tab = 0
	m._after_tab()
	await wait(0.2)
	for i in 40:
		_press("ui_down")
		await get_tree().process_frame
	var f := get_viewport().gui_get_focus_owner()
	if f is Button and not f.disabled:
		f.pressed.emit()
	for i in 20:
		_press("ui_up" if i % 2 else "ui_down")
		await get_tree().process_frame
	await wait(0.3)
	check(is_instance_valid(m) and m.is_inside_tree(), "planner: building from the bottom of the list and moving on is fine")
	game.close_menus_for_test()
	await wait(0.3)


func _press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)


func _refill_now(m: Control) -> void:
	m._fill(true)


func _cname(c: Control) -> String:
	var t: String = c.get("text") if c.get("text") is String else ""
	return "%s'%s'" % [c.get_class(), t.substr(0, 24)]


## The stash screen moves things both ways, by mouse and by controller.
func _stash_take() -> void:
	var p: Node = game.local_player
	var pack: Dictionary = p.state()["pack"]
	pack.clear()
	pack["bandage"] = 1
	GameState.add_to_stash("canned_beans", 3)
	var m: Control = StashMenu.new()
	game.show_menu(m)
	await wait(0.3)
	var before := int(pack.get("canned_beans", 0))
	m._move("canned_beans", "stash", 1)
	await wait(0.2)
	check(int(p.state()["pack"].get("canned_beans", 0)) == before + 1, "stash: taking an item puts it in the backpack (%d -> %d)" % [before, int(p.state()["pack"].get("canned_beans", 0))])
	# controller: from the backpack list, right moves into the stash list
	UIKit.focus_first(m.left)
	await wait(0.1)
	var f0 := get_viewport().gui_get_focus_owner()
	var ev := InputEventAction.new()
	ev.action = "ui_right"
	ev.pressed = true
	for _i in 2:   # backpack item > its Store all > the stash list
		Input.parse_input_event(ev)
		await wait(0.15)
	var f1 := get_viewport().gui_get_focus_owner()
	check(f1 != null and m.right.is_ancestor_of(f1), "stash: right on the controller moves from backpack to stash (%s -> %s)" % [f0, f1])
	# storing ONE item must move exactly one and leave the rest of the pack alone
	pack = p.state()["pack"]
	pack["bandage"] = 2
	pack["canned_beans"] = 4
	var st_b := GameState.stash_count("bandage")
	m._move("bandage", "pack", 1)
	await wait(0.2)
	pack = p.state()["pack"]
	check(int(pack.get("bandage", 0)) == 1 and int(pack.get("canned_beans", 0)) == 4 and GameState.stash_count("bandage") == st_b + 1,
		"stash: storing one moves exactly one, the rest stays (pack bandage %d beans %d, stash bandage %d -> %d)" % [int(pack.get("bandage", 0)), int(pack.get("canned_beans", 0)), st_b, GameState.stash_count("bandage")])
	# take all: totals add up on both sides
	var st_beans := GameState.stash_count("canned_beans")
	var pk_beans := int(pack.get("canned_beans", 0))
	m._move("canned_beans", "stash", 9999)
	await wait(0.2)
	pack = p.state()["pack"]
	var got := int(pack.get("canned_beans", 0)) - pk_beans
	check(got > 0 and GameState.stash_count("canned_beans") == st_beans - got,
		"stash: take all, counts add up (took %d, stash %d -> %d)" % [got, st_beans, GameState.stash_count("canned_beans")])
	# store everything: all of it arrives, and the controller can still move around
	var total := 0
	for k in pack.keys():
		total += int(pack[k])
	var before_all := 0
	for k in pack.keys():
		before_all += GameState.stash_count(k)
	var keys := pack.keys()
	m._deposit_all()
	await wait(0.3)
	var after_all := 0
	for k in keys:
		after_all += GameState.stash_count(k)
	check(p.state()["pack"].is_empty() and after_all == before_all + total, "stash: store everything moves every item (%d stored)" % (after_all - before_all))
	var f2 := get_viewport().gui_get_focus_owner()
	check(f2 != null and m.is_ancestor_of(f2) and f2.is_visible_in_tree(), "stash: after store everything the controller still has a place in the menu (%s)" % f2)
	var ev2 := InputEventAction.new()
	ev2.action = "ui_down"
	ev2.pressed = true
	Input.parse_input_event(ev2)
	await wait(0.15)
	var f3 := get_viewport().gui_get_focus_owner()
	check(f3 != null and m.is_ancestor_of(f3), "stash: and can move down the list (%s)" % f3)
	# random back-and-forth: for every item, backpack + stash must always add up
	# to the same total, and the numbers on screen must match the real ones
	var items := ["bandage", "canned_beans", "bottled_water", "cloth", "fresh_produce", "raw_meat", "firewood"]
	for it in items:
		GameState.add_to_stash(it, 6)
	var tot := {}
	for it in items:
		tot[it] = GameState.stash_count(it) + int(p.state()["pack"].get(it, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var bad := ""
	for step in 300:
		var it: String = items[rng.randi() % items.size()]
		var r := rng.randi() % 10
		if r < 4:
			m._move(it, "stash", 1)
		elif r < 8:
			m._move(it, "pack", 1)
		elif r == 8:
			m._move(it, "stash" if rng.randi() % 2 == 0 else "pack", 9999)
		else:
			m._deposit_all()
		await get_tree().process_frame
		for k in items:
			var now := GameState.stash_count(k) + int(p.state()["pack"].get(k, 0))
			if now != int(tot[k]) and bad == "":
				bad = "step %d: %s total %d, expected %d" % [step, k, now, tot[k]]
	check(bad == "", "stash: 300 random moves, every item's backpack + stash total stays exact " + bad)
	await wait(0.2)
	var shown_ok := true
	for row in m.right.get_children() + m.left.get_children():
		if row.is_queued_for_deletion():
			continue
		for c in row.get_children():
			if c is Button and c.has_meta("item"):
				var k: String = c.get_meta("item")
				var real := GameState.stash_count(k) if m.right.is_ancestor_of(c) else int(p.state()["pack"].get(k, 0))
				if not c.text.ends_with("×%d" % real):
					shown_ok = false
					print("MISMATCH ", c.text, " real ", real)
	check(shown_ok, "stash: every number on screen matches what is really there")
	# the "how many?" box: opens on an item, the pad changes the amount, the
	# split button halves the stack, confirm moves exactly that many
	GameState.add_to_stash("cloth", 10)
	_refill_now(m)
	await wait(0.3)
	var cb: Button = null
	for row in m.right.get_children():
		if not row.is_queued_for_deletion() and row.get_child(0).get_meta("item", "") == "cloth":
			cb = row.get_child(0)
	check(cb != null, "stash: cloth row exists")
	if cb:
		cb.grab_focus()
		await wait(0.1)
		var take_all_btn: Button = cb.get_parent().get_child(1)
		_press("ui_right")
		await wait(0.15)
		check(get_viewport().gui_get_focus_owner() == take_all_btn, "stash: right on a stash item reaches its Take all button")
		cb.grab_focus()
		await wait(0.1)
		cb.pressed.emit()
		await wait(0.3)
		check(m._pop != null and get_viewport().gui_get_focus_owner() == m._pop_slider, "stash: selecting an item opens the how-many box with the amount focused")
		var res := _focus_reach(m._pop)
		check(res == "", "controller reaches every button: stash how-many box " + res)
		_press("ui_right")
		await wait(0.1)
		_press("ui_right")
		await wait(0.1)
		check(int(m._pop_slider.value) == 3, "stash: right twice on the pad = 3 (%d)" % int(m._pop_slider.value))
		var cloth_stash := GameState.stash_count("cloth")
		var cloth_pack := int(p.state()["pack"].get("cloth", 0))
		_press("ui_accept")
		await wait(0.3)
		check(m._pop == null and GameState.stash_count("cloth") == cloth_stash - 3 and int(p.state()["pack"].get("cloth", 0)) == cloth_pack + 3,
			"stash: confirm moves exactly 3 (stash %d -> %d, pack %d -> %d)" % [cloth_stash, GameState.stash_count("cloth"), cloth_pack, int(p.state()["pack"].get("cloth", 0))])
		# split the stack from the stash side
		var cb2: Button = null
		for row in m.right.get_children():
			if not row.is_queued_for_deletion() and row.get_child(0).get_meta("item", "") == "cloth":
				cb2 = row.get_child(0)
		var have := GameState.stash_count("cloth")
		cb2.pressed.emit()
		await wait(0.3)
		for btn in m._pop.find_children("*", "Button", true, false):
			if btn.text.begins_with("Split"):
				btn.pressed.emit()
		check(int(m._pop_slider.value) == int(ceil(have / 2.0)), "stash: split stack picks half (%d of %d)" % [int(m._pop_slider.value), have])
		_press("ui_cancel")
		await wait(0.3)
		check(m._pop == null and is_instance_valid(m) and m.is_inside_tree() and GameState.stash_count("cloth") == have,
			"stash: B closes only the how-many box and moves nothing")
		var f := get_viewport().gui_get_focus_owner()
		check(f != null and m.is_ancestor_of(f), "stash: after the box closes the controller is back in the list (%s)" % f)
	# a weapon comes out one at a time
	GameState.add_to_stash("kitchen_knife", 2)
	var wc := GameState.stash_count("kitchen_knife")
	m._move("kitchen_knife", "stash", 9999)
	await wait(0.2)
	check(GameState.stash_count("kitchen_knife") == wc - 1, "stash: weapons are taken one at a time (%d -> %d)" % [wc, GameState.stash_count("kitchen_knife")])
	game.close_menus_for_test()
	await wait(0.2)


## Pause menu -> Quit to Title with the controller only, then the title menu
## must answer the D-pad and A (the user's report, twice).
func _quit_to_title_pad() -> void:
	await _pad(JOY_BUTTON_START)
	await wait(0.4)
	var quit_btn: Button = null
	for n in get_tree().root.find_children("*", "Button", true, false):
		if n is Button and n.text.to_lower().contains("quit to title") and n.is_visible_in_tree():
			quit_btn = n
	check(quit_btn != null, "quit to title: Start opens the pause menu with Quit to Title")
	if quit_btn == null:
		return
	# walk to it with the D-pad, like a player would
	for i in 20:
		if get_viewport().gui_get_focus_owner() == quit_btn:
			break
		await _pad(JOY_BUTTON_DPAD_DOWN)
	check(get_viewport().gui_get_focus_owner() == quit_btn, "quit to title: the D-pad reaches Quit to Title")
	await _pad(JOY_BUTTON_A)
	await wait(1.5)
	var title: Node = null
	for n in get_tree().root.find_children("*", "", true, false):
		if n is TitleScreen:
			title = n
	check(title != null and not get_tree().paused, "quit to title: the title screen is up and nothing is paused")
	if title == null:
		return
	var f := get_viewport().gui_get_focus_owner()
	check(f != null and title.menu.is_ancestor_of(f), "quit to title: a title menu button has controller focus (%s)" % [f.text if f is Button else str(f)])
	var start_f := f
	await _pad(JOY_BUTTON_DPAD_DOWN)
	f = get_viewport().gui_get_focus_owner()
	check(f != null and f != start_f and title.menu.is_ancestor_of(f), "quit to title: D-pad down moves through the title menu")
	# A on Options opens it
	for b in title.menu.get_children():
		if b is Button and b.text == "Options":
			b.grab_focus()
	await get_tree().process_frame
	await _pad(JOY_BUTTON_A)
	await wait(0.5)
	var opened := false
	for n in get_tree().root.find_children("*", "", true, false):
		if n is OptionsPanel and n.is_inside_tree():
			opened = true
			n.queue_free()
	check(opened, "quit to title: A on Options opens it")
	await wait(0.3)


func _pad(button: JoyButton) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		e.device = 0
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().process_frame


func _tutorial_flow() -> void:
	game.start_tutorial()
	await wait(4.5)
	var t: Node = game.tutorial
	check(t != null and t.is_inside_tree(), "tutorial starts on a new game")
	if t == null:
		return
	check(GameState.clock_frozen, "tutorial stops the clock")
	var p: Node = game.local_player
	var pack0: int = t._pack_total()
	t._show(t.S_SEARCH)
	check(t._crate != null and is_instance_valid(t._crate), "tutorial crate placed")
	var gift: String = t._gift
	game.on_interact(t._crate, p)
	await wait(5.0)
	var lm = game.open_menu
	check(lm != null and lm.has_method("take_all"), "searching opens the loot window")
	check(t._pack_total() == pack0, "nothing goes in the pack until you take it")
	if lm and lm.has_method("take_all"):
		var first: String = lm.items.keys()[0]
		lm.take(first)
		check(t._pack_total() > pack0 or t._weapons().has(first), "taking one stack puts it in the pack")
		lm.close()
		await wait(0.3)
		check(t._crate.has_meta("left_items") and not t._crate.used, "what you leave stays in the crate")
		game.on_interact(t._crate, p)
		await wait(0.3)
		check(game.open_menu != null and game.open_menu.has_method("take_all"), "the crate opens again without another search")
		game.open_menu.take_all()
		await wait(0.3)
		check(game.open_menu == null and t._crate.used, "taking everything closes the window and empties the crate")
	check(t._pack_total() > pack0, "searching the crate fills the pack")
	check(gift == "" or t._weapons().has(gift), "crate gives a weapon (%s)" % gift)
	# the weapon-swap step passes with the controller's RB
	if t._weapons().size() >= 2:
		t._show(t.S_SWAP)
		await wait(0.5)
		var eq0: int = p.state().get("equipped", 0)
		await _pad(JOY_BUTTON_RIGHT_SHOULDER)
		check(int(p.state().get("equipped", 0)) != eq0, "RB switches to the next weapon")
		await _pad(JOY_BUTTON_LEFT_SHOULDER)
		await wait(0.2)
		check(t.step == t.S_SWAP and t._done, "swapping with RB (even back with LB) passes the tutorial's swap step")
	t._show(t.S_LISTEN)
	check(t._marker_pos.distance_to(p.global_position) > 20.0, "walker warning marker is far away (%.0f m)" % t._marker_pos.distance_to(p.global_position))
	t._show(t.S_WALKER)
	await wait(1.0)
	var z = t._zombie
	check(z != null and is_instance_valid(z) and z.name in game.npcs, "tutorial walker spawns")
	if z and is_instance_valid(z) and z.name in game.npcs:
		check(z.global_position.distance_to(p.global_position) > 20.0, "walker starts far from the player (%.0f m)" % z.global_position.distance_to(p.global_position))
		game.damage_zombie_host(z.name, 999.0, Vector3.FORWARD, 0.0, 1)
	await wait(3.0)
	check(t.step == t.S_LOOT and t._bag != null, "walker drops a bag and the loot step starts")
	if t._bag:
		game.on_interact(t._bag, p)
		await wait(4.0)
	check(t.step >= t.S_END, "looting the bag moves to the last step")
	t.finish()
	await wait(1.0)
	check(not GameState.clock_frozen, "clock runs again after the tutorial")


func run() -> void:
	var main := get_tree().get_first_node_in_group("main")
	main.to_title()
	await wait(1.0)
	await _title_focus()
	await _update_progress()
	main.new_game("mara")
	await wait(1.0)
	game = get_tree().get_first_node_in_group("game_world")
	check(game != null, "game world started")
	check(game.local_player != null, "local player spawned")
	check(GameState.quests.has("first_walls"), "starting quests active")
	check(Content.errors.is_empty(), "content has no errors: %s" % str(Content.errors))
	await wait(2.0)
	check(game.nav_ready, "navigation mesh baked")
	await _game_focus()
	await _mouse_controls()
	await _roof_fade()
	await _collision_and_fade()
	await _stash_take()
	await _menu_scroll_checks()
	await _focus_audit()
	await _raid_checks()
	await _gfx_checks()
	await _rescue_nest_map_checks()
	await _ui_checks()
	await _progression_checks()
	await _wall_checks()
	await _gear_checks()
	await _jobs_checks()
	# quick use takes the item you picked, not just what you need most
	var qp: Node = game.local_player
	var pk: Dictionary = qp.state()["pack"]
	pk["canned_beans"] = 2
	pk["bandage"] = 2
	qp.set_quick_item("bandage")
	qp.quick_use()
	check(int(pk.get("bandage", 0)) == 1 and int(pk.get("canned_beans", 0)) == 2, "quick use takes the picked item (bandage), not food")
	# every key and mouse button does one job
	var used := {}
	for act in ["attack", "aim", "interact", "dodge", "reload", "inventory", "weapon_next", "weapon_prev", "sprint", "sprint_hold",
			"flashlight", "quick_use", "zoom_in", "zoom_out", "pause", "journal", "map", "narrate"]:
		for ev in InputMap.action_get_events(act):
			if ev is InputEventKey or ev is InputEventMouseButton:
				var k := ev.as_text()
				if used.has(k):
					check(false, "%s is bound to both %s and %s" % [k, used[k], act])
				used[k] = act
	var wd := false
	for ev in InputMap.action_get_events("zoom_out"):
		wd = wd or (ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_WHEEL_DOWN)
	check(wd, "mouse wheel down zooms out")
	check(used.size() > 20, "no key or mouse button is bound twice (%d checked)" % used.size())
	for f in ["capsule", "wide", "hero", "logo", "icon"]:
		check(FileAccess.get_file_as_bytes("res://assets/steam/%s.png" % f).size() > 1000, "Steam artwork %s ships with the game" % f)
	await _tutorial_flow()
	# --- build the palisade
	GameState.add_to_stash("wood", 40)
	check(GameState.start_build("palisade"), "palisade construction starts")
	GameState.advance_minutes(60 * 9)
	check(GameState.building_level("palisade") == 1, "palisade finished after 9 hours")
	check(GameState.quests["first_walls"]["state"] == "done", "first quest completes")
	check(GameState.wall_hp > 0, "walls have hp")
	await wait(0.5)
	# --- nightfall raid (raids only come on announced horde nights)
	GameState.flags["next_raid_day"] = GameState.day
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
		# horde zombies that spawn right at their spot on the wall stand and
		# batter it, so look at the whole horde, not just the first one
		var p0s := {}
		for z in zs:
			p0s[z] = (z as Node3D).global_position
		await wait(2.0)
		var moved := 0
		var near_wall := 0
		for z in p0s.keys():
			if not is_instance_valid(z):
				continue
			if (z as Node3D).global_position.distance_to(p0s[z]) > 0.3:
				moved += 1
			elif game.has_method("raid_spot_for"):
				near_wall += 1
		check(moved > 0, "raid zombies move toward the homestead (%d moving, %d at the wall)" % [moved, near_wall])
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
	await _nest_checks()
	# --- every area builds
	for aid in Content.db["areas"].keys():
		game.load_area(aid, Vector2.INF)
		await wait(0.5)
		check(game.area_id == aid and game.local_player != null, "area builds: " + aid)
		await wait(0.8)
		var fu := 0
		for k in game._occ_faded.keys():
			if float(game._occ_faded[k]) > 0.0:
				fu += 1
		check(fu <= 2, "%s: arriving, at most a couple of things fade (%d of %d)" % [aid, fu, game._occ_units.size()])
	await _quit_to_title_pad()
	print("SMOKE TEST DONE: %d failure(s)" % fails)
	get_tree().quit(fails)
