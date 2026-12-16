class_name FramedBar
extends Range
## A framed, outlined meter: brass rim and black outline (assets/ui/bar_frame),
## a tinted fill with a highlight line, a pale "recent loss" trail that drains
## after a hit, quarter notches, a glass sheen and an optional icon medallion
## on the left. Drop-in for ProgressBar (value / max_value).

var color := Color(0.8, 0.2, 0.15)
var icon: Texture2D
var notches := true
var _trail := -1.0
var _trail_hold := 0.0

static var _frame: StyleBoxTexture
static var _fill: StyleBoxTexture
static var _glass: StyleBoxTexture
static var _disc: Texture2D
static var _ring: Texture2D


static func _tex_box(path: String, m: float) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = load(path)
	s.texture_margin_left = m
	s.texture_margin_right = m
	s.texture_margin_top = m
	s.texture_margin_bottom = m
	return s


static func _load_art() -> void:
	if _frame:
		return
	_frame = _tex_box("res://assets/ui/bar_frame.png", 14)
	_fill = _tex_box("res://assets/ui/bar_fill.png", 9)
	_glass = _tex_box("res://assets/ui/bar_glass.png", 14)
	_disc = load("res://assets/ui/icon_disc.png")
	_ring = load("res://assets/ui/icon_ring.png")


func _init() -> void:
	max_value = 100.0
	step = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(160, 22)
	value_changed.connect(func(_v):
		_trail_hold = 0.6
		queue_redraw())
	changed.connect(queue_redraw)


func _process(delta: float) -> void:
	var r := _ratio()
	if _trail < 0.0 or r > _trail:
		_trail = r
		return
	if r < _trail:
		_trail_hold -= delta
		if _trail_hold <= 0.0:
			_trail = move_toward(_trail, r, delta * 0.6)
		queue_redraw()


func _ratio() -> float:
	return clampf((value - min_value) / maxf(max_value - min_value, 0.0001), 0.0, 1.0)


func _draw() -> void:
	_load_art()
	var sz := size
	var left := 0.0
	if icon:
		left = sz.y * 0.85
	var rect := Rect2(Vector2(left, 0), Vector2(sz.x - left, sz.y))
	var ci := get_canvas_item()
	_frame.draw(ci, rect)
	# inner recess: the frame's rim is about 6/32 of its height
	var pad := clampf(rect.size.y * 0.19, 2.0, 7.0)
	var inner := rect.grow(-pad)
	var r := _ratio()
	if _trail > r + 0.002:
		var tw := maxf(inner.size.x * _trail, inner.size.y)
		_fill.modulate_color = Color(1.0, 0.92, 0.75, 0.75)
		_fill.draw(ci, Rect2(inner.position, Vector2(tw, inner.size.y)))
	if r > 0.0:
		var w := maxf(inner.size.x * r, minf(inner.size.y, inner.size.x * r * 4.0))
		_fill.modulate_color = color
		_fill.draw(ci, Rect2(inner.position, Vector2(w, inner.size.y)))
	if notches and inner.size.x > 80:
		for i in range(1, 4):
			var x := inner.position.x + inner.size.x * i / 4.0
			draw_line(Vector2(x, inner.position.y + 1), Vector2(x, inner.end.y - 1), Color(0, 0, 0, 0.45), 2.0)
	_glass.draw(ci, rect)
	if icon:
		var d := sz.y * 1.5
		var c := Vector2(left * 0.55, sz.y * 0.5)
		var ir := Rect2(c - Vector2(d, d) * 0.5, Vector2(d, d))
		draw_texture_rect(_disc, ir, false)
		draw_texture_rect(icon, ir.grow(-d * 0.2), false, color.lightened(0.35))
		draw_texture_rect(_ring, ir, false)
