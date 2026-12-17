// Dead Season - flat man-made ground surfaces (roads, gravel shoulders,
// sidewalks, lots, plazas, lane paint). Built for thin BoxMesh slabs: the
// box's half size is read from its own corner vertices, so one material fits
// every slab. Edges listed in the per-instance "edges" vector are cut ragged
// with noise (discard, so depth sorting stays opaque), throw scattered grains
// and get a dirt / grass fringe so pavement melts into the ground instead of
// ending on a ruler line. Surfaces add their own wear: patched and cracked
// asphalt, oil, slab joints with weeds, faded paint with gaps.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float snow_amount;
global uniform float wetness;
global uniform vec4 foliage_tint;

// 0 asphalt, 1 gravel, 2 sidewalk slabs, 3 concrete lot, 4 pavers, 5 paint, 6 dirt track
uniform int kind = 0;
uniform vec4 albedo : source_color = vec4(0.2, 0.2, 0.2, 1.0);
uniform vec4 fringe : source_color = vec4(0.28, 0.24, 0.18, 1.0);
uniform vec4 creep : source_color = vec4(0.27, 0.31, 0.15, 1.0);
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool use_tex = false;
uniform sampler2D tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fringe_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D creep_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tex_scale = 0.2;
uniform float tex_tint = 0.15;
uniform float joint = 1.5;      // slab / joint spacing in metres
uniform float damage = 0.5;     // cracks, patches, paint wear
uniform float scatter = 0.3;    // grains thrown past a ragged edge
uniform float roughness_base = 0.9;
// ragged depth in metres for the local +x, -x, +z, -z sides (0 = clean edge)
instance uniform vec4 edges = vec4(0.0);

varying vec3 lp;
varying vec3 hs;
varying vec3 ln;
varying vec3 wpos;

void vertex() {
	lp = VERTEX;
	hs = abs(VERTEX);
	ln = NORMAL;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// world-aligned tangents to match the world-space texture projection
	mat3 inv = transpose(mat3(MODEL_MATRIX));
	TANGENT = normalize(inv * vec3(1.0, 0.0, 0.0));
	BINORMAL = normalize(inv * vec3(0.0, 0.0, 1.0));
}

float nz(vec2 uv) {
	return texture(noise_tex, uv).r;
}

float hash(float x) {
	return fract(sin(x * 127.1 + 311.7) * 43758.5453);
}

