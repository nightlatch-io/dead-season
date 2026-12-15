// Dead Season - "painted" surface shader used by every procedural prop.
// Breaks up flat colours with layered world-space noise (brush value
// variation, grime blotches, ground-up dirt), plank lines, seasonal foliage
// tint and snow that settles on upward-facing surfaces.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float snow_amount;
global uniform float wetness;
global uniform vec4 foliage_tint;

uniform vec4 albedo : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 albedo2 : source_color = vec4(0.4, 0.4, 0.4, 1.0);
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float noise_scale = 0.35;
uniform float grime = 0.35;
uniform float roughness_base = 0.85;
uniform float metallic = 0.0;
uniform float foliage = 0.0;
uniform float snow_cover = 1.0;
uniform float stripes = 0.0;
uniform float emission_strength = 0.0;
uniform vec4 emission_color : source_color = vec4(1.0, 0.6, 0.2, 1.0);

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float tri(vec3 p, vec3 n, float s) {
	vec3 b = pow(abs(n), vec3(4.0));
	b /= (b.x + b.y + b.z + 0.0001);
	float x = texture(noise_tex, p.yz * s).r;
	float y = texture(noise_tex, p.xz * s).r;
	float z = texture(noise_tex, p.xy * s).r;
	return x * b.x + y * b.y + z * b.z;
}

void fragment() {
	float n1 = tri(wpos, wnrm, noise_scale);
	float n2 = tri(wpos * 2.7 + 13.0, wnrm, noise_scale);
	float n3 = tri(wpos * 0.23 + 3.0, wnrm, noise_scale);
	float n4 = tri(wpos * 6.1 + 7.0, wnrm, noise_scale);
	vec3 col = mix(albedo.rgb, albedo2.rgb, smoothstep(0.32, 0.68, n3));
	col *= 0.72 + 0.56 * n1;
	col *= 0.9 + 0.2 * n4;
	col = mix(col, col * vec3(0.5, 0.45, 0.38), grime * smoothstep(0.52, 0.85, n2));
	col *= mix(1.0, 0.6 + 0.4 * smoothstep(0.0, 1.4, wpos.y), grime);
	if (stripes > 0.0) {
		float s = abs(sin(wpos.y * stripes * 3.14159 + n1 * 0.6));
		col *= 0.78 + 0.22 * smoothstep(0.0, 0.18, s);
	}
	if (foliage > 0.0) {
		col = mix(col, foliage_tint.rgb * (0.6 + 0.8 * n1) * (0.8 + 0.4 * n3), foliage);
	}
	float snow = snow_amount * snow_cover * smoothstep(0.45, 0.85, wnrm.y + (n1 - 0.5) * 0.7);
	col = mix(col, vec3(0.84, 0.88, 0.95) * (0.88 + 0.14 * n2), snow);
	ALBEDO = col;
	ROUGHNESS = clamp(mix(roughness_base - wetness * 0.45 * (1.0 - foliage), 0.55, snow), 0.05, 1.0);
	METALLIC = metallic * (1.0 - snow);
	SPECULAR = 0.35 + wetness * 0.35;
	EMISSION = emission_color.rgb * emission_strength;
}
