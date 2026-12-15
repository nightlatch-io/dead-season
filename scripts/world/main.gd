extends Node
## Top-level screen manager: title screen <-> game session.

var current: Node


func _ready() -> void:
	add_to_group("main")
	process_mode = Node.PROCESS_MODE_ALWAYS
	Net.disconnected.connect(func():
		to_title()
		GameState.notify.emit("Disconnected from the host.", "danger"))
	# command line helpers for testing: --dev-newgame, --dev-load=slot, --dev-host, --dev-join=ip
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--dev-shots="):
			to_title()
			var sh: Node = load("res://scripts/dev/screenshots.gd").new()
			add_child(sh)
			sh.call_deferred("run", a.get_slice("=", 1))
			return
		if a == "--dev-test":
			var t: Node = load("res://scripts/dev/smoke_test.gd").new()
			add_child(t)
			t.call_deferred("run")
			return
		if a == "--dev-newgame":
			new_game("mara", "--dev-host" in args)
			return
		if a.begins_with("--dev-load="):
			load_and_start(a.get_slice("=", 1))
			return
		if a.begins_with("--dev-join="):
			to_title()
			Net.join_game(a.get_slice("=", 1))
			return
	to_title()


func _swap(n: Node) -> void:
	get_tree().paused = false
	if current and is_instance_valid(current):
		current.queue_free()
	current = n
	add_child(n)


func to_title() -> void:
	Net.leave()
	GameState.active = false
	_swap(TitleScreen.new())


func new_game(survivor_id: String, host_coop := false) -> void:
	Net.leave()
	GameState.new_game(survivor_id)
	SaveSystem.play_time = 0.0
	SaveSystem.pending_load = {}
	if host_coop:
		var err := Net.host_game(Net.DEFAULT_PORT, true)
		if err != "":
			GameState.notify.emit(err, "danger")
	_start(true)


func load_and_start(slot: String) -> void:
	Net.leave()
	if not SaveSystem.load_game(slot):
		GameState.notify.emit("That save could not be read.", "danger")
		return
	_start(true)


func start_game_client() -> void:
	_start(false)


func _start(as_host: bool) -> void:
	var g := Game.new()
	_swap(g)
	if as_host:
		g.start_host()
	else:
		g.start_client()
