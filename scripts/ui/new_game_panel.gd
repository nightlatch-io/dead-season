class_name NewGamePanel
extends Control
## Pick who you start as, and whether to open the game to co-op.

var host_coop := false
var cards: HBoxContainer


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
	vb.add_child(UIKit.label("Autumn has come to Wrenfield, and the dead with it. Three of you made it to the old Ashby farm. Choose who you begin as; you can switch to any survivor later at the planning table.", 20))
	cards = HBoxContainer.new()
	cards.add_theme_constant_override("separation", 16)
	vb.add_child(cards)
	for s in Content.list("survivors"):
		if not s.get("starting", false):
			continue
		var card := VBoxContainer.new()
		card.custom_minimum_size = Vector2(400, 0)
		var sk := ""
		for k in s.get("skills", {}).keys():
			sk += "%s %s   " % [k.capitalize(), "◆".repeat(int(s["skills"][k]))]
		var aff: Dictionary = s.get("affinity", {})
		var best := aff.keys()
		best.sort_custom(func(a, b): return float(aff[a]) > float(aff[b]))
		var r := UIKit.rich("[b][color=#c9a45c]%s[/color][/b]\n[i]%s[/i]\n\n[b]%s:[/b] %s\n\nSpeed x%.2f · Health %d · Stamina %d\nBest with %s weapons\nStarts with: %s\n\n[font_size=17]%s[/font_size]" % [
			s.get("name", ""), s.get("bio", ""), s.get("trait", {}).get("name", ""), s.get("trait", {}).get("desc", ""), float(s.get("speed", 1)), int(s.get("health", 100)),
			int(s.get("stamina", 100)), " and ".join(best.slice(0, 2)), ", ".join(s.get("weapons", []).map(func(w): return Content.weapon(w).get("name", w))), sk])
		card.add_child(r)
		var sid: String = s["id"]
		card.add_child(UIKit.button("Begin as %s" % s.get("name", "").split(" ")[0], func(): _begin(sid), 380))
		cards.add_child(card)
	var coop := CheckButton.new()
	coop.text = "Open to co-op (LAN and internet, UDP port %d)" % Net.DEFAULT_PORT
	coop.focus_mode = Control.FOCUS_ALL
	coop.toggled.connect(func(v): host_coop = v)
	vb.add_child(coop)
	vb.add_child(UIKit.button("Back", func():
		Audio.ui("ui_back")
		queue_free()))
	UIKit.focus_first(cards)


func _begin(sid: String) -> void:
	get_tree().get_first_node_in_group("main").new_game(sid, host_coop)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		queue_free()
		get_viewport().set_input_as_handled()
