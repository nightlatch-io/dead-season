extends Node
## Co-op networking over ENet (UDP). Works on LAN (with automatic discovery)
## and over the internet (direct IP, optional UPnP port mapping). Linux and
## Windows builds speak the same protocol. The host is authoritative for the
## world (GameState, zombies, loot); each client is authoritative for its own
## survivor's movement, needs and backpack.

signal peer_joined(id: int, name: String)
signal peer_left(id: int)
signal joined_ok
signal join_failed(reason: String)
signal disconnected
signal lan_games_changed
signal upnp_result(text: String)

const DEFAULT_PORT := 24600
const DISCOVERY_PORT := 24601
const PROTOCOL := "deadseason-1"
const MAX_PLAYERS := 4

var peers: Dictionary = {}          # id -> {name}
var lan_games: Dictionary = {}      # "ip:port" -> {name, players, time}
var _disc_send: PacketPeerUDP
var _disc_recv: PacketPeerUDP
var _disc_timer := 0.0
var _upnp: UPNP
var _upnp_thread: Thread
var hosting_port := DEFAULT_PORT


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): join_failed.emit("Could not reach the host."); _reset())
	multiplayer.server_disconnected.connect(func(): _reset(); disconnected.emit())
	GameState.notify.connect(_relay_notify)


func is_host() -> bool:
	return multiplayer.is_server()


func is_online() -> bool:
	return multiplayer.multiplayer_peer is ENetMultiplayerPeer and \
		multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func my_id() -> int:
	return multiplayer.get_unique_id()


func player_name(id: int) -> String:
	if id == my_id():
		return Settings.get_val("player_name", "You")
	return peers.get(id, {}).get("name", "Player %d" % id)


# ------------------------------------------------------------------ session

func host_game(port := DEFAULT_PORT, try_upnp := false) -> String:
	_reset()
	var p := ENetMultiplayerPeer.new()
	var err := p.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		return "Could not open port %d (error %d). Is another game running?" % [port, err]
	p.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	multiplayer.multiplayer_peer = p
	hosting_port = port
	peers = {}
	_start_discovery_broadcast()
	if try_upnp:
		_upnp_thread = Thread.new()
		_upnp_thread.start(_upnp_map.bind(port))
	return ""


func join_game(address: String, port := DEFAULT_PORT) -> String:
	_reset()
	var p := ENetMultiplayerPeer.new()
	var err := p.create_client(address, port)
	if err != OK:
		return "Could not start connection (error %d)." % err
	p.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	multiplayer.multiplayer_peer = p
	return ""


func leave() -> void:
	_reset()


func _reset() -> void:
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	peers.clear()
	_stop_discovery()
	if _upnp:
		_upnp.delete_port_mapping(hosting_port, "UDP")
		_upnp = null


func _upnp_map(port: int) -> void:
	var u := UPNP.new()
	var err := u.discover(2000, 2, "InternetGatewayDevice")
	var msg := ""
	if err != OK or u.get_gateway() == null or not u.get_gateway().is_valid_gateway():
		msg = "UPnP: no compatible router found. Forward UDP port %d manually for internet play." % port
	elif u.add_port_mapping(port, port, "Dead Season", "UDP") == UPNP.UPNP_RESULT_SUCCESS:
		_upnp = u
		msg = "UPnP: port %d open. Friends can join at %s:%d" % [port, u.query_external_address(), port]
	else:
		msg = "UPnP: router refused the mapping. Forward UDP port %d manually." % port
	call_deferred("_emit_upnp", msg)


func _emit_upnp(msg: String) -> void:
	upnp_result.emit(msg)
	if _upnp_thread:
		_upnp_thread.wait_to_finish()
		_upnp_thread = null


func _on_peer_connected(id: int) -> void:
	if is_host():
		pass  # wait for _hello with name/version


