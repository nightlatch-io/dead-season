class_name HUD
extends CanvasLayer
## In-game overlay: needs, clock and season, weapon, prompts, objectives,
## notifications, banners and fades.

var game: Node
var root: Control
var bars: Dictionary = {}
var name_lbl: Label
var clock_lbl: RichTextLabel
var weapon_lbl: RichTextLabel
var prompt_lbl: RichTextLabel
var quest_lbl: RichTextLabel
var party_lbl: RichTextLabel
var hint_lbl: Label
var toasts: VBoxContainer
var banner_box: VBoxContainer
var banner_title: Label
var banner_sub: Label
var progress_bar: ProgressBar
var progress_lbl: Label
var fade_rect: ColorRect
var area_box: VBoxContainer
var report_panel: PanelContainer
var _loot_card: PanelContainer
var _banner_t := 0.0
var _refresh_t := 0.0


func _ready() -> void:
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIKit.theme()
	add_child(root)
	# --- vitals (top-left)
	var vit := UIKit.panel()
	vit.position = Vector2(20, 18)
	vit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vit)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	vit.add_child(vb)
	name_lbl = UIKit.label("", 22, UIKit.GOLD, UIKit.heading_font)
	vb.add_child(name_lbl)
	for pair in [["hp", "Health", Color(0.6, 0.1, 0.07)], ["stamina", "Stamina", Color(0.55, 0.5, 0.3)],
			["hunger", "Hunger", Color(0.55, 0.38, 0.15)], ["thirst", "Thirst", Color(0.2, 0.38, 0.55)],
			["fatigue", "Rest", Color(0.4, 0.3, 0.5)], ["warmth", "Warmth", Color(0.75, 0.42, 0.18)]]:
		var row := HBoxContainer.new()
		var l := UIKit.label(pair[1], 15, UIKit.MUTED)
		l.custom_minimum_size.x = 70
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(l)
		var b := UIKit.bar(pair[2])
		b.custom_minimum_size = Vector2(190, 12)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
		vb.add_child(row)
		bars[pair[0]] = b
	# --- clock (top-right)
	var cp := UIKit.panel()
	cp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cp.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	cp.position = Vector2(-380, 18)
	cp.custom_minimum_size = Vector2(360, 0)
	root.add_child(cp)
	clock_lbl = UIKit.rich("")
	clock_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cp.add_child(clock_lbl)
	# --- party (under clock)
	party_lbl = UIKit.rich("")
	party_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	party_lbl.position = Vector2(-380, 150)
	party_lbl.custom_minimum_size = Vector2(360, 0)
	party_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(party_lbl)
	# --- objectives (left)
	quest_lbl = UIKit.rich("")
	quest_lbl.position = Vector2(24, 300)
	quest_lbl.custom_minimum_size = Vector2(420, 0)
	quest_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest_lbl.add_theme_font_size_override("normal_font_size", 19)
	quest_lbl.add_theme_font_size_override("bold_font_size", 20)
	root.add_child(quest_lbl)
	# --- weapon (bottom-right)
	var wp := UIKit.panel()
	wp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wp.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	wp.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	wp.grow_vertical = Control.GROW_DIRECTION_BEGIN
	wp.offset_right = -20
	wp.offset_bottom = -20
	wp.offset_left = -340
	wp.offset_top = -20
	wp.custom_minimum_size = Vector2(320, 0)
	root.add_child(wp)
	weapon_lbl = UIKit.rich("")
	weapon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wp.add_child(weapon_lbl)
	# --- prompt (bottom-center)
	prompt_lbl = UIKit.rich("")
	prompt_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_lbl.position = Vector2(-300, -190)
	prompt_lbl.custom_minimum_size = Vector2(600, 0)
	prompt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_lbl.add_theme_font_size_override("normal_font_size", 26)
	root.add_child(prompt_lbl)
	# --- progress
	progress_bar = UIKit.bar(UIKit.GOLD)
	progress_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	progress_bar.position = Vector2(-150, -230)
	progress_bar.custom_minimum_size = Vector2(300, 16)
	progress_bar.visible = false
	root.add_child(progress_bar)
	progress_lbl = UIKit.label("", 18)
	progress_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	progress_lbl.position = Vector2(-150, -260)
	progress_lbl.visible = false
	root.add_child(progress_lbl)
	# --- hints
	hint_lbl = UIKit.label("", 15, Color(0.6, 0.56, 0.48))
	hint_lbl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint_lbl.position = Vector2(24, -40)
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	root.add_child(hint_lbl)
	# --- toasts (right)
	toasts = VBoxContainer.new()
	toasts.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	toasts.position = Vector2(-470, -60)
	toasts.custom_minimum_size = Vector2(450, 0)
	toasts.alignment = BoxContainer.ALIGNMENT_END
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toasts)
	# --- banner
	banner_box = VBoxContainer.new()
	banner_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_box.position = Vector2(-500, 150)
	banner_box.custom_minimum_size = Vector2(1000, 0)
	banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_box.modulate.a = 0.0
	root.add_child(banner_box)
	banner_title = UIKit.label("", 56, UIKit.GOLD, UIKit.title_font)
	banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	banner_title.add_theme_constant_override("shadow_offset_y", 3)
	banner_box.add_child(banner_title)
	banner_sub = UIKit.label("", 24, UIKit.PAPER)
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	banner_sub.add_theme_constant_override("shadow_offset_y", 2)
	banner_box.add_child(banner_sub)
	# --- area title
	area_box = VBoxContainer.new()
	area_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	area_box.position = Vector2(-450, -330)
	area_box.custom_minimum_size = Vector2(900, 0)
	area_box.modulate.a = 0
	area_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(area_box)
	# --- fade
	fade_rect = ColorRect.new()
	fade_rect.color = Color(0, 0, 0, 1)
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade_rect)
	GameState.notify.connect(toast)
	Settings.input_device_changed.connect(func(_p): _refresh())


