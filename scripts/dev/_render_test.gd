extends SceneTree
## Dev-only: renders a lineup of characters to user://render_test.png and quits.

var frames := 0
var models: Array = []


func _init() -> void:
	var root := Node3D.new()
	get_root().add_child.call_deferred(root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.25, 0.25, 0.28)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.5, 0.55)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	ground.mesh = pm
	root.add_child(ground)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 2.2, 7.5)
	cam.rotation_degrees = Vector3(-10, 0, 0)
	cam.fov = 45
	root.add_child(cam)
	var looks := [
		[{"body": "Male", "outfit": "Peasant", "variant": 1, "hair": "Hair_SimpleParted", "beard": true}, false, "idle"],
		[{"body": "Female", "outfit": "Ranger", "variant": 2, "hair": "Hair_Long"}, false, "walk"],
		[{"body": "Male", "outfit": "Ranger", "variant": 3, "hair": "Hair_Buzzed"}, false, "aim"],
		[{"body": "Female", "outfit": "Peasant", "variant": 2, "hair": "Hair_Buns"}, false, "swing"],
		[{"body": "Male", "outfit": "Peasant", "variant": 3, "skin_tint": Color(0.62, 0.7, 0.55), "tint": Color(0.55, 0.5, 0.45)}, true, "zwalk"],
		[{"body": "Female", "outfit": "Peasant", "variant": 1, "skin_tint": Color(0.6, 0.66, 0.56), "tint": Color(0.5, 0.48, 0.44), "hair": "Hair_Long", "hair_tint": Color(0.5, 0.5, 0.5)}, true, "zidle"],
	]
	for i in looks.size():
		var m := CharModel.new()
		root.add_child(m)
		m.build(looks[i][0], looks[i][1])
		m.position = Vector3(-5 + i * 2.0, 0, 0)
		m.rotation.y = PI + (0.5 if i % 2 == 0 else -0.5)
		m.set_meta("mode", looks[i][2])
		models.append(m)


func _process(delta: float) -> bool:
	frames += 1
	for m in models:
		match m.get_meta("mode"):
			"walk": m.set_locomotion(0.38, delta)
			"zwalk": m.set_locomotion(0.5, delta)
			"aim": m.set_aim(1.0)
			"swing":
				if frames == 40: m.upper("Sword_Attack", 0.6)
			_: m.set_locomotion(0.0, delta)
	if frames == 60:
		var img := get_root().get_texture().get_image()
		img.save_png(OS.get_environment("RENDER_OUT") if OS.get_environment("RENDER_OUT") != "" else "user://render_test.png")
		quit()
	return false