float hash2(vec2 v) {
	return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 rot(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

// two differently rotated samples blended by a noise mask: no visible repeat
vec3 untiled(sampler2D t, vec2 uv, float m) {
	vec3 a = texture(t, uv).rgb;
	vec3 b = texture(t, rot(uv, 2.1) * 0.83 + vec2(0.37, 0.61)).rgb;
	return mix(a, b, smoothstep(0.4, 0.6, m));
}

vec3 tint(vec3 t, vec3 c, float k) {
	float tl = dot(t, vec3(0.299, 0.587, 0.114));
	float cl = max(dot(c, vec3(0.299, 0.587, 0.114)), 0.03);
	return mix(t, c * tl / cl, k);
}

vec3 dirt_at(vec2 uv) {
	return use_tex ? tint(texture(fringe_tex, uv).rgb, fringe.rgb, 0.4) : fringe.rgb * (0.8 + 0.4 * nz(uv * 0.7));
}

vec3 weed_at(vec2 uv, float k) {
	vec3 c = mix(creep.rgb, foliage_tint.rgb * 0.6, 0.3);
	return use_tex ? tint(texture(creep_tex, uv).rgb, c, k) : c * (0.75 + 0.5 * nz(uv * 0.9));
}

// thin dark lines from the iso-contour of a noise field
float crack(vec2 p, float s, float w) {
	float v = abs(nz(p * s) - 0.5);
	return 1.0 - smoothstep(w * 0.4, w, v);
}

void fragment() {
	vec2 p = wpos.xz;
	bool top = ln.y > 0.5;
	// side faces on a ragged side disappear (the top face carries the edge)
	if (!top) {
		float side_r = ln.x > 0.5 ? edges.x : (ln.x < -0.5 ? edges.y : (ln.z > 0.5 ? edges.z : (ln.z < -0.5 ? edges.w : 0.0)));
		if (side_r > 0.0) {
			discard;
		}
	}
	float nl = nz(p * 0.09 + vec2(5.3, 1.1));
	float nm = nz(p * 0.47 + vec2(1.7, 8.2));
	float grain = nz(p * 4.7 + vec2(9.1, 3.3));
	float macro = nz(p * 0.035 + vec2(2.2, 7.4));
	vec4 d4 = vec4(hs.x - lp.x, hs.x + lp.x, hs.z - lp.z, hs.z + lp.z);
	// ragged cut: low noise wanders the width, mid noise bites chunks out
	float rag = clamp(0.1 + nl * 1.0 + (nm - 0.5) * 0.9, 0.06, 1.0);
	float fr = 0.0;
	bool loose = false;
	for (int i = 0; i < 4; i++) {
		float a = edges[i];
		if (a <= 0.0) {
			continue;
		}
		float d = d4[i] - a * rag;
		if (d < 0.0) {
			float s = clamp(1.0 + d / (a * 0.6 + 0.1), 0.0, 1.0);
			if (grain < mix(1.1, 0.42, s * scatter) || d4[i] < 0.002) {
				discard;
			}
			loose = true;
			fr = 1.0;
		} else {
			fr = max(fr, 1.0 - smoothstep(0.0, a * 0.8 + 0.2, d));
		}
	}

	float m = nz(p * 0.06 + vec2(4.4, 0.9));
	vec2 uv = p * tex_scale;
	vec3 col = albedo.rgb;
	vec3 nrm = vec3(0.5, 0.5, 1.0);
	if (use_tex) {
		col = tint(untiled(tex_albedo, uv, m), albedo.rgb, tex_tint);
		nrm = texture(tex_normal, uv).rgb;
	}
	float rough = roughness_base;
	float vary = 0.84 + 0.32 * macro;

	if (kind == 0) {
		// asphalt: sealed patches, crack networks, oil down the lanes
		vec2 cell = floor(p / vec2(4.0, 5.5));
		float h = hash2(cell);
		vec2 f = fract(p / vec2(4.0, 5.5));
		vec2 lo = vec2(hash2(cell + 3.1), hash2(cell + 5.7)) * 0.5 + 0.05;
		vec2 hi = lo + 0.12 + vec2(hash2(cell + 9.2), hash2(cell + 1.4)) * 0.28;
		float patch = (h < damage * 0.3 && all(greaterThan(f, lo)) && all(lessThan(f, hi))) ? 1.0 : 0.0;
		col = mix(col, col * vec3(0.68, 0.68, 0.71), patch);
		float seam = patch * (1.0 - smoothstep(0.0, 0.025, min(min(f.x - lo.x, hi.x - f.x), min(f.y - lo.y, hi.y - f.y)) * 4.0));
		col *= 1.0 - seam * 0.35;
		float zone = smoothstep(0.62 - damage * 0.3, 0.75 - damage * 0.3, nz(p * 0.05 + vec2(8.8, 2.1))) + fr * 0.8;
		float cr = max(crack(p, 0.23, 0.018), crack(p + 17.0, 0.51, 0.014) * 0.8) * clamp(zone, 0.0, 1.0) * (1.0 - patch);
		col *= 1.0 - cr * 0.55;
		float lane = 1.0 - smoothstep(0.35, 0.9, abs(abs(lp.x) - hs.x * 0.5));
		float oil = smoothstep(0.6, 0.72, nz(p * 0.33 + vec2(3.9, 6.1))) * lane * step(1.5, hs.x);
		col *= 1.0 - oil * 0.35;
		rough -= oil * 0.3;
		// worn wheel tracks a touch lighter and smoother
		float track = 1.0 - smoothstep(0.15, 0.5, abs(abs(abs(lp.x) - hs.x * 0.5) - 0.8));
		col *= 1.0 + track * 0.06 * step(1.5, hs.x);
		col *= vary;
		// grit and dust blown onto the edges
		col = mix(col, dirt_at(uv * 1.7), fr * fr * 0.55 * smoothstep(0.35, 0.65, nm));
	} else if (kind == 1) {
		// gravel shoulder: worn to dirt in places, weeds through it near the grass
		col *= vary;
		vec3 dirt_c = dirt_at(uv * 1.3);
		col = mix(col, dirt_c, smoothstep(0.5, 0.75, nm) * 0.7);
		vec3 weed = weed_at(uv * 1.6, 0.3);
		col = mix(col, weed, fr * smoothstep(0.45, 0.62, nz(p * 0.9 + vec2(2.7, 4.2))) * 0.85);
	} else if (kind == 2 || kind == 3) {
		// poured concrete: slabs with joints, each slab its own shade,
		// a few cracked, weeds in the joints, dirt creeping over the outer edge
		vec2 q = vec2(lp.x + hs.x, lp.z + hs.z);
		vec2 sp = kind == 2 ? vec2(max(hs.x * 2.0 / max(round(hs.x * 2.0 / 2.2), 1.0), 0.5), joint) : vec2(joint);
		vec2 id = floor(q / sp);
		vec2 jf = abs(fract(q / sp) - 0.5) * sp;
		float jd = min(sp.x * 0.5 - jf.x, sp.y * 0.5 - jf.y);
		float h = hash2(id + vec2(13.0, kind == 2 ? 0.0 : 7.0));
		// most slabs keep only the photo's tone; cracked ones keep its cracks too
		if (use_tex) {
			// per-slab tone from a few texels (the photos carry no mipmaps to blur with)
			vec2 su = id * vec2(0.137, 0.291);
			vec3 sc = texture(tex_albedo, su).rgb + texture(tex_albedo, su + vec2(0.31, 0.53)).rgb + texture(tex_albedo, su + vec2(0.67, 0.19)).rgb + texture(tex_albedo, su + vec2(0.45, 0.83)).rgb;
			vec3 smooth_c = tint(sc * 0.25, albedo.rgb, tex_tint) * (0.9 + 0.2 * nm);
			float cracked = step(1.0 - damage * 0.5, hash(h * 91.0));
			col = mix(smooth_c, col, 0.1 + 0.6 * cracked);
			col *= 0.94 + 0.12 * grain;
		}
		col *= 0.86 + 0.24 * h;
		col = mix(col, col * vec3(0.78, 0.74, 0.68), smoothstep(0.55, 0.8, nz(p * 0.21 + vec2(h * 7.0, 1.0))) * 0.6);
		float jl = 1.0 - smoothstep(0.008, 0.03, jd);
		float weeds = jl * smoothstep(0.5, 0.62, nm);
		col *= 1.0 - jl * 0.45;
		vec3 weed = weed_at(uv * 2.0, 0.35);
		col = mix(col, weed, weeds * 0.8);
		col *= vary;
		vec3 dirt_c = dirt_at(uv * 1.4);
		col = mix(col, dirt_c, fr * smoothstep(0.35, 0.6, nm) * 0.65);
		col = mix(col, weed, fr * fr * smoothstep(0.5, 0.65, grain) * 0.85);
	} else if (kind == 4) {
		col *= vary * (0.92 + 0.16 * hash2(floor(p * 1.6)));
		vec3 weed = weed_at(uv * 2.0, 0.35);
		col = mix(col, weed, fr * smoothstep(0.45, 0.6, nm) * 0.75);
		col = mix(col, dirt_at(uv), smoothstep(0.62, 0.8, nz(p * 0.12 + vec2(6.0, 2.0))) * 0.5);
	} else if (kind == 5) {
		// lane paint: long faded stretches, chipped edges, gaps
		float gone = smoothstep(0.58 - damage * 0.2, 0.68 - damage * 0.2, nz(p * 0.07 + vec2(1.3, 9.9)));
		float chip = nz(p * 1.1 + vec2(4.4, 4.4)) * 0.8 + nz(p * 3.1) * 0.2;
		if (chip < 0.22 + damage * 0.2 + gone * 0.3) {
			discard;
		}
		col *= 0.8 + 0.25 * nm;
		col = mix(col, col * vec3(0.55, 0.52, 0.48), (1.0 - smoothstep(0.35, 0.7, chip)) * 0.6);
	} else {
		// dirt track: ruts, a grass crown, grass taking the margins
		col *= vary;
		float rut = 1.0 - smoothstep(0.2, 0.55, abs(abs(lp.x) - min(0.9, hs.x * 0.45)));
		col *= 1.0 - rut * 0.18;
		vec3 weed = weed_at(uv * 1.2, 0.3);
		float crown = (1.0 - smoothstep(0.2, 0.45, abs(lp.x))) * smoothstep(0.35, 0.55, nm);
		col = mix(col, weed, max(crown * 0.7, fr * smoothstep(0.4, 0.6, nm) * 0.85));
		rough = 0.95;
	}
	if (loose) {
		col *= 0.9;
	}
	// rain: darker, glossy, puddles in the low spots of hard surfaces
	float puddle = (kind == 0 || kind == 3) ? smoothstep(0.64, 0.7, nz(p * 0.08 + vec2(7.0, 3.0))) * wetness : 0.0;
	col *= 1.0 - wetness * 0.3 - puddle * 0.2;
	rough = mix(rough - wetness * 0.45, 0.05, puddle);
	float snow = snow_amount * (top ? 1.0 : 0.3) * smoothstep(0.15, 0.45, macro * 0.5 + nm * 0.5 + snow_amount * 0.45);
	col = mix(col, vec3(0.84, 0.88, 0.95) * (0.88 + 0.14 * grain), snow);
	ALBEDO = col;
	if (use_tex && top) {
		NORMAL_MAP = mix(nrm, vec3(0.5, 0.5, 1.0), snow);
		NORMAL_MAP_DEPTH = 0.8;
	}
	ROUGHNESS = clamp(mix(rough, 0.6, snow), 0.05, 1.0);
	SPECULAR = 0.35 + wetness * 0.35;
}