func _process(delta: float) -> void:
	_banner_t -= delta
	if _banner_t <= 0.0 and banner_box.modulate.a > 0.0:
		banner_box.modulate.a = move_toward(banner_box.modulate.a, 0.0, delta * 0.8)
	_refresh_t -= delta
	if _refresh_t <= 0.0:
		_refresh_t = 0.1
		_refresh()
	if report_panel and is_instance_valid(report_panel) and Input.is_action_just_pressed("ui_cancel"):
		report_panel.queue_free()


func _refresh() -> void:
	var p: Player = game.local_player if game else null
	if p == null or not is_instance_valid(p):
		return
	var s := p.state()
	name_lbl.text = p.sdef.get("name", "")
	bars["hp"].max_value = p.max_hp
	bars["hp"].value = float(s.get("hp", 0))
	bars["stamina"].max_value = p.max_stamina
	bars["stamina"].value = p.stamina
	bars["hunger"].value = float(s.get("hunger", 0))
	bars["thirst"].value = float(s.get("thirst", 0))
	bars["fatigue"].value = 100.0 - float(s.get("fatigue", 0))
	bars["warmth"].value = float(s.get("warmth", 100))
	for k in ["hunger", "thirst", "fatigue", "warmth"]:
		var low: bool = bars[k].value < 25
		bars[k].modulate = Color(1, 0.5 + 0.5 * absf(sin(Time.get_ticks_msec() / 200.0)), 0.5) if low else Color.WHITE
	# clock
	var sea := GameState.season()
	var icon := "☼" if not GameState.is_night() else "☾"
	var txt := "[b][color=#c9a45c]Day %d[/color][/b]  %s  [b]%s[/b]\n" % [GameState.day, icon, GameState.clock_text()]
	txt += "%s, day %d of %d  ·  %s\n" % [sea.get("name", ""), GameState.day_of_season(), int(sea.get("days", 6)), GameState.weather.capitalize()]
	var dw := GameState.days_until_winter()
	if dw > 0 and dw <= 8:
		txt += "[color=#9ab0d0]Winter in %d day%s[/color]\n" % [dw, "s" if dw > 1 else ""]
	if not GameState.is_night():
		var to_dusk := float(sea.get("dusk", 19)) * 60.0 - GameState.minute
		if to_dusk < 180 and to_dusk > 0:
			txt += "[color=#e07050]Dusk in %dh %02dm[/color]" % [int(to_dusk / 60), int(to_dusk) % 60]
	else:
		txt += "[color=#e07050]NIGHT - the dead are restless[/color]"
	if game.area_def.get("kind") == "homestead" and GameState.max_wall_hp() > 0:
		txt += "\nWalls: %d / %d" % [int(GameState.wall_hp), int(GameState.max_wall_hp())]
	clock_lbl.text = txt
	# weapon
	var w := p.weapon()
	var wt := "[b]%s[/b]" % w.get("name", "Bare Hands")
	if w.has("ammo"):
		var mag := int(s.get("mags", {}).get(p.current_weapon_id(), 0))
		var reserve := int(s.get("pack", {}).get(w["ammo"], 0))
		wt += "\n%d / %d  [color=#a09070]%s[/color]" % [mag, reserve, Content.item_name(w["ammo"])]
		if p.reload_t > 0.0:
			wt += "  [color=#e0b060]reloading...[/color]"
	elif int(w.get("durability", -1)) > 0:
		var dur := int(s.get("durability", {}).get(p.current_weapon_id(), int(w["durability"])))
		wt += "\nCondition %d%%" % int(100.0 * dur / float(w["durability"]))
	var aff := float(p.sdef.get("affinity", {}).get(w.get("class", ""), 1.0))
	var aff_txt := "skilled" if aff > 1.15 else ("clumsy" if aff < 0.9 else "capable")
	wt += "\n[color=#8a8070]%s with %s weapons[/color]" % [aff_txt.capitalize(), w.get("class", "")]
	wt += "\n[color=#8a8070]Pack %.0f / %.0f kg[/color]" % [p.pack_weight(), p.pack_capacity()]
	weapon_lbl.text = wt
	# prompt
	if p.interact_target and p.searching_t < 0:
		prompt_lbl.text = "[center][color=#c9a45c]%s[/color] %s[/center]" % [Settings.prompt("interact"), p.interact_target.prompt()]
	else:
		prompt_lbl.text = ""
	# objectives: active quests (main last)
	var qt := ""
	var shown := 0
	for qid in GameState.quests.keys():
		var qs: Dictionary = GameState.quests[qid]
		if qs["state"] != "active" or shown >= 3:
			continue
		var q := Content.get_entry("quests", qid)
		qt += "[b][color=#c9a45c]%s[/color][/b]\n" % q.get("title", qid)
		var objs: Array = q.get("objectives", [])
		for i in objs.size():
			var done := GameState.objective_done(q, i, qs["progress"])
			var cnt := int(objs[i].get("count", 1))
			var prog := (" (%d/%d)" % [mini(int(qs["progress"][i]), cnt), cnt]) if cnt > 1 else ""
			qt += ("  [color=#6a6050][s]%s[/s][/color]\n" if done else "  ◇ %s\n") % (objs[i].get("text", "?") + prog)
		shown += 1
	quest_lbl.text = qt
	# party
	var pt := ""
	if Net.is_online():
		for peer in game.players.keys():
			var pl: Player = game.players[peer]
			if is_instance_valid(pl) and peer != Net.my_id():
				pt += "%s  [color=#a08060]%s[/color]  %d hp\n" % [Net.player_name(peer), pl.sdef.get("name", ""), int(pl.hp())]
	for n in game.npcs.values():
		if n is Follower and is_instance_valid(n) and not n.dead:
			pt += "[color=#90a070]%s[/color]  %d hp\n" % [n.sdef.get("name", ""), int(GameState.roster.get(n.survivor_id, {}).get("hp", 0))]
	party_lbl.text = pt
	if Settings.get_val("show_hints", true):
		hint_lbl.text = "%s attack   %s aim   %s dodge   %s reload   %s pack   %s quick use   %s journal   %s menu" % [
			Settings.prompt("attack"), Settings.prompt("aim"), Settings.prompt("dodge"), Settings.prompt("reload"),
			Settings.prompt("inventory"), Settings.prompt("quick_use"), Settings.prompt("journal"), Settings.prompt("pause")]
	else:
		hint_lbl.text = ""


