class_name LobbyPanel
extends Control
## Join a co-op game: games on your LAN appear automatically, or type an
## address for internet play.

var lan_list: VBoxContainer
var ip_edit: LineEdit
var port_edit: LineEdit
var status: Label
var join_btn: Button


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.015, 0.01, 0.85)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var p := UIKit.panel(Vector2(900, 0))
	center.add_child(p)
	var vb := VBoxContainer.new()
	p.add_child(vb)
	vb.add_child(UIKit.heading("Join Co-op", 38))
	vb.add_child(UIKit.label("Linux and Windows players can play together. To host, start or load a game and choose 'Open to co-op' (or 'Open Game to Co-op' in the pause menu).", 18, UIKit.MUTED))
	vb.add_child(UIKit.label("Games on your network", 22, UIKit.GOLD, UIKit.heading_font))
	lan_list = VBoxContainer.new()
	vb.add_child(lan_list)
	vb.add_child(UIKit.label("Join by address", 22, UIKit.GOLD, UIKit.heading_font))
	var hb := HBoxContainer.new()
	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "IP address or host name"
	ip_edit.custom_minimum_size = Vector2(420, 44)
	ip_edit.text = "127.0.0.1"
	hb.add_child(ip_edit)
	port_edit = LineEdit.new()
	port_edit.text = str(Net.DEFAULT_PORT)
	port_edit.custom_minimum_size = Vector2(120, 44)
	hb.add_child(port_edit)
	join_btn = UIKit.button("Join", func(): _join(ip_edit.text.strip_edges(), int(port_edit.text)), 160)
	hb.add_child(join_btn)
	vb.add_child(hb)
	var nl := HBoxContainer.new()
	nl.add_child(UIKit.label("Your name:", 20))
	var ne := LineEdit.new()
	ne.text = str(Settings.get_val("player_name", ""))
	ne.custom_minimum_size = Vector2(300, 40)
	ne.text_changed.connect(func(t):
		Settings.data["player_name"] = t
		Settings.save_settings())
	nl.add_child(ne)
	vb.add_child(nl)
	status = UIKit.label("", 18, Color(0.9, 0.7, 0.5))
	vb.add_child(status)
	vb.add_child(UIKit.button("Back", _close))
	Net.start_listening()
	Net.lan_games_changed.connect(_fill)
	Net.join_failed.connect(func(r): status.text = r)
	_fill()
	# start on the first game found, else on Join (the address is filled in)
	if get_viewport().gui_get_focus_owner() == null or not is_ancestor_of(get_viewport().gui_get_focus_owner()):
		join_btn.grab_focus.call_deferred()
	UIKit.trap_focus(self)


func _fill() -> void:
	UIKit.clear(lan_list)
	if Net.lan_games.is_empty():
		lan_list.add_child(UIKit.label("Searching the local network...", 18, UIKit.MUTED))
	for k in Net.lan_games.keys():
		var g: Dictionary = Net.lan_games[k]
		var b := UIKit.button("%s's homestead  -  %s day %s  -  %d/%d players  (%s)" % [g.get("name", "?"), g.get("season", ""), str(g.get("day", "?")), int(g.get("players", 1)), int(g.get("max", 4)), k],
			func(): _join(str(g["ip"]), int(g.get("port", Net.DEFAULT_PORT))), 840)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		lan_list.add_child(b)
	# a list refresh must not drop the controller: keep focus inside the panel
	var f := get_viewport().gui_get_focus_owner()
	if f == null or not is_ancestor_of(f) or lan_list.is_ancestor_of(f):
		if lan_list.get_children().any(func(c): return c is Button and not c.is_queued_for_deletion()):
			UIKit.focus_first(lan_list)
		elif join_btn:
			join_btn.grab_focus.call_deferred()


func _join(ip: String, port: int) -> void:
	if ip == "":
		status.text = "Enter an address."
		return
	status.text = "Connecting to %s:%d..." % [ip, port]
	var err := Net.join_game(ip, port)
	if err != "":
		status.text = err


func _close() -> void:
	Net.stop_listening()
	Audio.ui("ui_back")
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()
