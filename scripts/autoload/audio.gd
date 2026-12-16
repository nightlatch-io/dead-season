extends Node
## Music (cross-fading) and one-shot sound effects. A mood ("title",
## "homestead", "town", "night", "raid") can have several tracks:
## res://assets/music/music_<mood>.ogg, music_<mood>_2.ogg, ... One plays, then
## a stretch of silence, then another from the same mood. A mod can override
## any of them with user://mods/<mod>/audio/<same name>.(ogg|wav).

var _players: Array[AudioStreamPlayer] = []
var _active := 0
var current := ""
var _cache: Dictionary = {}
var _sfx_pool: Array[AudioStreamPlayer] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus in ["Music", "SFX", "UI", "Voice"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master")
	# a little room reverb on effects
	var sfx_i := AudioServer.get_bus_index("SFX")
	if AudioServer.get_bus_effect_count(sfx_i) == 0:
		var rv := AudioEffectReverb.new()
		rv.room_size = 0.5
		rv.wet = 0.07
		rv.dry = 1.0
		AudioServer.add_bus_effect(sfx_i, rv)
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Music"
		p.volume_db = -80
		add_child(p)
		_players.append(p)
		p.finished.connect(_on_track_end.bind(p))
	for i in 12:
		var s := AudioStreamPlayer.new()
		s.bus = "SFX"
		add_child(s)
		_sfx_pool.append(s)
	Settings._apply_audio()


func _load_stream(name: String) -> AudioStream:
	if _cache.has(name):
		return _cache[name]
	var stream: AudioStream = null
	# mod overrides first
	for root in Content.mod_dirs():
		var d := DirAccess.open(root)
		if d == null:
			continue
		for sub in d.get_directories():
			for ext in ["ogg", "wav"]:
				var p := root.path_join(sub).path_join("audio").path_join("%s.%s" % [name, ext])
				if FileAccess.file_exists(p):
					stream = AudioStreamOggVorbis.load_from_file(p) if ext == "ogg" else AudioStreamWAV.load_from_file(p)
	if stream == null:
		for base in ["res://assets/music/%s.ogg" % name, "res://assets/audio/%s.ogg" % name, "res://assets/audio/%s.wav" % name]:
			if ResourceLoader.exists(base):
				stream = load(base)
				break
	# music tracks play once; _on_track_end picks the next one after a pause
	if stream is AudioStreamWAV and name.begins_with("music_"):
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	elif stream is AudioStreamOggVorbis and name.begins_with("music_"):
		stream.loop = false
	_cache[name] = stream
	return stream


var _last_variant := {}
var _gap_timer: SceneTreeTimer


func _variants(track: String) -> Array:
	var out := []
	for i in range(1, 7):
		var n := "music_" + track + ("" if i == 1 else "_%d" % i)
		if _load_stream(n) != null:
			out.append(n)
	return out


func _pick(track: String) -> AudioStream:
	var v := _variants(track)
	if v.is_empty():
		return null
	var choice: String = v[randi() % v.size()]
	if v.size() > 1:
		while choice == _last_variant.get(track, ""):
			choice = v[randi() % v.size()]
	_last_variant[track] = choice
	return _load_stream(choice)


func play_music(track: String, fade := 2.5) -> void:
	if track == current:
		return
	current = track
	_crossfade(_pick(track) if track != "" else null, fade)


func _crossfade(stream: AudioStream, fade: float) -> void:
	var old := _players[_active]
	_active = 1 - _active
	var nxt := _players[_active]
	var tw := create_tween().set_parallel(true)
	tw.tween_property(old, "volume_db", -80.0, fade).set_trans(Tween.TRANS_SINE)
	if stream:
		nxt.stream = stream
		nxt.volume_db = -40
		nxt.play()
		tw.tween_property(nxt, "volume_db", 0.0, fade).set_trans(Tween.TRANS_SINE)
	tw.chain().tween_callback(func(): if old.volume_db <= -79: old.stop())


func _on_track_end(p: AudioStreamPlayer) -> void:
	if p != _players[_active] or current == "":
		return
	# a quiet stretch between pieces keeps the score from wearing thin
	var track := current
	var wait := 4.0 if track == "raid" else randf_range(12.0, 28.0)
	_gap_timer = get_tree().create_timer(wait, true)
	_gap_timer.timeout.connect(func():
		if current == track and not _players[_active].playing:
			_crossfade(_pick(track), 4.0))


func stop_music(fade := 2.0) -> void:
	play_music("", fade)


var _variant_count := {}


## name, name_2, name_3 ... are recordings of the same sound: pick one at random
func _variant(name: String) -> String:
	if not _variant_count.has(name):
		var n := 1
		while n < 8 and _load_stream("%s_%d" % [name, n + 1]) != null:
			n += 1
		_variant_count[name] = n
	var c: int = _variant_count[name]
	if c <= 1:
		return name
	var i := randi() % c
	return name if i == 0 else "%s_%d" % [name, i + 1]


func sfx(name: String, volume_db := 0.0, pitch_jitter := 0.06) -> void:
	var stream := _load_stream(_variant(name))
	if stream == null:
		return
	for p in _sfx_pool:
		if not p.playing:
			p.stream = stream
			p.volume_db = volume_db
			p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
			p.play()
			return


var _ui_last := {}


func ui(name: String) -> void:
	# Rate-limit so holding a stick through a list doesn't machine-gun clicks.
	var now := Time.get_ticks_msec()
	if now - int(_ui_last.get(name, -1000)) < 70:
		return
	_ui_last[name] = now
	var stream := _load_stream(name)
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.bus = "UI"
	p.stream = stream
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


## Positional sound in the 3D world.
func sfx_at(name: String, pos: Vector3, volume_db := 0.0, parent: Node = null) -> void:
	var stream := _load_stream(_variant(name))
	if stream == null:
		return
	var host: Node = parent if parent else get_tree().current_scene
	if host == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.bus = "SFX"
	p.stream = stream
	p.volume_db = volume_db
	p.unit_size = 8.0
	p.max_distance = 60.0
	p.pitch_scale = randf_range(0.92, 1.08)
	host.add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)
