// Grass blades: dark roots, seasonal tips, wind sway, flattened by snow.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

global uniform float snow_amount;
global uniform vec4 foliage_tint;
uniform vec4 root : source_color = vec4(0.13, 0.15, 0.07, 1.0);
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
	// patches of green and straw-gold grass, so fields aren't one flat colour
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float patch = 0.5 + 0.5 * sin(wp.x * 0.13 + sin(wp.z * 0.09) * 2.0) * cos(wp.z * 0.11);
	// close to the meadow photo underneath, so tufts read as grass, not pale spikes
	vec3 green = vec3(0.27, 0.38, 0.13);
	vec3 tip = mix(green, foliage_tint.rgb * 0.95, 0.2 + 0.35 * patch);
	ALBEDO = mix(root.rgb, tip, smoothstep(0.0, 0.45, h));
	ROUGHNESS = 0.9;
	BACKLIGHT = vec3(0.12, 0.15, 0.05);
}
