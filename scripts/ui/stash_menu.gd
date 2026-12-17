class_name StashMenu
extends GameMenu
## Move goods between your backpack and the homestead stash.

var left: VBoxContainer
var right: VBoxContainer
var focused := ""
var focused_side := ""
var _hint: RichTextLabel
var _focused_index := 0
var _store_all_btn: Button
var _focus_on_all := false        # the controller was on a row's Take all / Store all
var _pop: Control = null          # the "how many?" box, while it's open
var _pop_slider: HSlider
var _pop_item := ""
var _pop_side := ""
const HINT := {
	"pack": "{ui_accept} store: choose how many    {ui_alt} store all of it    {ui_alt2} store everything    {ui_cancel} close",
	"stash": "{ui_accept} take: choose how many    {ui_alt} take all you can carry    {ui_cancel} close",
	"pop": "left / right: how many    {ui_accept} confirm    {ui_alt} all    {ui_cancel} cancel",
}


func min_size() -> Vector2:
	return Vector2(1100, 0)


func build() -> void:
	body.add_child(UIKit.heading("Homestead Stash", 34))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 24)
	body.add_child(hb)
	for side in ["pack", "stash"]:
		var col := VBoxContainer.new()
		col.custom_minimum_size = Vector2(520, 540)
		hb.add_child(col)
		col.add_child(UIKit.label("Your backpack" if side == "pack" else "Stash", 24, UIKit.GOLD, UIKit.heading_font))
		col.add_child(UIKit.label("Select an item to store some in the stash." if side == "pack" else "Select an item to take some into your backpack.", 17, UIKit.MUTED))
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(520, 480)
		sc.follow_focus = true
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		col.add_child(sc)
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(vb)
		if side == "pack":
			left = vb
		else:
			right = vb
	_hint = UIKit.prompt_line(HINT["stash"], 17)
	body.add_child(_hint)
	_store_all_btn = UIKit.button("Store everything in the stash", _deposit_all)
	body.add_child(_store_all_btn)
	_fill()
	GameState.stash_changed.connect(func(): if is_inside_tree(): call_deferred("_fill", true))
	# while the "how many?" box is open, the controller stays inside it
	get_viewport().gui_focus_changed.connect(func(c: Control):
		if _pop and is_instance_valid(_pop) and _pop_slider and c != null and not _pop.is_ancestor_of(c):
			_pop_slider.call_deferred("grab_focus"))


func _fill(keep := false) -> void:
	UIKit.clear(left)
	UIKit.clear(right)
	var p := me()
	var pack: Dictionary = p.state().get("pack", {})
	left.add_child(UIKit.label(UIKit.weight_pair(p.pack_weight(), p.pack_capacity()), 16, UIKit.MUTED))
	var pk := pack.keys()
	pk.sort()
	for it in pk:
		_row(left, it, int(pack[it]), "pack")
	for it in GameState.all_stash_items():
		_row(right, it, GameState.stash_count(it), "stash")
	if keep:
		_refocus()


## After the lists are rebuilt, keep the controller somewhere useful: the same
## item on the same side if it's still there, else the row where it was, else
## the other list (e.g. after storing everything the backpack is empty).
func _refocus() -> void:
	if _pop:
		return   # the "how many?" box has the controller
	var box: VBoxContainer = left if focused_side == "pack" else right
	var other: VBoxContainer = right if focused_side == "pack" else left
	var btns := _item_buttons(box)
	for b in btns:
		if b.get_meta("item", "") == focused:
			var target: Button = b
			if _focus_on_all and b.get_parent().get_child_count() > 1:
				target = b.get_parent().get_child(1)
			target.call_deferred("grab_focus")
			return
	if not btns.is_empty():
		btns[clampi(_focused_index, 0, btns.size() - 1)].call_deferred("grab_focus")
		return
	var ob := _item_buttons(other)
	if not ob.is_empty():
		ob[0].call_deferred("grab_focus")
	elif _store_all_btn:
		_store_all_btn.call_deferred("grab_focus")


