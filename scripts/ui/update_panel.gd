extends Control
## "Check for Updates" from the title screen. Says which version is installed
## and what it changed, or finds a newer one, starts the download (the Updater
## autoload does the work) and lists what the new version brings.
## Never blocks: no network just means "couldn't check".

var _http: HTTPRequest
var _status: Label
var _notes: RichTextLabel
var _restart: Button
var _manifest := {}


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
	var p := UIKit.panel(Vector2(820, 0))
	center.add_child(p)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	p.add_child(vb)
	vb.add_child(UIKit.heading("Updates", 38))
	vb.add_child(UIKit.label("Installed: version %s  ·  build %d%s" % [Updater.current_version, Updater.current_build,
		"  (patched)" if Updater.patch_loaded else ""], 20, UIKit.MUTED))
	_status = UIKit.label("Checking for updates...", 26, UIKit.PAPER)
	vb.add_child(_status)
	_notes = UIKit.rich("")
	_notes.custom_minimum_size = Vector2(760, 120)
	_notes.fit_content = true
	_notes.add_theme_font_size_override("normal_font_size", 21)
	_notes.add_theme_font_size_override("bold_font_size", 22)
	vb.add_child(_notes)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	_restart = UIKit.button("Restart Now", _restart_game, 300)
	_restart.visible = false
	row.add_child(_restart)
	var back := UIKit.button("Back", func():
		Audio.ui("ui_back")
		queue_free(), 200)
	row.add_child(back)
	UIKit.focus_first(row)
	_check()


func _check() -> void:
	_http = HTTPRequest.new()
	_http.use_threads = true
	_http.timeout = 15.0
	_http.max_redirects = 10
	add_child(_http)
	_http.request_completed.connect(_on_manifest)
	if _http.request(Updater.MANIFEST_URL) != OK:
		_offline()


func _offline() -> void:
	_status.text = "Couldn't reach the update server. You can keep playing this version."
	_show_notes(_local_history(), Updater.current_build, "This version")


func _on_manifest(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_offline()
		return
	var m = JSON.parse_string(body.get_string_from_utf8())
	if not (m is Dictionary) or not m.has("build"):
		_offline()
		return
	_manifest = m
	var latest := int(m["build"])
	if latest <= Updater.current_build:
		_status.text = "You're up to date."
		_show_notes(_local_history(), Updater.current_build, "What's in this version")
		return
	_status.text = "Version %s is out." % m.get("version", "")
	var hist: Array = m.get("history", [])
	var lines := ""
	for e in hist:
		if int(e.get("build", 0)) > Updater.current_build:
			lines += "[b][color=#e8c66a]%s[/color][/b]\n" % e.get("version", "")
			for n in e.get("notes", []):
				lines += "  •  %s\n" % n
	_notes.text = "[b]What's new[/b]\n" + lines if lines != "" else ""
	if Updater._enabled():
		Updater.check()


func _local_history() -> Array:
	var f := FileAccess.open("res://data/changelog.json", FileAccess.READ)
	if f == null:
		return []
	var d = JSON.parse_string(f.get_as_text())
	return d if d is Array else []


func _show_notes(hist: Array, build: int, head: String) -> void:
	for e in hist:
		if int(e.get("build", 0)) == build:
			var lines := ""
			for n in e.get("notes", []):
				lines += "  •  %s\n" % n
			_notes.text = "[b]%s (%s, build %d)[/b]\n%s" % [head, e.get("version", ""), build, lines]
			return


func _process(_d: float) -> void:
	if _manifest.is_empty() or int(_manifest.get("build", 0)) <= Updater.current_build:
		return
	if Updater.update_ready:
		_status.text = "Version %s is downloaded. Restart to play it." % _manifest.get("version", "")
		if not _restart.visible:
			_restart.visible = true
			_restart.grab_focus()
	elif Updater.status != "":
		_status.text = Updater.status
	elif not Updater._enabled():
		_status.text = "Version %s is out. Download it from the GitHub releases page." % _manifest.get("version", "")


func _restart_game() -> void:
	OS.create_process(OS.get_executable_path(), [])
	get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		queue_free()
		get_viewport().set_input_as_handled()
