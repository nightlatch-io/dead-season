extends Node
## Player settings: graphics, audio, controls, gameplay. Stored in
## user://settings.cfg. Also builds the input map (keyboard/mouse + Xbox pad)
## and tracks whether the last input came from a gamepad so prompts can show
## the right glyphs.

signal changed
signal input_device_changed(is_pad: bool)

const PATH := "user://settings.cfg"

## Balanced is the default: tuned for mid laptop GPUs (RTX 3050-3070 laptop
## class at 1080p). Each step up adds what costs the most for the least.
const PRESETS := {
	"Low": {"render_scale": 0.75, "upscaler": 1, "msaa": 0, "screen_aa": 1, "taa": false, "shadows": 1, "ssao": false,
		"ssil": false, "ssr": false, "glow": true, "volumetric_fog": false, "sdfgi": false, "painterly": 0,
		"foliage": 0.4, "lod": 4.0, "particles": 0.5, "dof": false},
	"Balanced": {"render_scale": 1.0, "upscaler": 0, "msaa": 0, "screen_aa": 1, "taa": false, "shadows": 2, "ssao": true,
		"ssil": false, "ssr": false, "glow": true, "volumetric_fog": false, "sdfgi": false, "painterly": 0,
		"foliage": 0.8, "lod": 1.5, "particles": 0.8, "dof": false},
	"Medium": {"render_scale": 1.0, "upscaler": 0, "msaa": 0, "screen_aa": 1, "taa": false, "shadows": 2, "ssao": true,
		"ssil": false, "ssr": false, "glow": true, "volumetric_fog": true, "sdfgi": false, "painterly": 0,
		"foliage": 1.0, "lod": 1.0, "particles": 1.0, "dof": true},
	"High": {"render_scale": 1.0, "upscaler": 0, "msaa": 1, "screen_aa": 1, "taa": false, "shadows": 3, "ssao": true,
		"ssil": true, "ssr": false, "glow": true, "volumetric_fog": true, "sdfgi": false, "painterly": 1,
		"foliage": 1.0, "lod": 1.0, "particles": 1.0, "dof": true},
	"Ultra": {"render_scale": 1.0, "upscaler": 0, "msaa": 2, "screen_aa": 2, "taa": true, "shadows": 4, "ssao": true,
		"ssil": true, "ssr": true, "glow": true, "volumetric_fog": true, "sdfgi": true, "painterly": 1,
		"foliage": 1.3, "lod": 0.5, "particles": 1.0, "dof": true},
}
const DEFAULT_PRESET := "Balanced"


var data := {
	# display
	"window_mode": 0,            # 0 windowed, 1 borderless fullscreen, 2 exclusive fullscreen
	"resolution": "1600x900",
	"vsync": 1,                  # 0 off, 1 on, 2 adaptive, 3 mailbox
	"max_fps": 0,
	"ui_scale": 1.0,
	# rendering
	# (the graphics values below are the Balanced preset)
	"preset": "Balanced",
	"render_scale": 1.0,
	"upscaler": 0,               # 0 bilinear, 1 FSR 1.0, 2 FSR 2.2
	"msaa": 0,                   # 0 off, 1 2x, 2 4x, 3 8x
	"screen_aa": 1,              # 0 off, 1 FXAA, 2 SMAA
	"taa": false,
	"shadows": 2,                # 0 off .. 4 ultra
	"ssao": true,
	"ssil": false,
	"ssr": false,
	"glow": true,
	"volumetric_fog": false,
	"sdfgi": false,
	"painterly": 0,              # 0 off, 1 subtle, 2 strong oil-paint filter
	"film_grain": 0.0,           # off: animated noise reads as a crawling pattern on laptop panels
	"ink": 0.4,
	"post_saturation": 1.0,
	"vignette": 0.45,
	"dof": false,
	"foliage": 0.8,              # scatter/grass density multiplier
	"lod": 1.5,                  # mesh LOD threshold (pixels); lower is more detailed
	"particles": 0.8,
	"brightness": 1.0,
	"contrast": 1.05,
	"saturation": 0.95,
	"gamma": 1.0,
	"camera_shake": true,
	"ragdolls": true,
	"fov": 34.0,
	# audio
	"vol_master": 0.9,
	"vol_music": 0.35,
	"vol_sfx": 0.9,
	"vol_ui": 0.5,
	"vol_voice": 1.0,
	"narration": true,           # read story, notes and menu text aloud
	"narrate_menus": false,      # also read descriptions when a menu item is focused
	"voice_fallback": false,     # use the system voice for lines with no recording
	# controls
	"vibration": true,
	"aim_assist": true,
	"click_move": true,
	"action_bar": true,          # the clickable bar along the bottom of the screen          # left click walks / attacks / uses (Diablo style); off: left click attacks
	"stick_deadzone": 0.2,
	"invert_zoom": false,
	# gameplay
	"autosave": true,
	"units": 0,                  # 0 US (lb, ft), 1 metric (kg, m)
	"show_hints": false,
	"photo_textures": true,
	"subtitles": true,
	"player_name": "",
	"settings_version": 5,
}

