// Screen-space "oil paint" pass: anisotropy-free Kuwahara filter that turns
// the render into brush strokes, plus colour grading (cool shadows, warm
// highlights), optional film grain (off by default) and vignette.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform int radius = 3;
uniform float grain = 0.0;
uniform float vignette = 0.45;
uniform float grade = 1.0;
uniform vec3 shadow_tint = vec3(0.86, 0.93, 1.1);
uniform vec3 highlight_tint = vec3(1.04, 1.0, 0.93);
uniform float damage_flash = 0.0;
uniform float cold = 0.0;
// muted war-diary look: drained colour, firmer contrast, charcoal ink edges
uniform float saturation = 1.0;
uniform float contrast = 1.12;
uniform float ink = 0.4;
uniform vec3 paper = vec3(0.92, 0.9, 0.85);

// PCG-style integer hash: uniform, no visible structure, exact on every GPU
float hash_px(uvec2 p, uint f) {
	uint v = p.x * 1973u + p.y * 9277u + f * 26699u;
	v = v * 747796405u + 2891336453u;
	v = ((v >> ((v >> 28u) + 4u)) ^ v) * 277803737u;
	v = (v >> 22u) ^ v;
	return float(v) / 4294967295.0;
}

float luma(vec2 uv) {
	return dot(textureLod(screen_tex, uv, 0.0).rgb, vec3(0.299, 0.587, 0.114));
}

vec4 region(vec2 uv, vec2 px, ivec2 lo, ivec2 hi) {
	vec3 sum = vec3(0.0);
	vec3 sq = vec3(0.0);
	float n = 0.0;
	for (int x = lo.x; x <= hi.x; x++) {
		for (int y = lo.y; y <= hi.y; y++) {
			vec3 c = textureLod(screen_tex, uv + vec2(float(x), float(y)) * px, 0.0).rgb;
			sum += c;
			sq += c * c;
			n += 1.0;
		}
	}
	vec3 mean = sum / n;
	vec3 v = abs(sq / n - mean * mean);
	return vec4(mean, v.r + v.g + v.b);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE * 1.0;
	vec3 col;
	if (radius > 0) {
		vec4 a = region(uv, px, ivec2(-radius, -radius), ivec2(0, 0));
		vec4 b = region(uv, px, ivec2(0, -radius), ivec2(radius, 0));
		vec4 c = region(uv, px, ivec2(-radius, 0), ivec2(0, radius));
		vec4 d = region(uv, px, ivec2(0, 0), ivec2(radius, radius));
		vec4 best = a;
		if (b.a < best.a) best = b;
		if (c.a < best.a) best = c;
		if (d.a < best.a) best = d;
		col = best.rgb;
	} else {
		col = textureLod(screen_tex, uv, 0.0).rgb;
	}
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 graded = col * mix(shadow_tint, highlight_tint, smoothstep(0.15, 0.75, l));
	graded = mix(graded, vec3(l) * vec3(0.85, 0.92, 1.1), cold * 0.35);
	col = mix(col, graded, grade);
	// gentle S-curve and saturation lift so fog and grading don't flatten the frame
	vec3 sc = col / (col + vec3(0.18));
	col = mix(col, col * (0.82 + 0.5 * smoothstep(0.0, 1.0, sc)), 0.6 * grade);
	float l2 = dot(col, vec3(0.299, 0.587, 0.114));
	col = max(mix(vec3(l2), col, 1.0 + 0.04 * grade), vec3(0.0));
	// ink: luminance edges drawn as soft charcoal lines
	if (ink > 0.0) {
		vec2 e = SCREEN_PIXEL_SIZE * 1.5;
		float gx = luma(uv + vec2(e.x, 0.0)) - luma(uv - vec2(e.x, 0.0));
		float gy = luma(uv + vec2(0.0, e.y)) - luma(uv - vec2(0.0, e.y));
		float edge = smoothstep(0.04, 0.2, length(vec2(gx, gy)));
		col *= 1.0 - edge * ink * 0.6;
	}
	float lm = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(lm), col, saturation);
	col = (col - 0.45) * contrast + 0.45;
	col = max(col, vec3(0.0)) * paper;
	if (grain > 0.0) {
		// Integer hash per pixel (no sin(): its precision collapses on big
		// arguments into crawling diagonal stripes). The frame index wraps so
		// the input never grows; stronger in the darks like real film.
		uint fr = uint(mod(floor(TIME * 24.0), 256.0));
		float g = hash_px(uvec2(FRAGCOORD.xy), fr);
		col += (g - 0.5) * 0.06 * grain * (1.0 - 0.6 * smoothstep(0.2, 0.8, lm));
	}
	vec2 vc = uv - 0.5;
	float vig = 1.0 - smoothstep(0.35, 0.95, length(vc * vec2(1.25, 1.0)));
	col *= mix(1.0, vig, vignette);
	col = mix(col, vec3(0.5, 0.02, 0.0), damage_flash * (1.0 - vig) * 0.8);
	COLOR = vec4(col, 1.0);
}
