class_name HUD
extends CanvasLayer
## In-game overlay, built for reading from a couch: a portrait with two bars,
## needs that only appear when they matter, a minimap with the clock, one
## always-visible goal, the weapon, and the button prompt in front of you.
## Longer words are spoken by the Narrator instead of printed.

var game: Node
var root: Control
var bars: Dictionary = {}
var name_lbl: Label
var portrait: TextureRect
var portrait_initial: Label
var needs_box: HBoxContainer
var party_box: VBoxContainer
var minimap: Minimap
var action_bar: PanelContainer
var clock_lbl: RichTextLabel
var goal_lbl: RichTextLabel
var goal_arrow: Control
var _goal_diamond: Polygon2D
var _goal_pointer: Polygon2D
var weapon_name: Label
var weapon_ammo: Label
var weapon_cond: FramedBar
var weapon_cond_row: HBoxContainer
var weapon_cond_lbl: Label
var prompt_lbl: RichTextLabel
var hint_lbl: RichTextLabel
var toasts: VBoxContainer
var banner_box: VBoxContainer
var banner_title: Label
var banner_sub: Label
var progress_bar: FramedBar
var progress_lbl: Label
var fade_rect: ColorRect
var area_box: VBoxContainer
var report_panel: PanelContainer
var _loot_card: PanelContainer
var _banner_t := 0.0
var _refresh_t := 0.0
var _portrait_for := ""
var _goal_text := ""
var _goal_target = null
var _party_ids: Array = []
var _need_chips: Dictionary = {}

const NEEDS := [["hunger", "Hungry", Color(0.98, 0.66, 0.28), "hunger"], ["thirst", "Thirsty", Color(0.4, 0.72, 1.0), "thirst"],
	["fatigue", "Tired", Color(0.72, 0.6, 0.95), "tired"], ["warmth", "Cold", Color(0.6, 0.88, 1.0), "cold"]]
const HP_COL := Color(0.86, 0.2, 0.17)
const STAM_COL := Color(0.3, 0.78, 0.7)


func _shadowed(l: Control) -> void:
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_outline_size", 6)


