class_name Interactable
extends Node3D
## Anything the player can use: loot containers, the planning table, the
## stash, beds, the road out, survivors to rescue, notes. The game world
## decides what happens (Game.on_interact).

var kind := ""
var data: Dictionary = {}
var id := ""
var radius := 2.4
var used := false
var marker: MeshInstance3D


func setup(d: Dictionary) -> void:
	data = d
	kind = d.get("type", "")
	id = d.get("id", kind + "_" + str(d.get("pos", [0, 0])))
	add_to_group("interactable")
	if kind in ["container", "note", "rescue", "plan_table", "stash", "bed", "travel"]:
		marker = MeshInstance3D.new()
		var m := SphereMesh.new()
		m.radius = 0.09
		m.height = 0.18
		m.radial_segments = 6
		m.rings = 3
		marker.mesh = m
		marker.material_override = Mats.glow(Color(1.0, 0.82, 0.45), 2.5)
		marker.position = Vector3(0, 2.2, 0)
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(marker)


func _process(_delta: float) -> void:
	if marker and marker.visible:
		marker.position.y = 2.2 + sin(Time.get_ticks_msec() / 400.0 + position.x) * 0.12


func prompt() -> String:
	match kind:
		"container":
			if has_meta("left_items"):
				return "Open %s" % data.get("kind", "container")
			return "Search %s" % data.get("kind", "container") if not used else "Searched"
		"travel":
			return data.get("label", "Travel")
		"rescue":
			return "Rescue " + data.get("label", "survivor")
		"plan_table":
			return "Plan the homestead"
		"stash":
			return "Open stash (deposit backpack)"
		"bed":
			return "Sleep"
		"note":
			return "Read"
		"nest":
			return "Hold to burn the nest"
	return data.get("label", "Use")


func set_used(v: bool) -> void:
	used = v
	if marker:
		marker.visible = not v
