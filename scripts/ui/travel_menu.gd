class_name TravelMenu
extends GameMenu
## Choose a district of Wrenfield to scavenge, and who comes along.

var crew_box: VBoxContainer


func min_size() -> Vector2:
	return Vector2(1000, 0)


func build() -> void:
	body.add_child(UIKit.heading("The Road to Wrenfield", 34))
	var s := GameState.season()
	var dusk := float(s.get("dusk", 19)) * 60.0
	body.add_child(UIKit.label("Now %s  ·  dark at %02d:%02d" % [GameState.clock_text(), int(dusk / 60), int(dusk) % 60], 22, UIKit.MUTED))
	Narrator.say(Narrator.line("The road costs time both ways. Be home before dark."), true)
	for a in GameState.districts():
		var unlocked := GameState.district_unlocked(a)
		var st := GameState.area_state(a["id"])
		var mins := int(a.get("travel_minutes", 40))
		var arrive := GameState.minute + mins
		var late := arrive + mins + 120 > dusk or GameState.is_night()
		var status := "reclaimed" if st["reclaimed"] else ("explored" if st["visited"] else "unexplored")
		var txt := "%s      %d min  ·  danger %s  ·  %s" % [a.get("name", a["id"]), mins, "■".repeat(clampi(int(round(float(a.get("danger", 1.0)) * 2)), 1, 5)), status]
		if not unlocked:
			txt = "Unknown district"
		var b := UIKit.button(txt, func(): _go(a["id"]), 940)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = not unlocked
		if late and unlocked:
			b.add_theme_color_override("font_color", Color(0.95, 0.55, 0.4))
			txt += "  ·  back after dark"
			b.text = txt
		if unlocked:
			UIKit.speak_on_focus(b, a.get("desc", ""))
		else:
			UIKit.speak_on_focus(b, Narrator.line("Explore further before you can find this district."))
		body.add_child(b)
	body.add_child(HSeparator.new())
	body.add_child(UIKit.label("Who comes along (up to 2)", 22, UIKit.GOLD))
	crew_box = VBoxContainer.new()
	body.add_child(crew_box)
	_crew()
	body.add_child(UIKit.button("Stay home", close))


func _crew() -> void:
	UIKit.clear(crew_box)
	var n := 0
	for sid in GameState.living_survivors():
		if GameState.survivor_controlled_by(sid) != 0:
			continue
		var r: Dictionary = GameState.roster[sid]
		var on: bool = r.get("job") == "expedition"
		if on:
			n += 1
		var sd := Content.get_entry("survivors", sid)
		var toggle := func():
			var count := GameState.roster.values().filter(func(x): return x.get("job") == "expedition").size()
			if on:
				GameState.req("assign_job", [sid, "idle"])
			elif count < 2:
				GameState.req("assign_job", [sid, "expedition"])
			_crew()
			UIKit.focus_first(crew_box)
		var b := UIKit.button("%s  %s" % ["✔" if on else "  ", sd.get("name", sid)], toggle, 600)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		crew_box.add_child(b)


func _go(id: String) -> void:
	var g := game
	queue_free()
	g.travel_to(id)
