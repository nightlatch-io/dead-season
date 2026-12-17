class_name HomesteadMenu
extends GameMenu
## The planning table: upgrade buildings, assign survivors to jobs, switch
## who you play as, craft at the workshop, repair the walls.

const JOBS := ["idle", "build", "farm", "timber", "scavenge", "guard", "expedition", "rest"]
const JOB_DESC := {"idle": "Chops wood, keeps house", "build": "Speeds construction", "farm": "Boosts the garden",
	"timber": "Fells trees past the fields: wood and firewood each day",
	"scavenge": "Spends the day in an explored district and brings back supplies (can get hurt)",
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
	footer("{tab_prev} {tab_next} switch tab    {ui_accept} choose    {ui_cancel} close")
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


## What one point of each bonus means, in plain words. %s is the amount.
const REWARD := {
	"beds": "%s more beds: room for more survivors to live here",
	"warmth": "%s warmth: less firewood burned each day",
	"storage": "%s more storage space",
	"defense": "%s defense: fewer of the dead get through at night",
	"wall_hp": "%s wall strength: the walls hold longer in a raid",
	"guard_slots": "%s guard posts: a survivor on guard shoots at the dead at night",
	"water_per_day": "%s water every day",
	"food_per_day": "%s fresh food every day in the warm months",
	"preserve_per_day": "preserves %s fresh food a day so it lasts the winter",
	"firewood_per_day": "%s firewood every day",
	"wood_per_day": "%s wood every day",
	"parts_per_day": "%s parts every day",
	"ammo_per_day": "%s ammo every day",
	"heal_per_day": "%s healing a day for injured survivors",
	"morale": "%s morale: survivors are happier and work better",
	"repair": "repairs weapons (level %s)",
	"craft_tier": "workshop level %s",
	"winter_growing": "keeps %s of the garden growing under snow",
	"searchlight": "a searchlight lights up night raids",
}


## The plain-words rewards for going from one level's bonuses to the next's.
func _reward_lines(cur: Dictionary, nxt: Dictionary) -> Array:
	var out := []
	for k in nxt.keys():
		var gain := float(nxt[k]) - float(cur.get(k, 0))
		if gain <= 0.0:
			continue
		var amt := ""
		if k == "winter_growing":
			amt = "%d%%" % int(round(gain * 100.0))
		elif k in ["repair", "craft_tier"]:
			amt = str(int(nxt[k]))
		else:
			amt = "+%s" % (str(int(gain)) if is_equal_approx(gain, roundf(gain)) else "%.1f" % gain)
		var phrase: String = REWARD.get(k, k + " %s")
		out.append(phrase % amt if "%s" in phrase else phrase)
	if float(nxt.get("craft_tier", 0)) > float(cur.get("craft_tier", 0)):
		var unlocks := []
		for r in GameState.recipes():
			if int(r[3]) > int(cur.get("craft_tier", 0)) and int(r[3]) <= int(nxt["craft_tier"]):
				unlocks.append(Content.item_name(r[0]))
		if not unlocks.is_empty():
			out.append("unlocks crafting: " + ", ".join(unlocks))
	return out


func _buildings(box: VBoxContainer) -> void:
	UIKit.clear(box)
	for b in Content.list("buildings"):
		var id: String = b["id"]
		var st: Dictionary = GameState.buildings.get(id, {"level": 0, "target": 0})
		var lvl := int(st["level"])
		var cur := GameState.building_level_def(id, lvl)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		var name_l := UIKit.rich("[b][color=#c9a45c]%s[/color][/b]\n[color=#a09478]%s[/color]" % [b.get("name", id), cur.get("name", "Not built")])
		name_l.custom_minimum_size = Vector2(300, 0)
		name_l.add_theme_font_size_override("normal_font_size", 22)
		name_l.add_theme_font_size_override("bold_font_size", 24)
		row.add_child(name_l)
		var right := VBoxContainer.new()
		right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(right)
		var about := UIKit.label(b.get("desc", ""), 17, UIKit.MUTED)
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		right.add_child(about)
		var now_l := _reward_lines({}, cur.get("bonus", {}))
		if not now_l.is_empty():
			var nl := UIKit.rich("[color=#a09478]Now gives you:[/color] " + "; ".join(now_l))
			nl.add_theme_font_size_override("normal_font_size", 17)
			right.add_child(nl)
		if int(st["target"]) > lvl:
			var pb := UIKit.bar(UIKit.GOLD, float(st["hours"]))
			pb.value = float(st["progress"])
			pb.custom_minimum_size = Vector2(420, 16)
			right.add_child(UIKit.label("Building... %d h left" % int(ceil(float(st["hours"]) - float(st["progress"]))), 20))
			right.add_child(pb)
		else:
			var nxt := GameState.building_level_def(id, lvl + 1)
			if nxt.is_empty():
				right.add_child(UIKit.label("Complete", 20, UIKit.MUTED))
			else:
				var do_build := func():
					GameState.req("start_build", [id])
					Audio.sfx("hammer")
				var btn := UIKit.button("%s %s  ·  %d h" % ["Upgrade to" if lvl > 0 else "Build", nxt.get("name", ""), int(nxt.get("hours", 0))], do_build, 520)
				btn.disabled = not GameState.can_afford(nxt.get("cost", {}))
				var gets := _reward_lines(cur.get("bonus", {}), nxt.get("bonus", {}))
				var reward_txt := "[color=#c9a45c][b]Reward:[/b][/color] " + ("; ".join(gets) if not gets.is_empty() else "a sturdier building")
				var rl := UIKit.rich(reward_txt)
				rl.add_theme_font_size_override("normal_font_size", 19)
				rl.add_theme_font_size_override("bold_font_size", 19)
				UIKit.speak_on_focus(btn, b.get("desc", "") + " Reward: " + "; ".join(gets) + ".")
				right.add_child(rl)
				right.add_child(btn)
				right.add_child(UIKit.cost_row(nxt.get("cost", {})))
		box.add_child(row)
		box.add_child(HSeparator.new())


func _survivors(box: VBoxContainer) -> void:
	UIKit.clear(box)
	for sid in GameState.roster.keys():
		var r: Dictionary = GameState.roster[sid]
		if not r["alive"]:
			continue
		var sd := Content.get_entry("survivors", sid)
		var owner := GameState.survivor_controlled_by(sid)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		var tex := Portraits.get_tex(sid, sd)
		if tex:
			var t := TextureRect.new()
			t.texture = tex
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			t.custom_minimum_size = Vector2(64, 64)
			t.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			row.add_child(t)
		var info := VBoxContainer.new()
		info.custom_minimum_size = Vector2(330, 0)
		info.add_child(UIKit.rich("[b]%s[/b]  [color=#a09070]%s[/color]" % [sd.get("name", sid), sd.get("trait", {}).get("name", "")]))
		var hb := UIKit.bar(Color(0.6, 0.12, 0.08), float(sd.get("health", 100)))
		hb.value = float(r["hp"])
		hb.custom_minimum_size = Vector2(240, 10)
		info.add_child(hb)
		row.add_child(info)
		if owner != 0:
			var pl := UIKit.label("You are playing as them" if owner == Net.my_id() else "Played by %s" % Net.player_name(owner), 20, Color(0.5, 0.65, 0.8))
			pl.autowrap_mode = TextServer.AUTOWRAP_OFF
			pl.custom_minimum_size = Vector2(240, 0)
			pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			row.add_child(pl)
		else:
			var job: String = r.get("job", "idle")
			var cycle := func():
				var i := JOBS.find(job)
				var nj: String = JOBS[(i + 1) % JOBS.size()]
				if nj == "expedition" and GameState.roster.values().filter(func(x): return x.get("job") == "expedition").size() >= 2:
					nj = JOBS[(i + 2) % JOBS.size()]
				GameState.req("assign_job", [sid, nj])
			var jb := UIKit.button("Job: %s" % job.capitalize(), cycle, 240)
			UIKit.speak_on_focus(jb, JOB_DESC.get(job, ""))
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
			var pb := UIKit.button("Play as", play, 140)
			UIKit.speak_on_focus(pb, sd.get("bio", ""))
			row.add_child(pb)
		box.add_child(row)


func _best(sd: Dictionary) -> String:
	var aff: Dictionary = sd.get("affinity", {})
	var keys := aff.keys()
	keys.sort_custom(func(a, b): return float(aff[a]) > float(aff[b]))
	return ", ".join(keys.slice(0, 2))


func _defenses(box: VBoxContainer) -> void:
	UIKit.clear(box)
	var guards := mini(GameState._count_job("guard"), int(GameState.bonus("guard_slots")))
	var t := "[b]Defense[/b]  %d\n[b]Tonight[/b]  about %d of the dead\n[b]Walls[/b]  %d / %d\n[b]Guards[/b]  %d of %d\n" % [int(GameState.defense_rating()), int(GameState.raid_threat()),
		int(GameState.wall_hp), int(GameState.max_wall_hp()), guards, int(GameState.bonus("guard_slots"))]
	var rt := UIKit.rich(t)
	rt.add_theme_font_size_override("normal_font_size", 24)
	rt.add_theme_font_size_override("bold_font_size", 24)
	box.add_child(rt)
	var rep := UIKit.button("Repair walls (lumber)", func(): GameState.req("repair_walls", []), 420)
	UIKit.speak_on_focus(rep, Narrator.line("Be home at nightfall and you fight the raid yourself. Stay away, and the walls and guards must hold on their own."))
	rep.disabled = GameState.wall_hp >= GameState.max_wall_hp() or GameState.stash_count("wood") <= 0
	box.add_child(rep)


func _workshop(box: VBoxContainer) -> void:
	UIKit.clear(box)
	var tier := int(GameState.bonus("craft_tier"))
	for r in GameState.recipes():
		var id: String = r[0]
		var needs: Dictionary = r[1]
		var gives: int = r[2]
		var req_tier: int = r[3]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 24)
		var b := UIKit.item_button(id, "Make %d %s%s" % [gives, Content.item_name(id), "" if tier >= req_tier else "  (better workshop)"],
			func(): GameState.req("craft", [id]), 460)
		b.disabled = tier < req_tier or not GameState.can_afford(needs)
		row.add_child(b)
		row.add_child(UIKit.cost_row(needs, 34))
		box.add_child(row)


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
	box.add_child(UIKit.rich(t))
	box.add_child(UIKit.label("Stash", 22, UIKit.GOLD, UIKit.heading_font))
	var st := {}
	for it in GameState.all_stash_items():
		st[it] = GameState.stash_count(it)
	box.add_child(UIKit.item_grid(st, 6))
