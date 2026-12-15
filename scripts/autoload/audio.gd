extends Node
## Music (cross-fading, looping) and one-shot sound effects. Tracks are
## looked up by short name ("title", "homestead", "town", "night") in
## res://assets/audio/music_<name>.wav, or overridden by a mod that ships
## user://mods/<mod>/audio/music_<name>.(ogg|wav).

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
		rv.wet = 0.12
		rv.dry = 1.0
		AudioServer.add_bus_effect(sfx_i, rv)
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Music"
		p.volume_db = -80
		add_child(p)
		_players.append(p)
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
		var base := "res://assets/audio/%s.wav" % name
		if ResourceLoader.exists(base):
			stream = load(base)
	if stream is AudioStreamWAV and name.begins_with("music_"):
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
	elif stream is AudioStreamOggVorbis and name.begins_with("music_"):
		stream.loop = true
	_cache[name] = stream
	return stream


func play_music(track: String, fade := 2.5) -> void:
	if track == current:
		return
	current = track
	var stream := _load_stream("music_" + track) if track != "" else null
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


func stop_music(fade := 2.0) -> void:
	play_music("", fade)


func sfx(name: String, volume_db := 0.0, pitch_jitter := 0.06) -> void:
	var stream := _load_stream(name)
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
	var stream := _load_stream(name)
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
