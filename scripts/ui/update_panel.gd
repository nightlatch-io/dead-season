extends Control
## "Check for Updates" from the title screen. Says which version is installed
## and what it changed, or finds a newer one, starts the download (the Updater
## autoload does the work) and lists what the new version brings.
## Never blocks: no network just means "couldn't check".
## Also opens by itself at every launch (title screen) and stays until closed:
## it says what it's doing, and after an update what changed.

const SEEN := "user://last_seen_build.txt"
var _steps: RichTextLabel
var _lines: Array[String] = []
var _phase := ""          # "", "download", "verify", "ready", "failed"
var _check_t := 0.0
var _just_updated := false

var _http: HTTPRequest
var _status: Label
var _notes: RichTextLabel
var _scroll: ScrollContainer
var _restart: Button
var _manifest := {}
var _expected := 0.0     # download size from the manifest (GitHub's redirect often hides it)
var _got := 0.0          # bytes seen so far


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
	var seen := _seen_build()
	_just_updated = seen > 0 and Updater.current_build > seen
	_save_seen()
	vb.add_child(UIKit.heading("Updated to %s" % Updater.current_version if _just_updated else "Updates", 38))
	vb.add_child(UIKit.label("Installed: version %s  ·  build %d%s" % [Updater.current_version, Updater.current_build,
		"  (patched)" if Updater.patch_loaded else ""], 20, UIKit.MUTED))
	_status = UIKit.label("Checking for updates...", 26, UIKit.PAPER)
	vb.add_child(_status)
	_steps = UIKit.rich("")
	_steps.fit_content = true
	_steps.custom_minimum_size = Vector2(760, 0)
	_steps.add_theme_font_size_override("normal_font_size", 19)
	_steps.add_theme_color_override("default_color", UIKit.MUTED)
	vb.add_child(_steps)
	if _just_updated:
		_log_ok("Updated to %s (build %d) on this launch." % [Updater.current_version, Updater.current_build])
	if SaveSystem.saves_wiped:
		_log_ok("This version starts everyone fresh: saved games were cleared.")
	_notes = UIKit.rich("")
	_notes.custom_minimum_size = Vector2(740, 0)
	_notes.fit_content = true
	_notes.add_theme_font_size_override("normal_font_size", 21)
	_notes.add_theme_font_size_override("bold_font_size", 22)
	# the text must let the mouse wheel through to the scroll box under it
	_notes.mouse_filter = Control.MOUSE_FILTER_PASS
	var sc := ScrollContainer.new()
	_scroll = sc
	sc.custom_minimum_size = Vector2(760, 330)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	sc.add_child(_notes)
	# the buttons sit in one row, so the d-pad's up / down scroll the notes
	UIKit.pad_scroll(sc, true)
	vb.add_child(sc)
	vb.add_child(UIKit.prompt_line(UIKit.scroll_hint() + "    {ui_cancel} close", 17))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	_restart = UIKit.button("Restart Now", _restart_game, 300)
	_restart.visible = false
	row.add_child(_restart)
	var back := UIKit.button("Continue" if _just_updated else "Close", func():
		Audio.ui("ui_back")
		queue_free(), 200)
	row.add_child(back)
	UIKit.focus_first(row)
	UIKit.trap_focus(self)
	_check()


func _log(t: String, replace_last := false) -> void:
	if replace_last and not _lines.is_empty():
		_lines[-1] = t
	else:
		_lines.append(t)
	_steps.text = "\n".join(_lines)


func _log_ok(t: String, replace_last := false) -> void:
	_log("[color=#90c070]✔[/color]  " + t, replace_last)


func _log_bad(t: String, replace_last := false) -> void:
	_log("[color=#e07060]✘[/color]  " + t, replace_last)


func _mb(b: float) -> String:
	return "%.1f MB" % (b / 1048576.0) if b >= 104857.6 else "%d KB" % int(ceil(b / 1024.0))


func _check() -> void:
	_log("…  Connecting to GitHub to look for a newer version.")
	_http = HTTPRequest.new()
	_http.use_threads = true
	_http.timeout = 15.0
	_http.max_redirects = 10
	add_child(_http)
	_http.request_completed.connect(_on_manifest)
	if _http.request(Updater.MANIFEST_URL) != OK:
		_offline()


func _offline(why := "no connection") -> void:
	_status.text = "Couldn't reach the update server. You can keep playing this version."
	_log_bad("Couldn't reach GitHub (%s). Nothing was changed; the game will check again next launch." % why, _lines.size() > 0 and _lines[-1].begins_with("…  Connecting"))
	_show_local()


func _show_local() -> void:
	if _just_updated:
		_show_since(_local_history(), _seen_before, "What's new")
	else:
		_show_notes(_local_history(), Updater.current_build, "What's in this version")


var _seen_before := 0


func _seen_build() -> int:
	var f := FileAccess.open(SEEN, FileAccess.READ)
	_seen_before = int(f.get_as_text().strip_edges()) if f else 0
	return _seen_before


func _save_seen() -> void:
	var f := FileAccess.open(SEEN, FileAccess.WRITE)
	if f:
		f.store_string(str(Updater.current_build))


