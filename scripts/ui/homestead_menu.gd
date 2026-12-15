class_name HomesteadMenu
extends GameMenu
## The planning table: upgrade buildings, assign survivors to jobs, switch
## who you play as, craft at the workshop, repair the walls.

const JOBS := ["idle", "build", "farm", "guard", "expedition", "rest"]
const JOB_DESC := {"idle": "Chops wood, keeps house", "build": "Speeds construction", "farm": "Boosts the garden",
	"guard": "Shoots from the watchtower at night", "expedition": "Comes with you on the road (max 2)", "rest": "Recovers faster"}

var pages: Dictionary = {}


func min_size() -> Vector2:
	return Vector2(1100, 0)


func build() -> void:
	body.add_child(UIKit.heading("Ashby Hollow - Planning Table", 34))
	make_tabs()
	pages["Buildings"] = tab_page("Buildings")
	pages["Survivors"] = tab_page("Survivors")
	pages["Defenses"] = tab_page("Defenses")
	pages["Workshop"] = tab_page("Workshop")
	pages["Overview"] = tab_page("Overview")
	refresh()
	footer("%s / %s switch tab    %s choose    %s close" % [Settings.prompt("tab_prev"), Settings.prompt("tab_next"), Settings.prompt("ui_accept"), Settings.prompt("ui_cancel")])
	GameState.buildings_changed.connect(_soft_refresh)
	GameState.stash_changed.connect(_soft_refresh)
	GameState.roster_changed.connect(_soft_refresh)


func _soft_refresh() -> void:
	if is_inside_tree():
		call_deferred("refresh", true)


func refresh(keep_focus := false) -> void:
	var tab := tabs.current_tab
	_buildings(pages["Buildings"])
	_survivors(pages["Survivors"])
	_defenses(pages["Defenses"])
	_workshop(pages["Workshop"])
	_overview(pages["Overview"])
	tabs.current_tab = tab
	if keep_focus:
		UIKit.focus_first(tabs.get_current_tab_control())


func _cost_text(cost: Dictionary) -> String:
	var parts := []
	for it in cost.keys():
		var have := GameState.stash_count(it)
		var col := "#90c070" if have >= int(cost[it]) else "#e06040"
		parts.append("[color=%s]%d/%d %s[/color]" % [col, have, int(cost[it]), Content.item_name(it)])
	return ", ".join(parts) if not parts.is_empty() else "free"


func _bonus_text(b: Dictionary) -> String:
	var names := {"beds": "beds", "defense": "defense", "wall_hp": "wall strength", "guard_slots": "guard posts", "water_per_day": "water/day",
		"food_per_day": "food/day", "preserve_per_day": "preserved/day", "firewood_per_day": "firewood/day", "wood_per_day": "lumber/day",
		"parts_per_day": "parts/day", "ammo_per_day": "ammo/day", "heal_per_day": "healing/day", "warmth": "warmth", "storage": "storage",
		"morale": "morale", "craft_tier": "crafting tier", "repair": "repair", "winter_growing": "winter growing", "searchlight": "searchlight"}
	var parts := []
	for k in b.keys():
		var v = b[k]
		var vs := str(v)
		if v is float and is_equal_approx(v, roundf(v)):
			vs = str(int(v))
		parts.append("+%s %s" % [vs, names.get(k, k)])
	return ", ".join(parts)


func _buildings(box: VBoxContainer) -> void:
	UIKit.clear(box)
	box.add_child(UIKit.label("Build speed x%.2f (assign builders on the Survivors tab). Construction continues while you are away." % GameState.build_speed(), 17, UIKit.MUTED))
	for b in Content.list("buildings"):
		var id: String = b["id"]
		var st: Dictionary = GameState.buildings.get(id, {"level": 0, "target": 0})
		var lvl := int(st["level"])
		var cur := GameState.building_level_def(id, lvl)
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		var head := "[b][color=#c9a45c]%s[/color][/b]  -  %s (level %d)\n[i]%s[/i]" % [b.get("name", id), cur.get("name", "?"), lvl, b.get("desc", "")]
		if not cur.get("bonus", {}).is_empty():
			head += "\nNow: " + _bonus_text(cur["bonus"])
		row.add_child(UIKit.rich(head))
		if int(st["target"]) > lvl:
			var pb := UIKit.bar(UIKit.GOLD, float(st["hours"]))
			pb.value = float(st["progress"])
			pb.custom_minimum_size = Vector2(500, 14)
			row.add_child(UIKit.label("Under construction: %.0f of %.0f hours" % [float(st["progress"]), float(st["hours"])], 17))
			row.add_child(pb)
		else:
			var nxt := GameState.building_level_def(id, lvl + 1)
			if nxt.is_empty():
				row.add_child(UIKit.label("Fully upgraded.", 17, UIKit.MUTED))
			else:
				row.add_child(UIKit.rich("Next: [b]%s[/b]  (%d h)  %s\nCost: %s" % [nxt.get("name", ""), int(nxt.get("hours", 0)), _bonus_text(nxt.get("bonus", {})), _cost_text(nxt.get("cost", {}))]))
				var do_build := func():
					GameState.req("start_build", [id])
					Audio.sfx("hammer")
				var btn := UIKit.button("Build %s" % nxt.get("name", ""), do_build, 420)
				btn.disabled = not GameState.can_afford(nxt.get("cost", {}))
				row.add_child(btn)
		row.add_child(HSeparator.new())
		box.add_child(row)


