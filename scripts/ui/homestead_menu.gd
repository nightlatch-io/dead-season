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
var _pop: Control = null        # the job pop-out, when open
var _pop_sid := ""              # whose job it is choosing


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
	# remember what had focus, so a rebuild lands back on the same button
	# (a job change or a stash tick must never throw the cursor to the top)
	var f := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var in_pop := jobs_open() and f != null and _pop.is_ancestor_of(f)
	var fkey := ""
	var fidx := -1
	if keep_focus and not in_pop and _want_key == "" and _want_idx < 0 and f != null \
			and tabs.get_current_tab_control().is_ancestor_of(f):
		fkey = str(f.get_meta("fkey", ""))
		# count among the same generation of buttons (live, or the ones a
		# rebuild this frame is about to free)
		var f_dying := f.is_queued_for_deletion() or UIKit._dying(f, tabs.get_current_tab_control())
		fidx = _focusables(tabs.get_current_tab_control(), true).filter(func(c): return \
			(c.is_queued_for_deletion() or UIKit._dying(c, tabs.get_current_tab_control())) == f_dying).find(f)
	_buildings(pages["Buildings"])
	_survivors(pages["Survivors"])
	_defenses(pages["Defenses"])
	_workshop(pages["Workshop"])
	_overview(pages["Overview"])
	tabs.current_tab = tab
	if keep_focus and not in_pop:
		if _want_key == "" and _want_idx < 0:
			_restore_focus(fkey, fidx)
		# else a focus move is already waiting: it finds the rebuilt button


## Focusable controls of a page in order, leaving out ones being freed.
func _focusables(root: Node, with_dying := false) -> Array:
	var out := []
	for c in root.find_children("*", "Control", true, false):
		if c is Control and c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() \
				and (with_dying or (not c.is_queued_for_deletion() and not UIKit._dying(c, root))):
			out.append(c)
	return out


var _want_key := ""     # a focus move waiting for the next frame
var _want_idx := -1


## Focus the control tagged fkey on the current page; else the one at the same
## position; else the first one. Done a moment later, so any rebuilds queued
## in between (roster / stash signals) are finished first.
func _restore_focus(fkey: String, fidx := -1) -> void:
	_want_key = fkey
	_want_idx = fidx if fkey == "" else -1
	if fkey == "" and fidx < 0:
		_want_idx = 0
	_apply_focus.call_deferred()


func _apply_focus() -> void:
	var key := _want_key
	var idx := _want_idx
	_want_key = ""
	_want_idx = -1
	if not is_inside_tree() or jobs_open() or (key == "" and idx < 0):
		return
	var list := _focusables(tabs.get_current_tab_control())
	if list.is_empty():
		_ensure_focus.call_deferred()
		return
	var pick: Control = null
	if key != "":
		for c in list:
			if str(c.get_meta("fkey", "")) == key:
				pick = c
				break
	if pick == null and idx >= 0:
		pick = list[mini(idx, list.size() - 1)]
	if pick == null:
		pick = list[0]
	pick.grab_focus()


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


## The next locked buildings worth mentioning (at most two): ones whose
## unlock only needs something already in reach (a building on offer, or a
## task already started).
func _coming_up() -> Array:
	var out := []
	for b in Content.list("buildings"):
		var id: String = b["id"]
		if GameState.building_unlocked(id):
			continue
		var u: Variant = b.get("unlock", {})
		var near := true
		for c in (u if u is Array else [u]):
			if c is Dictionary and c.has("building") and not GameState.building_unlocked(str(c["building"])):
				near = false
			if c is Dictionary and c.has("quest") and not GameState.quests.has(str(c["quest"])):
				near = false
		if near:
			out.append(id)
		if out.size() >= 2:
			break
	return out


