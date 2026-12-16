extends Node
## Content registry. Loads every JSON file under res://data, then every mod
## folder (user://mods/* and <game folder>/mods/*), merging entries by id.
## Nothing here is compiled: edit JSON, press F5 in the dev console
## (`reload`), and the game picks the change up.
##
## File shape: { "<category>": [ { "id": "...", ... }, ... ], "<config>": { ... } }
## A mod entry with the same id overrides fields of the base entry
## (deep merge). Add "remove": true to delete an entry.

signal reloaded

const BASE_DIR := "res://data"
const CATEGORIES := ["items", "weapons", "survivors", "buildings", "enemies", "behaviors",
	"loot_tables", "seasons", "quests", "areas"]

var db: Dictionary = {}          # category -> { id -> entry }
var order: Dictionary = {}       # category -> [ids in load order]
var config: Dictionary = {}      # dict-valued top-level keys (e.g. calendar)
var errors: PackedStringArray = []
var warnings: PackedStringArray = []
var loaded_mods: PackedStringArray = []
var source_of: Dictionary = {}   # "category/id" -> file path that last touched it
var mod_scripts: Dictionary = {} # path -> Script (custom behaviors from mods)


func _ready() -> void:
	load_all()


func mod_dirs() -> PackedStringArray:
	var dirs: PackedStringArray = []
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://mods"))
	dirs.append("user://mods")
	var exe_mods := OS.get_executable_path().get_base_dir().path_join("mods")
	if not OS.has_feature("editor") and DirAccess.dir_exists_absolute(exe_mods):
		dirs.append(exe_mods)
	if OS.has_feature("editor"):
		var proj_mods := ProjectSettings.globalize_path("res://mods")
		if DirAccess.dir_exists_absolute(proj_mods):
			dirs.append(proj_mods)
	# command line: --content-dir=/path/to/folder
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with("--content-dir="):
			dirs.append(a.get_slice("=", 1))
	return dirs


func load_all() -> void:
	db.clear()
	order.clear()
	config.clear()
	errors.clear()
	warnings.clear()
	loaded_mods.clear()
	source_of.clear()
	mod_scripts.clear()
	for c in CATEGORIES:
		db[c] = {}
		order[c] = []
	for f in _list_json(BASE_DIR):
		_load_file(f)
	for root in mod_dirs():
		var d := DirAccess.open(root)
		if d == null:
			continue
		var subs := d.get_directories()
		subs.sort()
		for sub in subs:
			var mod_path := root.path_join(sub)
			var manifest := _read_json(mod_path.path_join("mod.json"))
			if manifest is Dictionary and manifest.get("enabled", true) == false:
				continue
			loaded_mods.append(sub)
			for f in _list_json(mod_path):
				if f.get_file() == "mod.json":
					continue
				_load_file(f)
	_validate()
	reloaded.emit()
	print("[Content] loaded: ", _summary(), " mods: ", loaded_mods)
	for e in errors:
		push_warning("[Content] " + e)


func _summary() -> String:
	var parts := []
	for c in CATEGORIES:
		parts.append("%s=%d" % [c, db[c].size()])
	return ", ".join(parts)