func _item_buttons(box: VBoxContainer) -> Array:
	var out := []
	for row in box.get_children():
		if row.is_queued_for_deletion():
			continue   # the old rows, still in the tree until the frame ends
		for c in row.get_children():
			if c is Button and c.has_meta("item"):
				out.append(c)
	return out


## One row: the item (select it to choose how many to move) and a button that
## moves all of it, labelled with which way it goes. Both can be reached with
## the controller: left/right walks backpack item > Store all > stash item >
## Take all.
func _row(box: VBoxContainer, it: String, n: int, side: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var b := UIKit.item_button(it, "%s  ×%d" % [Content.item_name(it), n], func(): pass, 370)
	b.pressed.connect(func(): _ask_amount(b, it, side))
	b.tooltip_text = "Choose how many to store in the stash" if side == "pack" else "Choose how many to take into your backpack"
	b.set_meta("item", it)
	var idx := box.get_child_count()
	var on_focus := func(on_all: bool):
		focused = it
		focused_side = side
		_focus_on_all = on_all
		_focused_index = idx - (1 if side == "pack" else 0)
		_hint.text = "[center]%s[/center]" % UIKit.prompts(HINT[side], 27)
	b.focus_entered.connect(on_focus.bind(false))
	row.add_child(b)
	var all := UIKit.button("Store all" if side == "pack" else "Take all", func(): _move(it, side, 9999), 122)
	all.set_meta("all_of", it)
	all.tooltip_text = "Store all of it in the stash" if side == "pack" else "Take as many as you can carry"
	all.focus_entered.connect(on_focus.bind(true))
	row.add_child(all)
	box.add_child(row)


## How many of this item can move that way right now.
func _max_movable(it: String, side: String) -> int:
	var p := me()
	if side == "pack":
		return int(p.state()["pack"].get(it, 0))
	var n := GameState.stash_count(it)
	if Content.item(it).get("category") == "weapon":
		n = mini(n, 1)   # weapons one at a time (each takes a slot)
	var unit := float(Content.item(it).get("weight", 0.5))
	if unit > 0:
		n = mini(n, int(floor((p.pack_capacity() - p.pack_weight()) / unit + 0.0001)))
	return maxi(n, 0)


## The small "how many?" box above the item: a slider, Half (split the
## stack), All, then confirm or cancel.
func _ask_amount(b: Button, it: String, side: String) -> void:
	var cap := _max_movable(it, side)
	if cap <= 0:
		_move(it, side, 1)   # says why (no room)
		return
	if cap == 1:
		_move(it, side, 1)   # nothing to choose
		return
	var have := int(me().state()["pack"].get(it, 0)) if side == "pack" else GameState.stash_count(it)
	_close_amount()
	_pop_item = it
	_pop_side = side
	var take := side == "stash"
	var blocker := Control.new()
	blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	blocker.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			_close_amount())
	add_child(blocker)
	_pop = blocker
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blocker.add_child(dim)
	var box := UIKit.panel(Vector2(460, 0))
	blocker.add_child(box)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	box.add_child(vb)
	var title := UIKit.label(("Take how many %s?" if take else "Store how many %s?") % Content.item_name(it), 22, UIKit.GOLD, UIKit.heading_font)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	var amt := UIKit.label("", 30)
	amt.autowrap_mode = TextServer.AUTOWRAP_OFF
	amt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(amt)
	var sl := HSlider.new()
	sl.min_value = 1
	sl.max_value = cap
	sl.step = 1
	sl.value = 1
	sl.custom_minimum_size = Vector2(420, 32)
	sl.focus_mode = Control.FOCUS_ALL
	vb.add_child(sl)
	_pop_slider = sl
	if cap < have and take:
		var carry := UIKit.label("You can carry %d of the %d." % [cap, have], 16, UIKit.MUTED)
		carry.autowrap_mode = TextServer.AUTOWRAP_OFF
		carry.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(carry)
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 8)
	row1.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(row1)
	var half := UIKit.button("Split stack (half)", func(): sl.value = clampi(int(ceil(have / 2.0)), 1, cap), 220)
	row1.add_child(half)
	var all := UIKit.button("All (%d)" % cap, func(): sl.value = cap, 180)
	row1.add_child(all)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(row2)
	var ok := UIKit.button("", _confirm_amount, 220)
	row2.add_child(ok)
	var cancel := UIKit.button("Cancel", _close_amount, 180)
	row2.add_child(cancel)
	# the d-pad moves only inside the box (it floats over the lists)
	_link(sl, sl, half, sl, sl)
	_link(half, sl, ok, half, all)
	_link(all, sl, cancel, half, all)
	_link(ok, half, ok, ok, cancel)
	_link(cancel, all, cancel, ok, cancel)
	var upd := func(_v := 0.0):
		amt.text = "%d  of  %d" % [int(sl.value), have]
		ok.text = ("Take %d" if take else "Store %d") % int(sl.value)
	sl.value_changed.connect(upd)
	upd.call()
	_hint.text = "[center]%s[/center]" % UIKit.prompts(HINT["pop"], 27)
	sl.grab_focus()
	# sit just above the item (below it if there's no room above)
	box.reset_size()
	await get_tree().process_frame
	if is_instance_valid(box):
		box.reset_size()
	if not is_instance_valid(box) or not is_instance_valid(b):
		return
	var r := b.get_global_rect()
	var pos := Vector2(r.position.x + (r.size.x - box.size.x) * 0.5, r.position.y - box.size.y - 8)
	if pos.y < 8:
		pos.y = r.end.y + 8
	var vp := get_viewport_rect().size
	pos.x = clampf(pos.x, 8, vp.x - box.size.x - 8)
	pos.y = clampf(pos.y, 8, vp.y - box.size.y - 8)
	box.global_position = pos


