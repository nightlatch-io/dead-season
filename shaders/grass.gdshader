// Grass blades: dark roots, seasonal tips, wind sway, flattened by snow.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

global uniform float snow_amount;
global uniform vec4 foliage_tint;
uniform vec4 root : source_color = vec4(0.12, 0.13, 0.06, 1.0);
uniform float sway = 0.12;

varying float h;

void vertex() {
	h = VERTEX.y;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(TIME * 1.7 + wp.x * 0.35 + wp.z * 0.21) + 0.5 * sin(TIME * 3.1 + wp.x * 1.1);
	VERTEX.x += w * sway * h;
	VERTEX.z += w * sway * 0.5 * h;
	VERTEX.y *= 1.0 - snow_amount * 0.85;
}

void fragment() {
	vec3 tip = foliage_tint.rgb * 1.15;
	ALBEDO = mix(root.rgb, tip, clamp(h * 1.6, 0.0, 1.0));
	ROUGHNESS = 0.9;
	BACKLIGHT = vec3(0.25, 0.3, 0.1);
}
