extends CanvasLayer
## Developer console (` or F1). Type `help` for commands. Also opens the
## content browser (F2) and the area editor (F3). Mods can register extra
## commands with DevConsole.register("name", callable, "help text").

var panel: PanelContainer
var output: RichTextLabel
var input: LineEdit
var history: PackedStringArray = []
var hist_i := 0
var commands: Dictionary = {}
var god := false


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel = PanelContainer.new()
	panel.theme = UIKit.theme()
	panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	panel.custom_minimum_size = Vector2(0, 420)
	panel.visible = false
	add_child(panel)
	var vb := VBoxContainer.new()
	panel.add_child(vb)
	output = RichTextLabel.new()
	output.bbcode_enabled = true
	output.scroll_following = true
	output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	output.add_theme_font_size_override("normal_font_size", 17)
	vb.add_child(output)
	input = LineEdit.new()
	input.placeholder_text = "command  (help, give, spawn, time, season, weather, travel, build, recruit, quest, reclaim, god, reload, validate...)"
	input.text_submitted.connect(_submit)
	vb.add_child(input)
	_register_builtins()
	print_line("[color=#c9a45c]Dead Season developer console.[/color] Type [b]help[/b].")


func register(name: String, cb: Callable, help := "") -> void:
	commands[name] = {"cb": cb, "help": help}


func print_line(t: String) -> void:
	output.append_text(t + "\n")


func _game() -> Node:
	return get_tree().get_first_node_in_group("game_world")


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("dev_console"):
		toggle()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("dev_browser"):
		_open_tool(ContentBrowser.new())
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("dev_editor"):
		if _game():
			_open_tool(AreaEditor.new())
		get_viewport().set_input_as_handled()
	elif panel.visible and event is InputEventKey and event.pressed:
		if event.keycode == KEY_UP and history.size() > 0:
			hist_i = clampi(hist_i - 1, 0, history.size() - 1)
			input.text = history[hist_i]
			input.caret_column = input.text.length()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_DOWN and history.size() > 0:
			hist_i = clampi(hist_i + 1, 0, history.size())
			input.text = history[hist_i] if hist_i < history.size() else ""
			get_viewport().set_input_as_handled()


func _open_tool(tool: Control) -> void:
	for c in get_children():
		if c is ContentBrowser or c is AreaEditor:
			c.queue_free()
			if c.get_script() == tool.get_script():
				return
	add_child(tool)


func toggle() -> void:
	panel.visible = not panel.visible
	if panel.visible:
		input.grab_focus()
		input.clear()
	else:
		input.release_focus()


func _submit(text: String) -> void:
	input.clear()
	text = text.strip_edges()
	if text == "":
		return
	history.append(text)
	hist_i = history.size()
	print_line("[color=#8a8070]> %s[/color]" % text)
	var parts := text.split(" ", false)
	var cmd := parts[0].to_lower()
	var args := parts.slice(1)
	if commands.has(cmd):
		var res = commands[cmd]["cb"].call(args)
		if res is String and res != "":
			print_line(res)
	else:
		print_line("[color=#e06040]Unknown command.[/color] Try help.")