func _survivors(box: VBoxContainer) -> void:
	UIKit.clear(box)
	box.add_child(UIKit.label("Press a survivor's job to cycle it. 'Play as' swaps who you control (at the homestead).", 17, UIKit.MUTED))
	for sid in GameState.roster.keys():
		var r: Dictionary = GameState.roster[sid]
		if not r["alive"]:
			continue
		var sd := Content.get_entry("survivors", sid)
		var owner := GameState.survivor_controlled_by(sid)
		var row := HBoxContainer.new()
		var info := UIKit.rich("[b]%s[/b]  [color=#a09070]%s[/color]\nhp %d  morale %d  speed x%.2f  best: %s" % [sd.get("name", sid), sd.get("trait", {}).get("name", ""),
			int(r["hp"]), int(r.get("morale", 70)), float(sd.get("speed", 1)), _best(sd)])
		info.custom_minimum_size = Vector2(520, 0)
		row.add_child(info)
		if owner != 0:
			row.add_child(UIKit.label("Played by %s" % Net.player_name(owner), 18, Color(0.5, 0.65, 0.8)))
		else:
			var job: String = r.get("job", "idle")
			var cycle := func():
				var i := JOBS.find(job)
				var nj: String = JOBS[(i + 1) % JOBS.size()]
				if nj == "expedition" and GameState.roster.values().filter(func(x): return x.get("job") == "expedition").size() >= 2:
					nj = JOBS[(i + 2) % JOBS.size()]
				GameState.req("assign_job", [sid, nj])
			var jb := UIKit.button("Job: %s" % job.capitalize(), cycle, 220)
			jb.tooltip_text = JOB_DESC.get(job, "")
			row.add_child(jb)
			var play := func():
				var g := game
				var old: String = g.local_player.survivor_id
				GameState.req("claim_survivor", [Net.my_id(), sid])
				GameState.players[Net.my_id()] = sid
				if GameState.roster.has(old):
					GameState.roster[old]["job"] = "idle"
				queue_free()
				if not Net.is_host() or Net.is_online():
					g.respawn_as(sid)
				else:
					g.load_area("homestead", Vector2(g.local_player.global_position.x, g.local_player.global_position.z))
			row.add_child(UIKit.button("Play as", play, 140))
		box.add_child(row)
		box.add_child(UIKit.label("    " + JOB_DESC.get(r.get("job", "idle"), ""), 15, UIKit.MUTED))


func _best(sd: Dictionary) -> String:
	var aff: Dictionary = sd.get("affinity", {})
	var keys := aff.keys()
	keys.sort_custom(func(a, b): return float(aff[a]) > float(aff[b]))
	return ", ".join(keys.slice(0, 2))


func _defenses(box: VBoxContainer) -> void:
	UIKit.clear(box)
	var guards := mini(GameState._count_job("guard"), int(GameState.bonus("guard_slots")))
	var t := "[b]Defense rating:[/b] %d\n[b]Expected raid tonight:[/b] about %d of the dead (threat %d)\n" % [int(GameState.defense_rating()), int(GameState.raid_threat()), int(GameState.raid_threat() * 3.0)]
	t += "[b]Walls:[/b] %d / %d\n[b]Guards posted:[/b] %d of %d posts\n\n" % [int(GameState.wall_hp), int(GameState.max_wall_hp()), guards, int(GameState.bonus("guard_slots"))]
	t += "[i]If you are home at nightfall the raid is fought in person: the gate closes, the dead must break the palisade, guards shoot from the tower. If you are away (or asleep) it is resolved against your defense rating.[/i]"
	box.add_child(UIKit.rich(t))
	var rep := UIKit.button("Repair walls (lumber)", func(): GameState.req("repair_walls", []), 420)
	rep.disabled = GameState.wall_hp >= GameState.max_wall_hp() or GameState.stash_count("wood") <= 0
	box.add_child(rep)


func _workshop(box: VBoxContainer) -> void:
	UIKit.clear(box)
	var tier := int(GameState.bonus("craft_tier"))
	box.add_child(UIKit.label("Workshop tier %d. Crafted goods go into the stash." % tier, 17, UIKit.MUTED))
	for r in GameState.recipes():
		var id: String = r[0]
		var needs: Dictionary = r[1]
		var gives: int = r[2]
		var req_tier: int = r[3]
		var b := UIKit.button("Craft %d x %s   (%s)%s" % [gives, Content.item_name(id), _plain_cost(needs), "" if tier >= req_tier else "  - needs workshop tier %d" % req_tier],
			func(): GameState.req("craft", [id]), 820)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = tier < req_tier or not GameState.can_afford(needs)
		box.add_child(b)


func _plain_cost(c: Dictionary) -> String:
	var p := []
	for k in c.keys():
		p.append("%d %s" % [int(c[k]), Content.item_name(k)])
	return ", ".join(p)


func _overview(box: VBoxContainer) -> void:
	UIKit.clear(box)
	var s := GameState.season()
	var people := GameState.living_survivors().size()
	var t := "[b]Beds[/b] %d for %d survivors\n" % [GameState.beds(), people]
	t += "[b]Each day[/b] the homestead needs about %d food, %d water and %d firewood (%s).\n" % [
		int(ceil(people * float(s.get("hunger_mult", 1)))), int(ceil(people * float(s.get("thirst_mult", 1)))),
		int(ceil(people * float(s.get("firewood_per_survivor", 0.5)) / maxf(1.0, GameState.bonus("warmth") * 0.5))), s.get("name", "")]
	t += "[b]Produces[/b] water %d, garden %d x%.1f (season), firewood %d, preserves %d\n\n" % [int(GameState.bonus("water_per_day")), int(GameState.bonus("food_per_day")),
		float(s.get("garden_mult", 1)), int(GameState.bonus("firewood_per_day")), int(GameState.bonus("preserve_per_day"))]
	t += "[b]Stash[/b]\n"
	for it in GameState.all_stash_items():
		t += UIKit.item_line(it, GameState.stash_count(it)) + "\n"
	box.add_child(UIKit.rich(t))
