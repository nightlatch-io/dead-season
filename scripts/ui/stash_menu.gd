class_name StashMenu
extends GameMenu
## Move goods between your backpack and the homestead stash.

var left: VBoxContainer
var right: VBoxContainer
var focused := ""
var focused_side := ""
var _hint: RichTextLabel
const HINT := {
	"pack": "{ui_accept} store one in the stash    {ui_alt} store all of it    {ui_alt2} store everything    {ui_cancel} close",
	"stash": "{ui_accept} take one into your backpack    {ui_alt} take all you can carry    {ui_cancel} close",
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
		col.add_child(UIKit.label("Select an item to store it in the stash." if side == "pack" else "Select an item to take it into your backpack.", 17, UIKit.MUTED))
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
	body.add_child(UIKit.button("Store everything in the stash", _deposit_all))
	_fill()
	GameState.stash_changed.connect(func(): if is_inside_tree(): call_deferred("_fill", true))


func _fill(keep := false) -> void:
	UIKit.clear(left)
	UIKit.clear(right)
	var p := me()
	var pack: Dictionary = p.state().get("pack", {})
	left.add_child(UIKit.label("%.1f / %.0f kg" % [p.pack_weight(), p.pack_capacity()], 16, UIKit.MUTED))
	var pk := pack.keys()
	pk.sort()
	for it in pk:
		_row(left, it, int(pack[it]), "pack")
	for it in GameState.all_stash_items():
		_row(right, it, GameState.stash_count(it), "stash")
	if keep:
		UIKit.focus_first(left if focused_side == "pack" else right)


## One row: the item (select it to move one) and a button that moves all of
## it, labelled with which way it goes.
func _row(box: VBoxContainer, it: String, n: int, side: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var b := UIKit.item_button(it, "%s  ×%d" % [Content.item_name(it), n], func(): _move(it, side, 1), 370)
	b.tooltip_text = "Store one in the stash" if side == "pack" else "Take one into your backpack"
	b.focus_entered.connect(func():
		focused = it
		focused_side = side
		_hint.text = "[center]%s[/center]" % UIKit.prompts(HINT[side], 27))
	row.add_child(b)
	var all := UIKit.button("Store all" if side == "pack" else "Take all", func(): _move(it, side, 9999), 122)
	all.focus_mode = Control.FOCUS_NONE   # A/X on the item cover the controller
	all.tooltip_text = "Store all of it in the stash" if side == "pack" else "Take as many as you can carry"
	row.add_child(all)
	box.add_child(row)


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
		var n := mini(count, GameState.stash_count(it))
		var unit := float(Content.item(it).get("weight", 0.5))
		if unit > 0:
			n = mini(n, int(floor((p.pack_capacity() - p.pack_weight()) / unit)))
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
	if event.is_action_pressed("ui_alt") and focused != "":
		_move(focused, focused_side, 9999)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_alt2"):
		_deposit_all()
		get_viewport().set_input_as_handled()
		return
	super(event)
