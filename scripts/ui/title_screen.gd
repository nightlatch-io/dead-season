class_name TitleScreen
extends Node3D
## Title: the homestead at dusk under a slowly circling camera, the logo,
## and the main menu. Plays the epic overture.

var camera: Camera3D
var ui: CanvasLayer
var menu: VBoxContainer
var sub_layer: Control
var t := 0.0
var env_ctl: WorldEnv
var post: ColorRect


func _ready() -> void:
	# started from a non-Steam shortcut: give it library artwork, once
	if OS.get_environment("SteamGameId") != "" and not FileAccess.file_exists("user://steam_art.txt"):
		var msg: String = load("res://scripts/util/steam_art.gd").new().install(false)
		print("Steam artwork: ", msg)
		if msg.begins_with("Added"):
			FileAccess.open("user://steam_art.txt", FileAccess.WRITE).store_string(msg)
	GameState.active = false
	GameState.day = 1
	GameState.minute = 18.4 * 60.0
	GameState.weather = "fog"
	GameState.buildings = {"farmhouse": {"level": 2, "target": 2}, "watchtower": {"level": 2, "target": 2}, "well": {"level": 1, "target": 1},
		"garden": {"level": 2, "target": 2}, "smokehouse": {"level": 1, "target": 1}, "woodshed": {"level": 1, "target": 1},
		"workshop": {"level": 0, "target": 1, "progress": 2, "hours": 8}, "infirmary": {"level": 0, "target": 0}, "bunkhouse": {"level": 0, "target": 0},
		"palisade": {"level": 1, "target": 1}}
	GameState.wall_hp = 400
	env_ctl = WorldEnv.new()
	add_child(env_ctl)
	var b := AreaBuilder.new()
	add_child(b.build(Content.get_entry("areas", "homestead")))
	# a few of the dead at the treeline for mood
	for i in 7:
		var z := HumanoidRig.new()
		add_child(z)
		var e := Content.get_entry("enemies", ["walker", "walker", "runner", "bloater"][i % 4])
		z.build(e.get("colors", {}), true, float(e.get("scale", 1.0)), i * 13)
		var a := deg_to_rad(60 + i * 9)
		z.position = Vector3(cos(a) * 36, 0, sin(a) * 36)
		z.rotation.y = a + PI / 2 + PI
		z.set_meta("idle", true)
	camera = Camera3D.new()
	camera.fov = 40
	camera.far = 300
	add_child(camera)
	camera.current = true
	var pl := CanvasLayer.new()
	pl.layer = 1
	add_child(pl)
	post = ColorRect.new()
	post.set_anchors_preset(Control.PRESET_FULL_RECT)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/painterly_post.gdshader")
	post.material = sm
	pl.add_child(post)
	_apply()
	Settings.changed.connect(_apply)
	_build_ui()
	# the title is music only: no voice
	Narrator.stop()
	Audio.play_music("title", 2.0)


func _apply() -> void:
	Settings.apply_viewport(get_viewport())
	var sm: ShaderMaterial = post.material
	sm.set_shader_parameter("radius", [0, 2, 4][clampi(int(Settings.get_val("painterly", 1)), 0, 2)])
	sm.set_shader_parameter("grain", float(Settings.get_val("film_grain", 0.35)))
	sm.set_shader_parameter("ink", float(Settings.get_val("ink", 0.55)))
	sm.set_shader_parameter("saturation", float(Settings.get_val("post_saturation", 0.6)))
	sm.set_shader_parameter("vignette", float(Settings.get_val("vignette", 0.45)) + 0.15)


func _process(delta: float) -> void:
	t += delta
	var a := t * 0.03 + 0.6
	camera.position = Vector3(cos(a) * 46, 15 + sin(t * 0.07) * 2.0, sin(a) * 46)
	camera.look_at(Vector3(0, 2.5, -2), Vector3.UP)
	for c in get_children():
		if c is HumanoidRig and c.has_meta("idle"):
			c.animate(delta, 0.3)