func _on_peer_disconnected(id: int) -> void:
	var name: String = player_name(id)
	peers.erase(id)
	if is_host():
		GameState.players.erase(id)
		GameState.mark_dirty()
		GameState.notify.emit("%s left the game." % name, "net")
	peer_left.emit(id)


func _on_connected() -> void:
	_hello.rpc_id(1, Settings.get_val("player_name", "Survivor"), PROTOCOL, SaveSystem.GAME_VERSION)


@rpc("any_peer", "reliable")
func _hello(name: String, protocol: String, version: String) -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	if protocol != PROTOCOL:
		_rejected.rpc_id(id, "Version mismatch: host runs %s (%s)." % [SaveSystem.GAME_VERSION, PROTOCOL])
		return
	if not GameState.active:
		_rejected.rpc_id(id, "The host is not in a game yet.")
		return
	peers[id] = {"name": name}
	# give the newcomer a free survivor (they can switch at the planning table)
	for sid in GameState.living_survivors():
		if GameState.survivor_controlled_by(sid) == 0 and GameState.roster[sid]["job"] != "expedition":
			GameState.players[id] = sid
			break
	if not GameState.players.has(id):
		for sid in GameState.living_survivors():
			if GameState.survivor_controlled_by(sid) == 0:
				GameState.players[id] = sid
				break
	var game := get_tree().get_first_node_in_group("game_world")
	var snapshot: Dictionary = game.net_snapshot() if game else {}
	_welcome.rpc_id(id, GameState.to_dict(), GameState.current_area, snapshot, _peer_names())
	_peer_list.rpc(_peer_names())
	GameState.notify.emit("%s joined the homestead." % name, "net")
	peer_joined.emit(id, name)


func _peer_names() -> Dictionary:
	var d := {1: Settings.get_val("player_name", "Host")}
	for id in peers.keys():
		d[id] = peers[id]["name"]
	return d


@rpc("authority", "reliable")
func _rejected(reason: String) -> void:
	join_failed.emit(reason)
	_reset()


@rpc("authority", "reliable")
func _peer_list(names: Dictionary) -> void:
	for id in names.keys():
		if int(id) != my_id():
			peers[int(id)] = {"name": names[id]}


@rpc("authority", "reliable")
func _welcome(state: Dictionary, area: String, snapshot: Dictionary, names: Dictionary) -> void:
	_peer_list(names)
	GameState.from_dict(state, true)
	GameState.current_area = area
	SaveSystem.pending_load = {"net_snapshot": snapshot}
	joined_ok.emit()
	var main := get_tree().get_first_node_in_group("main")
	if main:
		main.start_game_client()


# ------------------------------------------------------------------ world state

func broadcast_time(day: int, minute: float, weather: String) -> void:
	if is_online() and is_host():
		_time.rpc(day, minute, weather)


@rpc("authority", "unreliable_ordered")
func _time(day: int, minute: float, weather: String) -> void:
	var old_night := GameState.is_night()
	GameState.day = day
	GameState.minute = minute
	if weather != GameState.weather:
		GameState.weather = weather
		GameState.weather_changed.emit(weather)
	GameState.time_changed.emit(day, minute)
	if GameState.is_night() and not old_night:
		GameState.nightfall.emit()


func broadcast_state(state: Dictionary) -> void:
	if is_online() and is_host():
		_state.rpc(state)


@rpc("authority", "reliable")
func _state(state: Dictionary) -> void:
	GameState.from_dict(state, true)


func broadcast_event(kind: String, data: Dictionary) -> void:
	if is_online() and is_host():
		_event.rpc(kind, data)


@rpc("authority", "reliable")
func _event(kind: String, data: Dictionary) -> void:
	match kind:
		"dusk_warning": GameState.dusk_warning.emit()
		"dawn": GameState.dawn.emit(data)
		"season": GameState.season_changed.emit(Content.season_list()[int(data.get("index", 0))])
		"victory": GameState.victory.emit()
		"build_done", "build_started": GameState.buildings_changed.emit()
	var game := get_tree().get_first_node_in_group("game_world")
	if game and game.has_method("on_net_event"):
		game.on_net_event(kind, data)