var using_pad := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()
	load_settings()
	if data["player_name"] == "":
		data["player_name"] = OS.get_environment("USER") if OS.get_environment("USER") != "" else OS.get_environment("USERNAME")
		if data["player_name"] == "":
			data["player_name"] = "Survivor"
	apply_display()
	Input.joy_connection_changed.connect(func(_d, connected): if connected: _set_pad(true))
	if Input.get_connected_joypads().size() > 0:
		_set_pad(true)


func get_val(key: String, default = null):
	return data.get(key, default)


func set_val(key: String, value) -> void:
	data[key] = value
	if key in ["window_mode", "resolution", "vsync", "max_fps", "ui_scale"]:
		apply_display()
	elif key.begins_with("vol_"):
		_apply_audio()
	changed.emit()


func apply_preset(name: String) -> void:
	if not PRESETS.has(name):
		return
	for k in PRESETS[name].keys():
		data[k] = PRESETS[name][k]
	data["preset"] = name
	changed.emit()


## True when every value of the preset is what the player has now.
func _matches_preset(name: String) -> bool:
	for k in PRESETS[name]:
		var a: Variant = data.get(k)
		var b: Variant = PRESETS[name][k]
		if typeof(a) in [TYPE_FLOAT, TYPE_INT] and typeof(b) in [TYPE_FLOAT, TYPE_INT]:
			if not is_equal_approx(float(a), float(b)):
				return false
		elif a != b:
			return false
	return true


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in data.keys():
		cfg.set_value("settings", k, data[k])
	cfg.save(PATH)


func load_settings(path := PATH) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK:
		var old_version := int(cfg.get_value("settings", "settings_version", 1))
		for k in cfg.get_section_keys("settings"):
			if data.has(k):
				data[k] = cfg.get_value("settings", k)
		if old_version < 2:
			# v2 (couch overhaul): hints off, closer default camera handled in game
			data["show_hints"] = false
		if old_version < 3:
			# v3 (audio pass): much quieter music, no robotic system voice
			data["vol_music"] = minf(float(data["vol_music"]), 0.35)
			data["vol_ui"] = minf(float(data["vol_ui"]), 0.5)
			data["voice_fallback"] = false
			# richer colour, lighter ink lines
			data["post_saturation"] = maxf(float(data.get("post_saturation", 1.0)), 1.0)
			data["ink"] = minf(float(data.get("ink", 0.4)), 0.4)
		if old_version < 4:
			# v4: far less talking; menus are not read out unless asked for
			data["narrate_menus"] = false
		if old_version < 5:
			# v5 (graphics pass): film grain caused a crawling diagonal pattern;
			# the old default (untouched High) moves to the lighter Balanced preset
			data["film_grain"] = 0.0
			if str(data.get("preset", "")) == "High" and _matches_preset("High"):
				for k in PRESETS[DEFAULT_PRESET]:
					data[k] = PRESETS[DEFAULT_PRESET][k]
				data["preset"] = DEFAULT_PRESET
		data["settings_version"] = 5
	_apply_audio()


# ------------------------------------------------------------------ display

func apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dev-shots") and not "--onscreen" in OS.get_cmdline_user_args():
			return   # dev screenshot runs keep their small background window
	var mode: int = data["window_mode"]
	match mode:
		0:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			var parts: PackedStringArray = str(data["resolution"]).split("x")
			if parts.size() == 2:
				var sz := Vector2i(int(parts[0]), int(parts[1]))
				DisplayServer.window_set_size(sz)
				var screen := DisplayServer.screen_get_size()
				DisplayServer.window_set_position((screen - sz) / 2)
		1:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		2:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	var vs := [DisplayServer.VSYNC_DISABLED, DisplayServer.VSYNC_ENABLED, DisplayServer.VSYNC_ADAPTIVE, DisplayServer.VSYNC_MAILBOX]
	DisplayServer.window_set_vsync_mode(vs[clampi(int(data["vsync"]), 0, 3)])
	Engine.max_fps = [0, 30, 60, 120, 144, 165, 240][clampi(int(data["max_fps"]), 0, 6)]
	get_tree().root.content_scale_factor = float(data["ui_scale"])


