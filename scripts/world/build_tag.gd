extends Node3D
## The tag over a building going up: "Under construction 40%" in small, warm
## off-white letters with a dark outline, and a green progress bar under it
## (drawn like the survivors' nameplates). Reads the building's progress from
## GameState, so it fills in as the hours pass.
## Made by Props.scaffold(): load("res://scripts/world/build_tag.gd").new().setup(id)

const BAR_W := 96.0
const BAR_H := 6.0
const TEXT_COL := Color(0.93, 0.87, 0.74)     # warm paper, not stark white
const GREEN := Color(0.35, 0.8, 0.3)          # the nameplates' health green

static var _px: ImageTexture

var building := ""
var label: Label3D
var fill: Sprite3D
var _t := 0.0


func setup(id: String) -> Node3D:
	building = id
	name = "BuildTag"
	return self


func _ready() -> void:
	label = Props.tag_label(self, "", Vector3.ZERO, 22, TEXT_COL)
	label.name = "Text"
	label.outline_size = 8
	label.outline_modulate = Color(0.06, 0.05, 0.04, 0.95)
	if _px == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_px = ImageTexture.create_from_image(img)
	for part in [["Back", Color(0.03, 0.03, 0.03, 0.85), BAR_W + 2, BAR_H + 2, 8], ["Fill", GREEN, BAR_W, BAR_H, 9]]:
		var s := Sprite3D.new()
		s.name = part[0]
		s.texture = _px
		s.modulate = part[1]
		s.pixel_size = label.pixel_size
		s.fixed_size = true
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.no_depth_test = true
		s.shaded = false
		s.render_priority = part[4]
		s.scale = Vector3(part[2], part[3], 1)
		s.offset = Vector2(0, -16.0 / float(part[3]))
		add_child(s)
		if part[0] == "Fill":
			fill = s
	_update()


func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = 0.25
		_update()


## How far along the building is, 0..1.
func progress() -> float:
	var b: Dictionary = GameState.buildings.get(building, {})
	var hrs := float(b.get("hours", 0.0))
	if hrs <= 0.0:
		return 0.0
	return clampf(float(b.get("progress", 0.0)) / hrs, 0.0, 1.0)


func _update() -> void:
	if label == null or fill == null:
		return
	var f := progress()
	label.text = "Under construction  %d%%" % int(floor(f * 100.0))
	var w := maxf(BAR_W * f, 0.01)
	fill.visible = f > 0.0
	fill.scale.x = w
	fill.offset.x = -(BAR_W - w) / (2.0 * w)