func _buildings(box: VBoxContainer) -> void:
	UIKit.clear(box)
	# what opens up next, in one or two short lines (not a wall of locked items)
	var soon := _coming_up()
	if not soon.is_empty():
		# buildings that open up the same way share a line
		var by_how := {}
		for id in soon:
			var how := GameState.unlock_text(id)
			if not by_how.has(how):
				by_how[how] = []
			by_how[how].append("[color=#c9a45c]%s[/color]" % GameState.building_def(id).get("name", id))
		var cu := VBoxContainer.new()
		cu.name = "ComingUp"
		cu.add_theme_constant_override("separation", 2)
		var first := true
		for how in by_how:
			var line := UIKit.rich("[color=#a09478][b]%s[/b][/color]  %s  [color=#8a8070]once you[/color] %s" % [
				"Coming up:" if first else "", " and ".join(by_how[how]), how.substr(0, 1).to_lower() + how.substr(1)])
			line.add_theme_font_size_override("normal_font_size", 18)
			line.add_theme_font_size_override("bold_font_size", 18)
			cu.add_child(line)
			first = false
		box.add_child(cu)
		box.add_child(HSeparator.new())
	for b in Content.list("buildings"):
		var id: String = b["id"]
		if not GameState.building_unlocked(id):
			continue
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
				btn.set_meta("fkey", "build:" + id)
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
			var jb := UIKit.button("Job: %s" % job.capitalize(), func(): pass, 240)
			jb.pressed.connect(func(): _open_jobs(sid, jb))
			jb.set_meta("fkey", "job:" + sid)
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
			pb.set_meta("fkey", "play:" + sid)
			row.add_child(pb)
		box.add_child(row)


## The job pop-out: every job with what it does, the current one marked and
## focused. Choosing one assigns it; B closes just the pop-out. Focus goes
## back to that survivor's job button either way.
func _open_jobs(sid: String, anchor: Button) -> void:
	_close_jobs(false)
	if not GameState.roster.has(sid):
		return
	_pop_sid = sid
	var cur: String = GameState.roster[sid].get("job", "idle")
	var blocker := Control.new()
	blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	blocker.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			_close_jobs())
	add_child(blocker)
	_pop = blocker
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blocker.add_child(dim)
	var box := UIKit.panel(Vector2(0, 0))
	blocker.add_child(box)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	box.add_child(vb)
	var who: String = str(Content.get_entry("survivors", sid).get("name", sid)).split(" ")[0]
	var title := UIKit.label("Job for %s" % who, 22, UIKit.GOLD, UIKit.heading_font)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	vb.add_child(title)
	var exp_full := GameState.expedition_count(sid) >= GameState.MAX_EXPEDITION
	var btns: Array[Button] = []
	var cur_btn: Button = null
	for j in JOBS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		vb.add_child(row)
		var nm: String = j.capitalize() + ("  (now)" if j == cur else "")
		var b := UIKit.button(nm, func(): _choose_job(sid, j), 200)
		b.name = "Job_" + j
		b.set_meta("job", j)
		var desc: String = JOB_DESC.get(j, "")
		if j == "expedition" and exp_full and cur != "expedition":
			b.disabled = true
			desc = "Only %d can come with you. Both places are taken." % GameState.MAX_EXPEDITION
		if j == cur:
			b.add_theme_color_override("font_color", UIKit.GOLD)
			b.add_theme_color_override("font_focus_color", UIKit.GOLD)
			cur_btn = b
		UIKit.speak_on_focus(b, desc)
		row.add_child(b)
		var dl := UIKit.label(desc, 17, UIKit.MUTED)
		dl.custom_minimum_size = Vector2(330, 0)
		dl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(dl)
		btns.append(b)
	vb.add_child(UIKit.prompt_line("{ui_accept} choose    {ui_cancel} back", 16))
	# the d-pad stays inside the pop-out (up/down wrap around)
	for i in btns.size():
		var b := btns[i]
		var up := btns[posmod(i - 1, btns.size())]
		var dn := btns[(i + 1) % btns.size()]
		b.focus_neighbor_top = b.get_path_to(up)
		b.focus_neighbor_bottom = b.get_path_to(dn)
		b.focus_neighbor_left = b.get_path_to(b)
		b.focus_neighbor_right = b.get_path_to(b)
		b.focus_next = b.get_path_to(dn)
		b.focus_previous = b.get_path_to(up)
	(cur_btn if cur_btn else btns[0]).grab_focus()
	# sit beside the job button (or below it if there's no room)
	box.reset_size()
	await get_tree().process_frame
	if not is_instance_valid(box) or not is_instance_valid(anchor):
		return
	box.reset_size()
	var r := anchor.get_global_rect()
	var vp := get_viewport_rect().size
	var pos := Vector2(r.end.x + 10, r.position.y - 40)
	if pos.x + box.size.x > vp.x - 8:
		pos.x = r.position.x - box.size.x - 10
	pos.x = clampf(pos.x, 8, maxf(8.0, vp.x - box.size.x - 8))
	pos.y = clampf(pos.y, 8, maxf(8.0, vp.y - box.size.y - 8))
	box.global_position = pos