func toast(text: String, kind := "info") -> void:
	var colors := {"danger": "#e06040", "warn": "#e0b060", "quest": "#c9a45c", "victory": "#f0d080", "rescue": "#90c070",
		"build": "#b0a080", "save": "#8090a0", "season": "#9ab0d0", "loot": "#c0b090", "net": "#80a0c0"}
	var r := UIKit.rich("[right][color=%s]%s[/color][/right]" % [colors.get(kind, "#d8cfb8"), text])
	r.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	r.add_theme_constant_override("shadow_offset_y", 2)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts.add_child(r)
	while toasts.get_child_count() > 6:
		toasts.get_child(0).free()
	var tw := r.create_tween()
	tw.tween_interval(5.0)
	tw.tween_property(r, "modulate:a", 0.0, 1.0)
	tw.tween_callback(r.queue_free)


func banner(title: String, sub: String, seconds := 4.0) -> void:
	banner_title.text = title
	banner_sub.text = sub
	banner_box.modulate.a = 1.0
	_banner_t = seconds


func area_title(title: String, desc: String) -> void:
	UIKit.clear(area_box)
	var t := UIKit.label(title, 46, UIKit.GOLD, UIKit.title_font)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	t.add_theme_constant_override("shadow_offset_y", 3)
	area_box.add_child(t)
	var d := UIKit.label(desc, 22, UIKit.PAPER)
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	area_box.add_child(d)
	var tw := area_box.create_tween()
	area_box.modulate.a = 0
	tw.tween_interval(1.0)
	tw.tween_property(area_box, "modulate:a", 1.0, 1.5)
	tw.tween_interval(3.5)
	tw.tween_property(area_box, "modulate:a", 0.0, 2.0)