func _relay_notify(text: String, kind: String) -> void:
	if is_online() and is_host():
		_notify.rpc(text, kind)


@rpc("authority", "reliable")
func _notify(text: String, kind: String) -> void:
	GameState.notify.emit(text, kind)


func request_host(method: String, args: Array) -> void:
	_request.rpc_id(1, method, args)


@rpc("any_peer", "reliable")
func _request(method: String, args: Array) -> void:
	if not is_host():
		return
	if method in GameState.ALLOWED_REQUESTS:
		if method == "claim_survivor":
			args = [multiplayer.get_remote_sender_id(), args[1] if args.size() > 1 else args[0]]
		GameState.callv(method, args)


func send_survivor_to_owner(sid: String) -> void:
	var owner := GameState.survivor_controlled_by(sid)
	if owner > 1 and is_online():
		_survivor_update.rpc_id(owner, sid, GameState.roster[sid])


@rpc("authority", "reliable")
func _survivor_update(sid: String, state: Dictionary) -> void:
	GameState.roster[sid] = state
	GameState.roster_changed.emit()
	var game := get_tree().get_first_node_in_group("game_world")
	if game and game.has_method("on_local_survivor_updated"):
		game.on_local_survivor_updated()


# ------------------------------------------------------------------ gameplay relays (all forward to the game world)

func _game() -> Node:
	return get_tree().get_first_node_in_group("game_world")


func send_player_state(state: Dictionary) -> void:
	if is_online():
		_player_state.rpc(state)


@rpc("any_peer", "unreliable_ordered")
func _player_state(state: Dictionary) -> void:
	var g := _game()
	if g:
		g.apply_remote_player(multiplayer.get_remote_sender_id(), state)


func change_area(area_id: String, arrive: Vector2) -> void:
	if is_online() and is_host():
		_change_area.rpc(area_id, arrive)


@rpc("authority", "reliable")
func _change_area(area_id: String, arrive: Vector2) -> void:
	var g := _game()
	if g:
		g.load_area(area_id, arrive)


func zombie_spawned(zname: String, enemy_id: String, pos: Vector3) -> void:
	if is_online() and is_host():
		_zombie_spawned.rpc(zname, enemy_id, pos)


@rpc("authority", "reliable")
func _zombie_spawned(zname: String, enemy_id: String, pos: Vector3) -> void:
	var g := _game()
	if g:
		g.spawn_zombie_local(zname, enemy_id, pos)


func zombies_sync(data: Array) -> void:
	if is_online() and is_host():
		_zombies_sync.rpc(data)


@rpc("authority", "unreliable_ordered")
func _zombies_sync(data: Array) -> void:
	var g := _game()
	if g:
		g.apply_zombie_sync(data)


func damage_zombie(zname: String, amount: float, dir: Vector3, knock: float) -> void:
	if is_host():
		var g := _game()
		if g:
			g.damage_zombie_host(zname, amount, dir, knock, my_id())
	else:
		_damage_zombie.rpc_id(1, zname, amount, dir, knock)


@rpc("any_peer", "reliable")
func _damage_zombie(zname: String, amount: float, dir: Vector3, knock: float) -> void:
	var g := _game()
	if g and is_host():
		g.damage_zombie_host(zname, amount, dir, knock, multiplayer.get_remote_sender_id())


func zombie_died(zname: String, pos: Vector3) -> void:
	if is_online() and is_host():
		_zombie_died.rpc(zname, pos)


@rpc("authority", "reliable")
func _zombie_died(zname: String, pos: Vector3) -> void:
	var g := _game()
	if g:
		g.kill_zombie_local(zname, pos)


