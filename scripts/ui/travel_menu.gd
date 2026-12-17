class_name TravelMenu
extends GameMenu
## Choose a district of Wrenfield to scavenge, and who comes along.

var crew_box: HBoxContainer


func min_size() -> Vector2:
	return Vector2(1000, 0)


func build() -> void:
	body.add_child(UIKit.heading("The Road to Wrenfield", 34))
	var s := GameState.season()
	var dusk := float(s.get("dusk", 19)) * 60.0
	body.add_child(UIKit.label("Now %s  ·  dark at %02d:%02d" % [GameState.clock_text(), int(dusk / 60), int(dusk) % 60], 22, UIKit.MUTED))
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
	var head := HBoxContainer.new()
	var who := UIKit.label("Who comes along", 24, UIKit.GOLD)
	who.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(who)
	crew_note = UIKit.label("", 20, UIKit.MUTED)
	crew_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crew_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	crew_note.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(crew_note)
	body.add_child(head)
	crew_box = HBoxContainer.new()
	crew_box.add_theme_constant_override("separation", 12)
	body.add_child(crew_box)
	_crew()
	var stay := UIKit.button("Stay home", close)
	body.add_child(stay)
	_wire_focus(stay)


## The crew cards sit in a row under the district list: make left/right walk
## the row (wrapping), up go back to the districts and down to "Stay home",
## so every survivor can be reached with a controller or the keyboard.
func _wire_focus(stay: Control) -> void:
	var cards: Array = _cards.values()
	if cards.is_empty():
		return
	var last_district: Control = null
	for c in body.get_children():
		if c is Button and c != stay and not c.disabled:
			last_district = c
	for i in cards.size():
		var b: Button = cards[i]
		b.focus_neighbor_left = b.get_path_to(cards[(i - 1 + cards.size()) % cards.size()])
		b.focus_neighbor_right = b.get_path_to(cards[(i + 1) % cards.size()])
		b.focus_neighbor_bottom = b.get_path_to(stay)
		if last_district:
			b.focus_neighbor_top = b.get_path_to(last_district)
	stay.focus_neighbor_top = stay.get_path_to(cards[0])
	if last_district:
		last_district.focus_neighbor_bottom = last_district.get_path_to(cards[0])


const MAX_CREW := 2
var crew_note: Label
var _cards := {}


## One card per survivor at home. Pressing a card adds or removes them; the
## cards update in place, so you can pick several without leaving the screen.
func _crew() -> void:
	_cards.clear()
	for sid in GameState.living_survivors():
		if GameState.survivor_controlled_by(sid) != 0:
			continue
		var sd := Content.get_entry("survivors", sid)
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(176, 210)
		b.icon = Portraits.get_tex(sid, sd)
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.add_theme_constant_override("icon_max_width", 120)
		b.add_theme_font_size_override("font_size", 19)
		b.focus_mode = Control.FOCUS_ALL
		b.toggled.connect(func(on: bool): _set_coming(sid, on))
		crew_box.add_child(b)
		_cards[sid] = b
	if _cards.is_empty():
		crew_box.add_child(UIKit.label("Nobody else is at home.", 20, UIKit.MUTED))
	_refresh_crew()


func _coming() -> Array:
	return GameState.roster.keys().filter(func(k): return GameState.roster[k].get("job") == "expedition")


func _set_coming(sid: String, on: bool) -> void:
	var was: bool = GameState.roster[sid].get("job") == "expedition"
	if on == was:
		return
	if on and _coming().size() >= MAX_CREW:
		Audio.ui("ui_back")
		crew_note.text = "Only %d can come. Press someone to leave them home." % MAX_CREW
		_refresh_crew(false)
		return
	Audio.ui("ui_accept")
	GameState.req("assign_job", [sid, "expedition" if on else "idle"])
	# a co-op guest waits for the host to confirm; show the choice right away
	if not Net.is_host():
		GameState.roster[sid]["job"] = "expedition" if on else "idle"
	_refresh_crew()


func _refresh_crew(update_note := true) -> void:
	var coming := _coming()
	for sid in _cards:
		var b: Button = _cards[sid]
		var r: Dictionary = GameState.roster[sid]
		var sd := Content.get_entry("survivors", sid)
		var on: bool = sid in coming
		b.set_pressed_no_signal(on)
		var hp := int(round(100.0 * float(r.get("hp", 100)) / float(sd.get("health", 100))))
		var job: String = r.get("job", "idle")
		var home_txt := "stays home" if job in ["idle", "expedition"] else "at home: %s" % job
		b.text = "%s\n%s\n%s" % [str(sd.get("name", sid)).split(" ")[0], "Health %d%%" % hp, "COMING" if on else home_txt]
		b.modulate = Color.WHITE if on else Color(0.78, 0.78, 0.78)
	if update_note:
		crew_note.text = "%d of %d chosen" % [coming.size(), MAX_CREW]


func _go(id: String) -> void:
	var g := game
	queue_free()
	g.travel_to(id)
