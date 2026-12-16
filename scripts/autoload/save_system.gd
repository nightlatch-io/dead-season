extends Node
## Saves are plain UTF-8 JSON files in user://saves. The same file loads on
## Linux and Windows (user:// is ~/.local/share/godot/app_userdata/Dead Season
## on Linux and %APPDATA%\Godot\app_userdata\Dead Season on Windows).

signal saved(slot: String)

const DIR := "user://saves"
const SLOTS := ["slot1", "slot2", "slot3", "slot4", "slot5"]
## Read from res://version.json (via the Updater) so patches can bump it.
var GAME_VERSION := "0.1.0"

var play_time := 0.0
var pending_load: Dictionary = {}   # filled before the world starts


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	GAME_VERSION = Updater.current_version
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	_wipe_once()


## Some updates start everyone over (the save format or the opening changed).
## Bump SAVE_WIPE to clear every saved game once, on the first launch of that build.
const SAVE_WIPE := 1
var saves_wiped := false   # the update window mentions it


func _wipe_once() -> void:
	var marker := "user://save_wipe.txt"
	var f := FileAccess.open(marker, FileAccess.READ)
	var done := int(f.get_as_text().strip_edges()) if f else 0
	f = null
	if done >= SAVE_WIPE:
		return
	var d := DirAccess.open(DIR)
	if d:
		for fn in d.get_files():
			if fn.ends_with(".json") or fn.ends_with(".png") or fn.ends_with(".bak"):
				d.remove(fn)
				saves_wiped = true
	f = FileAccess.open(marker, FileAccess.WRITE)
	if f:
		f.store_string(str(SAVE_WIPE))


func _process(delta: float) -> void:
	if GameState.active and not get_tree().paused:
		play_time += delta


func slot_path(slot: String) -> String:
	return DIR.path_join(slot + ".json")


func save_game(slot: String, player_state: Dictionary = {}) -> bool:
	if not Net.is_host():
		GameState.notify.emit("Only the host can save in co-op.", "warn")
		return false
	var game := get_tree().get_first_node_in_group("game_world")
	if player_state.is_empty() and game and game.has_method("local_player_state"):
		player_state = game.local_player_state()
	var s := GameState.season()
	var sid: String = GameState.players.get(1, "")
	var data := {
		"meta": {"game_version": GAME_VERSION, "save_version": GameState.SAVE_VERSION, "slot": slot,
			"timestamp": int(Time.get_unix_time_from_system()), "date": Time.get_datetime_string_from_system(false, true),
			"day": GameState.day, "season": s.get("name", ""), "clock": GameState.clock_text(),
			"area": Content.get_entry("areas", GameState.current_area).get("name", GameState.current_area),
			"survivor": Content.get_entry("survivors", sid).get("name", sid), "play_time": play_time,
			"survivors": GameState.living_survivors().size(), "mods": Array(Content.loaded_mods)},
		"world": GameState.to_dict(),
		"player": player_state,
	}
	var tmp := slot_path(slot) + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		GameState.notify.emit("Could not write save file!", "danger")
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(slot_path(slot)))
	saved.emit(slot)
	GameState.notify.emit("Game saved (%s)." % slot_label(slot), "save")
	return true


func autosave(reason := "") -> void:
	if not Settings.get_val("autosave", true) or not Net.is_host() or not GameState.active:
		return
	# rotate two autosaves so a bad moment never eats the only one
	var a := slot_path("autosave")
	if FileAccess.file_exists(a):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(a), ProjectSettings.globalize_path(slot_path("autosave_prev")))
	save_game("autosave")
	if reason != "":
		print("[Save] autosave: ", reason)


func slot_label(slot: String) -> String:
	match slot:
		"autosave": return "Autosave"
		"autosave_prev": return "Previous Autosave"
		"quicksave": return "Quicksave"
	return "Slot " + slot.trim_prefix("slot")


func read_meta(slot: String) -> Dictionary:
	var d := read_save(slot)
	return d.get("meta", {}) if not d.is_empty() else {}


func read_save(slot: String) -> Dictionary:
	var p := slot_path(slot)
	if not FileAccess.file_exists(p):
		return {}
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(p)) != OK or not (j.data is Dictionary):
		return {}
	return j.data


func all_slots() -> Array:
	return ["autosave", "autosave_prev", "quicksave"] + SLOTS


func latest_slot() -> String:
	var best := ""
	var best_t := -1
	for s in all_slots():
		var m := read_meta(s)
		if not m.is_empty() and int(m.get("timestamp", 0)) > best_t:
			best_t = int(m["timestamp"])
			best = s
	return best


func delete_slot(slot: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(slot_path(slot)))


## Loads the world state; the caller then starts the game scene, which reads
## pending_load["player"] to place the player.
func load_game(slot: String) -> bool:
	var d := read_save(slot)
	if d.is_empty():
		return false
	GameState.from_dict(d.get("world", {}))
	play_time = float(d.get("meta", {}).get("play_time", 0.0))
	pending_load = d.get("player", {})
	return true


func open_folder() -> void:
	OS.shell_open(ProjectSettings.globalize_path(DIR))
