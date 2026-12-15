class_name JournalMenu
extends GameMenu
## Tasks, the season calendar and winter readiness, the state of Wrenfield,
## the homestead roster and statistics.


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
	footer("%s / %s switch tab    %s close" % [Settings.prompt("tab_prev"), Settings.prompt("tab_next"), Settings.prompt("ui_cancel")])
	body.add_child(UIKit.button("Close", close))


func _tasks(box: VBoxContainer) -> void:
	var active := ""
	var done := ""
	for qid in GameState.quests.keys():
		var q := Content.get_entry("quests", qid)
		var qs: Dictionary = GameState.quests[qid]
		if qs["state"] == "active":
			active += "[b][color=#c9a45c]%s[/color][/b]\n[i]%s[/i]\n" % [q.get("title", qid), q.get("desc", "")]
			var objs: Array = q.get("objectives", [])
			for i in objs.size():
				var cnt := int(objs[i].get("count", 1))
				var mark := "◆" if GameState.objective_done(q, i, qs["progress"]) else "◇"
				active += "   %s %s%s\n" % [mark, objs[i].get("text", ""), (" (%d/%d)" % [mini(int(qs["progress"][i]), cnt), cnt]) if cnt > 1 else ""]
			active += "\n"
		else:
			done += "[color=#7a7060]✓ %s[/color]\n" % q.get("title", qid)
	box.add_child(UIKit.rich(active + ("\n[b]Completed[/b]\n" + done if done != "" else "")))


func _calendar(box: VBoxContainer) -> void:
	var s := GameState.season()
	var t := "[b][color=#c9a45c]%s[/color][/b], day %d of %d\n[i]%s[/i]\n\n" % [s.get("name", ""), GameState.day_of_season(), int(s.get("days", 6)), s.get("desc", "")]
	t += "Daylight %02d:%02d to %02d:%02d.  Around %d°C.\n\n" % [int(s.get("dawn", 6)), int(fmod(float(s.get("dawn", 6)), 1.0) * 60), int(s.get("dusk", 19)), int(fmod(float(s.get("dusk", 19)), 1.0) * 60), int(s.get("temperature", 10))]
	t += "[b]The year[/b]\n"
	for se in Content.season_list():
		var cur: bool = se.get("id") == s.get("id")
		t += "%s %s (%d days): garden x%.1f, firewood %.1f per person a day, raids x%.1f\n" % ["▶" if cur else "  ", se.get("name", ""), int(se.get("days", 6)), float(se.get("garden_mult", 1)), float(se.get("firewood_per_survivor", 0.5)), float(se.get("night_horde_mult", 1))]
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
		t += "\n[b]Winter readiness[/b] %s\n" % ("(winter is here)" if dw == 0 else "(winter in %d days)" % dw)
		t += _ready_line("Preserved food", food, food_need) + _ready_line("Firewood", wood, wood_need) + _ready_line("Water (incl. well)", water, water_need)
		t += "[i]Fresh food spoils. Build a smokehouse to preserve it; the garden freezes in winter.[/i]\n"
	box.add_child(UIKit.rich(t))


func _ready_line(label: String, have: int, need: int) -> String:
	var col := "#90c070" if have >= need else ("#e0b060" if have >= need / 2 else "#e06040")
	return "  %s: [color=%s]%d / %d[/color]\n" % [label, col, have, need]


func _town(box: VBoxContainer) -> void:
	var rc := GameState.reclaimed_count()
	var t := "[b]Wrenfield reclaimed: %d of %d districts[/b]\n\n" % [rc.x, rc.y]
	for a in GameState.districts():
		var st := GameState.area_state(a["id"])
		var nests := 0
		for it in a.get("interactables", []):
			if it.get("type") == "nest":
				nests += 1
		var status := "[color=#90c070]RECLAIMED[/color]" if st["reclaimed"] else ("[color=#e0b060]%d of %d nests burned[/color]" % [st["nests"].size(), nests] if st["visited"] else "[color=#7a7060]unexplored[/color]")
		if not GameState.district_unlocked(a):
			status = "[color=#5a5048]unknown - explore further first[/color]"
		t += "[b][color=#c9a45c]%s[/color][/b]  %s\n[i]%s[/i]\n" % [a.get("name", a["id"]), status, a.get("desc", "")]
		var y := []
		for k in a.get("yields", {}).keys():
			y.append("%d %s" % [int(a["yields"][k]), Content.item_name(k)])
		t += "  When reclaimed, sends each dawn: %s\n\n" % ", ".join(y)
	box.add_child(UIKit.rich(t))


func _people(box: VBoxContainer) -> void:
	var t := "Beds %d  ·  Survivors %d\n\n" % [GameState.beds(), GameState.living_survivors().size()]
	for sid in GameState.roster.keys():
		var r: Dictionary = GameState.roster[sid]
		var sd := Content.get_entry("survivors", sid)
		if not r["alive"]:
			t += "[color=#6a5a50]† %s[/color]\n" % sd.get("name", sid)
			continue
		var who := GameState.survivor_controlled_by(sid)
		t += "[b]%s[/b]  %s  hp %d  morale %d  job: %s%s\n" % [sd.get("name", sid), sd.get("trait", {}).get("name", ""), int(r["hp"]), int(r.get("morale", 70)), r.get("job", "idle"), ("  [color=#80a0c0](%s)[/color]" % Net.player_name(who)) if who != 0 else ""]
	box.add_child(UIKit.rich(t))


func _stats(box: VBoxContainer) -> void:
	var s := GameState.stats
	box.add_child(UIKit.rich("Days survived: %d\nNights endured: %d\nThe dead put down: %d\nItems scavenged: %d\nSurvivors lost: %d" % [GameState.day, int(s.get("nights", 0)), int(s.get("kills", 0)), int(s.get("items_found", 0)), int(s.get("deaths", 0))]))
