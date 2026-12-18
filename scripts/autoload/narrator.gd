extends Node
## Reads the game's words aloud so nobody on the couch has to squint at text.
##
## say() queues a line. Recorded lines live in assets/voice/<key>.ogg, where the
## key is the first 16 hex digits of the line's MD5 (tools/gen_voice.py records
## every line found in data/ and in Narrator.say("...") calls). A line with no
## recording falls back to the system voice, if the player allows it.
##
## One button (R3 / N): skips the line being read, or repeats the last one
## when nothing is playing. Subtitles show one short line at the bottom.

signal line_started(text: String)
signal line_finished

const VOICE_DIR := "res://assets/voice/"
const MAX_QUEUE := 2

var queue: Array[String] = []
var current := ""
var last := ""
var _player: AudioStreamPlayer
var _tts_active := false
var _tts_t := 0.0
var _layer: CanvasLayer
var _box: PanelContainer
var _text: Label
var _hint: RichTextLabel
var _hold_t := 0.0
var _focus_t := 0.0
var _focus_text := ""
var _music_ducked := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.bus = "Voice" if AudioServer.get_bus_index("Voice") >= 0 else "Master"
	_player.finished.connect(_on_done)
	add_child(_player)
	_build_subtitles()


func enabled() -> bool:
	return bool(Settings.get_val("narration", true))


static func key_for(text: String) -> String:
	return text.strip_edges().md5_text().substr(0, 16)


func has_recording(text: String) -> bool:
	return ResourceLoader.exists(VOICE_DIR + key_for(text) + ".ogg")


## Queue a line. interrupt=true drops whatever is playing or waiting.
func say(text: String, interrupt := false) -> void:
	text = _clean(text)
	if text == "":
		return
	if interrupt:
		stop()
	if text == current or queue.has(text):
		return
	if queue.size() >= MAX_QUEUE:
		queue.pop_front()
	queue.append(text)
	if current == "":
		_next()


## Say a sentence built from a template and a name, e.g.
## say_tpl("%s joins the homestead.", "Wren Ashby", "survivors"). The category
## tells tools/gen_voice.py which names to record the template with.
func say_tpl(template: String, value: String, _category: String, interrupt := false) -> void:
	say(template % value, interrupt)


## Marks a literal as a spoken line so tools/gen_voice.py records it; returns it.
func line(text: String) -> String:
	return text


## Say several lines in order (e.g. a title, then its description).
func say_all(lines: Array, interrupt := false) -> void:
	var first := true
	for l in lines:
		say(str(l), interrupt and first)
		first = false


## Read a menu item's description after the focus has rested on it briefly.
func focus_text(text: String) -> void:
	if not bool(Settings.get_val("narrate_menus", true)):
		return
	_focus_text = _clean(text)
	_focus_t = 0.45


func stop() -> void:
	queue.clear()
	_player.stop()
	if _tts_active:
		DisplayServer.tts_stop()
		_tts_active = false
	if current != "":
		last = current
	current = ""
	_show("")
	_duck(false)


func skip_or_repeat() -> void:
	if current != "":
		var keep := queue.duplicate()
		stop()
		queue = keep
		if not queue.is_empty():
			_next()
	elif last != "":
		say(last)


func is_speaking() -> bool:
	return current != ""


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("narrate"):
		skip_or_repeat()
	if _focus_t > 0.0:
		_focus_t -= delta
		if _focus_t <= 0.0 and _focus_text != "":
			say(_focus_text, true)
			_focus_text = ""
	if _tts_active:
		_tts_t -= delta
		if _tts_t <= 0.0 and not DisplayServer.tts_is_speaking():
			_tts_active = false
			_on_done()
	if _box and _box.visible and _menu_up() != _in_menu:
		_place()
	if current == "" and _hold_t > 0.0:
		_hold_t -= delta
		if _hold_t <= 0.0:
			_show("")


