// Dead Season - ground. Blends grass, dirt, mud and stones with large-scale
// noise, tinted by season, wet with rain, buried under snow in winter.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

global uniform float snow_amount;
global uniform float wetness;
global uniform vec4 foliage_tint;

uniform vec4 grass : source_color = vec4(0.2, 0.27, 0.14, 1.0);
uniform vec4 dirt : source_color = vec4(0.26, 0.23, 0.19, 1.0);
uniform vec4 mud : source_color = vec4(0.16, 0.12, 0.09, 1.0);
uniform vec4 stone : source_color = vec4(0.38, 0.36, 0.33, 1.0);
uniform float grass_amount = 0.75;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
// photo layers (CC0 Poly Haven); colours above tint them toward the area palette
uniform bool use_tex = false;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tex_scale = 0.22;
uniform float tex_tint = 0.3;

vec3 tinted(vec3 t, vec3 c) {
	float tl = dot(t, vec3(0.299, 0.587, 0.114));
	float cl = max(dot(c, vec3(0.299, 0.587, 0.114)), 0.03);
	return mix(t, c * tl / cl, tex_tint);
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
	vec3 gc = mix(grass.rgb, foliage_tint.rgb * 0.7, 0.12);
	float gm = smoothstep(0.5 - grass_amount * 0.5, 0.75 - grass_amount * 0.4, big * 0.7 + mid * 0.3);
	float mm = smoothstep(0.62, 0.8, mid) * (1.0 - gm) * 0.8;
	float sm = smoothstep(0.78, 0.86, speck) * 0.6;
	vec3 col;
	vec3 nm = vec3(0.5, 0.5, 1.0);
	if (use_tex) {
		vec2 uv = p * tex_scale;
		vec2 uv2 = p * tex_scale * 0.37 + vec2(0.31, 0.77);
		// two scales blended to hide tiling
		vec3 g = mix(texture(grass_tex, uv).rgb, texture(grass_tex, uv2).rgb, 0.35);
		vec3 d = mix(texture(dirt_tex, uv).rgb, texture(dirt_tex, uv2).rgb, 0.35);
		g = tinted(g, gc) * (0.85 + 0.3 * mid);
		d = tinted(d, dirt.rgb) * (0.9 + 0.2 * big);
		col = mix(d, g, gm);
		col = mix(col, tinted(texture(mud_tex, uv * 0.8).rgb, mud.rgb), mm);
		col = mix(col, tinted(texture(stone_tex, uv * 1.3).rgb, stone.rgb), sm);
		nm = mix(texture(dirt_nrm, uv).rgb, texture(grass_nrm, uv).rgb, gm);
	} else {
		vec3 g = gc * (0.75 + 0.5 * fine);
		vec3 d = dirt.rgb * (0.8 + 0.4 * mid);
		col = mix(d, g, gm);
		col = mix(col, mud.rgb, mm);
		col = mix(col, stone.rgb * (0.7 + 0.6 * speck), sm);
		col *= 0.85 + 0.3 * fine;
	}
	float wet = wetness * (0.6 + 0.4 * (1.0 - big));
	col *= 1.0 - wet * 0.35;
	float snow = snow_amount * smoothstep(0.15, 0.45, big * 0.5 + fine * 0.5 + snow_amount * 0.45);
	vec3 snow_c = use_tex ? texture(snow_tex, p * tex_scale * 0.7).rgb * 0.95 : vec3(0.82, 0.86, 0.93) * (0.9 + 0.12 * fine);
	col = mix(col, snow_c, snow);
	if (use_tex) {
		NORMAL_MAP = mix(nm, texture(snow_nrm, p * tex_scale * 0.7).rgb, snow);
	}
	ALBEDO = col;
	ROUGHNESS = mix(0.95 - wet * 0.6, 0.6, snow);
	SPECULAR = 0.3 + wet * 0.4;
}