## Applies per-viewport rendering settings (called by the game world and menus).
func apply_viewport(vp: Viewport) -> void:
	if vp == null:
		return
	vp.scaling_3d_scale = float(data["render_scale"])
	var ups := [Viewport.SCALING_3D_MODE_BILINEAR, Viewport.SCALING_3D_MODE_FSR, Viewport.SCALING_3D_MODE_FSR2]
	vp.scaling_3d_mode = ups[clampi(int(data["upscaler"]), 0, 2)]
	var msaa := [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X]
	vp.msaa_3d = msaa[clampi(int(data["msaa"]), 0, 3)]
	var saa := [Viewport.SCREEN_SPACE_AA_DISABLED, Viewport.SCREEN_SPACE_AA_FXAA, Viewport.SCREEN_SPACE_AA_SMAA]
	vp.screen_space_aa = saa[clampi(int(data["screen_aa"]), 0, 2)]
	vp.use_taa = bool(data["taa"])
	vp.mesh_lod_threshold = float(data["lod"])
	var shadow_sizes := [0, 1024, 2048, 4096, 8192]
	var q := clampi(int(data["shadows"]), 0, 4)
	if q > 0:
		RenderingServer.directional_shadow_atlas_set_size(shadow_sizes[q], true)
		var filt := [RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
			RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH]
		RenderingServer.directional_soft_shadow_filter_set_quality(filt[q])
		RenderingServer.positional_soft_shadow_filter_set_quality(filt[q])
		vp.positional_shadow_atlas_size = shadow_sizes[q]


## Applies settings to a WorldEnvironment's Environment.
func apply_environment(env: Environment) -> void:
	if env == null:
		return
	env.ssao_enabled = bool(data["ssao"])
	env.ssil_enabled = bool(data["ssil"])
	env.ssr_enabled = bool(data["ssr"])
	env.glow_enabled = bool(data["glow"])
	env.volumetric_fog_enabled = bool(data["volumetric_fog"])
	env.sdfgi_enabled = bool(data["sdfgi"])
	env.adjustment_enabled = true
	env.adjustment_brightness = float(data["brightness"])
	env.adjustment_contrast = float(data["contrast"])
	env.adjustment_saturation = float(data["saturation"])
	env.tonemap_exposure = float(data["gamma"])


func shadows_enabled() -> bool:
	return int(data["shadows"]) > 0


func _apply_audio() -> void:
	for pair in [["Master", "vol_master"], ["Music", "vol_music"], ["SFX", "vol_sfx"], ["UI", "vol_ui"], ["Voice", "vol_voice"]]:
		var idx := AudioServer.get_bus_index(pair[0])
		if idx >= 0:
			var v := float(data[pair[1]])
			AudioServer.set_bus_volume_db(idx, linear_to_db(max(v, 0.0001)))
			AudioServer.set_bus_mute(idx, v <= 0.001)


func resolutions() -> PackedStringArray:
	return PackedStringArray(["1280x720", "1366x768", "1600x900", "1920x1080", "2560x1440", "3440x1440", "3840x2160"])


# ------------------------------------------------------------------ input

func _set_pad(v: bool) -> void:
	if v != using_pad:
		using_pad = v
		input_device_changed.emit(v)


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		_set_pad(true)
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.5:
		_set_pad(true)
	elif event is InputEventKey or (event is InputEventMouseButton) or (event is InputEventMouseMotion and event.relative.length() > 4.0):
		_set_pad(false)


func rumble(weak: float, strong: float, duration: float) -> void:
	if not data["vibration"]:
		return
	for d in Input.get_connected_joypads():
		Input.start_joy_vibration(d, weak, strong, duration)


