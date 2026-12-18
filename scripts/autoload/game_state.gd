extends Node
## The world simulation: clock, seasons, weather, homestead stash, buildings,
## survivor roster, quests and district state. The host (or single player)
## owns it; clients receive snapshots through Net and send requests with
## GameState.req(). Everything here serializes to plain JSON (see to_dict).

signal time_changed(day: int, minute: float)
signal hour_passed(hour: int)
signal dusk_warning
signal nightfall
signal dawn(report: Dictionary)
signal season_changed(season: Dictionary)
signal weather_changed(weather: String)
signal stash_changed
signal roster_changed
signal buildings_changed
signal wall_changed               # a wall section took damage or was repaired
signal quest_updated(quest_id: String, text: String)
signal notify(text: String, kind: String)
signal state_loaded
signal victory

const SAVE_VERSION := 1
const ALLOWED_REQUESTS := ["start_build", "deposit_pack", "take_from_stash", "assign_job", "repair_walls",
	"push_survivor", "mark_container_looted", "destroy_nest", "rescue_survivor", "register_kill",
	"visit_area", "consume_from_stash", "claim_survivor", "craft",
	"give_item", "take_from_survivor", "set_survivor_weapon", "repair_wall_section", "set_gate"]

var active := false               # a game is running
var day := 1
var minute := 480.0               # minute of the day, 0..1440
var weather := "clear"
var weather_hours_left := 6.0
var stash: Dictionary = {}        # item -> count (non-perishable)
var fresh: Array = []             # [{item, count, expires}] perishables
var buildings: Dictionary = {}    # id -> {level, target, progress, hours}
var roster: Dictionary = {}       # survivor id -> state dict
var quests: Dictionary = {}       # quest id -> {state, progress:[...]}
var areas: Dictionary = {}        # area id -> {visited, reclaimed, looted:{}, nests:[], rescued:[]}
var flags: Dictionary = {}
var clock_frozen := false         # the tutorial stops the day while it runs
var stats := {"kills": 0, "nights": 0, "deaths": 0, "items_found": 0}
## The wall is tracked per section (wall_dmg: 0 intact .. 1 broken through).
## wall_hp stays as the total for older code and older saves.
var wall_dmg: Array = []
var wall_hp: float:
	get:
		return _wall_hp_total()
	set(v):
		_set_wall_hp_total(v)
var current_area := "homestead"
var players: Dictionary = {}      # peer id -> survivor id
var last_report: Dictionary = {}
var _last_hour := -1
var _warned_dusk := false
var _was_night := false
var _sync_timer := 0.0
var _dirty := false
var raid_fought := false          # set by the world when a night raid was fought in person
var sleep_defenders := 0          # players asleep at home while the night resolves


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


# =================================================================== setup

func new_game(start_survivor: String) -> void:
	var cal := Content.calendar()
	day = 1
	minute = float(cal["start_hour"]) * 60.0
	stash = {"canned_beans": 6, "bottled_water": 8, "wood": 40, "cloth": 8, "scrap": 6, "firewood": 10, "bandage": 3, "seeds": 2, "pistol_ammo": 12}
	fresh = [{"item": "fresh_produce", "count": 4, "expires": 6}]
	buildings.clear()
	for b in Content.list("buildings"):
		var lvl := int(b.get("start_level", 0))
		buildings[b["id"]] = {"level": lvl, "target": lvl, "progress": 0.0, "hours": 0.0}
	roster.clear()
	for s in Content.list("survivors"):
		if s.get("starting", false):
			_add_survivor(s["id"])
	quests.clear()
	for q in Content.list("quests"):
		if q.get("auto_start", false):
			start_quest(q["id"], true)
	areas.clear()
	flags.clear()
	stats = {"kills": 0, "nights": 0, "deaths": 0, "items_found": 0}
	wall_hp = max_wall_hp()
	flags["next_raid_day"] = FIRST_RAID_DAY
	current_area = "homestead"
	weather = "clear"
	players = {1: start_survivor if roster.has(start_survivor) else roster.keys()[0]}
	_last_hour = int(minute / 60)
	_was_night = is_night()
	_warned_dusk = false
	active = true
	visit_area("homestead")
	_check_unlocks(true)
	state_loaded.emit()


func _add_survivor(id: String) -> void:
	var s := Content.get_entry("survivors", id)
	if s.is_empty():
		return
	var weapons: Array = s.get("weapons", []).duplicate()
	var mags := {}
	for w in weapons:
		mags[w] = int(Content.weapon(w).get("mag", 0))
	roster[id] = {"alive": true, "hp": float(s.get("health", 100)), "hunger": 85.0, "thirst": 85.0, "fatigue": 10.0,
		"warmth": 100.0, "morale": 70.0, "job": "idle", "weapons": weapons, "equipped": 0, "mags": mags,
		"durability": {}, "pack": {}, "xp": {}}
	roster_changed.emit()


# =================================================================== clock

func season_index() -> int:
	var seasons := Content.season_list()
	if seasons.is_empty():
		return 0
	var total := 0
	for s in seasons:
		total += int(s.get("days", 6))
	var d := (day - 1) % total
	for i in seasons.size():
		d -= int(seasons[i].get("days", 6))
		if d < 0:
			return i
	return 0


func season() -> Dictionary:
	var seasons := Content.season_list()
	return seasons[season_index()] if not seasons.is_empty() else {}


func day_of_season() -> int:
	var seasons := Content.season_list()
	var total := 0
	for s in seasons:
		total += int(s.get("days", 6))
	var d := (day - 1) % maxi(total, 1)
	for s in seasons:
		var n := int(s.get("days", 6))
		if d < n:
			return d + 1
		d -= n
	return 1


func days_until_winter() -> int:
	var seasons := Content.season_list()
	var idx := season_index()
	if seasons.is_empty() or seasons[idx].get("id") == "winter":
		return 0
	var days := int(seasons[idx].get("days", 6)) - day_of_season() + 1
	var i := (idx + 1) % seasons.size()
	while seasons[i].get("id") != "winter" and i != idx:
		days += int(seasons[i].get("days", 6))
		i = (i + 1) % seasons.size()
	return days


func hour() -> float:
	return minute / 60.0


func is_night() -> bool:
	var s := season()
	var h := hour()
	return h >= float(s.get("dusk", 19)) or h < float(s.get("dawn", 6))


func daylight() -> float:
	## 0 = deep night, 1 = full day, smooth across dawn/dusk.
	var s := season()
	var h := hour()
	var dawn_h := float(s.get("dawn", 6))
	var dusk_h := float(s.get("dusk", 19))
	if h < dawn_h - 1.0 or h > dusk_h + 1.0:
		return 0.0
	if h < dawn_h + 1.0:
		return smoothstep(dawn_h - 1.0, dawn_h + 1.0, h)
	if h > dusk_h - 1.0:
		return 1.0 - smoothstep(dusk_h - 1.0, dusk_h + 1.0, h)
	return 1.0


func clock_text() -> String:
	var h := int(minute / 60) % 24
	var m := int(minute) % 60
	return "%02d:%02d" % [h, m]


func _process(delta: float) -> void:
	if not active or not Net.is_host():
		return
	if get_tree().paused or clock_frozen:
		return
	advance_minutes(delta * float(Content.calendar()["minutes_per_real_second"]))
	_sync_timer -= delta
	if _sync_timer <= 0.0:
		_sync_timer = 0.5
		Net.broadcast_time(day, minute, weather)
		if _dirty:
			_dirty = false
			Net.broadcast_state(to_dict())


func mark_dirty() -> void:
	_dirty = true


func advance_minutes(m: float) -> void:
	# step in small chunks so hourly events (construction, weather, dusk) all fire
	while m > 20.0:
		_advance(20.0)
		m -= 20.0
	_advance(m)


func _advance(m: float) -> void:
	minute += m
	while minute >= 1440.0:
		minute -= 1440.0
		day += 1
		_on_new_calendar_day()
	var h := int(minute / 60)
	if h != _last_hour:
		_last_hour = h
		_on_hour(h)
	var s := season()
	var night := is_night()
	if not night and hour() > float(s.get("dusk", 19)) - 1.0 and not _warned_dusk:
		_warned_dusk = true
		dusk_warning.emit()
		Net.broadcast_event("dusk_warning", {})
	if night and not _was_night:
		_was_night = true
		nightfall.emit()
		Net.broadcast_event("nightfall", {})
	elif not night and _was_night:
		_was_night = false
		_warned_dusk = false
		stats["nights"] += 1
		var report := run_daily_tick(raid_fought, sleep_defenders)
		raid_fought = false
		dawn.emit(report)
		Net.broadcast_event("dawn", report)
	time_changed.emit(day, minute)


func set_time(new_day: int, new_minute: float) -> void:
	day = new_day
	minute = new_minute
	_last_hour = int(minute / 60)
	_was_night = is_night()
	_warned_dusk = hour() > float(season().get("dusk", 19)) - 1.0
	time_changed.emit(day, minute)
	mark_dirty()


func _on_new_calendar_day() -> void:
	var idx := season_index()
	if day_of_season() == 1:
		season_changed.emit(Content.season_list()[idx])
		Net.broadcast_event("season", {"index": idx})
		notify.emit("%s has come. %s" % [season().get("name", "?"), season().get("desc", "")], "season")


