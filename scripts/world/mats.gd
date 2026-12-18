class_name Mats
## Shared material factory. Every prop uses the "painted" shader with its own
## palette so surfaces get brushy value variation, grime and seasonal snow.

static var _cache: Dictionary = {}
static var _noise: NoiseTexture2D
static var _shader: Shader
static var _ground: Shader
static var _grass: Shader

## Photo texture sets (CC0, Poly Haven) per painted-material key:
## [slug, world scale, tint toward the palette colour, normal strength]
const TEX := {
	"wood": ["weathered_planks", 0.55, 0.25, 1.0],
	"clap": ["weathered_plank_siding", 0.45, 0.55, 1.0],
	"plaster": ["worn_plaster_wall", 0.3, 0.6, 0.8],
	"roof": ["grey_roof_tiles", 0.4, 0.45, 1.0],
	"stone": ["old_stone_wall", 0.35, 0.3, 1.0],
	"metal": ["rusty_metal_02", 0.5, 0.3, 0.8],
	"rust": ["rusty_metal_02", 0.6, 0.1, 0.8],
	"cloth": ["hessian_230", 1.2, 0.7, 0.6],
	"bark": ["bark_brown_02", 0.6, 0.2, 1.0],
	"road_asphalt": ["worn_asphalt", 0.18, 0.1, 0.8],
	"road_town": ["road_damaged", 0.16, 0.1, 0.8],
	"road_dirt": ["grass_path_2", 0.16, 0.05, 1.0],
	"cobble": ["overgrown_concrete_pavers", 0.22, 0.15, 1.0],
	"earth": ["farm_soil", 0.4, 0.1, 1.0],
	"soil": ["farm_soil", 0.4, 0.1, 1.0],
	"furrow": ["farm_soil", 0.3, 0.1, 1.0],
	"hay": ["thatch_roof_angled", 0.6, 0.3, 0.8],
	"brick": ["red_brick", 0.4, 0.3, 1.0],
	"corrugated": ["rusty_corrugated_iron", 0.4, 0.2, 1.0],
}
static var _tex_cache: Dictionary = {}


static func tex(slug: String, kind: String) -> Texture2D:
	var k := slug + "/" + kind
	if not _tex_cache.has(k):
		var path := "res://assets/textures/%s/%s.jpg" % [slug, kind]
		_tex_cache[k] = load(path) if ResourceLoader.exists(path) else null
	return _tex_cache[k]


static func textures_on() -> bool:
	return bool(Settings.get_val("photo_textures", true)) if Engine.get_main_loop() else true


static func _apply_tex(m: ShaderMaterial, key: String) -> void:
	var t: Array = TEX.get(key, TEX.get(key.get_slice("_", 0), []))
	if t.is_empty() or not textures_on():
		return
	var a := tex(t[0], "albedo")
	if a == null:
		return
	m.set_shader_parameter("use_tex", true)
	m.set_shader_parameter("tex_albedo", a)
	m.set_shader_parameter("tex_normal", tex(t[0], "normal"))
	m.set_shader_parameter("tex_rough", tex(t[0], "rough"))
	m.set_shader_parameter("tex_scale", t[1])
	m.set_shader_parameter("tex_tint", t[2])
	m.set_shader_parameter("normal_strength", t[3])


static func noise() -> NoiseTexture2D:
	if _noise == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.012
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
		n.fractal_octaves = 5
		n.seed = 4242
		_noise = NoiseTexture2D.new()
		_noise.width = 512
		_noise.height = 512
		_noise.seamless = true
		_noise.generate_mipmaps = true
		_noise.noise = n
	return _noise