func _register_builtins() -> void:
	register("help", func(_a):
		var t := ""
		var keys := commands.keys()
		keys.sort()
		for k in keys:
			t += "[b]%s[/b]  %s\n" % [k, commands[k]["help"]]
		return t, "list commands")
	register("give", _give, "give <item|weapon> [count]   (to your pack; 'give all' fills the stash)")
	register("stash", _stash, "stash <item> [count]   add to the homestead stash")
	register("spawn", _spawn, "spawn <enemy> [count]   near you")
	register("time", _time, "time <hh:mm>   set the clock")
	register("day", func(a): GameState.set_time(int(a[0]) if a.size() > 0 else GameState.day + 1, GameState.minute); return "Day %d" % GameState.day, "day <n>   jump to a day (season follows)")
	register("season", _season, "season <spring|summer|autumn|winter>")
	register("weather", func(a): GameState.set_weather(a[0] if a.size() > 0 else "clear"); return "Weather: " + GameState.weather, "weather <clear|overcast|rain|fog|snow|blizzard>")
	register("travel", _travel, "travel <area id>   go there now")
	register("areas", func(_a): return ", ".join(Content.db["areas"].keys()), "list areas")
	register("items", func(_a): return ", ".join(Content.db["items"].keys() + Content.db["weapons"].keys()), "list items and weapons")
	register("enemies", func(_a): return ", ".join(Content.db["enemies"].keys()), "list enemies")
	register("build", _build, "build <building> [level]   set a building's level instantly")
	register("recruit", _recruit, "recruit <survivor>")
	register("quest", _quest, "quest <start|complete|list> [id]")
	register("reclaim", _reclaim, "reclaim <area>   mark a district reclaimed")
	register("god", func(_a): god = not god; return "God mode " + ("on" if god else "off"), "toggle invulnerability")
	register("heal", _heal, "restore health and needs")
	register("killall", _killall, "kill every zombie in the area")
	register("reload", _reload, "reload all JSON content and mods (then re-enter the area)")
	register("validate", func(_a): Content.load_all(); return ("[color=#90c070]Content OK.[/color]" if Content.errors.is_empty() else "\n".join(Content.errors)), "check content for errors")
	register("mods", func(_a): return "Mods: %s\nFolders: %s" % [", ".join(Content.loaded_mods), ", ".join(Array(Content.mod_dirs()).map(func(d): return ProjectSettings.globalize_path(d)))], "list mods and mod folders")
	register("export_base", func(_a): return "Base content copied to " + Content.export_base_copy(), "copy base JSON to user://mods/_base_copy")
	register("save", func(a): SaveSystem.save_game(a[0] if a.size() > 0 else "quicksave"); return "", "save [slot]")
	register("load", func(a):
		get_tree().get_first_node_in_group("main").load_and_start(a[0] if a.size() > 0 else "quicksave")
		return "", "load [slot]")
	register("newarea", _newarea, "newarea <id> [size]   create an empty district in your mod and go there")
	register("browser", func(_a): _open_tool(ContentBrowser.new()); return "", "open the content browser (F2)")
	register("editor", func(_a): _open_tool(AreaEditor.new()); return "", "open the area editor (F3)")
	register("fps", func(_a): return "FPS %d, draw calls %d, objects %d" % [Engine.get_frames_per_second(),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)], "performance info")
	register("state", func(_a): return JSON.stringify(GameState.to_dict()).left(3000), "dump world state (truncated)")


func _player() -> Player:
	var g := _game()
	return g.local_player if g else null


func _give(a: Array) -> String:
	if a.is_empty():
		return "give <item> [count]"
	if a[0] == "all":
		for it in Content.db["items"].keys():
			GameState.add_to_stash(it, 20)
		return "Stash filled."
	if not Content.has_item_or_weapon(a[0]):
		return "Unknown item."
	var p := _player()
	if p == null:
		return "Not in game."
	var got := p.add_to_pack(a[0], int(a[1]) if a.size() > 1 else 1)
	return "Gave %d %s" % [got, Content.item_name(a[0])]


func _stash(a: Array) -> String:
	if a.is_empty() or not Content.has_item_or_weapon(a[0]):
		return "stash <item> [count]"
	GameState.add_to_stash(a[0], int(a[1]) if a.size() > 1 else 10)
	return "OK"


func _spawn(a: Array) -> String:
	var g := _game()
	if g == null or not Net.is_host():
		return "Host only, in game."
	var e: String = a[0] if a.size() > 0 else "walker"
	var n := int(a[1]) if a.size() > 1 else 1
	for i in n:
		var p: Vector3 = g.local_player.global_position + Vector3(randf_range(-8, 8), 0, randf_range(-8, 8)) - g.local_player.global_transform.basis.z * 8
		g.spawn_zombie(e, p)
	return "Spawned %d %s" % [n, e]


func _time(a: Array) -> String:
	if a.is_empty():
		return GameState.clock_text()
	var hm: PackedStringArray = a[0].split(":")
	GameState.set_time(GameState.day, float(hm[0]) * 60.0 + (float(hm[1]) if hm.size() > 1 else 0.0))
	return "Time " + GameState.clock_text()


func _season(a: Array) -> String:
	if a.is_empty():
		return GameState.season().get("name", "")
	var d := 1
	for s in Content.season_list():
		if s["id"] == a[0]:
			GameState.set_time(d, GameState.minute)
			GameState.season_changed.emit(s)
			return "Season: " + s["name"] + " (jumped to day %d)" % d
		d += int(s.get("days", 6))
	return "Unknown season."


func _travel(a: Array) -> String:
	var g := _game()
	if g == null or a.is_empty() or Content.get_entry("areas", a[0]).is_empty():
		return "travel <area id>"
	g.load_area(a[0], Vector2.INF)
	return ""