const PAD_GLYPHS := {"interact": "A", "dodge": "B", "reload": "X", "inventory": "Y", "attack": "RT", "aim": "LT",
	"weapon_next": "RB", "weapon_prev": "LB", "pause": "Menu", "journal": "View", "sprint": "L3", "flashlight": "D-Pad Right",
	"quick_use": "D-Pad Left", "zoom_in": "D-Pad Up", "zoom_out": "D-Pad Down", "narrate": "R3", "ui_accept": "A", "ui_cancel": "B",
	"tab_next": "RB", "tab_prev": "LB", "ui_alt": "X", "ui_alt2": "Y", "map": "View"}
const KEY_GLYPHS := {"interact": "E", "dodge": "Space", "reload": "R", "inventory": "Tab", "attack": "LMB", "aim": "RMB",
	"weapon_next": "2", "weapon_prev": "1", "pause": "Esc", "journal": "J", "sprint": "Caps Lock", "flashlight": "F",
	"quick_use": "Q", "zoom_in": "Wheel Up", "zoom_out": "Wheel Down", "narrate": "N", "ui_accept": "Enter", "ui_cancel": "Esc",
	"tab_next": "E", "tab_prev": "Q", "ui_alt": "X", "ui_alt2": "Y", "map": "M"}


const PAD_ICONS := {"interact": "a", "dodge": "b", "reload": "x", "inventory": "y", "attack": "rt", "aim": "lt",
	"weapon_next": "rb", "weapon_prev": "lb", "pause": "menu", "journal": "view", "map": "view", "sprint": "l3", "flashlight": "dpad_right",
	"quick_use": "dpad_left", "zoom_in": "dpad_up", "zoom_out": "dpad_down", "narrate": "r3", "ui_accept": "a", "ui_cancel": "b",
	"tab_next": "rb", "tab_prev": "lb", "ui_alt": "x", "ui_alt2": "y", "move": "ls", "aim_stick": "rs", "zoom": "dpad"}
const KEY_EXTRA := {"move": "W A S D", "aim_stick": "Mouse", "zoom": "Mouse Wheel", "sprint": "Shift"}


## Show controller (Xbox) buttons: when a controller is in use or plugged in.
func show_pad() -> bool:
	return using_pad or not Input.get_connected_joypads().is_empty()


## BBCode for one control: the Xbox button icon on a controller, a keycap on keyboard.
## Use in RichTextLabels. px is the icon height.
func prompt_bb(action: String, px := 30) -> String:
	if show_pad() and PAD_ICONS.has(action):
		var path := "res://assets/ui/pad/%s.png" % PAD_ICONS[action]
		if ResourceLoader.exists(path):
			return "[img height=%d]%s[/img]" % [px, path]
	var k: String = KEY_EXTRA.get(action, KEY_GLYPHS.get(action, action))
	return "[bgcolor=#1c1e24][color=#f0e0b0] %s [/color][/bgcolor]" % k


## Returns "[A]" / "[E]" style prompt text for an action.
func prompt(action: String) -> String:
	var g: Dictionary = PAD_GLYPHS if using_pad else KEY_GLYPHS
	return "[%s]" % g.get(action, action)


func _add_key(action: String, keys: Array) -> void:
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)


func _add_mouse(action: String, button: int) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	InputMap.action_add_event(action, e)


func _add_pad(action: String, button: int) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.device = -1
	InputMap.action_add_event(action, e)