func _on_hour(h: int) -> void:
	hour_passed.emit(h)
	# construction
	for id in buildings.keys():
		var b: Dictionary = buildings[id]
		if b["target"] > b["level"]:
			b["progress"] += build_speed()
			if b["progress"] >= b["hours"]:
				b["level"] = b["target"]
				b["progress"] = 0.0
				var name: String = building_level_def(id, b["level"]).get("name", id)
				notify.emit("Construction complete: %s" % name, "build")
				Net.broadcast_event("build_done", {"id": id})
				if id == "palisade":
					wall_hp = max_wall_hp()
				event("build", {"building": id, "level": b["level"]})
				buildings_changed.emit()
				mark_dirty()
	# weather
	weather_hours_left -= 1.0
	if weather_hours_left <= 0.0:
		_roll_weather()


func _roll_weather() -> void:
	var table: Dictionary = season().get("weather", {"clear": 1})
	var total := 0.0
	for k in table.keys():
		total += float(table[k])
	var r := randf() * total
	var pick := "clear"
	for k in table.keys():
		r -= float(table[k])
		if r <= 0.0:
			pick = k
			break
	weather_hours_left = randf_range(3.0, 9.0)
	if pick != weather:
		weather = pick
		weather_changed.emit(weather)
		mark_dirty()


func set_weather(w: String) -> void:
	weather = w
	weather_hours_left = 6.0
	weather_changed.emit(w)
	mark_dirty()


# =================================================================== buildings

func building_def(id: String) -> Dictionary:
	return Content.get_entry("buildings", id)


func building_level_def(id: String, level: int) -> Dictionary:
	var levels: Array = building_def(id).get("levels", [])
	if level < 0 or level >= levels.size():
		return {}
	return levels[level]


func building_level(id: String) -> int:
	return int(buildings.get(id, {}).get("level", 0))


func bonus(key: String) -> float:
	var total := 0.0
	for id in buildings.keys():
		total += float(building_level_def(id, buildings[id]["level"]).get("bonus", {}).get(key, 0.0))
	return total


func max_wall_hp() -> float:
	return bonus("wall_hp")


func defense_rating() -> float:
	var guards := 0
	for id in roster.keys():
		if roster[id]["alive"] and roster[id]["job"] == "guard":
			guards += 1
	guards = mini(guards, int(bonus("guard_slots")))
	var weapons_bonus := 0.0
	for id in roster.keys():
		if roster[id]["alive"]:
			weapons_bonus += 1.5
	return bonus("defense") + guards * 9.0 + weapons_bonus + (wall_hp / max(1.0, max_wall_hp())) * 6.0 * float(max_wall_hp() > 0)


func beds() -> int:
	return int(bonus("beds"))


func living_survivors() -> Array:
	var out := []
	for id in roster.keys():
		if roster[id]["alive"]:
			out.append(id)
	return out


func build_speed() -> float:
	var speed := 1.0
	for id in roster.keys():
		var r: Dictionary = roster[id]
		if r["alive"] and r["job"] == "build":
			var s := Content.get_entry("survivors", id)
			speed += 0.35 + 0.1 * float(s.get("skills", {}).get("building", 1))
			speed *= float(s.get("trait", {}).get("build_mult", 1.0)) if s.get("trait", {}).has("build_mult") else 1.0
	return speed


func can_afford(cost: Dictionary) -> bool:
	for it in cost.keys():
		if stash_count(it) < int(cost[it]):
			return false
	return true


## Is this building offered at the planning table yet? Buildings open up one
## step at a time ("unlock" in buildings.json: {"building": id, "level": n}
## and/or {"quest": id}, or a list of those that must all hold). One already
## built past its starting level, or going up right now, always stays.
func building_unlocked(id: String) -> bool:
	var def := building_def(id)
	if def.is_empty():
		return false
	var b: Dictionary = buildings.get(id, {})
	if int(b.get("level", 0)) > int(def.get("start_level", 0)) or int(b.get("target", 0)) > int(b.get("level", 0)):
		return true
	return unlock_met(def.get("unlock", {}))


func unlock_met(u: Variant) -> bool:
	if u is Array:
		for x in u:
			if not unlock_met(x):
				return false
		return true
	if not (u is Dictionary) or u.is_empty():
		return true
	if u.has("building") and building_level(str(u["building"])) < int(u.get("level", 1)):
		return false
	if u.has("quest"):
		var qid := str(u["quest"])
		# a quest a mod removed must never lock a building for good
		if not Content.get_entry("quests", qid).is_empty() and str(quests.get(qid, {}).get("state", "")) != "done":
			return false
	return true


## What opens a building up, in plain words: "Build the Timber Wall".
func unlock_text(id: String) -> String:
	var u: Variant = building_def(id).get("unlock", {})
	var parts := []
	for c in (u if u is Array else [u]):
		if not (c is Dictionary):
			continue
		if c.has("building"):
			var bid := str(c["building"])
			var lv := int(c.get("level", 1))
			var nm: String = building_level_def(bid, lv).get("name", building_def(bid).get("name", bid))
			parts.append(("Build the %s" if building_level(bid) < 1 else "Upgrade to the %s") % nm)
		if c.has("quest"):
			parts.append("Finish \"%s\"" % Content.get_entry("quests", str(c["quest"])).get("title", c["quest"]))
	return " and ".join(parts) if not parts.is_empty() else "Coming soon"


## Note buildings that have just opened up and say so on the HUD (silent at
## the start of a game and when loading, so old saves don't flood the screen).
func _check_unlocks(silent := false) -> void:
	var known: Array = flags.get("unlocked_buildings", [])
	var opened := []
	for b in Content.list("buildings"):
		var id: String = b["id"]
		if not known.has(id) and building_unlocked(id):
			known.append(id)
			opened.append(id)
	flags["unlocked_buildings"] = known
	if silent or opened.is_empty():
		return
	for id in opened:
		var nm: String = building_def(id).get("name", id)
		notify.emit("New building: %s. Plan it at the planning table." % nm, "quest")
		Net.broadcast_event("building_unlocked", {"id": id})
	buildings_changed.emit()
	mark_dirty()


func start_build(id: String) -> bool:
	var b: Dictionary = buildings.get(id, {})
	if b.is_empty() or b["target"] > b["level"]:
		return false
	if not building_unlocked(id):
		notify.emit("That can't be built yet.", "warn")
		return false
	var next := int(b["level"]) + 1
	var def := building_level_def(id, next)
	if def.is_empty():
		return false
	var cost: Dictionary = def.get("cost", {})
	if not can_afford(cost):
		notify.emit("Not enough materials.", "warn")
		return false
	for it in cost.keys():
		remove_from_stash(it, int(cost[it]))
	b["target"] = next
	b["hours"] = float(def.get("hours", 1))
	b["progress"] = 0.0
	if b["hours"] <= 0.0:
		b["level"] = next
	notify.emit("Construction started: %s (%d h)" % [def.get("name", id), int(b["hours"])], "build")
	Net.broadcast_event("build_started", {"id": id})
	buildings_changed.emit()
	mark_dirty()
	return true


# =================================================================== wall sections
# The wall is split into sections of about 12 m (the gate is left out). Each
# keeps its own damage, 0 (whole) to 1 (broken through), so the player can see
# which part is hurt and has to walk there to mend it.

const WALL_SECTION_LEN := 12.0
var _wsec: Array = []                       # [[from, to], ...] distances along the wall line
var _wsec_line := PackedVector2Array()
var _wsec_cum := PackedFloat32Array()


func _wall_cfg() -> Dictionary:
	return Content.get_entry("areas", "homestead").get("palisade", {})


## The wall's sections: [from, to] distances along its line, gate left out.
func wall_sections() -> Array:
	if _wsec.is_empty():
		var cfg := _wall_cfg()
		if cfg.is_empty():
			return _wsec
		var line := AreaBuilder.palisade_line(cfg)
		if line.size() < 2:
			return _wsec
		_wsec_line = line
		_wsec_cum = AreaBuilder._line_cum(line)
		var total: float = _wsec_cum[_wsec_cum.size() - 1]
		var gw := float(cfg.get("gate_width", 7))
		var gs := AreaBuilder._line_project(line, _wsec_cum, AreaBuilder.palisade_gate(cfg))
		for r in [[0.0, gs - gw / 2.0], [gs + gw / 2.0, total]]:
			var a: float = maxf(0.0, float(r[0]))
			var b: float = minf(total, float(r[1]))
			if b - a < 1.0:
				continue
			var n := maxi(1, roundi((b - a) / WALL_SECTION_LEN))
			for k in n:
				_wsec.append([lerpf(a, b, float(k) / n), lerpf(a, b, float(k + 1) / n)])
	return _wsec


func wall_section_count() -> int:
	return wall_sections().size()


## Damage per section, kept the same length as the sections.
func _wdmg() -> Array:
	var n := wall_sections().size()
	if wall_dmg.size() != n:
		var old := wall_dmg.duplicate()
		wall_dmg.resize(n)
		for i in n:
			wall_dmg[i] = clampf(float(old[i]), 0.0, 1.0) if i < old.size() and old[i] != null else 0.0
	return wall_dmg


func _wall_hp_total() -> float:
	var m := max_wall_hp()
	var d := _wdmg()
	if m <= 0.0 or d.is_empty():
		return m
	var sum := 0.0
	for f in d:
		sum += float(f)
	return m * (1.0 - sum / d.size())