func _build(a: Array) -> String:
	if a.is_empty() or not GameState.buildings.has(a[0]):
		return "build <building> [level]   buildings: " + ", ".join(GameState.buildings.keys())
	var lvl := int(a[1]) if a.size() > 1 else GameState.building_level(a[0]) + 1
	lvl = clampi(lvl, 0, Content.get_entry("buildings", a[0]).get("levels", []).size() - 1)
	GameState.buildings[a[0]]["level"] = lvl
	GameState.buildings[a[0]]["target"] = lvl
	if a[0] == "palisade":
		GameState.wall_hp = GameState.max_wall_hp()
	GameState.buildings_changed.emit()
	GameState.event("build", {"building": a[0], "level": lvl})
	return "%s is now level %d" % [a[0], lvl]


func _recruit(a: Array) -> String:
	if a.is_empty() or Content.get_entry("survivors", a[0]).is_empty():
		return "recruit <survivor>: " + ", ".join(Content.db["survivors"].keys())
	GameState.rescue_survivor(a[0], GameState.current_area)
	return "Recruited."


func _quest(a: Array) -> String:
	if a.is_empty() or a[0] == "list":
		var t := ""
		for q in Content.db["quests"].keys():
			t += "%s  [%s]\n" % [q, GameState.quests.get(q, {}).get("state", "not started")]
		return t
	if a.size() < 2:
		return "quest <start|complete> <id>"
	if a[0] == "start":
		GameState.start_quest(a[1])
	elif a[0] == "complete" and GameState.quests.has(a[1]):
		var q := Content.get_entry("quests", a[1])
		for i in q.get("objectives", []).size():
			GameState.quests[a[1]]["progress"][i] = int(q["objectives"][i].get("count", 1))
		GameState._try_complete(a[1])
	return "OK"


func _reclaim(a: Array) -> String:
	if a.is_empty():
		return "reclaim <area>"
	var area := Content.get_entry("areas", a[0])
	for it in area.get("interactables", []):
		if it.get("type") == "nest":
			GameState.destroy_nest(a[0], it.get("id", "nest"))
	return "OK"


func _heal(_a: Array) -> String:
	var p := _player()
	if p == null:
		return "Not in game."
	var s := p.state()
	s["hp"] = p.max_hp
	s["hunger"] = 100.0
	s["thirst"] = 100.0
	s["fatigue"] = 0.0
	s["warmth"] = 100.0
	p.stamina = p.max_stamina
	return "Healed."


func _killall(_a: Array) -> String:
	var g := _game()
	if g == null or not Net.is_host():
		return "Host only."
	var n := 0
	for z in g.get_tree().get_nodes_in_group("zombies"):
		g.damage_zombie_host(z.name, 99999, Vector3.FORWARD, 0, 1)
		n += 1
	return "Killed %d." % n


func _reload(_a: Array) -> String:
	Content.load_all()
	var g := _game()
	if g:
		var p: Vector3 = g.local_player.global_position
		g.load_area(g.area_id, Vector2(p.x, p.z))
	return "Reloaded: " + Content._summary() + ("" if Content.errors.is_empty() else "\n[color=#e06040]%d errors - run validate[/color]" % Content.errors.size())


func _newarea(a: Array) -> String:
	if a.is_empty():
		return "newarea <id> [size]"
	var id: String = a[0]
	var size := int(a[1]) if a.size() > 1 else 100
	var def := {"id": id, "name": id.capitalize(), "kind": "district", "size": [size, size], "seed": randi() % 10000, "music": "town", "night_music": "night",
		"ground": "roadside", "travel_minutes": 50, "danger": 1.0, "desc": "A new district.", "player_spawn": [0, size / 2 - 6], "arrive_at": [0, size / 2 - 6],
		"yields": {"scrap": 1}, "interactables": [{"type": "travel", "pos": [3, size / 2 - 3], "label": "Road home"}], "props": [], "scatter": [{"type": "grass", "count": 1, "density": 0.8}],
		"spawns": [], "night_spawns": {"interval": 9, "max_alive": 25, "types": {"walker": 1}}}
	var path := Content.write_override("areas", def)
	Content.load_all()
	var g := _game()
	if g:
		g.load_area(id, Vector2.INF)
	return "Created %s in %s. Press F3 to edit it." % [id, ProjectSettings.globalize_path(path)]
