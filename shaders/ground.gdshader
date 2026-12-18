// Dead Season - ground. Two grasses, dirt, mud and stones are mixed by
// large-scale noise with height-aware (crisp but irregular) transitions; every
// layer is sampled twice at different rotations and blended by noise so the
// photo never shows its repeat; broad colour drift (dry yellow vs green,
// light vs dark) runs over everything. Tinted by season, wet with rain,
// buried under snow in winter. Areas can pass a wear mask (trodden paths and
// scuffed yards round buildings), drawn in bare earth with ragged edges.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

global uniform float snow_amount;
global uniform float wetness;
global uniform vec4 foliage_tint;

uniform vec4 grass : source_color = vec4(0.2, 0.27, 0.14, 1.0);
uniform vec4 dirt : source_color = vec4(0.26, 0.23, 0.19, 1.0);
uniform vec4 mud : source_color = vec4(0.16, 0.12, 0.09, 1.0);
uniform vec4 stone : source_color = vec4(0.38, 0.36, 0.33, 1.0);
uniform vec4 dry : source_color = vec4(0.36, 0.33, 0.23, 1.0);
uniform float grass_amount = 0.75;
uniform float dry_amount = 0.45;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
// photo layers (CC0 Poly Haven); colours above tint them toward the area palette
uniform bool use_tex = false;
uniform bool use_grass2 = false;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass2_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tex_scale = 0.22;
uniform float tex_tint = 0.3;
// wear mask: r = how trodden (0 grass .. 1 bare path); rect = (x0, z0, 1/width, 1/depth) in metres
uniform bool use_wear = false;
uniform sampler2D wear_tex : hint_default_black, filter_linear, repeat_disable;
uniform vec4 wear_rect = vec4(-60.0, -60.0, 0.0083, 0.0083);

vec3 tinted(vec3 t, vec3 c) {
	float tl = dot(t, vec3(0.299, 0.587, 0.114));
	float cl = max(dot(c, vec3(0.299, 0.587, 0.114)), 0.03);
	return mix(t, c * tl / cl, tex_tint);
}

