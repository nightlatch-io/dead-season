class_name JournalMenu
extends GameMenu
## Tasks, the season calendar and winter readiness, the state of Wrenfield,
## the homestead roster and statistics.


const MAP_TAB := 5
var start_tab := -1


## The area around you, larger than the corner map: roads, buildings, the
## palisade, exits, unsearched containers and your current goal.
func _map(box: VBoxContainer) -> void:
	box.add_child(UIKit.label(game.area_def.get("name", "") if game else "", 24, UIKit.GOLD))
	var c := CenterContainer.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(c)
	var m := Minimap.new()
	m.game = game
	# home is small and busy: zoom in so every building's name fits
	m.meters = 40.0 if game and game.area_def.get("kind") == "homestead" else 70.0
	m.show_labels = true
	m.custom_minimum_size = Vector2(400, 400)
	if game and game.hud and game.hud.minimap:
		m.objective_pos = game.hud.minimap.objective_pos
	c.add_child(m)
	var key := UIKit.label("Up is the way the camera faces. Gold: your goal. Red dots: the dead nearby. Orange or red wall: damaged.", 18, UIKit.MUTED)
	key.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(key)


func min_size() -> Vector2:
	return Vector2(980, 0)


func build() -> void:
	body.add_child(UIKit.heading("Journal", 36))
	make_tabs()
	_tasks(tab_page("Tasks"))
	_calendar(tab_page("Seasons"))
	_town(tab_page("Wrenfield"))
	_people(tab_page("Survivors"))
	_stats(tab_page("Record"))
	_map(tab_page("Map"))
	if start_tab >= 0:
		tabs.current_tab = clampi(start_tab, 0, tabs.get_tab_count() - 1)
	footer("{tab_prev} {tab_next} switch tab    {ui_cancel} close")
	body.add_child(UIKit.button("Close", close))


## A focusable row: big title, one short status line; its longer text is spoken.
func _row(box: VBoxContainer, title: String, status: String, spoken: String) -> Button:
	var b := Button.new()
	b.flat = false
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 64)
	b.focus_mode = Control.FOCUS_ALL
	var r := UIKit.rich("[b][color=#c9a45c]%s[/color][/b]\n%s" % [title, status])
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.offset_left = 14
	r.offset_top = 6
	r.add_theme_font_size_override("normal_font_size", 20)
	r.add_theme_font_size_override("bold_font_size", 22)
	b.add_child(r)
	b.focus_entered.connect(func(): Audio.ui("ui_move"))
	UIKit.speak_on_focus(b, spoken)
	box.add_child(b)
	return b


func _tasks(box: VBoxContainer) -> void:
	var done := []
	for qid in GameState.quests.keys():
		var q := Content.get_entry("quests", qid)
		var qs: Dictionary = GameState.quests[qid]
		if qs["state"] != "active":
			done.append(q.get("title", qid))
			continue
		var objs: Array = q.get("objectives", [])
		var next := ""
		var n_done := 0
		for i in objs.size():
			if GameState.objective_done(q, i, qs["progress"]):
				n_done += 1
			elif next == "":
				var cnt := int(objs[i].get("count", 1))
				next = objs[i].get("text", "") + ((" (%d/%d)" % [mini(int(qs["progress"][i]), cnt), cnt]) if cnt > 1 else "")
		var steps := ("  [color=#8a8070]%d of %d done[/color]" % [n_done, objs.size()]) if objs.size() > 1 else ""
		_row(box, q.get("title", qid), "◇ " + next + steps, q.get("desc", ""))
	if not done.is_empty():
		box.add_child(UIKit.label("Done: " + ", ".join(done), 18, UIKit.MUTED))