## Setting the total (older code and older saves) spreads the damage over a
## few sections; 0 knocks a few sections flat, like the old breach did.
func _set_wall_hp_total(v: float) -> void:
	var d := _wdmg()
	for i in d.size():
		d[i] = 0.0
	var m := max_wall_hp()
	var n := d.size()
	if m <= 0.0 or n == 0 or v >= m - 0.5:
		return
	if v <= 0.0:
		var k4 := mini(4, n)
		for k in k4:
			d[int(float(k * n) / k4)] = 1.0
		return
	var missing := (1.0 - v / m) * n          # in whole sections
	var spread := clampi(ceili(missing / 0.8), 1, n)
	for k in spread:
		d[int(float(k * n) / spread)] = minf(0.9, missing / spread)


func wall_section_frac(i: int) -> float:
	var d := _wdmg()
	return float(d[i]) if i >= 0 and i < d.size() else 0.0


func wall_section_broken(i: int) -> bool:
	return max_wall_hp() > 0.0 and wall_section_frac(i) >= 1.0


func wall_damaged_sections() -> Array:
	var out: Array = []
	if max_wall_hp() <= 0.0:
		return out
	for i in wall_section_count():
		if wall_section_frac(i) >= 0.02:
			out.append(i)
	return out


## The section nearest to a ground point (x, z); -1 without a wall line.
func wall_section_at(p: Vector2) -> int:
	var secs := wall_sections()
	if secs.is_empty():
		return -1
	var s := AreaBuilder._line_project(_wsec_line, _wsec_cum, p)
	var best := 0
	var bd := INF
	for i in secs.size():
		var a: float = secs[i][0]
		var b: float = secs[i][1]
		if s >= a and s <= b:
			return i
		var dd := minf(absf(s - a), absf(s - b))
		if dd < bd:
			bd = dd
			best = i
	return best


## [point, direction] on the wall line at share t (0..1) of section i.
func wall_section_point(i: int, t := 0.5) -> Array:
	var secs := wall_sections()
	if i < 0 or i >= secs.size():
		return [Vector2.ZERO, Vector2.RIGHT]
	return AreaBuilder._line_at(_wsec_line, _wsec_cum, lerpf(float(secs[i][0]), float(secs[i][1]), t))


## Unit vector on the ground pointing out of the homestead at section i.
func wall_section_outward(i: int) -> Vector2:
	var at := wall_section_point(i)
	var p: Vector2 = at[0]
	var dir: Vector2 = at[1]
	var out := Vector2(dir.y, -dir.x)
	if (p - AreaBuilder._v2(_wall_cfg().get("center", [0, 0]))).dot(out) < 0.0:
		out = -out
	return out


## For the minimap: each straight piece of each wall section, in homestead
## world (x, z), with its damage (0 = whole, 1 = broken through).
## [] while the wall isn't built.
func wall_segments_damage() -> Array:
	var out: Array = []
	var secs := wall_sections()
	if secs.is_empty() or building_level("palisade") <= 0:
		return out
	var d := _wdmg()
	for i in secs.size():
		var a: float = secs[i][0]
		var b: float = secs[i][1]
		for k in _wsec_line.size() - 1:
			var u := maxf(a, _wsec_cum[k])
			var v := minf(b, _wsec_cum[k + 1])
			if v - u < 0.01:
				continue
			var dir := (_wsec_line[k + 1] - _wsec_line[k]).normalized()
			out.append({"a": _wsec_line[k] + dir * (u - _wsec_cum[k]), "b": _wsec_line[k] + dir * (v - _wsec_cum[k]),
				"frac": float(d[i]), "section": i})
	return out


## Where a section is, in plain words ("the north side").
func wall_section_name(i: int) -> String:
	var p: Vector2 = wall_section_point(i)[0]
	var v := p - AreaBuilder._v2(_wall_cfg().get("center", [0, 0]))
	var names := ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]
	return "the %s side" % names[posmod(roundi(atan2(v.y, v.x) / (PI / 4.0)), 8)]


func _wood_per_section() -> float:
	return 3.0 + float(maxi(1, building_level("palisade")))


## Wood needed to mend section i completely.
func wall_section_wood(i: int) -> int:
	return maxi(0, ceili(wall_section_frac(i) * _wood_per_section() - 0.01))


static func _wall_vis(f: float) -> int:
	if f < 0.02:
		return 0
	if f < 0.4:
		return 1
	if f < 0.75:
		return 2
	if f < 1.0:
		return 3
	return 4


## Damage per section in a few steps: the world rebuilds the wall when it changes.
func wall_visual_key() -> String:
	var parts := PackedStringArray()
	for f in _wdmg():
		parts.append(str(_wall_vis(float(f))))
	return "".join(parts)


## Which sections are broken through: the paths are rebaked when it changes.
func wall_breach_key() -> String:
	var parts := PackedStringArray()
	if max_wall_hp() > 0.0:
		for i in wall_section_count():
			if wall_section_broken(i):
				parts.append(str(i))
	return ",".join(parts)


func _wall_changed(big: bool) -> void:
	wall_changed.emit()
	if big:
		buildings_changed.emit()
	mark_dirty()


## Damage one section. Only a horde stronger than the defenses can break a
## section through (can_breach); otherwise it stops short.
func damage_wall_section(i: int, amount: float, can_breach := false) -> void:
	if max_wall_hp() <= 0.0 or i < 0 or i >= wall_section_count() or amount <= 0.0:
		return
	var d := _wdmg()
	var was := float(d[i])
	var cap := 1.0 if can_breach else maxf(was, 0.9)
	d[i] = clampf(was + amount, 0.0, cap)
	var now := float(d[i])
	if now <= was:
		return
	if now >= 1.0:
		notify.emit("The dead broke through the wall on %s!" % wall_section_name(i), "danger")
		Narrator.say("They broke through the wall!")
		Net.broadcast_event("breach", {})
	elif not flags.get("wall_repair_hint", false):
		# the first time the wall takes damage, say how to fix it
		flags["wall_repair_hint"] = true
		notify.emit("The wall is damaged on %s. Walk up to the damaged part and repair it with wood." % wall_section_name(i), "build")
	_wall_changed(_wall_vis(was) != _wall_vis(now))


## Older callers: wear the wall by this many hit points, spread over a few
## random sections. Never breaks it through.
func damage_walls(amount: float) -> void:
	var m := max_wall_hp()
	var n := wall_section_count()
	if m <= 0.0 or n == 0 or amount <= 0.0:
		return
	var left := amount / m * n
	var order: Array = range(n)
	order.shuffle()
	for i in order:
		if left <= 0.001:
			break
		var add := minf(left, 0.6)
		damage_wall_section(i, add, false)
		left -= add


## Mend section i with wood: first what the player carried (the caller has
## already taken `carried` out of their backpack), then wood from the stash.
## Returns the wood used.
func repair_wall_section(i: int, carried := 0) -> int:
	var need := wall_section_wood(i)
	if need <= 0:
		if carried > 0:
			add_to_stash("wood", carried)
		return 0
	if carried > need:
		add_to_stash("wood", carried - need)
		carried = need
	var from_stash: int = remove_from_stash("wood", need - carried) if need > carried else 0
	var used := carried + from_stash
	if used <= 0:
		notify.emit("No wood. Carry wood in your backpack or keep some in the stash to repair the wall.", "warn")
		return 0
	var d := _wdmg()
	d[i] = 0.0 if used >= need else maxf(0.0, float(d[i]) - used / _wood_per_section())
	var src := "from your backpack" if from_stash == 0 else ("from the stash" if carried == 0 else "from your backpack and the stash")
	if float(d[i]) <= 0.0:
		notify.emit("Wall repaired (%d wood %s)." % [used, src], "build")
	else:
		notify.emit("Wall partly repaired (%d wood %s). Bring more wood to finish." % [used, src], "build")
	_wall_changed(true)
	return used


## Older callers: mend every damaged section from the stash.
func repair_walls() -> bool:
	var did := false
	for i in wall_section_count():
		if wall_section_wood(i) > 0 and stash_count("wood") > 0:
			did = repair_wall_section(i, 0) > 0 or did
	return did


## For the planning table: when the next horde comes.
func horde_status_text() -> String:
	var n := days_until_raid()
	if n == 0:
		return "Tonight! " + raid_reason()
	if n == 1:
		return "Tomorrow night. " + raid_reason()
	return "In %d days. The homestead is safe until then." % n


## For the planning table: which parts of the wall are damaged, in plain words.
func wall_damage_text() -> String:
	if building_level("palisade") <= 0:
		return "The wall isn't built yet."
	var by_name := {}
	var order: Array = []
	for i in wall_damaged_sections():
		var nm := wall_section_name(i)
		if not by_name.has(nm):
			by_name[nm] = [0.0, 0]
			order.append(nm)
		by_name[nm][0] = maxf(float(by_name[nm][0]), wall_section_frac(i))
		by_name[nm][1] = int(by_name[nm][1]) + wall_section_wood(i)
	if order.is_empty():
		return "The wall is whole."
	var parts := PackedStringArray()
	for nm in order:
		var f: float = by_name[nm][0]
		var how := "broken through" if f >= 1.0 else ("badly damaged" if f >= 0.5 else "damaged")
		parts.append("%s: %s, %d wood" % [str(nm), how, int(by_name[nm][1])])
	return "Damaged wall on " + "; ".join(parts) + "."


