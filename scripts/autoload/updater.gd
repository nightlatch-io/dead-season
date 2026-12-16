extends Node
## Self-updater. Must stay the FIRST autoload and must not use any other game
## class: in _init it layers the downloaded patch pack over the game before
## anything else is loaded, so later autoloads and scenes come from the patch.
##
## How updates work (see tools/publish.sh):
##   * Every release on GitHub has a manifest.json. The game reads the one from
##     the latest release, in the background, a few seconds after launch.
##   * A "patch" is a small .pck with only the files changed since the last full
##     build. It is downloaded to user://updates and used from the next launch.
##   * A "full" update replaces the game executable itself (only when the engine,
##     project settings or the updater changed). The new file is downloaded next
##     to the game, checked, then swapped in; the next launch runs it.
##
## Nothing here may break the game: every failure (offline, GitHub down, bad
## download, wrong checksum, no write access, a patch that won't start) just
## leaves the installed version running. Saves (user://saves) are never touched.

const MANIFEST_URL := "https://github.com/nightlatch-io/dead-season/releases/latest/download/manifest.json"
const DIR := "user://updates"
const STATE := "user://updates/state.json"
const CHECK_DELAY := 4.0

signal status_changed(text: String)

var base_version := "0.0.0"     # version built into the executable
var base_build := 0
var current_version := "0.0.0"  # version actually running (base + patch)
var current_build := 0
var patch_loaded := false
var status := ""                # short line for the title screen ("" = nothing to say)
var update_ready := false       # something new will be used after a restart

var _state := {}
var _http: HTTPRequest
var _job := {}


func _init() -> void:
	var v := _read_version()
	base_version = v.get("version", "0.0.0")
	base_build = int(v.get("build", 0))
	current_version = base_version
	current_build = base_build
	# release check: tools/publish.sh smoke-tests a patch on the base build this way
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--with-patch="):
			if ProjectSettings.load_resource_pack(a.trim_prefix("--with-patch="), true):
				patch_loaded = true
				var tv := _read_version()
				current_version = tv.get("version", base_version)
				current_build = int(tv.get("build", base_build))
			print("[Updater] test patch loaded: %s (build %d) over %s" % [current_version, current_build, base_version])
			return
	if not _enabled():
		return
	DirAccess.make_dir_recursive_absolute(DIR)
	_state = _load_state()
	_cleanup_old_executable()
	if int(_state.get("base_build", base_build)) != base_build:
		# a new executable is running: patches made for the old one don't apply
		_drop_patch()
		_state["base_build"] = base_build
		_save_state()
	var pf: String = _state.get("patch_file", "")
	if pf != "" and FileAccess.file_exists(pf):
		if bool(_state.get("boot_pending", false)):
			# last launch with this patch never reached the title screen: drop it
			_state["bad_build"] = int(_state.get("patch_build", 0))
			_drop_patch()
			_save_state()
		else:
			_state["boot_pending"] = true
			_save_state()
			if ProjectSettings.load_resource_pack(pf, true):
				patch_loaded = true
				var pv := _read_version()
				current_version = pv.get("version", base_version)
				current_build = int(pv.get("build", base_build))
			else:
				_drop_patch()
				_state.erase("boot_pending")
				_save_state()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _enabled() and not "--no-update" in OS.get_cmdline_user_args():
		get_tree().create_timer(CHECK_DELAY, true).timeout.connect(check)


## Called by the title screen: the running version starts fine.
func mark_boot_ok() -> void:
	if _state.get("boot_pending", false):
		_state.erase("boot_pending")
		_save_state()


func _enabled() -> bool:
	if OS.has_feature("editor") or DisplayServer.get_name() == "headless":
		return false
	return OS.get_name() in ["Windows", "Linux"]


func _read_version() -> Dictionary:
	var f := FileAccess.open("res://version.json", FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}


func _load_state() -> Dictionary:
	var f := FileAccess.open(STATE, FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}


func _save_state() -> void:
	var f := FileAccess.open(STATE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_state, " "))


func _drop_patch() -> void:
	var pf: String = _state.get("patch_file", "")
	if pf != "" and FileAccess.file_exists(pf):
		DirAccess.remove_absolute(pf)
	_state.erase("patch_file")
	_state.erase("patch_build")
	_state.erase("boot_pending")


func _set_status(t: String) -> void:
	status = t
	status_changed.emit(t)


# ---------------------------------------------------------------- checking

func check() -> void:
	if _http != null:
		return
	_http = HTTPRequest.new()
	_http.use_threads = true
	_http.timeout = 20.0
	_http.max_redirects = 10
	add_child(_http)
	_http.request_completed.connect(_on_manifest)
	if _http.request(MANIFEST_URL) != OK:
		_finish()


func _finish() -> void:
	if _http:
		_http.queue_free()
		_http = null


func _platform() -> String:
	return "windows" if OS.get_name() == "Windows" else "linux"