func _ready() -> void:
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIKit.theme()
	add_child(root)
	# --- portrait + vitals (top-left)
	var top_left := HBoxContainer.new()
	top_left.position = Vector2(24, 20)
	top_left.add_theme_constant_override("separation", 14)
	top_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_left)
	var frame := _portrait_frame(124)
	top_left.add_child(frame)
	portrait = frame.get_meta("tex")
	portrait_initial = UIKit.label("", 48, UIKit.GOLD, UIKit.title_font)
	portrait_initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	portrait_initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	portrait_initial.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.add_child(portrait_initial)
	frame.move_child(portrait_initial, 1)
	var vit := VBoxContainer.new()
	vit.add_theme_constant_override("separation", 6)
	vit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_left.add_child(vit)
	name_lbl = UIKit.label("", 24, UIKit.PAPER, UIKit.heading_font)
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	_shadowed(name_lbl)
	vit.add_child(name_lbl)
	bars["hp"] = UIKit.bar(HP_COL, 100, "health")
	bars["hp"].custom_minimum_size = Vector2(320, 28)
	vit.add_child(bars["hp"])
	bars["stamina"] = UIKit.bar(STAM_COL, 100, "stamina")
	bars["stamina"].custom_minimum_size = Vector2(290, 20)
	bars["stamina"].notches = false
	vit.add_child(bars["stamina"])
	needs_box = HBoxContainer.new()
	needs_box.add_theme_constant_override("separation", 8)
	vit.add_child(needs_box)
	for n in NEEDS:
		var chip := _need_chip(n[1], n[2], n[3])
		chip.visible = false
		needs_box.add_child(chip)
		_need_chips[n[0]] = chip
	# --- followers (small portraits under the main one)
	party_box = VBoxContainer.new()
	party_box.position = Vector2(26, 176)
	party_box.add_theme_constant_override("separation", 6)
	party_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(party_box)
	# --- minimap + clock (top-right)
	var tr := VBoxContainer.new()
	tr.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tr.offset_left = -258
	tr.offset_right = -24
	tr.offset_top = 18
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.add_theme_constant_override("separation", 4)
	root.add_child(tr)
	minimap = Minimap.new()
	minimap.game = game
	minimap.custom_minimum_size = Vector2(234, 234)
	tr.add_child(minimap)
	clock_lbl = UIKit.rich("")
	clock_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clock_lbl.add_theme_font_size_override("normal_font_size", 22)
	clock_lbl.add_theme_font_size_override("bold_font_size", 22)
	_shadowed(clock_lbl)
	tr.add_child(clock_lbl)
	# --- goal (top-center), always on screen
	var gb := HBoxContainer.new()
	gb.set_anchors_preset(Control.PRESET_CENTER_TOP)
	gb.grow_horizontal = Control.GROW_DIRECTION_BOTH
	gb.offset_left = -420
	gb.offset_right = 420
	gb.offset_top = 22
	gb.alignment = BoxContainer.ALIGNMENT_CENTER
	gb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(gb)
	goal_arrow = Control.new()
	goal_arrow.custom_minimum_size = Vector2(34, 34)
	goal_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gb.add_child(goal_arrow)
	var gc := Color(1.0, 0.85, 0.35)
	_goal_diamond = Polygon2D.new()
	_goal_diamond.polygon = PackedVector2Array([Vector2(0, -10), Vector2(10, 0), Vector2(0, 10), Vector2(-10, 0)])
	_goal_diamond.color = gc
	_goal_diamond.position = Vector2(17, 20)
	goal_arrow.add_child(_goal_diamond)
	_goal_pointer = Polygon2D.new()
	_goal_pointer.polygon = PackedVector2Array([Vector2(13, 0), Vector2(-9, -10), Vector2(-4, 0), Vector2(-9, 10)])
	_goal_pointer.color = gc
	_goal_pointer.position = Vector2(17, 20)
	_goal_pointer.visible = false
	goal_arrow.add_child(_goal_pointer)
	goal_lbl = UIKit.rich("")
	goal_lbl.fit_content = true
	goal_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	goal_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	goal_lbl.add_theme_font_size_override("normal_font_size", 28)
	goal_lbl.add_theme_font_size_override("bold_font_size", 28)
	_shadowed(goal_lbl)
	gb.add_child(goal_lbl)
	# --- weapon (bottom-right): name, big ammo count, condition bar
	var wp := VBoxContainer.new()
	wp.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	wp.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	wp.grow_vertical = Control.GROW_DIRECTION_BEGIN
	wp.offset_right = -30
	wp.offset_bottom = -44
	wp.offset_left = -330
	wp.alignment = BoxContainer.ALIGNMENT_END
	wp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(wp)
	weapon_ammo = UIKit.label("", 46, UIKit.PAPER, UIKit.heading_font)
	weapon_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_shadowed(weapon_ammo)
	wp.add_child(weapon_ammo)
	weapon_name = UIKit.label("", 24, UIKit.GOLD)
	weapon_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_name.autowrap_mode = TextServer.AUTOWRAP_OFF
	_shadowed(weapon_name)
	wp.add_child(weapon_name)
	# weapon condition: a labelled bar, "Condition 72%"
	weapon_cond_row = HBoxContainer.new()
	weapon_cond_row.alignment = BoxContainer.ALIGNMENT_END
	weapon_cond_row.add_theme_constant_override("separation", 10)
	weapon_cond_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wp.add_child(weapon_cond_row)
	weapon_cond_lbl = UIKit.label("Condition", 17, UIKit.PAPER)
	weapon_cond_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	weapon_cond_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_shadowed(weapon_cond_lbl)
	weapon_cond_row.add_child(weapon_cond_lbl)
	weapon_cond = _bar(Color(0.85, 0.75, 0.5), Vector2(200, 14))
	weapon_cond.notches = false
	weapon_cond.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	weapon_cond_row.add_child(weapon_cond)
	# --- prompt (bottom-center)
	prompt_lbl = UIKit.rich("")
	prompt_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_lbl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	prompt_lbl.offset_left = -360
	prompt_lbl.offset_right = 360
	prompt_lbl.offset_top = -210
	prompt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_lbl.add_theme_font_size_override("normal_font_size", 30)
	_shadowed(prompt_lbl)
	root.add_child(prompt_lbl)
	# --- progress
	progress_bar = UIKit.bar(UIKit.GOLD)
	progress_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	progress_bar.position = Vector2(-150, -240)
	progress_bar.custom_minimum_size = Vector2(300, 22)
	progress_bar.visible = false
	root.add_child(progress_bar)
	progress_lbl = UIKit.label("", 22)
	progress_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF   # it had no width, so it wrapped letter by letter
	progress_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	progress_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	progress_lbl.custom_minimum_size = Vector2(300, 0)
	progress_lbl.position = Vector2(-150, -275)
	progress_lbl.visible = false
	_shadowed(progress_lbl)
	root.add_child(progress_lbl)
	# --- optional button hints (off by default)
	hint_lbl = UIKit.rich("")
	hint_lbl.fit_content = true
	hint_lbl.custom_minimum_size = Vector2(900, 0)
	hint_lbl.add_theme_font_size_override("normal_font_size", 17)
	hint_lbl.add_theme_color_override("default_color", Color(0.7, 0.66, 0.58))
	hint_lbl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint_lbl.position = Vector2(26, -44)
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	_shadowed(hint_lbl)
	root.add_child(hint_lbl)
	# --- the fixed action bar (bottom-center), clickable with the mouse
	action_bar = load("res://scripts/ui/action_bar.gd").new()
	action_bar.game = game
	action_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	action_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	action_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	action_bar.visible = bool(Settings.get_val("action_bar", true))
	root.add_child(action_bar)
	if action_bar.visible:
		hint_lbl.position.y = -150
	# --- toasts (left, under the party), at most three short lines
	toasts = VBoxContainer.new()
	toasts.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	toasts.position = Vector2(28, 40)
	toasts.custom_minimum_size = Vector2(520, 0)
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toasts)
	# --- banner: a title only; the line under it is spoken
	banner_box = VBoxContainer.new()
	banner_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	banner_box.offset_left = -600
	banner_box.offset_right = 600
	banner_box.offset_top = 170
	banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_box.modulate.a = 0.0
	root.add_child(banner_box)
	banner_title = UIKit.label("", 64, UIKit.GOLD, UIKit.title_font)
	banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shadowed(banner_title)
	banner_box.add_child(banner_title)
	banner_sub = UIKit.label("", 24, UIKit.PAPER)
	banner_sub.visible = false
	banner_box.add_child(banner_sub)
	# --- area title
	area_box = VBoxContainer.new()
	area_box.set_anchors_preset(Control.PRESET_CENTER)
	area_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	area_box.offset_left = -600
	area_box.offset_right = 600
	area_box.offset_top = -170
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