## The gate opens and shuts by itself (shut at night); a player can override
## it by hand until the next dusk or dawn.
func set_gate(open: bool) -> void:
	flags["gate_manual"] = 1 if open else 0
	mark_dirty()


# =================================================================== stash

func stash_count(item: String) -> int:
	var n := int(stash.get(item, 0))
	for b in fresh:
		if b["item"] == item:
			n += int(b["count"])
	return n


func stash_total_by_tag(tag: String) -> int:
	var n := 0
	for it in stash.keys():
		if tag in Content.item(it).get("tags", []):
			n += int(stash[it])
	for b in fresh:
		if tag in Content.item(b["item"]).get("tags", []):
			n += int(b["count"])
	return n


func stash_total_by_category(cat: String) -> int:
	var n := 0
	for it in all_stash_items():
		if Content.item(it).get("category", "") == cat:
			n += stash_count(it)
	return n


func all_stash_items() -> Array:
	var keys := stash.keys()
	for b in fresh:
		if not keys.has(b["item"]):
			keys.append(b["item"])
	keys.sort()
	return keys


func add_to_stash(item: String, count: int) -> void:
	if count <= 0:
		return
	var def := Content.item(item)
	if def.has("spoil_days"):
		fresh.append({"item": item, "count": count, "expires": day + int(def["spoil_days"])})
	else:
		stash[item] = int(stash.get(item, 0)) + count
	stash_changed.emit()
	mark_dirty()
	_check_stash_quests()


func remove_from_stash(item: String, count: int) -> int:
	var removed := 0
	# perishables: oldest first
	fresh.sort_custom(func(a, b): return a["expires"] < b["expires"])
	for b in fresh:
		if removed >= count:
			break
		if b["item"] == item:
			var take := mini(int(b["count"]), count - removed)
			b["count"] -= take
			removed += take
	fresh = fresh.filter(func(b): return b["count"] > 0)
	if removed < count and stash.has(item):
		var take := mini(int(stash[item]), count - removed)
		stash[item] -= take
		removed += take
		if stash[item] <= 0:
			stash.erase(item)
	stash_changed.emit()
	mark_dirty()
	return removed


## Put these items into the stash. The caller has already taken them out of
## the survivor's pack (the owner of a survivor is the authority on its
## pack), so only the given items move and the rest of the pack is untouched.
func deposit_pack(survivor_id: String, pack: Dictionary) -> void:
	var n := 0
	for it in pack.keys():
		if int(pack[it]) <= 0:
			continue
		add_to_stash(it, int(pack[it]))
		n += int(pack[it])
	if n > 1 or pack.size() > 1:
		notify.emit("Stored %d items in the homestead stash." % n, "loot")
	roster_changed.emit()


func take_from_stash(survivor_id: String, item: String, count: int) -> void:
	if not roster.has(survivor_id):
		return
	var got := remove_from_stash(item, count)
	if got <= 0:
		return
	var def := Content.item(item)
	var pack: Dictionary = roster[survivor_id]["pack"]
	if def.get("category") == "weapon":
		# into a free weapon slot if there is one (and they don't carry it
		# already); any others ride in the pack as items, like when looting
		var ws: Array = roster[survivor_id]["weapons"]
		var left := got
		if ws.size() < 3 and not ws.has(item):
			ws.append(item)
			roster[survivor_id]["mags"][item] = 0
			left -= 1
		if left > 0:
			pack[item] = int(pack.get(item, 0)) + left
	else:
		pack[item] = int(pack.get(item, 0)) + got
		if def.has("capacity"):
			equip_best_backpack(survivor_id)
	roster_changed.emit()
	mark_dirty()
	Net.send_survivor_to_owner(survivor_id)


func consume_from_stash(survivor_id: String, item: String) -> void:
	if remove_from_stash(item, 1) <= 0:
		return
	apply_consumable(survivor_id, item)
	Net.send_survivor_to_owner(survivor_id)


func apply_consumable(survivor_id: String, item: String) -> void:
	var r: Dictionary = roster.get(survivor_id, {})
	if r.is_empty():
		return
	var d := Content.item(item)
	r["hunger"] = clampf(r["hunger"] + float(d.get("hunger", 0)), 0, 100)
	r["thirst"] = clampf(r["thirst"] + float(d.get("thirst", 0)), 0, 100)
	r["fatigue"] = clampf(r["fatigue"] + float(d.get("fatigue", 0)), 0, 100)
	r["warmth"] = clampf(r["warmth"] + float(d.get("warmth", 0)), 0, 100)
	var max_hp := float(Content.get_entry("survivors", survivor_id).get("health", 100))
	r["hp"] = clampf(r["hp"] + float(d.get("health", 0)), 1, max_hp)
	roster_changed.emit()


# =================================================================== giving to other survivors

## The weapon a survivor fights with. Someone a person plays uses the one they
## picked; a companion uses the one picked for them in their gear, else the
## one they're best with.
func held_weapon(sid: String) -> String:
	var r: Dictionary = roster.get(sid, {})
	var ws: Array = r.get("weapons", [])
	if ws.is_empty():
		return "fists"
	if r.get("gear_set", false) or survivor_controlled_by(sid) != 0:
		return ws[clampi(int(r.get("equipped", 0)), 0, ws.size() - 1)]
	var aff: Dictionary = Content.get_entry("survivors", sid).get("affinity", {})
	var best: String = ws[0]
	var best_a := -1.0
	for w in ws:
		var a := float(aff.get(Content.weapon(w).get("class", ""), 1.0))
		if a > best_a:
			best_a = a
			best = w
	return best


## Roughly how much harm a companion does per second with this weapon (the
## same sums follower.gd fights with); ranged weapons count a bit extra.
func weapon_score(sid: String, wid: String) -> float:
	var w := Content.weapon(wid)
	var sd := Content.get_entry("survivors", sid)
	var aff := float(sd.get("affinity", {}).get(w.get("class", ""), 1.0))
	if w.has("ammo"):
		var pellets := maxf(1.0, float(w.get("pellets", 1)) * 0.6)
		return float(w.get("damage", 30)) * pellets * aff * 0.8 * float(w.get("rate", 1.0)) / 1.6 * 1.25
	var skill := 1.0 + 0.08 * float(sd.get("skills", {}).get("melee", 2))
	return float(w.get("damage", 10)) * aff * skill * float(w.get("rate", 1.4)) / 1.1


## Hand something to another survivor. The giver has already taken it out of
## their own pack (each player is in charge of their own pack). Food, water
## and medicine are used on them right away; a weapon goes into a free slot
## and a companion fights with it if it's better than what they hold;
## anything else goes into their pack.
func give_item(sid: String, item: String, count := 1) -> void:
	var r: Dictionary = roster.get(sid, {})
	if r.is_empty() or not r.get("alive", false) or count <= 0 or not Content.has_item_or_weapon(item):
		return
	var cat: String = Content.item(item).get("category", "")
	if cat in ["food", "drink", "medical"]:
		for i in count:
			apply_consumable(sid, item)
	elif cat == "weapon":
		for i in count:
			_hand_weapon(sid, item)
	else:
		var pack: Dictionary = r["pack"]
		pack[item] = int(pack.get(item, 0)) + count
		if Content.item(item).has("capacity"):
			equip_best_backpack(sid)   # a roomier backpack goes straight on
	roster_changed.emit()
	mark_dirty()
	if Net.is_host():
		Net.send_survivor_to_owner(sid)


func _hand_weapon(sid: String, wid: String) -> void:
	var r: Dictionary = roster[sid]
	var ws: Array = r["weapons"]
	var pack: Dictionary = r["pack"]
	if not r.has("mags"):
		r["mags"] = {}
	var mags: Dictionary = r["mags"]
	if ws.has(wid):
		pack[wid] = int(pack.get(wid, 0)) + 1
		return
	var played := survivor_controlled_by(sid) != 0
	var held := held_weapon(sid)
	var better := ws.is_empty() or weapon_score(sid, wid) > weapon_score(sid, held)
	if ws.size() >= 3:
		if played or not better:
			pack[wid] = int(pack.get(wid, 0)) + 1
			return
		# hands full: the weakest one goes into their pack to make room
		var worst := 0
		for i in ws.size():
			if weapon_score(sid, ws[i]) < weapon_score(sid, ws[worst]):
				worst = i
		var old: String = ws[worst]
		pack[old] = int(pack.get(old, 0)) + 1
		mags.erase(old)
		ws[worst] = wid
	else:
		ws.append(wid)
	mags[wid] = 0
	if played:
		return   # a player picks their own weapon
	r["equipped"] = maxi(0, ws.find(wid if better else held))
	r["gear_set"] = true


