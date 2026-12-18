class_name NewGamePanel
extends Control
## Pick who you start as, and whether to open the game to co-op.

var host_coop := false
var cards: HBoxContainer
var choice_buttons: Array[Button] = []


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.015, 0.01, 0.8)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var p := UIKit.panel(Vector2(1300, 0))
	center.add_child(p)
	var vb := VBoxContainer.new()
	p.add_child(vb)
	vb.add_child(UIKit.heading("Who Holds the Homestead?", 38))
	# printed, not read aloud: the player is busy choosing here
	Narrator.stop()
	vb.add_child(UIKit.label("Four of you made it to the old Ashby farm. Pick who you begin as; you can switch later at the planning table.", 21, UIKit.MUTED))
	cards = HBoxContainer.new()
	cards.add_theme_constant_override("separation", 18)
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(cards)
	var btns: Array[Button] = []
	var start_on: Button = null   # the "good first pick" gets focus first
	for s in Content.list("survivors"):
		if not s.get("starting", false):
			continue
		var card := VBoxContainer.new()
		card.custom_minimum_size = Vector2(290, 0)
		card.add_theme_constant_override("separation", 6)
		var sid: String = s["id"]
		var tex := Portraits.get_tex(sid, s)
		if tex:
			var t := TextureRect.new()
			t.texture = tex
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			t.custom_minimum_size = Vector2(220, 220)
			t.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			card.add_child(t)
		var head := "[center][b][color=#c9a45c]%s[/color][/b]\n%s[/center]" % [s.get("name", ""), s.get("trait", {}).get("name", "")]
		# every card gets the same number of lines, so names, stats and buttons align
		head += "[center][color=#90c070]%s[/color][/center]" % ("Balanced - good first pick" if s.get("recommended", false) else " ")
		var r := UIKit.rich(head)
		r.add_theme_font_size_override("normal_font_size", 21)
		r.add_theme_font_size_override("bold_font_size", 26)
		card.add_child(r)
		for st in [["Speed", float(s.get("speed", 1)), 0.85, 1.2], ["Toughness", float(s.get("health", 100)), 80.0, 130.0], ["Stamina", float(s.get("stamina", 100)), 80.0, 130.0]]:
			var row := HBoxContainer.new()
			var l := UIKit.label(st[0], 18, UIKit.MUTED)
			l.custom_minimum_size.x = 100
			l.autowrap_mode = TextServer.AUTOWRAP_OFF
			row.add_child(l)
			var bar := UIKit.bar(UIKit.GOLD)
			bar.custom_minimum_size = Vector2(170, 10)
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bar.value = clampf((float(st[1]) - float(st[2])) / (float(st[3]) - float(st[2])), 0.08, 1.0) * 100.0
			row.add_child(bar)
			card.add_child(row)
		# push every button to the bottom so all four line up
		var push := Control.new()
		push.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.add_child(push)
		var btn := UIKit.button("Begin as %s" % s.get("name", "").split(" ")[0], func(): _begin(sid), 280)
		card.add_child(btn)
		if s.get("recommended", false) and start_on == null:
			start_on = btn
		btns.append(btn)
		cards.add_child(card)
	var coop_row := HBoxContainer.new()
	var cl := UIKit.label("Co-op", 22)
	cl.autowrap_mode = TextServer.AUTOWRAP_OFF
	cl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coop_row.add_child(cl)
	var coop := OptSelector.new().setup(["Solo", "Open to friends"], 1 if host_coop else 0)
	coop.value_changed.connect(func(i): host_coop = i == 1)
	coop_row.add_child(coop)
	vb.add_child(coop_row)
	vb.add_child(UIKit.button("Back", func():
		Audio.ui("ui_back")
		queue_free()))
	# explicit pad/arrow-key route: left/right walks the four "Begin as" buttons
	# (wrapping), down goes to Co-op, then Back
	var back: Control = vb.get_child(vb.get_child_count() - 1)
	for i in btns.size():
		var b := btns[i]
		b.focus_neighbor_left = b.get_path_to(btns[(i - 1 + btns.size()) % btns.size()])
		b.focus_neighbor_right = b.get_path_to(btns[(i + 1) % btns.size()])
		b.focus_neighbor_top = b.get_path_to(b)
		b.focus_neighbor_bottom = b.get_path_to(coop)
	coop.focus_neighbor_top = coop.get_path_to(btns[0]) if btns.size() > 0 else NodePath()
	coop.focus_neighbor_bottom = coop.get_path_to(back)
	back.focus_neighbor_top = back.get_path_to(coop)
	choice_buttons = btns
	if start_on:
		start_on.grab_focus.call_deferred()
	elif btns.size() > 0:
		btns[0].grab_focus.call_deferred()
	else:
		UIKit.focus_first(cards)
	UIKit.trap_focus(self)


func _exit_tree() -> void:
	Narrator.stop()


func _begin(sid: String) -> void:
	get_tree().get_first_node_in_group("main").new_game(sid, host_coop)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Audio.ui("ui_back")
		queue_free()
		get_viewport().set_input_as_handled()