func _next() -> void:
	if queue.is_empty():
		current = ""
		_duck(false)
		return
	current = queue.pop_front()
	last = current
	line_started.emit(current)
	_show(current)
	if not enabled():
		# subtitles only: give the reader time, then move on
		_tts_active = false
		_player.stop()
		get_tree().create_timer(clampf(current.length() * 0.06, 2.5, 9.0), true).timeout.connect(func():
			if current != "" and not _player.playing:
				_on_done())
		return
	_duck(true)
	var path := VOICE_DIR + key_for(current) + ".ogg"
	if ResourceLoader.exists(path):
		_player.stream = load(path)
		_player.play()
	elif bool(Settings.get_val("voice_fallback", true)) and DisplayServer.get_name() != "headless" and _tts_voice() != "":
		DisplayServer.tts_speak(current, _tts_voice(), int(80 * float(Settings.get_val("vol_voice", 1.0))), 1.0, 0.95)
		_tts_active = true
		_tts_t = 0.5
	else:
		get_tree().create_timer(clampf(current.length() * 0.06, 2.5, 9.0), true).timeout.connect(func():
			if current != "" and not _player.playing and not _tts_active:
				_on_done())


func _tts_voice() -> String:
	var v := DisplayServer.tts_get_voices_for_language("en")
	return v[0] if not v.is_empty() else ""


func _on_done() -> void:
	if current == "":
		return
	current = ""
	line_finished.emit()
	_hold_t = 0.8
	if queue.is_empty():
		_next()
	else:
		# a short breath between lines, like a person reading aloud
		get_tree().create_timer(0.55, true).timeout.connect(func():
			if current == "":
				_next())


func _duck(on: bool) -> void:
	if on == _music_ducked:
		return
	_music_ducked = on
	var i := AudioServer.get_bus_index("Music")
	if i >= 0:
		var base := linear_to_db(maxf(float(Settings.get_val("vol_music", 0.75)), 0.0001))
		AudioServer.set_bus_volume_db(i, base - (7.0 if on else 0.0))


static func _clean(t: String) -> String:
	# strip BBCode and collapse whitespace so subtitles and keys stay stable
	var re := RegEx.create_from_string("\\[[^\\]]*\\]")
	t = re.sub(t, "", true)
	t = t.replace("\n\n", " ").replace("\n", " ").strip_edges()
	while t.contains("  "):
		t = t.replace("  ", " ")
	return t


# ------------------------------------------------------------------ subtitles

func _build_subtitles() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 40
	add_child(_layer)
	_box = PanelContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.02, 0.02, 0.02, 0.72)
	st.set_corner_radius_all(6)
	st.content_margin_left = 22
	st.content_margin_right = 22
	st.content_margin_top = 10
	st.content_margin_bottom = 10
	_box.add_theme_stylebox_override("panel", st)
	_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_box.offset_bottom = -128
	_box.visible = false
	_layer.add_child(_box)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(vb)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(760, 0)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.add_theme_font_size_override("font_size", 26)
	_text.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
	vb.add_child(_text)
	_hint = RichTextLabel.new()
	_hint.bbcode_enabled = true
	_hint.fit_content = true
	_hint.scroll_active = false
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint.add_theme_font_size_override("normal_font_size", 15)
	_hint.add_theme_color_override("default_color", Color(0.65, 0.6, 0.5))
	vb.add_child(_hint)


func _show(text: String) -> void:
	if _box == null:
		return
	if text == "" or not bool(Settings.get_val("subtitles", true)):
		_box.visible = false
		return
	if _text.theme == null and ResourceLoader.exists("res://scripts/ui/ui_kit.gd"):
		_text.theme = UIKit.theme()
		_hint.theme = _text.theme
	_text.text = text
	_hint.text = "[right]%s skip[/right]" % Settings.prompt_bb("narrate", 22)
	_place()
	_box.offset_left = 0
	_box.offset_right = 0
	_box.visible = true


var _in_menu := false


## Menus fill the middle and bottom of the screen: subtitles move to a single
## wide line at the very top while the game is paused behind a menu.
func _menu_up() -> bool:
	if get_tree() == null:
		return false
	if get_tree().paused:
		return true
	var g := get_tree().get_first_node_in_group("game_world")
	return g != null and g.has_method("ui_blocking") and g.ui_blocking()


func _place() -> void:
	var in_menu := _menu_up()
	_in_menu = in_menu
	if in_menu:
		_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_box.grow_vertical = Control.GROW_DIRECTION_END
		_box.offset_top = 4
		_box.offset_bottom = 4
		_text.custom_minimum_size.x = 1180
		_text.add_theme_font_size_override("font_size", 21)
		_hint.visible = false
	else:
		_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_box.offset_top = -128
		_box.offset_bottom = -128
		_text.custom_minimum_size.x = 760
		_text.add_theme_font_size_override("font_size", 26)
		_hint.visible = true
	_box.offset_left = 0
	_box.offset_right = 0
	_box.reset_size()