## Take something back from a companion (the taker has already put it in
## their own pack). from_slot: a weapon they carry ready, not one in the pack.
## Only companions: someone a person plays looks after their own things.
func take_from_survivor(sid: String, item: String, count := 1, from_slot := false) -> void:
	var r: Dictionary = roster.get(sid, {})
	if r.is_empty() or count <= 0 or survivor_controlled_by(sid) != 0:
		return
	var pack: Dictionary = r["pack"]
	var ws: Array = r["weapons"]
	if from_slot and ws.has(item):
		var held := held_weapon(sid)
		ws.erase(item)
		r.get("mags", {}).erase(item)
		if ws.is_empty() or held == item:
			r["gear_set"] = false
			r["equipped"] = 0
		else:
			r["equipped"] = maxi(0, ws.find(held))
	elif not from_slot and int(pack.get(item, 0)) > 0:
		pack[item] = int(pack[item]) - count
		if int(pack[item]) <= 0:
			pack.erase(item)
	else:
		return
	roster_changed.emit()
	mark_dirty()


## Pick which of their weapons a companion fights with.
func set_survivor_weapon(sid: String, wid: String) -> void:
	var r: Dictionary = roster.get(sid, {})
	if r.is_empty() or survivor_controlled_by(sid) != 0:
		return
	var i: int = r.get("weapons", []).find(wid)
	if i < 0:
		return
	r["equipped"] = i
	r["gear_set"] = true
	roster_changed.emit()
	mark_dirty()


## Workshop crafting. sid: who is at the bench; a backpack they make that
## beats the one they wear goes straight onto their back (else to the stash).
func craft(recipe: String, sid := "") -> void:
	var r: Array = []
	for x in recipes():
		if x[0] == recipe:
			r = x
			break
	if r.is_empty() or bonus("craft_tier") < float(r[3]):
		notify.emit("The workshop can't make that yet.", "warn")
		return
	var needs: Dictionary = r[1]
	if not can_afford(needs):
		notify.emit("Not enough materials.", "warn")
		return
	for it in needs.keys():
		remove_from_stash(it, int(needs[it]))
	var gives := int(r[2])
	var cap := float(Content.item(recipe).get("capacity", 0))
	if cap > 0.0 and roster.has(sid) and cap > backpack_capacity(sid):
		var pack: Dictionary = roster[sid]["pack"]
		pack[recipe] = int(pack.get(recipe, 0)) + 1
		equip_best_backpack(sid)
		if gives > 1:
			add_to_stash(recipe, gives - 1)
		var who: String = str(Content.get_entry("survivors", sid).get("name", sid)).split(" ")[0]
		notify.emit("Crafted a %s. %s is wearing it and can carry %s now." % [Content.item_name(recipe), who,
			weight_text(carry_capacity(sid))], "build")
		Net.send_survivor_to_owner(sid)
		mark_dirty()
		return
	add_to_stash(recipe, gives)
	notify.emit("Crafted %d x %s" % [gives, Content.item_name(recipe)], "build")


## [item, needs, gives, workshop tier] for everything the workshop makes: the
## basics below, then every item in items.json with a "recipe"
## ({"needs": {...}, "gives": n, "tier": n}).
func recipes() -> Array:
	var out: Array = [["bandage", {"cloth": 2}, 2, 0], ["pistol_ammo", {"scrap": 2, "parts": 1}, 8, 1],
		["shells", {"scrap": 2, "parts": 1}, 4, 1], ["bolts", {"wood": 1, "scrap": 1}, 6, 1],
		["rifle_ammo", {"scrap": 3, "parts": 2}, 5, 2]]
	for d in Content.list("items"):
		var rc: Dictionary = d.get("recipe", {})
		if not rc.is_empty():
			out.append([str(d["id"]), rc.get("needs", {}), int(rc.get("gives", 1)), int(rc.get("tier", 0))])
	return out


# =================================================================== backpacks

## The backpack a survivor wears ("" for just the old bag they started with).
func backpack_of(sid: String) -> String:
	var b := str(roster.get(sid, {}).get("backpack", ""))
	return b if b != "" and Content.item(b).has("capacity") else ""


## How much a survivor can carry (kg): their own strength and knack for
## packing, plus the backpack they wear.
func carry_capacity(sid: String) -> float:
	var skill := float(Content.get_entry("survivors", sid).get("skills", {}).get("scavenging", 2))
	return 22.0 + 3.0 * skill + backpack_capacity(sid)


## A weight in the player's units, e.g. "75 lb".
static func weight_text(kg: float) -> String:
	return "%d kg" % int(round(kg)) if UIKit.metric() else "%d lb" % int(round(kg * 2.20462))


## Extra carry weight (kg) the survivor's backpack gives.
func backpack_capacity(sid: String) -> float:
	var b := backpack_of(sid)
	return float(Content.item(b).get("capacity", 0)) if b != "" else 0.0


## Put on the roomiest backpack the survivor has in their pack, if it beats
## the one they wear. True if they changed packs.
func equip_best_backpack(sid: String) -> bool:
	var r: Dictionary = roster.get(sid, {})
	if r.is_empty():
		return false
	var pack: Dictionary = r.get("pack", {})
	var best := ""
	var best_cap := backpack_capacity(sid)
	for it in pack.keys():
		var c := float(Content.item(it).get("capacity", 0))
		if int(pack[it]) > 0 and c > best_cap:
			best = it
			best_cap = c
	return best != "" and wear_backpack(sid, best)


## Wear this backpack from the survivor's pack; the one they wore goes into
## their pack in its place.
func wear_backpack(sid: String, item: String) -> bool:
	var r: Dictionary = roster.get(sid, {})
	if r.is_empty() or not Content.item(item).has("capacity"):
		return false
	var pack: Dictionary = r.get("pack", {})
	if int(pack.get(item, 0)) <= 0:
		return false
	pack[item] = int(pack[item]) - 1
	if int(pack[item]) <= 0:
		pack.erase(item)
	var old := backpack_of(sid)
	if old != "":
		pack[old] = int(pack.get(old, 0)) + 1
	r["backpack"] = item
	roster_changed.emit()
	mark_dirty()
	return true


# =================================================================== roster

const MAX_EXPEDITION := 2


## How many living survivors are set to come on the road (leaving one out).
func expedition_count(except_sid := "") -> int:
	var n := 0
	for id in roster.keys():
		if id != except_sid and roster[id]["alive"] and roster[id].get("job", "") == "expedition":
			n += 1
	return n


func assign_job(survivor_id: String, job: String) -> void:
	if not roster.has(survivor_id) or not roster[survivor_id]["alive"]:
		return
	if job == "expedition" and roster[survivor_id].get("job", "") != "expedition" and expedition_count(survivor_id) >= MAX_EXPEDITION:
		notify.emit("Only %d can come with you." % MAX_EXPEDITION, "warn")
		roster_changed.emit()   # a guest who showed it early gets corrected
		return
	roster[survivor_id]["job"] = job
	roster_changed.emit()
	mark_dirty()


func survivor_controlled_by(sid: String) -> int:
	for peer in players.keys():
		if players[peer] == sid:
			return int(peer)
	return 0


func claim_survivor(peer_id: int, sid: String) -> void:
	if not roster.has(sid) or not roster[sid]["alive"]:
		return
	var other := survivor_controlled_by(sid)
	if other != 0 and other != peer_id:
		return
	players[peer_id] = sid
	if roster[sid]["job"] == "expedition":
		roster[sid]["job"] = "idle"
	roster_changed.emit()
	mark_dirty()


func push_survivor(sid: String, state: Dictionary) -> void:
	if roster.has(sid):
		for k in state.keys():
			roster[sid][k] = state[k]
		mark_dirty()


func survivor_died(sid: String) -> void:
	if not roster.has(sid):
		return
	roster[sid]["alive"] = false
	roster[sid]["job"] = "dead"
	stats["deaths"] += 1
	notify.emit("%s has fallen." % Content.get_entry("survivors", sid).get("name", sid), "danger")
	Narrator.say_tpl("%s has fallen.", Content.get_entry("survivors", sid).get("name", sid), "survivors")
	roster_changed.emit()
	mark_dirty()


func rescue_survivor(sid: String, area_id: String) -> void:
	if roster.has(sid):
		return
	_add_survivor(sid)
	# a rescued survivor sticks with you for the rest of the run if there's
	# room in the party; if not, they make their own way home
	var joins := followers_for(1).size() < MAX_EXPEDITION and area_id != "homestead"
	roster[sid]["job"] = "expedition" if joins else "idle"
	area_state(area_id)["rescued"].append(sid)
	var name: String = Content.get_entry("survivors", sid).get("name", sid)
	Narrator.say_tpl("%s joins the homestead.", name, "survivors")
	if joins:
		notify.emit("%s joins your party and follows you." % name, "rescue")
	else:
		notify.emit("Your party is full (%d with you). %s heads home to the homestead." % [MAX_EXPEDITION, name], "rescue")
	if living_survivors().size() > beds():
		notify.emit("Not enough beds at the homestead. Morale will suffer.", "warn")
		Narrator.say("There aren't enough beds. Morale will suffer.")
	var gw: Node = get_tree().get_first_node_in_group("game_world") if is_inside_tree() else null
	if gw and gw.has_method("on_survivor_rescued"):
		gw.on_survivor_rescued(sid, joins)
	roster_changed.emit()
	event("recruit", {"survivor": sid})
	mark_dirty()


func followers_for(peer_id: int) -> Array:
	## Survivors set to "expedition" follow the host; up to 2.
	if peer_id != 1:
		return []
	var out := []
	for id in roster.keys():
		var r: Dictionary = roster[id]
		if r["alive"] and r["job"] == "expedition" and survivor_controlled_by(id) == 0:
			out.append(id)
	return out.slice(0, 2)