func _bar(col: Color, sz: Vector2) -> FramedBar:
	var b := UIKit.bar(col)
	b.custom_minimum_size = sz
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


## Round brass-ringed portrait holder; get_meta("tex") is the TextureRect.
func _portrait_frame(px: float) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(px, px)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var clip := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.09, 0.11, 0.14)
	st.set_corner_radius_all(int(px / 2))
	clip.add_theme_stylebox_override("panel", st)
	clip.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	clip.set_anchors_preset(Control.PRESET_FULL_RECT)
	clip.offset_left = px * 0.07
	clip.offset_top = px * 0.07
	clip.offset_right = -px * 0.07
	clip.offset_bottom = -px * 0.07
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(clip)
	var t := TextureRect.new()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	clip.add_child(t)
	var ring := TextureRect.new()
	ring.texture = load("res://assets/ui/portrait_ring.png")
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.stretch_mode = TextureRect.STRETCH_SCALE
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(ring)
	holder.set_meta("tex", t)
	return holder


func _need_chip(word: String, col: Color, icon_name: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.art("plate", 18, 8, 2))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	p.add_child(hb)
	var ic := TextureRect.new()
	ic.texture = UIKit.icon(icon_name)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.custom_minimum_size = Vector2(30, 30)
	ic.modulate = col
	hb.add_child(ic)
	var l := UIKit.label(word, 19, col.lightened(0.3))
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(l)
	return p