func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 10
	add_child(ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UIKit.theme()
	ui.add_child(root)
	var shade := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.85))
	g.set_color(1, Color(0, 0, 0, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 64
	gt.height = 64
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	shade.custom_minimum_size = Vector2(900, 0)
	shade.size = Vector2(900, 1080)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	var col := VBoxContainer.new()
	col.position = Vector2(90, 110)
	col.add_theme_constant_override("separation", 10)
	root.add_child(col)
	var logo := UIKit.label("DEAD SEASON", 92, Color(0.82, 0.66, 0.36), UIKit.title_font)
	logo.autowrap_mode = TextServer.AUTOWRAP_OFF
	logo.add_theme_color_override("font_shadow_color", Color(0.25, 0.02, 0.0, 0.9))
	logo.add_theme_constant_override("shadow_offset_x", 4)
	logo.add_theme_constant_override("shadow_offset_y", 4)
	logo.add_theme_constant_override("shadow_outline_size", 8)
	col.add_child(logo)
	var tag := UIKit.label("Hold the homestead. Survive the seasons. Take back Wrenfield.", 24, UIKit.PAPER)
	if not has_meta("spoke"):
		set_meta("spoke", true)
	tag.autowrap_mode = TextServer.AUTOWRAP_OFF
	col.add_child(tag)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 40)
	col.add_child(sp)
	menu = VBoxContainer.new()
	col.add_child(menu)
	var latest := SaveSystem.latest_slot()
	if latest != "":
		menu.add_child(UIKit.button("Continue", func(): get_tree().get_first_node_in_group("main").load_and_start(latest), 380))
	menu.add_child(UIKit.button("New Game", func(): _sub(NewGamePanel.new()), 380))
	menu.add_child(UIKit.button("Load Game", func(): _sub(LoadPanel.new()), 380))
	menu.add_child(UIKit.button("Join Co-op Game", func(): _sub(LobbyPanel.new()), 380))
	menu.add_child(UIKit.button("Options", func(): _sub(OptionsPanel.new()), 380))
	menu.add_child(UIKit.button("Mods & Developer Tools", func(): _sub(ModsPanel.new()), 380))
	menu.add_child(UIKit.button("Check for Updates", func(): _sub(load("res://scripts/ui/update_panel.gd").new()), 380))
	menu.add_child(UIKit.button("Credits", func(): _sub(CreditsPanel.new()), 380))
	menu.add_child(UIKit.button("Quit", func(): get_tree().quit(), 380))
	var ver := UIKit.label("v%s  ·  Godot %s  ·  %d mod(s) loaded%s" % [SaveSystem.GAME_VERSION, Engine.get_version_info()["string"], Content.loaded_mods.size(),
		("  ·  %d content warning(s): see Mods & Developer Tools" % Content.errors.size()) if Content.errors.size() > 0 else ""], 15, UIKit.MUTED)
	ver.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	ver.position = Vector2(24, -36)
	ver.autowrap_mode = TextServer.AUTOWRAP_OFF
	root.add_child(ver)
	# reaching the title means this version starts fine (the updater keeps it)
	Updater.mark_boot_ok()
	# update status: downloads happen in the background and never block play
	var upd := UIKit.label("", 18, UIKit.GOLD)
	upd.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	upd.position = Vector2(24, -64)
	upd.autowrap_mode = TextServer.AUTOWRAP_OFF
	root.add_child(upd)
	var tick := Timer.new()
	tick.wait_time = 0.5
	tick.autostart = true
	tick.timeout.connect(func(): upd.text = Updater.status)
	upd.add_child(tick)
	sub_layer = root
	# down from Quit wraps to the top, up from the top to Quit
	UIKit.wrap_column(menu.get_children())
	UIKit.focus_first(menu)
	# once per launch: say what the updater is doing, until the player closes it
	if not Engine.has_meta("update_popup_shown") and DisplayServer.get_name() != "headless":
		Engine.set_meta("update_popup_shown", true)
		_sub(load("res://scripts/ui/update_panel.gd").new())


## Opens a window over the title (new game, load, options...). Only one at a
## time: opening another closes the first (the update window that opens by
## itself at launch, for one). The menu behind takes no input meanwhile and
## gets focus back when the last window closes.
var _panels: Array[Control] = []


func _sub(panel: Control) -> void:
	for old in _panels:
		if is_instance_valid(old) and not old.is_queued_for_deletion():
			old.queue_free()
	_panels.assign(_panels.filter(func(x): return is_instance_valid(x) and not x.is_queued_for_deletion()))
	# the main menu behind a panel must not take controller or mouse input
	_menu_enabled(false)
	_panels.append(panel)
	sub_layer.add_child(panel)
	panel.tree_exited.connect(func():
		_panels.erase(panel)
		if is_inside_tree() and _open_panels() == 0:
			_menu_enabled(true)
			UIKit.focus_first(menu))


func _open_panels() -> int:
	var n := 0
	for x in _panels:
		if is_instance_valid(x) and x.is_inside_tree() and not x.is_queued_for_deletion():
			n += 1
	return n


func _menu_enabled(on: bool) -> void:
	for b in menu.get_children():
		if b is Control:
			b.focus_mode = Control.FOCUS_ALL if on else Control.FOCUS_NONE
			b.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE
	if not on:
		var f := get_viewport().gui_get_focus_owner()
		if f and menu.is_ancestor_of(f):
			f.release_focus()
