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
	vec3 g = mix(grass.rgb, foliage_tint.rgb * 0.7, 0.3) * (0.75 + 0.5 * fine);
	vec3 d = dirt.rgb * (0.8 + 0.4 * mid);
	float gm = smoothstep(0.5 - grass_amount * 0.5, 0.75 - grass_amount * 0.4, big * 0.7 + mid * 0.3);
	vec3 col = mix(d, g, gm);
	col = mix(col, mud.rgb, smoothstep(0.62, 0.8, mid) * (1.0 - gm) * 0.8);
	col = mix(col, stone.rgb * (0.7 + 0.6 * speck), smoothstep(0.78, 0.86, speck) * 0.6);
	col *= 0.85 + 0.3 * fine;
	float wet = wetness * (0.6 + 0.4 * (1.0 - big));
	col *= 1.0 - wet * 0.35;
	float snow = snow_amount * smoothstep(0.15, 0.45, big * 0.5 + fine * 0.5 + snow_amount * 0.45);
	col = mix(col, vec3(0.82, 0.86, 0.93) * (0.9 + 0.12 * fine), snow);
	ALBEDO = col;
	ROUGHNESS = mix(0.95 - wet * 0.6, 0.6, snow);
	SPECULAR = 0.3 + wet * 0.4;
}
