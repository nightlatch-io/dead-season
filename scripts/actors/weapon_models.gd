class_name WeaponModels
## Simple weapon meshes, built along -Z from the grip.


static func build(model: String) -> Node3D:
	if model == "" or model == "none":
		return null
	var root := Node3D.new()
	var wood := Mats.wood(Color(0.38, 0.26, 0.15))
	var steel := Mats.metal(Color(0.5, 0.5, 0.52))
	var dark := Mats.metal(Color(0.12, 0.12, 0.13))
	match model:
		"knife":
			Props.box(root, Vector3(0.04, 0.03, 0.12), Vector3(0, 0, -0.04), wood)
			Props.box(root, Vector3(0.03, 0.008, 0.22), Vector3(0, 0, -0.2), steel)
		"machete":
			Props.box(root, Vector3(0.04, 0.035, 0.14), Vector3(0, 0, -0.05), Mats.dark())
			Props.box(root, Vector3(0.07, 0.01, 0.55), Vector3(0, 0, -0.4), steel)
		"bat":
			Props.cyl(root, 0.05, 0.025, 0.85, Vector3(0, 0, -0.38), Mats.wood(Color(0.55, 0.42, 0.28)), Vector3(90, 0, 0), 8)
			for i in 4:
				Props.box(root, Vector3(0.12, 0.004, 0.004), Vector3(0, 0.03 * (i % 2), -0.5 - i * 0.06), steel, Vector3(0, 0, 45))
		"pipe":
			Props.cyl(root, 0.03, 0.03, 0.8, Vector3(0, 0, -0.35), Mats.metal(Color(0.4, 0.38, 0.35)), Vector3(90, 0, 0), 8)
			Props.cyl(root, 0.045, 0.045, 0.08, Vector3(0, 0, -0.72), Mats.metal(Color(0.35, 0.32, 0.3)), Vector3(90, 0, 0), 8)
		"axe":
			Props.cyl(root, 0.025, 0.03, 0.9, Vector3(0, 0, -0.4), wood, Vector3(90, 0, 0), 6)
			Props.box(root, Vector3(0.03, 0.22, 0.14), Vector3(0, 0.08, -0.8), steel)
		"pitchfork":
			Props.cyl(root, 0.022, 0.022, 1.5, Vector3(0, 0, -0.55), wood, Vector3(90, 0, 0), 6)
			Props.box(root, Vector3(0.22, 0.02, 0.03), Vector3(0, 0, -1.3), steel)
			for x in [-0.1, -0.035, 0.035, 0.1]:
				Props.box(root, Vector3(0.015, 0.015, 0.3), Vector3(x, 0, -1.45), steel)
		"revolver":
			Props.box(root, Vector3(0.04, 0.1, 0.06), Vector3(0, -0.03, 0.0), wood, Vector3(-15, 0, 0))
			Props.cyl(root, 0.035, 0.035, 0.06, Vector3(0, 0.03, -0.06), dark, Vector3(90, 0, 0), 8)
			Props.cyl(root, 0.012, 0.012, 0.2, Vector3(0, 0.04, -0.17), dark, Vector3(90, 0, 0), 6)
		"rifle":
			Props.box(root, Vector3(0.05, 0.08, 0.5), Vector3(0, -0.02, 0.1), wood)
			Props.cyl(root, 0.015, 0.015, 0.7, Vector3(0, 0.03, -0.45), dark, Vector3(90, 0, 0), 6)
			Props.cyl(root, 0.025, 0.025, 0.3, Vector3(0, 0.08, -0.1), dark, Vector3(90, 0, 0), 6)
		"shotgun":
			Props.box(root, Vector3(0.05, 0.08, 0.4), Vector3(0, -0.02, 0.1), wood)
			for x in [-0.018, 0.018]:
				Props.cyl(root, 0.018, 0.018, 0.6, Vector3(x, 0.03, -0.38), dark, Vector3(90, 0, 0), 6)
		"crossbow":
			Props.box(root, Vector3(0.05, 0.06, 0.55), Vector3(0, 0, -0.15), wood)
			Props.box(root, Vector3(0.6, 0.03, 0.03), Vector3(0, 0.02, -0.38), dark, Vector3(0, 0, 0))
			Props.box(root, Vector3(0.01, 0.01, 0.4), Vector3(0, 0.05, -0.25), steel)
		_:
			Props.box(root, Vector3(0.05, 0.05, 0.4), Vector3(0, 0, -0.2), wood)
	return root