## Pin a control's d-pad neighbours (up, down, left, right).
func _link(c: Control, up: Control, down: Control, l: Control, r: Control) -> void:
	c.focus_neighbor_top = c.get_path_to(up)
	c.focus_neighbor_bottom = c.get_path_to(down)
	c.focus_neighbor_left = c.get_path_to(l)
	c.focus_neighbor_right = c.get_path_to(r)
	c.focus_next = c.get_path_to(down)
	c.focus_previous = c.get_path_to(up)


func _confirm_amount() -> void:
	if _pop == null:
		return
	var n := int(_pop_slider.value)
	var it := _pop_item
	var side := _pop_side
	_close_amount()
	_move(it, side, n)


func _close_amount() -> void:
	if _pop and is_instance_valid(_pop):
		_pop.queue_free()
	var had := _pop != null
	_pop = null
	_pop_slider = null
	if had:
		_hint.text = "[center]%s[/center]" % UIKit.prompts(HINT[focused_side if focused_side != "" else "stash"], 27)
		_refocus()


func _move(it: String, side: String, count: int) -> void:
	var p := me()
	if side == "pack":
		var pack: Dictionary = p.state()["pack"]
		var n := mini(count, int(pack.get(it, 0)))
		if n <= 0:
			return
		pack[it] = int(pack[it]) - n
		if pack[it] <= 0:
			pack.erase(it)
		GameState.req("deposit_pack", [p.survivor_id, {it: n}])
	else:
		var n := mini(count, _max_movable(it, side))
		if n <= 0:
			GameState.notify.emit("No room in your pack.", "warn")
			return
		GameState.req("take_from_stash", [p.survivor_id, it, n])
		if Content.item(it).get("category") == "weapon":
			p.refresh_weapon()
	call_deferred("_fill", true)


func _deposit_all() -> void:
	var p := me()
	var pack: Dictionary = p.state()["pack"]
	var dep := pack.duplicate()
	pack.clear()
	GameState.req("deposit_pack", [p.survivor_id, dep])
	call_deferred("_fill", true)


func _unhandled_input(event: InputEvent) -> void:
	if _pop:
		# the "how many?" box is open: it gets the controller, the menu doesn't
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
			_close_amount()
		elif event.is_action_pressed("ui_accept"):
			_confirm_amount()
		elif event.is_action_pressed("ui_alt") and _pop_slider:
			_pop_slider.value = _pop_slider.max_value
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_alt") and focused != "":
		_move(focused, focused_side, 9999)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_alt2"):
		_deposit_all()
		get_viewport().set_input_as_handled()
		return
	super(event)