static func painted(key: String, c1: Color, c2 = null, opts: Dictionary = {}) -> ShaderMaterial:
	var k := "%s|%s|%s|%s" % [key, c1.to_html(), str(c2), str(opts)]
	if _cache.has(k):
		return _cache[k]
	if _shader == null:
		_shader = load("res://shaders/painted.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("albedo", c1)
	m.set_shader_parameter("albedo2", c2 if c2 is Color else c1.darkened(0.25))
	m.set_shader_parameter("noise_tex", noise())
	_apply_tex(m, key)
	for o in opts.keys():
		m.set_shader_parameter(o, opts[o])
	_cache[k] = m
	return m


static func ground(palette: String) -> ShaderMaterial:
	if _ground == null:
		_ground = load("res://shaders/ground.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _ground
	m.set_shader_parameter("noise_tex", noise())
	if textures_on():
		# every district gets its own ground: farm grass and tilled earth at home,
		# gravel shoulders on the highway, cracked concrete in town, leaf litter on the hill
		# grass2 is a second grass mixed in broad patches so fields are not one photo
		# farm: a real meadow grass (ambientCG Grass004) with weedy, patchy turf
		# (Ground037) in broad stretches, clover-and-dirt bare ground (Ground003)
		# and plain trodden earth on the paths
		var sets := {"grass": "grass004", "grass2": "ground037", "dirt": "ground003", "mud": "muddy_tracks", "stone": "stony_dirt_path",
			"snow": "snow_02", "path": "dirt"}
		var scale := 0.26
		var tint := 0.32
		match palette:
			"town":
				sets = {"grass": "sparse_grass", "grass2": "leafy_grass", "dirt": "dirt", "mud": "concrete_moss", "stone": "rubble", "snow": "snow_02", "path": "dirt"}
				scale = 0.22
				tint = 0.3
			"hill":
				sets = {"grass": "forest_ground_04", "grass2": "forest_leaves_02", "dirt": "brown_mud_leaves_01", "mud": "leaves_forest_ground", "stone": "lichen_rock", "snow": "snow_02", "path": "brown_mud_leaves_01"}
				scale = 0.22
				tint = 0.3
			"roadside":
				sets = {"grass": "sparse_grass", "grass2": "leafy_grass", "dirt": "stony_dirt_path", "mud": "brown_mud", "stone": "gravel_road", "snow": "snow_02", "path": "stony_dirt_path"}
				scale = 0.22
				tint = 0.3
		m.set_shader_parameter("tex_scale", scale)
		m.set_shader_parameter("tex_tint", tint)
		m.set_shader_parameter("use_tex", true)
		m.set_shader_parameter("use_grass2", true)
		for k in sets:
			m.set_shader_parameter(k + "_tex", tex(sets[k], "albedo"))
			m.set_shader_parameter(k + "_nrm", tex(sets[k], "normal"))
	match palette:
		"town":
			m.set_shader_parameter("grass", Color(0.3, 0.34, 0.18))
			m.set_shader_parameter("dirt", Color(0.34, 0.31, 0.27))
			m.set_shader_parameter("stone", Color(0.4, 0.38, 0.36))
			m.set_shader_parameter("grass_amount", 0.4)
		"hill":
			m.set_shader_parameter("grass", Color(0.22, 0.32, 0.14))
			m.set_shader_parameter("dirt", Color(0.36, 0.24, 0.14))
			m.set_shader_parameter("grass_amount", 0.6)
		"roadside":
			m.set_shader_parameter("grass", Color(0.3, 0.36, 0.16))
			m.set_shader_parameter("dirt", Color(0.36, 0.32, 0.26))
			m.set_shader_parameter("grass_amount", 0.6)
		_:
			m.set_shader_parameter("grass", Color(0.25, 0.34, 0.15))
			m.set_shader_parameter("dirt", Color(0.33, 0.26, 0.19))
			m.set_shader_parameter("dry", Color(0.38, 0.35, 0.24))
			m.set_shader_parameter("grass_amount", 0.8)
			m.set_shader_parameter("dry_amount", 0.3)
	return m


## Hands a ground material its wear mask (see AreaBuilder._build_wear): an
## L8 texture over `rect` (world x/z metres) that marks trodden earth.
static func set_wear(m: ShaderMaterial, mask: Texture2D, rect: Rect2) -> void:
	if m == null or mask == null or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	m.set_shader_parameter("use_wear", true)
	m.set_shader_parameter("wear_tex", mask)
	m.set_shader_parameter("wear_rect", Vector4(rect.position.x, rect.position.y, 1.0 / rect.size.x, 1.0 / rect.size.y))


## Flat man-made ground (shaders/surface.gdshader): roads, shoulders,
## sidewalks, lots, plazas and lane paint. Ragged edges are set per mesh with
## set_instance_shader_parameter("edges", Vector4(+x, -x, +z, -z)).
## [kind, albedo slug, colour, tex scale, tint, joint, damage, scatter]
const SURF := {
	"asphalt": [0, "worn_asphalt", Color(0.19, 0.19, 0.19), 0.18, 0.15, 1.5, 0.55, 0.35],
	"asphalt_town": [0, "road_damaged", Color(0.17, 0.17, 0.17), 0.16, 0.2, 1.5, 0.45, 0.2],
	"asphalt_lot": [0, "asphalt_03", Color(0.21, 0.21, 0.2), 0.2, 0.1, 1.5, 0.7, 0.35],
	"dirt_road": [6, "dirt", Color(0.31, 0.25, 0.19), 0.2, 0.35, 1.5, 0.5, 0.5],
	"gravel": [1, "grass_path_2", Color(0.3, 0.28, 0.25), 0.22, 0.7, 1.5, 0.5, 0.6],
	"sidewalk": [2, "cracked_concrete", Color(0.42, 0.4, 0.37), 0.3, 0.3, 1.5, 0.35, 0.15],
	"concrete": [3, "cracked_concrete", Color(0.4, 0.38, 0.35), 0.25, 0.3, 4.0, 0.5, 0.25],
	"pavers": [4, "overgrown_concrete_pavers", Color(0.36, 0.33, 0.3), 0.22, 0.35, 1.5, 0.4, 0.2],
	"paint_yellow": [5, "", Color(0.6, 0.52, 0.24), 0.2, 0.0, 1.5, 0.45, 0.0],
	"paint_white": [5, "", Color(0.66, 0.64, 0.59), 0.2, 0.0, 1.5, 0.4, 0.0],
}
static var _surface: Shader


static func surface(name: String) -> ShaderMaterial:
	var key := "_surf_" + name
	if _cache.has(key):
		return _cache[key]
	if _surface == null:
		_surface = load("res://shaders/surface.gdshader")
	var s: Array = SURF.get(name, SURF["asphalt"])
	var m := ShaderMaterial.new()
	m.shader = _surface
	m.set_shader_parameter("kind", int(s[0]))
	m.set_shader_parameter("albedo", s[2])
	m.set_shader_parameter("tex_scale", float(s[3]))
	m.set_shader_parameter("tex_tint", float(s[4]))
	m.set_shader_parameter("joint", float(s[5]))
	m.set_shader_parameter("damage", float(s[6]))
	m.set_shader_parameter("scatter", float(s[7]))
	m.set_shader_parameter("noise_tex", noise())
	if int(s[0]) == 5:
		m.set_shader_parameter("roughness_base", 0.7)
	var slug: String = s[1]
	if slug != "" and textures_on():
		var a := tex(slug, "albedo")
		if a != null:
			m.set_shader_parameter("use_tex", true)
			m.set_shader_parameter("tex_albedo", a)
			m.set_shader_parameter("tex_normal", tex(slug, "normal"))
			m.set_shader_parameter("fringe_tex", tex("dirt", "albedo"))
			m.set_shader_parameter("creep_tex", tex("sparse_grass", "albedo"))
	_cache[key] = m
	return m


## Ragged-edge depths (metres) for one surface mesh: local +x, -x, +z, -z.
static func edges(mi: GeometryInstance3D, e: Vector4) -> void:
	mi.set_instance_shader_parameter("edges", e)


static func grass() -> ShaderMaterial:
	if _grass == null:
		_grass = load("res://shaders/grass.gdshader")
	if not _cache.has("_grass"):
		var m := ShaderMaterial.new()
		m.shader = _grass
		_cache["_grass"] = m
	return _cache["_grass"]


# ---- palette shortcuts
static func wood(c := Color(0.36, 0.25, 0.16)) -> ShaderMaterial:
	return painted("wood", c, c.darkened(0.3), {"stripes": 3.2, "grime": 0.45, "noise_scale": 0.5})

static func old_wood() -> ShaderMaterial:
	return wood(Color(0.33, 0.28, 0.22))

static func plaster(c: Color) -> ShaderMaterial:
	return painted("plaster", c, c.darkened(0.2), {"grime": 0.55, "noise_scale": 0.3})

static func clapboard(c: Color) -> ShaderMaterial:
	return painted("clap", c, c.darkened(0.25), {"stripes": 4.0, "grime": 0.55, "noise_scale": 0.35})

static func roof(c: Color) -> ShaderMaterial:
	return painted("roof", c, c.darkened(0.35), {"stripes": 5.0, "grime": 0.4, "snow_cover": 1.3})

static func stone(c := Color(0.42, 0.4, 0.37)) -> ShaderMaterial:
	return painted("stone", c, c.darkened(0.3), {"grime": 0.5, "noise_scale": 0.7})

static func metal(c := Color(0.35, 0.33, 0.3)) -> ShaderMaterial:
	return painted("metal", c, Color(0.42, 0.24, 0.12), {"grime": 0.5, "metallic": 0.55, "roughness_base": 0.6, "noise_scale": 0.6})

static func cloth(c: Color) -> ShaderMaterial:
	return painted("cloth", c, c.darkened(0.35), {"grime": 0.5, "noise_scale": 1.2, "snow_cover": 0.4})

static func skin(c: Color) -> ShaderMaterial:
	return painted("skin", c, c.darkened(0.15), {"grime": 0.15, "noise_scale": 2.0, "roughness_base": 0.7, "snow_cover": 0.0})

static func foliage(c := Color(0.3, 0.38, 0.16)) -> ShaderMaterial:
	return painted("leaf", c, c.darkened(0.4), {"foliage": 0.85, "grime": 0.1, "noise_scale": 0.9, "roughness_base": 0.9})

static func bark() -> ShaderMaterial:
	return painted("bark", Color(0.22, 0.17, 0.12), Color(0.15, 0.13, 0.1), {"stripes": 0.0, "grime": 0.3, "noise_scale": 1.4, "snow_cover": 0.6})

static func dark() -> ShaderMaterial:
	return painted("dark", Color(0.03, 0.03, 0.035), Color(0.06, 0.05, 0.04), {"grime": 0.0, "snow_cover": 0.0})

static func glow(c: Color, strength := 2.0) -> ShaderMaterial:
	return painted("glow", c, c, {"emission_strength": strength, "emission_color": c, "snow_cover": 0.0, "grime": 0.0})

static func blood() -> ShaderMaterial:
	return painted("blood", Color(0.18, 0.03, 0.02), Color(0.1, 0.02, 0.01), {"grime": 0.0, "roughness_base": 0.3, "snow_cover": 0.2})