func _process(delta: float) -> void:
	_banner_t -= delta
	if _banner_t <= 0.0 and banner_box.modulate.a > 0.0:
		banner_box.modulate.a = move_toward(banner_box.modulate.a, 0.0, delta * 0.8)
	_refresh_t -= delta
	if _refresh_t <= 0.0:
		_refresh_t = 0.1
		_refresh()
	_point_goal_arrow()
	if report_panel and is_instance_valid(report_panel) and Input.is_action_just_pressed("ui_cancel"):
		report_panel.queue_free()


func _refresh() -> void:
	var p: Player = game.local_player if game else null
	if p == null or not is_instance_valid(p):
		return
	if minimap.game == null:
		minimap.game = game
	if action_bar.game == null:
		action_bar.game = game
	var bar_on := bool(Settings.get_val("action_bar", true))
	if action_bar.visible != bar_on:
		action_bar.visible = bar_on
		hint_lbl.position.y = -150 if bar_on else -44
	var s := p.state()
	name_lbl.text = p.sdef.get("name", "")
	if _portrait_for != p.survivor_id:
		_portrait_for = p.survivor_id
		var tex := Portraits.get_tex(p.survivor_id, p.sdef)
		portrait.texture = tex
		portrait_initial.text = "" if tex else str(p.sdef.get("name", "?")).substr(0, 1)
	bars["hp"].max_value = p.max_hp
	bars["hp"].value = float(s.get("hp", 0))
	bars["stamina"].max_value = p.max_stamina
	bars["stamina"].value = p.stamina
	var pulse := 0.6 + 0.4 * absf(sin(Time.get_ticks_msec() / 220.0))
	bars["hp"].modulate = Color(1, 0.6 + pulse * 0.4, 0.6 + pulse * 0.4) if bars["hp"].value < p.max_hp * 0.3 else Color.WHITE
	for n in NEEDS:
		var v := float(s.get(n[0], 100))
		if n[0] == "fatigue":
			v = 100.0 - v
		var chip: Control = _need_chips[n[0]]
		chip.visible = v < 35.0
		chip.modulate = Color(1, 1, 1, pulse) if v < 15.0 else Color.WHITE
	# clock under the minimap: day, time, and only the warning that matters
	var sea := GameState.season()
	var icon := "☼" if not GameState.is_night() else "☾"
	var txt := "[right][b][color=#c9a45c]Day %d[/color][/b]  %s %s" % [GameState.day, icon, GameState.clock_text()]
	if GameState.is_night():
		txt += "\n[color=#e07050]Night[/color]"
	else:
		var to_dusk := float(sea.get("dusk", 19)) * 60.0 - GameState.minute
		if to_dusk < 120 and to_dusk > 0:
			txt += "\n[color=#e07050]Dusk soon[/color]"
		else:
			var dw := GameState.days_until_winter()
			if dw > 0 and dw <= 3:
				txt += "\n[color=#9ab0d0]Winter in %d day%s[/color]" % [dw, "s" if dw > 1 else ""]
	if game.area_def.get("kind") == "homestead" and GameState.max_wall_hp() > 0 and GameState.wall_hp < GameState.max_wall_hp() * 0.6:
		txt += "\n[color=#e0b060]Walls damaged[/color]"
	clock_lbl.text = txt + "[/right]"
	# weapon
	var w := p.weapon()
	weapon_name.text = w.get("name", "Bare Hands")
	if w.has("ammo"):
		var mag := int(s.get("mags", {}).get(p.current_weapon_id(), 0))
		var reserve := int(s.get("pack", {}).get(w["ammo"], 0))
		weapon_ammo.text = ("Reloading" if p.reload_t > 0.0 else "%d  /  %d" % [mag, reserve])
		weapon_ammo.add_theme_color_override("font_color", Color(1, 0.45, 0.35) if mag == 0 else UIKit.PAPER)
		weapon_ammo.visible = true
	else:
		weapon_ammo.visible = false
	if int(w.get("durability", -1)) > 0:
		var dur := int(s.get("durability", {}).get(p.current_weapon_id(), int(w["durability"])))
		weapon_cond.max_value = float(w["durability"])
		weapon_cond.value = dur
		weapon_cond_row.visible = true
		weapon_cond_lbl.text = "Condition %d%%" % roundi(100.0 * dur / maxf(1.0, float(w["durability"])))
		weapon_cond.modulate = Color(1, 0.5, 0.4) if dur < float(w["durability"]) * 0.2 else Color.WHITE
	else:
		weapon_cond_row.visible = false
	# prompt
	if p.interact_target and p.searching_t < 0:
		prompt_lbl.text = "[center]%s  %s[/center]" % [Settings.prompt_bb("interact", 34), p.interact_target.prompt()]
	else:
		prompt_lbl.text = ""
	_refresh_goal()
	_refresh_party()
	if Settings.get_val("show_hints", false):
		hint_lbl.text = UIKit.prompts("{attack} attack   {aim} aim   {dodge} dodge   {inventory} pack   {journal} journal   {narrate} replay voice", 26)
	else:
		hint_lbl.text = ""