func _on_manifest(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	_finish()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var m = JSON.parse_string(body.get_string_from_utf8())
	if not (m is Dictionary) or not m.has("build"):
		return
	var build := int(m["build"])
	if build <= current_build or build == int(_state.get("bad_build", -1)):
		return
	if build <= int(_state.get("ready_build", 0)):
		update_ready = true
		_set_status("Update %s ready - restart to play it" % m.get("version", ""))
		return
	var patch = m.get("patches", {}).get(_platform())
	if patch is Dictionary and int(m.get("base_build", -1)) == base_build:
		_download(str(patch["url"]), "%s/patch_%d.pck" % [DIR, build], str(patch["sha256"]), "patch", m)
		return
	var full = m.get("full", {}).get(_platform())
	if full is Dictionary and _exe_dir_writable():
		# a full download is the base build; any newer patch follows on a later launch
		var fm: Dictionary = m.duplicate()
		fm["build"] = int(m.get("base_build", build))
		if fm["build"] <= current_build:
			return
		_download(str(full["url"]), OS.get_executable_path().get_base_dir().path_join("DeadSeason.download"),
			str(full["sha256"]), "full", fm)


func _exe_dir_writable() -> bool:
	var d := OS.get_executable_path().get_base_dir()
	var probe := d.path_join(".update_probe")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return false
	f.close()
	DirAccess.remove_absolute(probe)
	return true


# ---------------------------------------------------------------- downloading

func _download(url: String, dest: String, sha: String, kind: String, manifest: Dictionary) -> void:
	_job = {"dest": dest, "part": dest + ".part", "sha": sha.to_lower(), "kind": kind, "manifest": manifest}
	if FileAccess.file_exists(_job["part"]):
		DirAccess.remove_absolute(_job["part"])
	_http = HTTPRequest.new()
	_http.use_threads = true
	_http.max_redirects = 10
	_http.download_chunk_size = 1 << 20
	_http.download_file = _job["part"]
	add_child(_http)
	_http.request_completed.connect(_on_downloaded)
	_set_status("Downloading update %s..." % manifest.get("version", ""))
	if _http.request(url) != OK:
		_fail()


func _process(_d: float) -> void:
	if _http and not _job.is_empty():
		var total := _http.get_body_size()
		if total > 0:
			status = "Downloading update %s... %d%%" % [_job["manifest"].get("version", ""), int(100.0 * _http.get_downloaded_bytes() / total)]


func _on_downloaded(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	_finish()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail()
		return
	_set_status("Checking update...")
	# hash on a worker thread: big files would stall the frame otherwise
	var part: String = _job["part"]
	WorkerThreadPool.add_task(func():
		var ok: bool = _sha256(part) == str(_job["sha"])
		_verified.call_deferred(ok))


func _sha256(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	while f.get_position() < f.get_length():
		ctx.update(f.get_buffer(1 << 20))
	return ctx.finish().hex_encode()


func _verified(ok: bool) -> void:
	if not ok:
		_fail()
		return
	var m: Dictionary = _job["manifest"]
	var installed := false
	if _job["kind"] == "patch":
		installed = _install_patch()
	else:
		installed = _install_full()
	if installed:
		_state["ready_build"] = int(m["build"])
		_save_state()
		update_ready = true
		_set_status("Update %s ready - restart to play it" % m.get("version", ""))
	else:
		_fail()
	_job = {}


func _install_patch() -> bool:
	var dest: String = _job["dest"]
	if DirAccess.rename_absolute(_job["part"], dest) != OK:
		return false
	var old: String = _state.get("patch_file", "")
	if old != "" and old != dest and FileAccess.file_exists(old):
		DirAccess.remove_absolute(old)
	_state["patch_file"] = dest
	_state["patch_build"] = int(_job["manifest"]["build"])
	_state.erase("boot_pending")
	return true


func _install_full() -> bool:
	var exe := OS.get_executable_path()
	var old := exe + ".old"
	if FileAccess.file_exists(old):
		DirAccess.remove_absolute(old)
	# a running program can be renamed (also on Windows), not overwritten
	if DirAccess.rename_absolute(exe, old) != OK:
		return false
	if DirAccess.rename_absolute(_job["part"], exe) != OK:
		DirAccess.rename_absolute(old, exe)
		return false
	if OS.get_name() != "Windows":
		FileAccess.set_unix_permissions(exe, 493)  # rwxr-xr-x
	# the new executable brings its own content: patches for the old one go
	_drop_patch()
	_state["base_build"] = int(_job["manifest"]["build"])
	return true


func _fail() -> void:
	for k in ["part"]:
		if _job.has(k) and FileAccess.file_exists(_job[k]):
			DirAccess.remove_absolute(_job[k])
	_job = {}
	_set_status("")


func _cleanup_old_executable() -> void:
	var old := OS.get_executable_path() + ".old"
	if FileAccess.file_exists(old):
		DirAccess.remove_absolute(old)