func _choose_job(sid: String, job: String) -> void:
	_close_jobs(false)
	if GameState.roster.has(sid) and GameState.roster[sid].get("job", "") != job:
		GameState.req("assign_job", [sid, job])
		# a co-op guest waits for the host; show the choice right away
		if not Net.is_host():
			GameState.roster[sid]["job"] = job
	_restore_focus("job:" + sid)
	refresh(true)


## Close the pop-out; focus goes back to its survivor's job button.
func _close_jobs(refocus := true) -> void:
	var had := _pop != null
	if _pop and is_instance_valid(_pop):
		_pop.queue_free()
	_pop = null
	var sid := _pop_sid
	_pop_sid = ""
	if had and refocus:
		_restore_focus("job:" + sid)


func jobs_open() -> bool:
	return _pop != null and is_instance_valid(_pop)


func _unhandled_input(event: InputEvent) -> void:
	if jobs_open():
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
			Audio.ui("ui_back")
			_close_jobs()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("tab_next") or event.is_action_pressed("tab_prev"):
			get_viewport().set_input_as_handled()
		return
	super._unhandled_input(event)


func _best(sd: Dictionary) -> String:
	var aff: Dictionary = sd.get("affinity", {})
	var keys := aff.keys()
	keys.sort_custom(func(a, b): return float(aff[a]) > float(aff[b]))
	return ", ".join(keys.slice(0, 2))


func _defenses(box: VBoxContainer) -> void:
	UIKit.clear(box)
	var guards := mini(GameState._count_job("guard"), int(GameState.bonus("guard_slots")))
	var t := "[b]Defense[/b]  %d\n[b]Next horde[/b]  %s\n[b]Wall[/b]  %d%%\n[b]Guards[/b]  %d of %d\n" % [int(GameState.defense_rating()), GameState.horde_status_text(),
		roundi(100.0 * GameState.wall_hp / maxf(1.0, GameState.max_wall_hp())), guards, int(GameState.bonus("guard_slots"))]
	t += "\n%s\nTo repair, walk up to the damaged part of the wall. Wood comes from your backpack first, then the stash (%d in the stash)." % [GameState.wall_damage_text(), GameState.stash_count("wood")]
	var rt := UIKit.rich(t)
	rt.add_theme_font_size_override("normal_font_size", 24)
	rt.add_theme_font_size_override("bold_font_size", 24)
	box.add_child(rt)
	var rep := UIKit.button("Where is the damage?", func(): GameState.notify.emit(GameState.wall_damage_text(), "build"), 420)
	rep.set_meta("fkey", "repair")
	UIKit.speak_on_focus(rep, Narrator.line("Be home at nightfall and you fight the raid yourself. Stay away, and the walls and guards must hold on their own."))
	rep.disabled = GameState.wall_damaged_sections().is_empty()
	box.add_child(rep)


## The building level that lets the workshop make things of this tier
## ("Machine Shop").
func _tier_name(t: int) -> String:
	for b in Content.list("buildings"):
		var levels: Array = b.get("levels", [])
		for lv in levels:
			if int(lv.get("bonus", {}).get("craft_tier", 0)) >= t:
				return str(lv.get("name", "workshop"))
	return "better workshop"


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
		var d := Content.item(id)
		var what := "Make %d %s" % [gives, Content.item_name(id)]
		if d.has("capacity"):
			# a backpack: say how much more it carries
			what = "Make a %s  (+%s carry)" % [Content.item_name(id), GameState.weight_text(float(d["capacity"]))]
		if tier < req_tier:
			what += "  (needs the %s)" % _tier_name(req_tier)
		var b := UIKit.item_button(id, what, func():
			var me: String = game.local_player.survivor_id if game and game.local_player else ""
			GameState.req("craft", [id, me]), 460)
		b.disabled = tier < req_tier or not GameState.can_afford(needs)
		b.set_meta("fkey", "craft:" + id)
		UIKit.speak_on_focus(b, str(d.get("desc", "")))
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