# ------------------------------------------------------------------ goal

## The one thing to do next: the first unfinished objective, preferring one
## that can be done in this area. Returns [text, Vector3 target or null].
func current_goal() -> Array:
	var best: Array = []
	var best_score := 99
	var order := 0
	for qid in GameState.quests.keys():
		var qs: Dictionary = GameState.quests[qid]
		if qs["state"] != "active":
			continue
		var q := Content.get_entry("quests", qid)
		var objs: Array = q.get("objectives", [])
		for i in objs.size():
			if GameState.objective_done(q, i, qs["progress"]):
				continue
			var o: Dictionary = objs[i]
			var cnt := int(o.get("count", 1))
			var text: String = o.get("text", q.get("title", ""))
			if cnt > 1:
				text += "  [color=#c9a45c]%d/%d[/color]" % [mini(int(qs["progress"][i]), cnt), cnt]
			var target = _goal_target_for(o)
			var score := (0 if target is Vector3 else 2) + (3 if q.get("main", false) else 0) + order
			if score < best_score:
				best_score = score
				best = [text, target]
			break
		order += 1
		if order > 2:
			order = 2
	return best if not best.is_empty() else ["", null]


func _goal_target_for(o: Dictionary):
	var b: AreaBuilder = game.builder
	if b == null:
		return null
	var here: String = game.area_id
	var home: bool = game.area_def.get("kind") == "homestead"
	var travel = null
	for id in b.interactables:
		var it = b.interactables[id]
		if is_instance_valid(it) and it.kind == "travel":
			travel = it.global_position
	match o.get("type", ""):
		"recruit":
			for id in b.interactables:
				var it = b.interactables[id]
				if is_instance_valid(it) and it.kind == "rescue" and not it.used and (o.get("survivor", "") == "" or it.data.get("survivor") == o.get("survivor")):
					return it.global_position
			var sd := Content.get_entry("survivors", o.get("survivor", ""))
			return travel if sd.get("recruit_area", "") != here else null
		"reclaim":
			if o.get("area", "") == here:
				var me: Vector3 = game.local_player.global_position
				var best = null
				for n in get_tree().get_nodes_in_group("nests"):
					if is_instance_valid(n) and (best == null or n.global_position.distance_to(me) < best.distance_to(me)):
						best = n.global_position
				return best
			return travel
		"visit":
			return travel if o.get("area", "") != here else null
		"build":
			if home:
				for id in b.interactables:
					var it = b.interactables[id]
					if is_instance_valid(it) and it.kind == "plan_table":
						return it.global_position
			return travel
		"stash_tag", "stash_item":
			if home:
				for id in b.interactables:
					var it = b.interactables[id]
					if is_instance_valid(it) and it.kind == "stash":
						return it.global_position
			return null
	return null


func _refresh_goal() -> void:
	var g := current_goal()
	var tut = game.get("tutorial")
	if tut and is_instance_valid(tut) and tut.is_processing():
		g = tut.objective()
	_goal_target = g[1]
	minimap.objective_pos = _goal_target
	var text: String = g[0]
	if text != _goal_text:
		var was := _goal_text
		_goal_text = text
		goal_lbl.text = text
		goal_arrow.visible = text != ""
		if text != "" and was != "":
			# a fresh goal: flash it and read it out
			var tw := goal_lbl.create_tween()
			goal_lbl.modulate = Color(1.6, 1.4, 0.9)
			tw.tween_property(goal_lbl, "modulate", Color.WHITE, 1.2)
	var dist := ""
	if _goal_target is Vector3 and game.local_player:
		var d: float = game.local_player.global_position.distance_to(_goal_target)
		if d > 6.0:
			dist = "  [color=#a09478]%d m[/color]" % int(d)
	if text != "":
		goal_lbl.text = text + dist