func _calendar(box: VBoxContainer) -> void:
	var s := GameState.season()
	_row(box, "%s, day %d of %d" % [s.get("name", ""), GameState.day_of_season(), int(s.get("days", 6))],
		"Daylight %02d:00 to %02d:00  ·  around %d°C" % [int(s.get("dawn", 6)), int(s.get("dusk", 19)), int(s.get("temperature", 10))], s.get("desc", ""))
	var dw := GameState.days_until_winter()
	var people := GameState.living_survivors().size()
	var winter := {}
	for se in Content.season_list():
		if se.get("id") == "winter":
			winter = se
	if not winter.is_empty():
		var wdays := int(winter.get("days", 6))
		var food_need := int(ceil(people * float(winter.get("hunger_mult", 1.3)) * wdays))
		var wood_need := int(ceil(people * float(winter.get("firewood_per_survivor", 2.0)) * wdays / maxf(1.0, GameState.bonus("warmth") * 0.5)))
		var water_need := int(ceil(people * float(winter.get("thirst_mult", 0.85)) * wdays))
		var food := GameState.stash_total_by_tag("preserved")
		var wood := GameState.stash_count("firewood")
		var water := GameState.stash_total_by_category("drink") + int(GameState.bonus("water_per_day")) * wdays
		var t := "[b]Ready for winter?[/b] %s\n" % ("(it's here)" if dw == 0 else "(%d days away)" % dw)
		t += _ready_line("Preserved food", food, food_need) + _ready_line("Firewood", wood, wood_need) + _ready_line("Water", water, water_need)
		var rt := UIKit.rich(t)
		rt.add_theme_font_size_override("normal_font_size", 22)
		rt.add_theme_font_size_override("bold_font_size", 22)
		box.add_child(rt)
		var tip := _row(box, "Winter tip", "Fresh food spoils. Smoke it.", Narrator.line("Fresh food spoils. Build a smokehouse to preserve it. The garden freezes in winter."))
		tip.custom_minimum_size.y = 56


func _ready_line(label: String, have: int, need: int) -> String:
	var col := "#90c070" if have >= need else ("#e0b060" if have >= need / 2 else "#e06040")
	return "  %s: [color=%s]%d / %d[/color]\n" % [label, col, have, need]


func _town(box: VBoxContainer) -> void:
	var rc := GameState.reclaimed_count()
	box.add_child(UIKit.label("Wrenfield reclaimed: %d of %d" % [rc.x, rc.y], 24, UIKit.PAPER, UIKit.heading_font))
	var how := UIKit.label("What reclaiming does: each district has nests, heaps where the dead gather and more of them rise. Burn every nest in a district and it's reclaimed. Far fewer of the dead roam there, and each dawn it sends supplies to the homestead.", 17, UIKit.MUTED)
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(how)
	for a in GameState.districts():
		var st := GameState.area_state(a["id"])
		var nests := 0
		for it in a.get("interactables", []):
			if it.get("type") == "nest":
				nests += 1
		var status := "[color=#90c070]Reclaimed: sends supplies each dawn[/color]" if st["reclaimed"] else ("[color=#e0b060]%d of %d nests burned[/color]" % [st["nests"].size(), nests] if st["visited"] and GameState.nests_active(a["id"]) else ("[color=#a09478]Visited[/color]" if st["visited"] else "[color=#8a8070]Unexplored[/color]"))
		if not GameState.district_unlocked(a):
			status = "[color=#6a6058]Unknown[/color]"
		_row(box, a.get("name", a["id"]), status, a.get("desc", ""))


func _people(box: VBoxContainer) -> void:
	box.add_child(UIKit.label("Beds %d  ·  Survivors %d" % [GameState.beds(), GameState.living_survivors().size()], 22))
	for sid in GameState.roster.keys():
		var r: Dictionary = GameState.roster[sid]
		var sd := Content.get_entry("survivors", sid)
		if not r["alive"]:
			box.add_child(UIKit.label("† %s" % sd.get("name", sid), 20, Color(0.5, 0.44, 0.4)))
			continue
		_row(box, sd.get("name", sid), "%s  ·  %s" % [sd.get("trait", {}).get("name", ""), str(r.get("job", "idle")).capitalize()], sd.get("bio", ""))


func _stats(box: VBoxContainer) -> void:
	var s := GameState.stats
	box.add_child(UIKit.rich("Days survived: %d\nNights endured: %d\nThe dead put down: %d\nItems scavenged: %d\nSurvivors lost: %d" % [GameState.day, int(s.get("nights", 0)), int(s.get("kills", 0)), int(s.get("items_found", 0)), int(s.get("deaths", 0))]))