func _list_json(root: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var d := DirAccess.open(root)
	if d == null:
		return out
	var files := d.get_files()
	files.sort()
	for f in files:
		# exported builds may expose files with .remap; we ship JSON raw so ignore others
		if f.ends_with(".json") and f != "changelog.json":  # release notes, read by the update panel
			out.append(root.path_join(f))
	var dirs := d.get_directories()
	dirs.sort()
	for sub in dirs:
		if sub.begins_with("."):
			continue
		out.append_array(_list_json(root.path_join(sub)))
	return out


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var txt := FileAccess.get_file_as_string(path)
	var j := JSON.new()
	if j.parse(txt) != OK:
		errors.append("%s:%d  %s" % [path, j.get_error_line(), j.get_error_message()])
		return null
	return j.data


func _load_file(path: String) -> void:
	var data = _read_json(path)
	if not (data is Dictionary):
		if data != null:
			errors.append("%s: top level must be an object" % path)
		return
	for key in data.keys():
		var val = data[key]
		if val is Array:
			if not db.has(key):
				db[key] = {}
				order[key] = []
				warnings.append("%s: unknown category '%s' (kept, available to scripts)" % [path, key])
			for entry in val:
				if not (entry is Dictionary) or not entry.has("id"):
					errors.append("%s: entry in '%s' without id" % [path, key])
					continue
				var id := str(entry["id"])
				if entry.get("remove", false):
					db[key].erase(id)
					order[key].erase(id)
					continue
				if db[key].has(id):
					db[key][id] = deep_merge(db[key][id], entry)
				else:
					db[key][id] = entry.duplicate(true)
					order[key].append(id)
				db[key][id]["_source"] = path
				source_of["%s/%s" % [key, id]] = path
		elif val is Dictionary:
			config[key] = deep_merge(config.get(key, {}), val)


static func deep_merge(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate(true)
	for k in b.keys():
		if out.has(k) and out[k] is Dictionary and b[k] is Dictionary:
			out[k] = deep_merge(out[k], b[k])
		else:
			out[k] = b[k] if not (b[k] is Dictionary or b[k] is Array) else b[k].duplicate(true)
	return out


func _validate() -> void:
	for id in db["weapons"].keys():
		var w: Dictionary = db["weapons"][id]
		if w.has("ammo") and not db["items"].has(w["ammo"]):
			errors.append("weapon %s: ammo item '%s' missing" % [id, w["ammo"]])
	for id in db["enemies"].keys():
		var e: Dictionary = db["enemies"][id]
		if not db["behaviors"].has(e.get("behavior", "")):
			errors.append("enemy %s: behavior '%s' missing" % [id, e.get("behavior", "")])
		if e.has("loot_table") and not db["loot_tables"].has(e["loot_table"]):
			errors.append("enemy %s: loot table '%s' missing" % [id, e["loot_table"]])
	for id in db["loot_tables"].keys():
		for en in db["loot_tables"][id].get("entries", []):
			if not has_item_or_weapon(en.get("item", "")):
				errors.append("loot %s: unknown item '%s'" % [id, en.get("item", "")])
	for id in db["buildings"].keys():
		for lvl in db["buildings"][id].get("levels", []):
			for it in lvl.get("cost", {}).keys():
				if not has_item_or_weapon(it):
					errors.append("building %s: cost item '%s' missing" % [id, it])
	for id in db["survivors"].keys():
		for w in db["survivors"][id].get("weapons", []):
			if not db["weapons"].has(w):
				errors.append("survivor %s: weapon '%s' missing" % [id, w])
	for id in db["areas"].keys():
		var a: Dictionary = db["areas"][id]
		for s in a.get("spawns", []):
			if not db["enemies"].has(s.get("enemy", "")):
				errors.append("area %s: spawn enemy '%s' missing" % [id, s.get("enemy", "")])
		for it in a.get("interactables", []):
			if it.get("type") == "container" and not db["loot_tables"].has(it.get("loot_table", "")):
				errors.append("area %s: container %s loot table '%s' missing" % [id, it.get("id", "?"), it.get("loot_table", "")])
			if it.get("type") == "rescue" and not db["survivors"].has(it.get("survivor", "")):
				errors.append("area %s: rescue survivor '%s' missing" % [id, it.get("survivor", "")])
	for id in db["quests"].keys():
		for nxt in db["quests"][id].get("rewards", {}).get("start", []):
			if not db["quests"].has(nxt):
				errors.append("quest %s: starts unknown quest '%s'" % [id, nxt])


# ------------------------------------------------------------------ accessors

func get_entry(category: String, id: String) -> Dictionary:
	return db.get(category, {}).get(id, {})


func list(category: String) -> Array:
	var out := []
	for id in order.get(category, []):
		if db[category].has(id):
			out.append(db[category][id])
	return out


func item(id: String) -> Dictionary:
	if db["items"].has(id):
		return db["items"][id]
	if db["weapons"].has(id):
		var w: Dictionary = db["weapons"][id].duplicate()
		w["category"] = "weapon"
		return w
	return {}


func has_item_or_weapon(id: String) -> bool:
	return db["items"].has(id) or db["weapons"].has(id)


func item_name(id: String) -> String:
	var it := item(id)
	return it.get("name", id.capitalize())


func weapon(id: String) -> Dictionary:
	return db["weapons"].get(id, db["weapons"].get("fists", {}))


func enemy(id: String) -> Dictionary:
	var e: Dictionary = db["enemies"].get(id, {}).duplicate(true)
	if e.is_empty():
		return e
	var b: Dictionary = db["behaviors"].get(e.get("behavior", ""), {})
	e["behavior_params"] = deep_merge(b, e.get("behavior_overrides", {}))
	return e


func season_list() -> Array:
	return list("seasons")


func calendar() -> Dictionary:
	var c: Dictionary = {"start_season": "autumn", "start_day": 1, "start_hour": 8.0, "minutes_per_real_second": 2.0}
	return deep_merge(c, config.get("calendar", {}))


func color(hex, fallback := Color(0.5, 0.5, 0.5)) -> Color:
	if hex is String and hex.begins_with("#"):
		return Color.html(hex)
	return fallback


## Loads a GDScript shipped by a mod (e.g. a custom zombie behavior). Paths
## are relative to the JSON file that referenced them.
func load_mod_script(rel_path: String, from_file: String) -> Script:
	var path := rel_path
	if not rel_path.begins_with("res://") and not rel_path.begins_with("user://") and not rel_path.is_absolute_path():
		path = from_file.get_base_dir().path_join(rel_path)
	if mod_scripts.has(path):
		return mod_scripts[path]
	if not FileAccess.file_exists(path):
		errors.append("script not found: " + path)
		return null
	var s := GDScript.new()
	s.source_code = FileAccess.get_file_as_string(path)
	var err := s.reload()
	if err != OK:
		errors.append("script failed to compile: %s (error %d)" % [path, err])
		return null
	mod_scripts[path] = s
	return s


## Writes the merged view of a category entry to a mod override file so it
## can be edited (used by the in-game content browser).
func write_override(category: String, entry: Dictionary, mod_name := "my_content") -> String:
	var dir := "user://mods".path_join(mod_name)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var path := dir.path_join("%s.json" % category)
	var existing = _read_json(path)
	var doc: Dictionary = existing if existing is Dictionary else {}
	var arr: Array = doc.get(category, [])
	var clean := entry.duplicate(true)
	clean.erase("_source")
	var replaced := false
	for i in arr.size():
		if arr[i] is Dictionary and arr[i].get("id") == clean["id"]:
			arr[i] = clean
			replaced = true
	if not replaced:
		arr.append(clean)
	doc[category] = arr
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(doc, "  "))
		f.close()
	return path


## Copies every base data file into user://mods/_base_copy so they can be
## studied or used as a starting point. The copy is disabled by default
## (mod.json enabled=false) so it does not double-load.
func export_base_copy() -> String:
	var dst_root := "user://mods/_base_copy"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dst_root.path_join("areas")))
	for f in _list_json(BASE_DIR):
		var rel := f.trim_prefix(BASE_DIR + "/")
		var dst := dst_root.path_join(rel)
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dst.get_base_dir()))
		var out := FileAccess.open(dst, FileAccess.WRITE)
		if out:
			out.store_string(FileAccess.get_file_as_string(f))
			out.close()
	var m := FileAccess.open(dst_root.path_join("mod.json"), FileAccess.WRITE)
	if m:
		m.store_string(JSON.stringify({"name": "Base data copy", "enabled": false,
			"note": "Reference copy of the built-in content. Copy entries into your own mod folder to change them."}, "  "))
		m.close()
	return ProjectSettings.globalize_path(dst_root)