func _point_goal_arrow() -> void:
	# the diamond turns into an arrow pointing at the goal when it is off-screen
	var show_ptr := false
	if _goal_target is Vector3 and game != null and game.camera != null and game.local_player != null:
		var cam: Camera3D = game.camera
		if cam.is_position_behind(_goal_target) or not cam.is_position_in_frustum(_goal_target):
			show_ptr = true
			var me := cam.unproject_position(game.local_player.global_position)
			var tg := cam.unproject_position(_goal_target)
			if cam.is_position_behind(_goal_target):
				tg = me - (tg - me)
			_goal_pointer.rotation = (tg - me).angle()
	_goal_pointer.visible = show_ptr
	_goal_diamond.visible = not show_ptr
	var pulse := 1.0 + 0.12 * sin(Time.get_ticks_msec() / 180.0)
	_goal_diamond.scale = Vector2.ONE * pulse
	_goal_pointer.scale = Vector2.ONE * pulse


func _refresh_party() -> void:
	var ids: Array = []
	for n in game.npcs.values():
		if n is Follower and is_instance_valid(n) and not n.dead:
			ids.append(n)
	if Net.is_online():
		for peer in game.players.keys():
			var pl: Player = game.players[peer]
			if is_instance_valid(pl) and peer != Net.my_id():
				ids.append(pl)
	var key := ids.map(func(x): return x.survivor_id)
	if key != _party_ids:
		_party_ids = key
		UIKit.clear(party_box)
		for a in ids:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var fr := _portrait_frame(60)
			var tex := Portraits.get_tex(a.survivor_id, a.sdef)
			if tex:
				fr.get_meta("tex").texture = tex
			else:
				var ini := UIKit.label(str(a.sdef.get("name", "?")).substr(0, 1), 26, UIKit.GOLD)
				ini.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				ini.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				ini.set_anchors_preset(Control.PRESET_FULL_RECT)
				fr.add_child(ini)
			row.add_child(fr)
			var hb := _bar(HP_COL, Vector2(120, 16))
			hb.notches = false
			hb.set_meta("who", a)
			row.add_child(hb)
			party_box.add_child(row)
	for row in party_box.get_children():
		var hb: FramedBar = row.get_child(1)
		var a = hb.get_meta("who")
		if is_instance_valid(a):
			if a is Follower:
				hb.max_value = float(a.sdef.get("health", 100))
				hb.value = float(GameState.roster.get(a.survivor_id, {}).get("hp", 0))
			else:
				hb.max_value = a.max_hp
				hb.value = a.hp()


# ------------------------------------------------------------------ messages

const SPOKEN_KINDS := ["danger", "victory", "rescue"]


func toast(text: String, kind := "info") -> void:
	var colors := {"danger": "#ff7a5a", "warn": "#f0c070", "quest": "#e8c070", "victory": "#f8e090", "rescue": "#a8d888",
		"build": "#d8c8a0", "save": "#a8b8c8", "season": "#b8cce8", "loot": "#e0d0b0", "net": "#a0c0e0"}
	if kind == "quest" or kind == "season":
		return  # the goal line, banners and narration already cover these
	var r := UIKit.rich("[color=%s]%s[/color]" % [colors.get(kind, "#ece4d0"), text])
	r.fit_content = true
	r.add_theme_font_size_override("normal_font_size", 22)
	_shadowed(r)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts.add_child(r)
	while toasts.get_child_count() > 3:
		toasts.get_child(0).free()
	var tw := r.create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(r, "modulate:a", 0.0, 0.8)
	tw.tween_callback(r.queue_free)


func banner(title: String, sub: String, seconds := 4.0, speak := false) -> void:
	banner_title.text = title
	banner_box.modulate.a = 1.0
	_banner_t = seconds
	# spoken lines show as subtitles; the rest are printed under the title
	banner_sub.text = sub
	banner_sub.visible = sub != "" and not (speak and Narrator.enabled())
	if speak and sub != "":
		Narrator.say(sub)