float lum(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

vec2 rot(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

// two rotated, offset samples swapped by a noise mask: hides the repeat
vec3 untiled(sampler2D t, vec2 uv, float m) {
	vec3 a = texture(t, uv).rgb;
	vec3 b = texture(t, rot(uv, 1.93) * 0.79 + vec2(0.41, 0.17)).rgb;
	return mix(a, b, m);
}

// average colour of a whole texture: its smallest mipmap (one fetch)
vec3 avg_tex(sampler2D t) {
	return textureLod(t, vec2(0.5), 14.0).rgb;
}

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float big = texture(noise_tex, p * 0.03).r;
	float mid = texture(noise_tex, p * 0.06 + 3.1).r;
	float fine = texture(noise_tex, p * 0.35 + 7.7).r;
	float speck = texture(noise_tex, p * 1.3 + 1.3).r;
	float huge = texture(noise_tex, p * 0.011 + 0.57).r;
	float drift = texture(noise_tex, p * 0.019 + vec2(6.1, 2.3)).r;
	float swap = smoothstep(0.42, 0.58, texture(noise_tex, p * 0.045 + vec2(1.9, 4.6)).r);
	vec3 gc = mix(grass.rgb, foliage_tint.rgb * 0.7, 0.12);
	// broad dry (yellow-brown) and lush stretches
	float dm = smoothstep(0.55 - dry_amount * 0.3, 0.75 - dry_amount * 0.3, drift * 0.75 + fine * 0.25);
	gc = mix(gc, dry.rgb, dm * 0.35);
	float field = big * 0.62 + mid * 0.28 + fine * 0.1;
	float th = 0.62 - grass_amount * 0.45;
	vec3 col;
	vec3 nm = vec3(0.5, 0.5, 1.0);
	if (use_tex) {
		vec2 uv = p * tex_scale;
		vec2 uv2 = p * tex_scale * 0.37 + vec2(0.31, 0.77);
		vec3 g = untiled(grass_tex, uv, swap);
		g = mix(g, texture(grass_tex, uv2).rgb, 0.3);
		if (use_grass2) {
			vec3 g2 = untiled(grass2_tex, uv * 0.9 + 0.5, 1.0 - swap);
			// match the second grass's overall tone to the first so only the detail changes
			vec3 a1 = avg_tex(grass_tex);
			vec3 a2 = avg_tex(grass2_tex);
			g2 = g2 / max(a2, vec3(0.02)) * a1;
			g = mix(g, g2, smoothstep(0.38, 0.68, mid * 0.6 + drift * 0.4));
		}
		vec3 d = untiled(dirt_tex, uv, 1.0 - swap);
		d = mix(d, texture(dirt_tex, uv2).rgb, 0.3);
		g = tinted(g, gc) * (0.85 + 0.3 * mid);
		d = tinted(d, dirt.rgb) * (0.88 + 0.24 * big);
		// height blend: grass tufts stand proud of the dirt at the border
		float hb = (lum(g) - lum(d)) * 0.6 + (fine - 0.5) * 0.25;
		float gm = smoothstep(-0.06, 0.06, field - th + hb * 0.12);
		// bare worn patches inside the grass
		float bare = smoothstep(0.7, 0.8, texture(noise_tex, p * 0.16 + vec2(5.5, 1.2)).r + (lum(d) - lum(g)) * 0.3);
		gm *= 1.0 - bare * 0.7;
		col = mix(d, g, gm);
		vec3 mc = tinted(untiled(mud_tex, uv * 0.8, swap), mud.rgb);
		float mm = smoothstep(0.62, 0.7, mid + (lum(col) - lum(mc)) * 0.2) * (1.0 - gm) * 0.85;
		col = mix(col, mc, mm);
		vec3 sc = tinted(texture(stone_tex, uv * 1.3).rgb, stone.rgb);
		float sm = smoothstep(0.76, 0.84, speck + lum(sc) * 0.15) * 0.65 * (1.0 - gm * 0.6);
		col = mix(col, sc, sm);
		nm = mix(texture(dirt_nrm, uv).rgb, texture(grass_nrm, uv).rgb, gm);
		if (use_wear) {
			// trodden earth: the mask's soft edge is broken up by fine and mid
			// noise and by the photo's own light/dark, so paths fray into the grass
			float wr = texture(wear_tex, (p - wear_rect.xy) * wear_rect.zw).r;
			vec3 pc = tinted(untiled(path_tex, uv * 0.85 + vec2(0.13, 0.71), swap), dirt.rgb * 1.08) * (0.9 + 0.2 * mid);
			float w = smoothstep(0.3, 0.62, wr + (fine - 0.5) * 0.5 + (speck - 0.5) * 0.18 + (lum(pc) - lum(col)) * 0.35);
			col = mix(col, pc, w);
			// a darker, damper rim where the grass gives way
			col *= 1.0 - 0.1 * w * (1.0 - w) * 4.0;
			nm = mix(nm, texture(path_nrm, uv * 0.85 + vec2(0.13, 0.71)).rgb, w);
		}
	} else {
		float gm = smoothstep(-0.05, 0.05, field - th);
		float mm = smoothstep(0.62, 0.8, mid) * (1.0 - gm) * 0.8;
		float sm = smoothstep(0.78, 0.86, speck) * 0.6;
		vec3 g = gc * (0.75 + 0.5 * fine);
		vec3 d = dirt.rgb * (0.8 + 0.4 * mid);
		col = mix(d, g, gm);
		col = mix(col, mud.rgb, mm);
		col = mix(col, stone.rgb * (0.7 + 0.6 * speck), sm);
		col *= 0.85 + 0.3 * fine;
	}
	// macro light/dark and warm/cool drift so no two stretches match
	col *= 0.8 + 0.4 * huge;
	col *= mix(vec3(1.04, 1.0, 0.93), vec3(0.95, 1.0, 1.04), drift);
	float wet = wetness * (0.6 + 0.4 * (1.0 - big));
	col *= 1.0 - wet * 0.35;
	float snow = snow_amount * smoothstep(0.15, 0.45, big * 0.5 + fine * 0.5 + snow_amount * 0.45);
	if (snow > 0.001) {   // most of the year: skip the snow fetches
		vec3 snow_c = use_tex ? texture(snow_tex, p * tex_scale * 0.7).rgb * 0.95 : vec3(0.82, 0.86, 0.93) * (0.9 + 0.12 * fine);
		col = mix(col, snow_c, snow);
		if (use_tex) {
			nm = mix(nm, texture(snow_nrm, p * tex_scale * 0.7).rgb, snow);
		}
	}
	if (use_tex) {
		NORMAL_MAP = nm;
	}
	ALBEDO = col;
	ROUGHNESS = mix(0.95 - wet * 0.6, 0.6, snow);
	SPECULAR = 0.3 + wet * 0.4;
}