# =================================================================== areas

func area_state(id: String) -> Dictionary:
	if not areas.has(id):
		areas[id] = {"visited": false, "reclaimed": false, "looted": {}, "nests": [], "rescued": []}
	return areas[id]


func visit_area(id: String) -> void:
	current_area = id
	var st := area_state(id)
	if not st["visited"]:
		st["visited"] = true
		flags[id + "_visited"] = true
		event("visit", {"area": id})
	mark_dirty()


func is_container_looted(area_id: String, cid: String, respawn_days: int) -> bool:
	var looted: Dictionary = area_state(area_id)["looted"]
	if not looted.has(cid):
		return false
	if respawn_days <= 0:
		return true
	return day - int(looted[cid]) < respawn_days


func mark_container_looted(area_id: String, cid: String) -> void:
	area_state(area_id)["looted"][cid] = day
	mark_dirty()


func destroy_nest(area_id: String, nest_id: String) -> void:
	var st := area_state(area_id)
	if nest_id in st["nests"]:
		return
	st["nests"].append(nest_id)
	notify.emit("The nest burns.", "rescue")
	var area := Content.get_entry("areas", area_id)
	var total := 0
	for it in area.get("interactables", []):
		if it.get("type") == "nest":
			total += 1
	if st["nests"].size() >= total and not st["reclaimed"]:
		st["reclaimed"] = true
		notify.emit("%s has been reclaimed! It will now supply the homestead each dawn." % area.get("name", area_id), "victory")
		Narrator.say_tpl("%s has been reclaimed.", area.get("name", area_id), "areas")
		Net.broadcast_event("reclaimed", {"area": area_id})
		event("reclaim", {"area": area_id})
	mark_dirty()


## Nests only appear once the story has introduced them for that district:
## its reclaim task has been given (or done), or it's already reclaimed.
## Until then a district has no nest to stumble on.
func nests_active(area_id: String) -> bool:
	if area_state(area_id)["reclaimed"]:
		return true
	for q in Content.list("quests"):
		if not quests.has(q["id"]):
			continue
		for o in q.get("objectives", []):
			if o.get("type") == "reclaim" and o.get("area") == area_id:
				return true
	return false


func districts() -> Array:
	return Content.list("areas").filter(func(a): return a.get("kind") == "district")


func district_unlocked(a: Dictionary) -> bool:
	var req: String = a.get("requires", "")
	return req == "" or flags.get(req, false)


func reclaimed_count() -> Vector2i:
	var ds := districts()
	var n := 0
	for a in ds:
		if area_state(a["id"])["reclaimed"]:
			n += 1
	return Vector2i(n, ds.size())


# =================================================================== daily tick

func run_daily_tick(raid_resolved := false, defenders_present := 0) -> Dictionary:
	var s := season()
	var lines: Array[String] = []
	var home := []
	for id in living_survivors():
		home.append(id)
	var people := home.size()

	# --- the night: quiet, unless it was an announced horde night
	if next_raid_day() <= day - 1:
		if not raid_resolved:
			lines.append_array(resolve_raid_offscreen(defenders_present))
		flags["raids_done"] = int(flags.get("raids_done", 0)) + 1
		_schedule_next_raid()
	elif building_level("palisade") > 0:
		lines.append("A quiet night. The wall kept the dead away.")
	else:
		lines.append("A quiet night. No dead came near the farm.")
	var horde_in := next_raid_day() - day
	if horde_in == 0:
		lines.append("A horde is coming tonight! %s Repair the wall and post guards." % raid_reason())
	elif horde_in == 1:
		lines.append("Scouts saw a horde gathering. It will reach us tomorrow night. %s" % raid_reason())
	var wall_warn := wall_warning_text()
	if wall_warn != "":
		lines.append(wall_warn)

	# --- production
	var water := int(bonus("water_per_day"))
	if water > 0:
		add_to_stash("well_water", water)
		lines.append("Well: +%d water" % water)
	var garden := bonus("food_per_day")
	if garden > 0:
		var mult := float(s.get("garden_mult", 1.0))
		if mult <= 0.0:
			mult = bonus("winter_growing")
		for id in roster.keys():
			var r: Dictionary = roster[id]
			if r["alive"] and r["job"] == "farm":
				var sv := Content.get_entry("survivors", id)
				mult *= 1.0 + 0.1 * float(sv.get("skills", {}).get("farming", 1))
				mult *= float(sv.get("trait", {}).get("garden_mult", 1.0))
		var food := int(round(garden * mult))
		if food > 0:
			add_to_stash("fresh_produce", food)
			lines.append("Garden: +%d fresh produce" % food)
		else:
			lines.append("Garden: nothing grows in %s" % s.get("name", "this season").to_lower())
	var fw := int(bonus("firewood_per_day"))
	var choppers := _count_job("idle") + _count_job("build")
	fw += int(choppers * 0.5)
	if fw > 0:
		add_to_stash("firewood", fw)
		lines.append("Woodshed: +%d firewood" % fw)
	var wood := int(bonus("wood_per_day"))
	if wood > 0:
		add_to_stash("wood", wood)
	# --- timber crews fell trees out past the fields
	var fellers := _count_job("timber")
	if fellers > 0:
		add_to_stash("wood", 2 * fellers)
		add_to_stash("firewood", fellers)
		lines.append("Timber crew: +%d wood, +%d firewood" % [2 * fellers, fellers])
	# --- scavengers work the explored districts on their own
	lines.append_array(_scavenge_runs())
	var parts := int(bonus("parts_per_day"))
	for id in roster.keys():
		if roster[id]["alive"]:
			parts += int(Content.get_entry("survivors", id).get("trait", {}).get("parts_per_day", 0)) if bonus("craft_tier") > 0 else 0
	if parts > 0:
		add_to_stash("parts", parts)
		lines.append("Workshop: +%d parts" % parts)
	var ammo := int(bonus("ammo_per_day"))
	if ammo > 0:
		add_to_stash("pistol_ammo", ammo)

	# --- smokehouse preserves perishables
	var preserve := int(bonus("preserve_per_day"))
	if preserve > 0:
		var converted := 0
		for src in ["raw_meat", "fresh_produce"]:
			while converted < preserve and stash_count(src) > 0:
				remove_from_stash(src, 1)
				add_to_stash("jerky" if src == "raw_meat" else "preserved_jar", 1)
				converted += 1
		if converted > 0:
			lines.append("Smokehouse: preserved %d food" % converted)

	# --- reclaimed districts send supplies
	for a in districts():
		if area_state(a["id"])["reclaimed"]:
			for it in a.get("yields", {}).keys():
				add_to_stash(it, int(a["yields"][it]))
			lines.append("%s sends supplies" % a.get("name", a["id"]))

	# --- consumption: everyone eats, drinks and needs heat
	var food_needed := int(ceil(people * float(s.get("hunger_mult", 1.0))))
	var water_needed := int(ceil(people * float(s.get("thirst_mult", 1.0))))
	var firewood_needed := int(ceil(people * float(s.get("firewood_per_survivor", 0.5)) / maxf(1.0, bonus("warmth") * 0.5)))
	var ate := _consume_food(food_needed)
	var drank := _consume_category("drink", water_needed)
	var burned := remove_from_stash("firewood", firewood_needed)
	lines.append("Consumed: %d food, %d water, %d firewood" % [ate, drank, burned])
	var morale_delta := 0.0
	if ate < food_needed:
		lines.append("HUNGER: %d went without food!" % (food_needed - ate))
		morale_delta -= 8.0 * (food_needed - ate)
	if drank < water_needed:
		lines.append("THIRST: %d went without water!" % (water_needed - drank))
		morale_delta -= 10.0 * (water_needed - drank)
	if burned < firewood_needed:
		lines.append("COLD: the hearth went dark. Survivors are freezing.")
		morale_delta -= 6.0 * (firewood_needed - burned)
	if people > beds():
		morale_delta -= 4.0 * (people - beds())
		lines.append("Crowded: %d without a bed" % (people - beds()))
	morale_delta += bonus("morale") * 0.3
	var heal := bonus("heal_per_day")
	for id in home:
		var r: Dictionary = roster[id]
		var sv := Content.get_entry("survivors", id)
		var max_hp := float(sv.get("health", 100))
		var h := heal * float(sv.get("trait", {}).get("heal_mult", 1.0))
		for other in home:
			h *= float(Content.get_entry("survivors", other).get("trait", {}).get("heal_mult", 1.0)) if other != id else 1.0
		r["hp"] = min(max_hp, r["hp"] + h)
		r["morale"] = clampf(r["morale"] + morale_delta, 0, 100)
		if ate < food_needed:
			r["hp"] = max(1.0, r["hp"] - 12.0)
		if burned < firewood_needed and float(s.get("cold_per_hour", 0)) > 5:
			r["hp"] = max(1.0, r["hp"] - 10.0)
		if survivor_controlled_by(id) == 0:
			r["hunger"] = 80.0
			r["thirst"] = 80.0
			r["fatigue"] = 10.0
			r["warmth"] = 100.0

	# --- spoilage
	var spoiled := 0
	for b in fresh:
		if int(b["expires"]) <= day:
			spoiled += int(b["count"])
			b["count"] = 0
	fresh = fresh.filter(func(b): return b["count"] > 0)
	if spoiled > 0:
		lines.append("Spoiled: %d fresh food rotted" % spoiled)

	# --- winter warning
	var dw := days_until_winter()
	if dw > 0 and dw <= 4:
		lines.append("Winter in %d days. Preserved food: %d, firewood: %d" % [dw, stash_total_by_tag("preserved"), stash_count("firewood")])

	_check_stash_quests()
	event("dawn", {"day": day})
	var report := {"day": day, "season": s.get("name", ""), "lines": lines}
	last_report = report
	roster_changed.emit()
	stash_changed.emit()
	mark_dirty()
	return report


