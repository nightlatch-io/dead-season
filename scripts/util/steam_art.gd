extends RefCounted
## Puts Dead Season's library artwork (cover, banner, hero, logo, icon) into
## Steam's grid folder for a non-Steam shortcut that points at this game, on
## Linux and Windows. It only ever adds image files to
## userdata/<user>/config/grid; Steam's config files are read, never written.
## Artwork you set yourself is left alone, unless you ask to replace it, and
## then the old files are copied to grid/dead_season_backup first.
##
## Used as load("res://scripts/util/steam_art.gd").new() (no class_name, so
## adding it didn't need a full build).

const ART := "res://assets/steam/"
# our file -> Steam's name for it, after the shortcut's app id
const FILES := {"capsule.png": "p", "wide.png": "", "hero.png": "_hero", "logo.png": "_logo", "icon.png": "_icon"}
const EXTS := [".png", ".jpg", ".jpeg", ".webp"]


## Steam install folders that exist on this machine.
func steam_roots() -> Array:
	var cands: Array = []
	if OS.get_name() == "Windows":
		var out := []
		if OS.execute("reg", ["query", "HKCU\\Software\\Valve\\Steam", "/v", "SteamPath"], out) == 0 and out.size() > 0:
			for line in str(out[0]).split("\n"):
				if "SteamPath" in line:
					cands.append(line.split("REG_SZ")[-1].strip_edges().replace("\\", "/"))
		cands.append_array(["C:/Program Files (x86)/Steam", "C:/Program Files/Steam"])
	else:
		var home := OS.get_environment("HOME")
		cands.append_array([home + "/.steam/steam", home + "/.local/share/Steam",
			home + "/.var/app/com.valvesoftware.Steam/.local/share/Steam"])
	var seen := {}
	var roots: Array = []
	for c in cands:
		if c == "" or not DirAccess.dir_exists_absolute(c + "/userdata"):
			continue
		# ~/.steam/steam is usually a link to ~/.local/share/Steam: count it once
		var key: String = c
		var d := DirAccess.open(c + "/userdata")
		if d:
			key = str(d.get_directories())
		if seen.has(key):
			continue
		seen[key] = true
		roots.append(c)
	return roots


## The app id of the shortcut that launched us, if Steam did (Steam sets
## SteamGameId to appid << 32 | 0x02000000 for non-Steam shortcuts).
func launched_app_id() -> int:
	var gid := OS.get_environment("SteamGameId")
	if gid.is_valid_int() and gid.length() >= 10:
		# the value is an unsigned 64-bit number, too big for int: divide as a
		# float (the low 32 bits are 0x02000000, far from rounding trouble)
		var hi := int(floor(gid.to_float() / 4294967296.0))
		if hi > 0:
			return hi
	return 0


## Non-Steam shortcuts in shortcuts.vdf whose name or target is this game.
func shortcut_app_ids(vdf_path: String) -> Array:
	var ids: Array = []
	var raw := FileAccess.get_file_as_bytes(vdf_path)
	if raw.is_empty():
		return ids
	# lower-case printable view of the binary file, one char per byte
	var chars := PackedStringArray()
	chars.resize(raw.size())
	for i in raw.size():
		var b := raw[i]
		chars[i] = String.chr(b).to_lower() if b >= 32 and b < 127 else "|"
	var text := "".join(chars)
	var marker := "|appid|"
	var starts: Array = []
	var at := text.find(marker)
	while at >= 0:
		starts.append(at)
		at = text.find(marker, at + 1)
	for i in starts.size():
		var s: int = starts[i]
		var e: int = starts[i + 1] if i + 1 < starts.size() else text.length()
		var entry := text.substr(s, e - s)
		if "deadseason" in entry or "dead season" in entry or "dead_season" in entry:
			var p: int = s + marker.length()
			if p + 4 <= raw.size():
				ids.append(raw.decode_u32(p))
	return ids


## Copies the artwork in. Returns a short sentence saying what happened.
func install(replace := false) -> String:
	var roots := steam_roots()
	if roots.is_empty():
		return "Steam isn't installed here (no Steam folder found)."
	var launched := launched_app_id()
	var done := 0
	var kept := 0
	var shortcuts := 0
	for root in roots:
		var ud := DirAccess.open(root + "/userdata")
		if ud == null:
			continue
		for user in ud.get_directories():
			var cfg: String = root + "/userdata/" + user + "/config"
			var ids := shortcut_app_ids(cfg + "/shortcuts.vdf")
			if launched and not ids.has(launched) and FileAccess.file_exists(cfg + "/shortcuts.vdf"):
				ids.append(launched)
			shortcuts += ids.size()
			for id in ids:
				var r := _write(cfg + "/grid", str(id), replace)
				done += r[0]
				kept += r[1]
	if shortcuts == 0:
		return "No Dead Season shortcut in Steam yet. Add the game with 'Add a Non-Steam Game', then try again."
	var msg := "Added %d artwork file%s to Steam." % [done, "" if done == 1 else "s"]
	if kept > 0:
		msg += " Kept %d you'd already set." % kept
	if done > 0:
		msg += " Restart Steam to see it."
	return msg


func _write(grid: String, id: String, replace: bool) -> Array:
	DirAccess.make_dir_recursive_absolute(grid)
	var done := 0
	var kept := 0
	for f in FILES:
		var base: String = grid + "/" + id + FILES[f]
		var existing := ""
		for x in EXTS:
			if FileAccess.file_exists(base + x):
				existing = base + x
		if existing != "":
			if not replace:
				kept += 1
				continue
			DirAccess.make_dir_recursive_absolute(grid + "/dead_season_backup")
			DirAccess.copy_absolute(existing, grid + "/dead_season_backup/" + existing.get_file())
			DirAccess.remove_absolute(existing)
		var bytes := FileAccess.get_file_as_bytes(ART + f)
		if bytes.is_empty():
			continue
		var fa := FileAccess.open(base + ".png", FileAccess.WRITE)
		if fa:
			fa.store_buffer(bytes)
			fa.close()
			done += 1
	return [done, kept]
