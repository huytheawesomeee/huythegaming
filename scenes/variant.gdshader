shader_type canvas_item;
// Shiny companion variants: hue shift and tint, or a drifting rainbow, plus a moving shimmer band.

uniform float hue_shift = 0.0;
uniform vec3 tint = vec3(1.0);
uniform bool rainbow = false;
uniform float shimmer = 0.0;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1.0e-10)), d / (q.x + 1.0e-10), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec3 hsv = rgb2hsv(c.rgb);
	hsv.x = fract(hsv.x + hue_shift);
	if (rainbow) {
		hsv.x = fract(hsv.x + TIME * 0.12 + UV.x * 0.6);
		hsv.y = max(hsv.y, 0.45);
	}
	vec3 rgb = hsv2rgb(hsv) * tint;
	float band = 1.0 - smoothstep(0.0, 0.07, abs(fract(UV.x + UV.y * 0.6 - TIME * 0.35) - 0.5));
	rgb += vec3(shimmer * band);
	COLOR = vec4(rgb, c.a) * COLOR;
}