## Survivors on the "scavenge" job spend the day in a district you've
## explored and come back with what they found; sometimes hurt, rarely not
## at all when the district is dangerous.
func _scavenge_runs() -> Array[String]:
	var out: Array[String] = []
	var places: Array = []
	for a in districts():
		if area_state(a["id"])["visited"]:
			places.append(a)
	for id in roster.keys():
		var r: Dictionary = roster[id]
		if not r["alive"] or r["job"] != "scavenge":
			continue
		var nm: String = str(Content.get_entry("survivors", id).get("name", id)).split(" ")[0]
		if places.is_empty():
			out.append("%s found no explored district to scavenge (explore one first)" % nm)
			continue
		var a: Dictionary = places[randi() % places.size()]
		var danger := float(a.get("danger", 1.0))
		var got: Array[String] = []
		for it in a.get("yields", {"scrap": 1}).keys():
			var n := int(a["yields"][it]) + (1 if randf() < 0.5 else 0)
			if n > 0:
				add_to_stash(it, n)
				got.append("%d %s" % [n, Content.item_name(it)])
		if randf() < 0.5:
			add_to_stash("canned_beans", 1)
			got.append("1 %s" % Content.item_name("canned_beans"))
		var line := "%s scavenged %s: %s" % [nm, a.get("name", a["id"]), ", ".join(got)]
		if randf() < 0.12 * danger:
			var sd := Content.get_entry("survivors", id)
			r["hp"] = maxf(float(sd.get("health", 100)) * 0.3, float(r.get("hp", 100)) - 25.0)
			line += " (came back hurt)"
		out.append(line)
	return out


func _count_job(job: String) -> int:
	var n := 0
	for id in roster.keys():
		if roster[id]["alive"] and roster[id]["job"] == job and survivor_controlled_by(id) == 0:
			n += 1
	return n


func _consume_food(n: int) -> int:
	var eaten := 0
	# eat what will spoil first, then preserved stores
	fresh.sort_custom(func(a, b): return a["expires"] < b["expires"])
	for b in fresh:
		while eaten < n and b["count"] > 0 and Content.item(b["item"]).get("category") == "food":
			b["count"] -= 1
			eaten += 1
	fresh = fresh.filter(func(b): return b["count"] > 0)
	if eaten < n:
		eaten += _consume_category("food", n - eaten)
	return eaten


func _consume_category(cat: String, n: int) -> int:
	var got := 0
	for it in all_stash_items():
		if got >= n:
			break
		if Content.item(it).get("category") == cat:
			got += remove_from_stash(it, n - got)
	return got


# =================================================================== hordes
# The homestead is a safe place: on an ordinary night the dead stay away.
# Hordes are rare events, announced the morning before and the morning of,
# with a reason. Only a horde stronger than the defenses can break the wall.

const FIRST_RAID_DAY := 5
const RAID_REASONS := [
	"Gunfire in Wrenfield stirred up a big horde, and it's drifting our way.",
	"The smoke from our chimney drew a horde out of the woods.",
	"A herd of the dead is coming down the valley road.",
	"A horde is following the river south, and we're in its path.",
	"Something drove the dead out of the hills. They're heading for the farm."]


## The night we are in (or just came out of): evening of day N and the
## following early morning both count as night N.
func raid_night() -> int:
	return day if hour() >= 12.0 else maxi(1, day - 1)


## The day whose night brings the next horde.
func next_raid_day() -> int:
	if not flags.has("next_raid_day"):
		flags["next_raid_day"] = maxi(FIRST_RAID_DAY, day + 3)   # older saves: a few days' warning
	return int(flags["next_raid_day"])


## The night the clock is in or heading into: from dawn on day N to the next dawn.
func _horde_night() -> int:
	return day if hour() >= float(season().get("dawn", 6)) else day - 1


## Is tonight (or the night we're in) a horde night?
func raid_tonight() -> bool:
	return _horde_night() == next_raid_day()


## 0 = tonight, 1 = tomorrow night...
func days_until_raid() -> int:
	return maxi(0, next_raid_day() - _horde_night())


func raid_reason() -> String:
	return str(flags.get("raid_reason", RAID_REASONS[1]))


func _schedule_next_raid() -> void:
	var gap := randi_range(3, 5) if season().get("id", "") == "winter" else randi_range(4, 6)
	flags["next_raid_day"] = day + gap
	flags["raid_reason"] = RAID_REASONS.pick_random()


## The first horde is half strength, the second three quarters, then full.
func raid_grace_mult() -> float:
	return clampf(0.5 + 0.25 * float(flags.get("raids_done", 0)), 0.5, 1.0)


## How hard tonight's horde presses compared with the defenses (above 1: it can
## break the wall through).
func raid_pressure() -> float:
	var defense := defense_rating() + makeshift_barricade_defense()
	return clampf(raid_threat() * 3.0 / maxf(1.0, defense), 0.2, 2.5)


## With no wall up, the survivors drag carts, furniture and fence posts across
## the gaps each night: a weak but real defense.
func makeshift_barricade_defense() -> float:
	if max_wall_hp() > 0.0 and wall_hp > 0.0:
		return 0.0
	return 4.0 + 3.0 * float(living_survivors().size())


## A short warning while the wall isn't built yet ("" once it is).
func wall_warning_text() -> String:
	if building_level("palisade") > 0:
		return ""
	var b: Dictionary = buildings.get("palisade", {})
	var left := days_until_raid()
	if int(b.get("target", 0)) > 0:
		return "The wall is still going up." if left > 1 else "The wall is still going up, and a horde is coming soon. Hurry the builders."
	if left == 0:
		return "No wall yet, and a horde is coming tonight! Build the wall at the homestead now."
	if left == 1:
		return "No wall yet, and a horde is coming tomorrow night! Build the wall at the homestead."
	return "No wall yet. The farm is quiet for now, but build the wall before a horde finds us."


func raid_threat() -> float:
	var hp: Dictionary = Content.get_entry("areas", "homestead").get("night_raid", {})
	return (float(hp.get("base", 6)) + day * float(hp.get("per_day", 1.0))) * float(season().get("night_horde_mult", 1.0)) * raid_grace_mult()


func resolve_raid_offscreen(defenders_present := 0) -> Array:
	var lines: Array = []
	var threat := raid_threat() * 3.0
	var barricade := makeshift_barricade_defense()
	var defense := defense_rating() + defenders_present * 10.0 + barricade
	var outcome := defense - threat * randf_range(0.7, 1.2)
	if barricade > 0.0:
		lines.append("With no standing wall, the survivors barricaded the farmhouse with whatever they could find.")
	var n := wall_section_count()
	var i0 := randi() % maxi(1, n)
	if outcome >= 0:
		lines.append("The horde came, and the raid broke against our defenses (threat %d vs defense %d)." % [int(threat), int(defense)])
		if max_wall_hp() > 0 and n > 0:
			# a well-kept wall holds: scuffed in a couple of places, never broken
			for k in 2:
				damage_wall_section((i0 + k) % n, randf_range(0.1, 0.3), false)
	else:
		var dmg := -outcome
		var broke := false
		if max_wall_hp() > 0 and n > 0:
			for k in 2 + int(dmg > 8.0):
				var i := (i0 + k) % n
				damage_wall_section(i, 0.3 + dmg * 0.03, dmg > 8.0)
				broke = wall_section_broken(i) or broke
		lines.append("The dead pushed hard in the night (threat %d vs defense %d)." % [int(threat), int(defense)])
		if broke:
			lines.append("They broke through the wall. Repair it before the next horde.")
		if (dmg > 6 and broke) or max_wall_hp() <= 0:
			var stolen := int(dmg)
			for it in ["canned_beans", "fresh_produce", "firewood", "bottled_water"]:
				stolen -= remove_from_stash(it, mini(stolen, 3))
			lines.append("Stores were trampled and spoiled.")
		if dmg > 12 and (broke or max_wall_hp() <= 0):
			var victims := living_survivors().filter(func(id): return survivor_controlled_by(id) == 0)
			if not victims.is_empty():
				var v: String = victims.pick_random()
				roster[v]["hp"] -= 35.0
				var name: String = Content.get_entry("survivors", v).get("name", v)
				if roster[v]["hp"] <= 0:
					survivor_died(v)
					lines.append("%s was dragged from the walls and killed." % name)
				else:
					lines.append("%s was badly hurt holding the line." % name)
	return lines


# =================================================================== quests

func start_quest(id: String, silent := false) -> void:
	var q := Content.get_entry("quests", id)
	if q.is_empty() or quests.has(id):
		return
	var prog := []
	for o in q.get("objectives", []):
		prog.append(0)
	quests[id] = {"state": "active", "progress": prog}
	if not silent:
		notify.emit("New task: %s" % q.get("title", id), "quest")
		if q.has("desc") and q.get("main", false):
			Narrator.say(q["desc"])
	quest_updated.emit(id, q.get("title", id))
	_check_stash_quests()
	_retro_check(id)
	mark_dirty()