func _add_axis(action: String, axis: int, dir: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = dir
	e.device = -1
	InputMap.action_add_event(action, e)


func _ensure(action: String, deadzone := 0.2) -> void:
	if InputMap.has_action(action):
		InputMap.action_erase_events(action)
	else:
		InputMap.add_action(action, deadzone)


func _setup_input() -> void:
	var dz: float = data["stick_deadzone"]
	for a in ["move_left", "move_right", "move_up", "move_down", "aim_left", "aim_right", "aim_up", "aim_down"]:
		_ensure(a, dz)
	_add_key("move_left", [KEY_A, KEY_LEFT]); _add_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_add_key("move_right", [KEY_D, KEY_RIGHT]); _add_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_add_key("move_up", [KEY_W, KEY_UP]); _add_axis("move_up", JOY_AXIS_LEFT_Y, -1.0)
	_add_key("move_down", [KEY_S, KEY_DOWN]); _add_axis("move_down", JOY_AXIS_LEFT_Y, 1.0)
	_add_axis("aim_left", JOY_AXIS_RIGHT_X, -1.0)
	_add_axis("aim_right", JOY_AXIS_RIGHT_X, 1.0)
	_add_axis("aim_up", JOY_AXIS_RIGHT_Y, -1.0)
	_add_axis("aim_down", JOY_AXIS_RIGHT_Y, 1.0)

	_ensure("attack", 0.35); _add_mouse("attack", MOUSE_BUTTON_LEFT); _add_axis("attack", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_ensure("aim", 0.35); _add_mouse("aim", MOUSE_BUTTON_RIGHT); _add_axis("aim", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_ensure("interact"); _add_key("interact", [KEY_E]); _add_pad("interact", JOY_BUTTON_A)
	_ensure("dodge"); _add_key("dodge", [KEY_SPACE]); _add_pad("dodge", JOY_BUTTON_B)
	_ensure("reload"); _add_key("reload", [KEY_R]); _add_pad("reload", JOY_BUTTON_X)
	_ensure("inventory"); _add_key("inventory", [KEY_TAB, KEY_I]); _add_pad("inventory", JOY_BUTTON_Y)
	_ensure("weapon_next"); _add_key("weapon_next", [KEY_2]); _add_pad("weapon_next", JOY_BUTTON_RIGHT_SHOULDER)
	_ensure("weapon_prev"); _add_key("weapon_prev", [KEY_1]); _add_pad("weapon_prev", JOY_BUTTON_LEFT_SHOULDER)
	_ensure("sprint"); _add_key("sprint", [KEY_CAPSLOCK]); _add_pad("sprint", JOY_BUTTON_LEFT_STICK)  # toggle run
	_ensure("sprint_hold"); _add_key("sprint_hold", [KEY_SHIFT])  # hold to run (keyboard)
	_ensure("flashlight"); _add_key("flashlight", [KEY_F]); _add_pad("flashlight", JOY_BUTTON_DPAD_RIGHT)
	_ensure("quick_use"); _add_key("quick_use", [KEY_Q]); _add_pad("quick_use", JOY_BUTTON_DPAD_LEFT)
	_ensure("zoom_in"); _add_key("zoom_in", [KEY_EQUAL, KEY_KP_ADD]); _add_mouse("zoom_in", MOUSE_BUTTON_WHEEL_UP); _add_pad("zoom_in", JOY_BUTTON_DPAD_UP)
	_ensure("zoom_out"); _add_key("zoom_out", [KEY_MINUS, KEY_KP_SUBTRACT]); _add_mouse("zoom_out", MOUSE_BUTTON_WHEEL_DOWN); _add_pad("zoom_out", JOY_BUTTON_DPAD_DOWN)
	_ensure("pause"); _add_key("pause", [KEY_ESCAPE, KEY_P]); _add_pad("pause", JOY_BUTTON_START)
	_ensure("journal"); _add_key("journal", [KEY_J]); _add_pad("journal", JOY_BUTTON_BACK)
	_ensure("map"); _add_key("map", [KEY_M])
	_ensure("narrate"); _add_key("narrate", [KEY_N]); _add_pad("narrate", JOY_BUTTON_RIGHT_STICK)  # skip / repeat narration
	_ensure("dev_console"); _add_key("dev_console", [KEY_QUOTELEFT, KEY_F1])
	_ensure("dev_browser"); _add_key("dev_browser", [KEY_F2])
	_ensure("dev_editor"); _add_key("dev_editor", [KEY_F3])
	_ensure("quicksave"); _add_key("quicksave", [KEY_F5])
	_ensure("quickload"); _add_key("quickload", [KEY_F9])
	# Menu tabs (LB/RB) and secondary buttons inside menus
	_ensure("tab_next"); _add_key("tab_next", [KEY_E, KEY_PAGEDOWN]); _add_pad("tab_next", JOY_BUTTON_RIGHT_SHOULDER)
	_ensure("tab_prev"); _add_key("tab_prev", [KEY_Q, KEY_PAGEUP]); _add_pad("tab_prev", JOY_BUTTON_LEFT_SHOULDER)
	_ensure("ui_alt"); _add_key("ui_alt", [KEY_X]); _add_pad("ui_alt", JOY_BUTTON_X)
	_ensure("ui_alt2"); _add_key("ui_alt2", [KEY_Y]); _add_pad("ui_alt2", JOY_BUTTON_Y)
	# Make sure the built-in UI actions also answer to the pad's B / A / sticks
	_add_pad("ui_cancel", JOY_BUTTON_B)
	_add_pad("ui_accept", JOY_BUTTON_A)