func _show_since(hist: Array, since: int, head: String) -> void:
	var lines := ""
	for e in hist:
		if int(e.get("build", 0)) > since and int(e.get("build", 0)) <= Updater.current_build:
			lines += "[b][color=#e8c66a]%s[/color][/b]\n" % e.get("version", "")
			for n in e.get("notes", []):
				lines += "  •  %s\n" % n
	_notes.text = "[b]%s[/b]\n%s" % [head, lines] if lines != "" else ""


func _on_manifest(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_offline("no connection" if result != HTTPRequest.RESULT_SUCCESS else "server answered %d" % code)
		return
	var m = JSON.parse_string(body.get_string_from_utf8())
	if not (m is Dictionary) or not m.has("build"):
		_offline("unreadable answer")
		return
	_log_ok("Connected to GitHub. Latest version there: %s (build %d)." % [m.get("version", "?"), int(m["build"])], true)
	_manifest = m
	var latest := int(m["build"])
	if latest <= Updater.current_build:
		_status.text = "You're up to date: version %s, build %d." % [Updater.current_version, Updater.current_build]
		_log_ok("You have the latest version. Nothing to download.")
		_show_local()
		return
	_status.text = "Version %s is out. Downloading it now; you can keep playing." % m.get("version", "")
	var plat := "windows" if OS.get_name() == "Windows" else "linux"
	var patch = m.get("patches", {}).get(plat)
	if patch is Dictionary and int(m.get("base_build", -1)) == Updater.base_build:
		_expected = float(patch.get("size", 0))
		_log_ok("Update %s found: a small patch, %s." % [m.get("version", ""), _mb(_expected)])
	else:
		var full = m.get("full", {}).get(plat, {})
		_expected = float(full.get("size", 0))
		_log_ok("Update %s found: a full download of the game, %s." % [m.get("version", ""), _mb(_expected)])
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
	_scroll_notes(_d)
	if _manifest.is_empty() or int(_manifest.get("build", 0)) <= Updater.current_build:
		return
	_check_t += _d
	if _check_t > 25.0 and Updater.status == "" and not Updater.update_ready and _phase == "":
		_phase = "failed"
		_status.text = "Version %s is out, but it couldn't be downloaded right now." % _manifest.get("version", "")
		_log_bad("The download didn't start (this install may not be writable, or an earlier copy of this version failed). It will try again next launch.")
		return
	if _phase == "failed":
		return
	if Updater.update_ready:
		if _phase != "ready":
			_finish_download_line()
			if _phase != "verify":
				_log_ok("Checked: the download is complete and intact (SHA-256 checksum).")
			else:
				_log_ok("Checked: the download is complete and intact (SHA-256 checksum).", true)
			_phase = "ready"
			_log_ok("Downloaded and checked. Installed; it starts the next time the game opens.")
		_status.text = "Version %s is ready. Restart to play it." % _manifest.get("version", "")
		if not _restart.visible:
			_restart.visible = true
			_restart.grab_focus()
	elif Updater.status.begins_with("Downloading"):
		var h: HTTPRequest = Updater._http
		var got := float(h.get_downloaded_bytes()) if h and is_instance_valid(h) else _got
		var total := float(h.get_body_size()) if h and is_instance_valid(h) else -1.0
		if total <= 0.0:
			total = _expected
		_got = maxf(_got, got)
		var line := "…  Downloading: %s of %s (%d%%)." % [_mb(_got), _mb(total), mini(99, int(100.0 * _got / total))] if total > 0 else "…  Downloading: %s so far." % _mb(_got)
		_log(line, _phase == "download")
		_phase = "download"
		_status.text = "Downloading version %s. You can keep playing." % _manifest.get("version", "")
		_check_t = 0.0
	elif Updater.status.begins_with("Checking"):
		if _phase != "verify":
			_finish_download_line()
			_phase = "verify"
			_log("…  Checking the download is complete and intact (SHA-256 checksum).")
		_check_t = 0.0
	elif Updater.status == "" and _phase in ["download", "verify"]:
		_phase = "failed"
		_log_bad("The download failed or didn't pass the check, so it was thrown away. Your installed version is untouched; it will try again next launch.")
		_status.text = "Couldn't update right now. You can keep playing this version."
	elif not Updater._enabled():
		_status.text = "Version %s is out. Download it from the GitHub releases page." % _manifest.get("version", "")


## The download is over (the updater moved on to checking or finished):
## turn the running "…  Downloading" line into a finished one with the full size.
func _finish_download_line() -> void:
	var size := _expected if _expected > 0.0 else _got
	var done := "Downloaded %s of %s (100%%)." % [_mb(size), _mb(size)]
	if _phase == "download":
		_log_ok(done, true)
	elif _phase == "":
		_log_ok(done)


func _restart_game() -> void:
	OS.create_process(OS.get_executable_path(), [])
	get_tree().quit()


## Up/down (keys, d-pad) and the right stick scroll the list of changes,
## since focus stays on the buttons underneath it.
func _scroll_notes(d: float) -> void:
	if _scroll == null:
		return
	var v := Input.get_axis("ui_up", "ui_down")
	var stick := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	if absf(stick) > 0.2:
		v += stick
	if absf(v) > 0.05:
		_scroll.scroll_vertical += int(v * 700.0 * d)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		queue_free()
		get_viewport().set_input_as_handled()