func area_title(title: String, desc: String) -> void:
	UIKit.clear(area_box)
	var t := UIKit.label(title, 54, UIKit.GOLD, UIKit.title_font)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shadowed(t)
	area_box.add_child(t)
	var tw := area_box.create_tween()
	area_box.modulate.a = 0
	tw.tween_interval(0.6)
	tw.tween_property(area_box, "modulate:a", 1.0, 1.0)
	tw.tween_interval(2.5)
	tw.tween_property(area_box, "modulate:a", 0.0, 1.5)
	# an area is described aloud only the first time you arrive
	var key := "heard_" + title
	if desc != "" and not GameState.flags.get(key, false):
		GameState.flags[key] = true
		Narrator.say(desc)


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


func loot_popup(got: Dictionary, left: Dictionary) -> void:
	# One clean card above the prompt: a big icon and count for each find.
	if _loot_card and is_instance_valid(_loot_card):
		_loot_card.queue_free()
	var p := UIKit.panel(Vector2(360, 0))
	_loot_card = p
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.offset_left = -180
	p.offset_right = 180
	p.offset_bottom = -250
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	p.add_child(vb)
	for id in got:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		row.add_child(UIKit.item_chip(id, int(got[id]), -1, 52))
		var nm := UIKit.label(Content.item_name(id), 24, UIKit.PAPER)
		nm.autowrap_mode = TextServer.AUTOWRAP_OFF
		nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(nm)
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
	var lines: Array = report.get("lines", [])
	# spoken summary: one or two plain sentences instead of a ledger
	var all := " ".join(lines)
	var spoken: Array = []
	if "killed" in all:
		spoken.append(Narrator.line("We lost someone in the night."))
	elif "raid broke" in all:
		spoken.append(Narrator.line("The raid broke against the walls."))
	elif "pushed hard" in all:
		spoken.append(Narrator.line("The dead pushed hard in the night."))
	else:
		spoken.append(Narrator.line("Morning. We made it through the night."))
	if all.contains("HUNGER"):
		spoken.append(Narrator.line("There wasn't enough food."))
	if all.contains("THIRST"):
		spoken.append(Narrator.line("We ran out of water."))
	if all.contains("COLD"):
		spoken.append(Narrator.line("The fire went out. Everyone is freezing."))
	if all.contains("Winter in"):
		spoken.append(Narrator.line("Winter is coming. Stock food and firewood."))
	# only the most urgent line is read out; the card shows the rest
	if not spoken.is_empty():
		Narrator.say(spoken[0])
	# card: gains and losses as short rows
	report_panel = UIKit.panel(Vector2(460, 0))
	report_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	report_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	report_panel.offset_right = -30
	report_panel.offset_left = -490
	report_panel.offset_top = -120
	report_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vb := VBoxContainer.new()
	report_panel.add_child(vb)
	vb.add_child(UIKit.heading("Day %d" % int(report.get("day", 0)), 34))
	var body := ""
	var shown := 0
	for l in lines:
		var bad: bool = (l.begins_with("HUNGER") or l.begins_with("THIRST") or l.begins_with("COLD") or "killed" in l or "Spoiled" in l or "hurt" in l)
		var good: bool = "+" in l or "sends" in l or "preserved" in l
		if not bad and not good:
			continue
		var short: String = l.split(".")[0].replace("HUNGER: ", "").replace("THIRST: ", "").replace("COLD: ", "")
		body += "[color=%s]%s[/color]\n" % ["#ff7a5a" if bad else "#d8cfb8", short]
		shown += 1
		if shown >= 6:
			break
	var r := UIKit.rich(body)
	r.add_theme_font_size_override("normal_font_size", 22)
	vb.add_child(r)
	vb.add_child(UIKit.prompt_line("{ui_cancel} close", 16))
	root.add_child(report_panel)
	var tw := report_panel.create_tween()
	tw.tween_interval(10.0)
	tw.tween_property(report_panel, "modulate:a", 0.0, 1.0)
	tw.tween_callback(report_panel.queue_free)
