class_name Portraits
## Head-and-shoulders portraits rendered from each survivor's 3D model in a
## small off-screen viewport, so the HUD, menus and roster share one look.
## Headless runs (tests, servers) get null and callers fall back to initials.

static var _cache: Dictionary = {}
static var _holder: Node


static func get_tex(survivor_id: String, sdef: Dictionary) -> Texture2D:
	if DisplayServer.get_name() == "headless" or not CharModel.available():
		return null
	if _cache.has(survivor_id):
		return _cache[survivor_id]
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	if _holder == null or not is_instance_valid(_holder):
		_holder = Node.new()
		_holder.name = "PortraitStudio"
		tree.root.add_child.call_deferred(_holder)
	var vp := SubViewport.new()
	vp.size = Vector2i(256, 256)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var rig := HumanoidRig.new()
	vp.add_child(rig)
	rig.build(sdef.get("colors", {}), false, 1.0, hash(survivor_id), sdef.get("look", {}))
	rig.rotation.y = PI + deg_to_rad(18)  # models face -Z; turn toward the camera
	var cam := Camera3D.new()
	cam.fov = 26
	cam.position = Vector3(0.05, 1.58, 1.25)
	cam.look_at_from_position(cam.position, Vector3(0, 1.52, 0))
	vp.add_child(cam)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-25, 35, 0)
	key.light_energy = 1.4
	key.light_color = Color(1.0, 0.9, 0.78)
	vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-10, -140, 0)
	fill.light_energy = 0.45
	fill.light_color = Color(0.6, 0.7, 0.9)
	vp.add_child(fill)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.33, 0.3)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	_holder.add_child.call_deferred(vp)
	# freeze the pose after a few frames so the portrait stays still
	var t := tree.create_timer(0.6)
	t.timeout.connect(func():
		if is_instance_valid(vp):
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE)
	var tex := vp.get_texture()
	_cache[survivor_id] = tex
	return tex