func fade(to_alpha: float, seconds: float) -> void:
	if seconds <= 0.0:
		fade_rect.color.a = to_alpha
		return
	var tw := fade_rect.create_tween()
	tw.tween_property(fade_rect, "color:a", to_alpha, seconds)


func progress(frac: float, text: String) -> void:
	progress_bar.visible = frac >= 0.0
	progress_lbl.visible = frac >= 0.0
	progress_bar.value = clampf(frac, 0, 1) * 100.0
	progress_lbl.text = text


func loot_popup(lines: Array, left: Dictionary) -> void:
	# One clean card above the prompt: big, high-contrast rows, never wrapped.
	if _loot_card and is_instance_valid(_loot_card):
		_loot_card.queue_free()
	var p := UIKit.panel(Vector2(440, 0))
	_loot_card = p
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.offset_left = -220
	p.offset_right = 220
	p.offset_bottom = -250
	var st: StyleBoxFlat = p.get_theme_stylebox("panel").duplicate()
	st.bg_color = Color(0.05, 0.04, 0.03, 0.97)
	st.border_color = UIKit.GOLD
	p.add_theme_stylebox_override("panel", st)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	p.add_child(vb)
	for l in lines:
		var row := UIKit.rich(l)
		row.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.custom_minimum_size = Vector2(400, 0)
		row.add_theme_font_size_override("normal_font_size", 28)
		row.add_theme_color_override("default_color", Color(1, 0.95, 0.85))
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(row)
	if not left.is_empty():
		var full := UIKit.label("Pack full", 22, Color(1, 0.6, 0.4))
		full.autowrap_mode = TextServer.AUTOWRAP_OFF
		vb.add_child(full)
	root.add_child(p)
	p.modulate.a = 0.0
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.15)
	tw.tween_interval(3.5)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)


func dawn_report(report: Dictionary) -> void:
	if report_panel and is_instance_valid(report_panel):
		report_panel.queue_free()
	report_panel = UIKit.panel(Vector2(560, 0))
	report_panel.set_anchors_preset(Control.PRESET_CENTER)
	report_panel.position = Vector2(-280, -220)
	report_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vb := VBoxContainer.new()
	report_panel.add_child(vb)
	vb.add_child(UIKit.heading("Dawn, Day %d" % int(report.get("day", 0)), 30))
	vb.add_child(UIKit.label(str(report.get("season", "")), 18, UIKit.MUTED))
	var body := ""
	for l in report.get("lines", []):
		var col := "#e07050" if (l.begins_with("HUNGER") or l.begins_with("THIRST") or l.begins_with("COLD") or "killed" in l or "Spoiled" in l) else "#d8cfb8"
		body += "[color=%s]• %s[/color]\n" % [col, l]
	vb.add_child(UIKit.rich(body))
	vb.add_child(UIKit.label("%s dismiss" % Settings.prompt("ui_cancel"), 15, UIKit.MUTED))
	root.add_child(report_panel)
	var tw := report_panel.create_tween()
	tw.tween_interval(14.0)
	tw.tween_property(report_panel, "modulate:a", 0.0, 1.0)
	tw.tween_callback(report_panel.queue_free)