func _retro_check(id: String) -> void:
	# objectives that may already be satisfied when the quest begins
	var q := Content.get_entry("quests", id)
	var objs: Array = q.get("objectives", [])
	for i in objs.size():
		var o: Dictionary = objs[i]
		match o.get("type"):
			"build":
				if building_level(o["building"]) >= int(o.get("level", 1)):
					quests[id]["progress"][i] = 1
			"recruit":
				if roster.has(o["survivor"]):
					quests[id]["progress"][i] = 1
			"visit":
				if area_state(o["area"])["visited"]:
					quests[id]["progress"][i] = 1
			"reclaim":
				if area_state(o["area"])["reclaimed"]:
					quests[id]["progress"][i] = 1
	_try_complete(id)


func objective_done(q: Dictionary, i: int, progress: Array) -> bool:
	var o: Dictionary = q["objectives"][i]
	var need := int(o.get("count", 1))
	return int(progress[i]) >= need


func event(kind: String, data: Dictionary) -> void:
	if not Net.is_host():
		return
	if kind == "build":
		_check_unlocks()
	for id in quests.keys():
		if quests[id]["state"] != "active":
			continue
		var q := Content.get_entry("quests", id)
		var objs: Array = q.get("objectives", [])
		var changed := false
		for i in objs.size():
			var o: Dictionary = objs[i]
			var t: String = o.get("type", "")
			match t:
				"build":
					if kind == "build" and data.get("building") == o.get("building") and int(data.get("level", 0)) >= int(o.get("level", 1)):
						quests[id]["progress"][i] = 1
						changed = true
				"recruit":
					if kind == "recruit" and (o.get("survivor", "") == "" or data.get("survivor") == o.get("survivor")):
						quests[id]["progress"][i] = int(quests[id]["progress"][i]) + 1
						changed = true
				"visit":
					if kind == "visit" and data.get("area") == o.get("area"):
						quests[id]["progress"][i] = 1
						changed = true
				"reclaim":
					if kind == "reclaim" and data.get("area") == o.get("area"):
						quests[id]["progress"][i] = 1
						changed = true
				"reclaim_all":
					var rc := reclaimed_count()
					quests[id]["progress"][i] = 1 if rc.x >= rc.y and rc.y > 0 else 0
					changed = true
				"kill":
					if kind == "kill" and (o.get("enemy", "") == "" or data.get("enemy") == o.get("enemy")):
						quests[id]["progress"][i] = int(quests[id]["progress"][i]) + 1
						changed = true
				"survive_nights":
					if kind == "dawn":
						quests[id]["progress"][i] = int(quests[id]["progress"][i]) + 1
						changed = true
				"day_reached":
					if kind == "dawn" and int(data.get("day", 0)) >= int(o.get("day", 1)):
						quests[id]["progress"][i] = 1
						changed = true
				"flag":
					if flags.get(o.get("flag", ""), false):
						quests[id]["progress"][i] = 1
						changed = true
		if changed:
			_try_complete(id)
			mark_dirty()


func _check_stash_quests() -> void:
	for id in quests.keys():
		if quests[id]["state"] != "active":
			continue
		var q := Content.get_entry("quests", id)
		var objs: Array = q.get("objectives", [])
		for i in objs.size():
			var o: Dictionary = objs[i]
			match o.get("type", ""):
				"stash_item":
					quests[id]["progress"][i] = stash_count(o["item"])
				"stash_tag":
					quests[id]["progress"][i] = stash_total_by_tag(o["tag"])
				"stash_category":
					quests[id]["progress"][i] = stash_total_by_category(o["category"])
		_try_complete(id)


func _try_complete(id: String) -> void:
	var q := Content.get_entry("quests", id)
	if quests[id]["state"] != "active":
		return
	var objs: Array = q.get("objectives", [])
	for i in objs.size():
		if not objective_done(q, i, quests[id]["progress"]):
			return
	quests[id]["state"] = "done"
	notify.emit("Task complete: %s" % q.get("title", id), "quest")
	Net.broadcast_event("quest_done", {"id": id})
	var rw: Dictionary = q.get("rewards", {})
	for it in rw.get("items", {}).keys():
		add_to_stash(it, int(rw["items"][it]))
	for sid in rw.get("survivors", []):
		_add_survivor(sid)
	for f in rw.get("flags", []):
		flags[f] = true
	for nxt in rw.get("start", []):
		start_quest(nxt)
	if rw.get("victory", false):
		flags["victory"] = true
		victory.emit()
		Net.broadcast_event("victory", {})
	quest_updated.emit(id, q.get("title", id))
	_check_unlocks()


func register_kill(enemy_id: String) -> void:
	stats["kills"] += 1
	event("kill", {"enemy": enemy_id})


# =================================================================== requests (client -> host)

func req(method: String, args: Array = []) -> void:
	if Net.is_host():
		if method in ALLOWED_REQUESTS:
			callv(method, args)
	else:
		Net.request_host(method, args)


# =================================================================== serialization

func to_dict() -> Dictionary:
	return {"version": SAVE_VERSION, "day": day, "minute": minute, "weather": weather, "stash": stash, "fresh": fresh,
		"buildings": buildings, "roster": roster, "quests": quests, "areas": areas, "flags": flags, "stats": stats,
		"wall_hp": wall_hp, "wall_dmg": _wdmg().duplicate(), "current_area": current_area, "players": _players_to_json()}


func _players_to_json() -> Dictionary:
	var d := {}
	for k in players.keys():
		d[str(k)] = players[k]
	return d


## Resources folded together in v0.2 (fewer types to track); old saves are remapped.
const MERGED_ITEMS := {"nails": "scrap", "rope": "cloth", "canned_peaches": "canned_beans",
	"apple": "fresh_produce", "coffee": "bottled_water", "salt": ""}


static func remap_items(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		var k2: String = MERGED_ITEMS.get(k, k)
		if k2 != "":
			out[k2] = int(out.get(k2, 0)) + int(d[k])
	return out


func from_dict(d: Dictionary, as_client := false) -> void:
	day = int(d.get("day", 1))
	if not as_client:
		minute = float(d.get("minute", 480))
	weather = str(d.get("weather", "clear"))
	stash = remap_items(_intify(d.get("stash", {})))
	fresh = d.get("fresh", [])
	for b in fresh:
		b["item"] = MERGED_ITEMS.get(b.get("item", ""), b.get("item", ""))
	fresh = fresh.filter(func(b): return b["item"] != "")
	for b in fresh:
		b["count"] = int(b["count"])
		b["expires"] = int(b["expires"])
	buildings = d.get("buildings", {})
	for id in buildings.keys():
		buildings[id]["level"] = int(buildings[id]["level"])
		buildings[id]["target"] = int(buildings[id]["target"])
	# make sure buildings added by mods after the save exist
	for b in Content.list("buildings"):
		if not buildings.has(b["id"]):
			var lvl := int(b.get("start_level", 0))
			buildings[b["id"]] = {"level": lvl, "target": lvl, "progress": 0.0, "hours": 0.0}
	var incoming: Dictionary = d.get("roster", {})
	if as_client:
		# keep our own survivor's live state (we are authoritative for it)
		var mine: String = players.get(multiplayer.get_unique_id(), "")
		if mine != "" and roster.has(mine) and incoming.has(mine):
			incoming[mine] = roster[mine]
	roster = incoming
	for id in roster.keys():
		roster[id]["pack"] = remap_items(_intify(roster[id].get("pack", {})))
		roster[id]["equipped"] = int(roster[id].get("equipped", 0))
	quests = d.get("quests", {})
	areas = d.get("areas", {})
	flags = d.get("flags", {})
	# older saves: if the wall isn't up yet, top the stash up once so it can
	# be started right away (new games start with enough)
	if not as_client and not flags.get("wall_kit", false):
		flags["wall_kit"] = true
		if buildings.has("palisade") and int(buildings["palisade"]["level"]) == 0 and int(buildings["palisade"]["target"]) == 0:
			stash["wood"] = maxi(int(stash.get("wood", 0)), 30)
			stash["cloth"] = maxi(int(stash.get("cloth", 0)), 5)
	if not as_client:
		_check_unlocks(true)
	stats = d.get("stats", stats)
	if d.get("wall_dmg") is Array:
		wall_dmg = (d["wall_dmg"] as Array).map(func(f): return clampf(float(f), 0.0, 1.0))
		_wdmg()
	else:
		# older saves kept one total: spread the damage over a few sections
		wall_hp = float(d.get("wall_hp", max_wall_hp()))
	current_area = str(d.get("current_area", "homestead"))
	var p: Dictionary = d.get("players", {})
	if not as_client:
		players = {1: p.get("1", roster.keys()[0] if not roster.is_empty() else "")}
	else:
		players = {}
		for k in p.keys():
			players[int(k)] = p[k]
	_last_hour = int(minute / 60)
	_was_night = is_night()
	active = true
	if not as_client:
		state_loaded.emit()
	stash_changed.emit()
	roster_changed.emit()
	buildings_changed.emit()


func _intify(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d.keys():
		out[k] = int(d[k])
	return out