func hit_player(peer: int, amount: float, from: Vector3) -> void:
	if peer == my_id():
		var g := _game()
		if g:
			g.local_player_hit(amount, from)
	elif is_online():
		_hit_player.rpc_id(peer, amount, from)


@rpc("authority", "reliable")
func _hit_player(amount: float, from: Vector3) -> void:
	var g := _game()
	if g:
		g.local_player_hit(amount, from)


func request_loot(cid: String) -> void:
	if is_host():
		var g := _game()
		if g:
			g.host_open_container(cid, my_id())
	else:
		_request_loot.rpc_id(1, cid)


@rpc("any_peer", "reliable")
func _request_loot(cid: String) -> void:
	var g := _game()
	if g and is_host():
		g.host_open_container(cid, multiplayer.get_remote_sender_id())


func send_loot(peer: int, cid: String, items: Dictionary) -> void:
	if peer == my_id():
		var g := _game()
		if g:
			g.receive_loot(cid, items)
	else:
		_send_loot.rpc_id(peer, cid, items)


@rpc("authority", "reliable")
func _send_loot(cid: String, items: Dictionary) -> void:
	var g := _game()
	if g:
		g.receive_loot(cid, items)


func container_looted(cid: String) -> void:
	if is_online() and is_host():
		_container_looted.rpc(cid)


@rpc("authority", "reliable")
func _container_looted(cid: String) -> void:
	var g := _game()
	if g:
		g.mark_container_visual(cid)


func fx(kind: String, pos: Vector3, dir: Vector3) -> void:
	if is_online():
		_fx.rpc(kind, pos, dir)


@rpc("any_peer", "unreliable")
func _fx(kind: String, pos: Vector3, dir: Vector3) -> void:
	var g := _game()
	if g:
		g.play_fx(kind, pos, dir, false)


# ------------------------------------------------------------------ LAN discovery

func _start_discovery_broadcast() -> void:
	_disc_send = PacketPeerUDP.new()
	_disc_send.set_broadcast_enabled(true)
	_disc_send.set_dest_address("255.255.255.255", DISCOVERY_PORT)


func start_listening() -> void:
	stop_listening()
	_disc_recv = PacketPeerUDP.new()
	if _disc_recv.bind(DISCOVERY_PORT) != OK:
		_disc_recv = null
	lan_games.clear()


func stop_listening() -> void:
	if _disc_recv:
		_disc_recv.close()
		_disc_recv = null


func _stop_discovery() -> void:
	if _disc_send:
		_disc_send.close()
		_disc_send = null


func _process(delta: float) -> void:
	if _disc_send and is_host():
		_disc_timer -= delta
		if _disc_timer <= 0.0:
			_disc_timer = 1.0
			var msg := JSON.stringify({"proto": PROTOCOL, "name": Settings.get_val("player_name", "Host"),
				"port": hosting_port, "players": peers.size() + 1, "max": MAX_PLAYERS,
				"day": GameState.day, "season": GameState.season().get("name", "")})
			_disc_send.put_packet(msg.to_utf8_buffer())
	if _disc_recv:
		var changed := false
		while _disc_recv.get_available_packet_count() > 0:
			var pkt := _disc_recv.get_packet()
			var ip := _disc_recv.get_packet_ip()
			var j = JSON.parse_string(pkt.get_string_from_utf8())
			if j is Dictionary and j.get("proto") == PROTOCOL:
				j["ip"] = ip
				j["time"] = Time.get_ticks_msec()
				lan_games["%s:%d" % [ip, int(j.get("port", DEFAULT_PORT))]] = j
				changed = true
		for k in lan_games.keys():
			if Time.get_ticks_msec() - int(lan_games[k]["time"]) > 4000:
				lan_games.erase(k)
				changed = true
		if changed:
			lan_games_changed.emit()


func _exit_tree() -> void:
	if _upnp_thread:
		_upnp_thread.wait_to_finish()
