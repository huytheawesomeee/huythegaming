shader_type canvas_item;
// The painted sky. At light 0 it is nearly black; as light rises to 1, colour spreads
// out from the planet and stars come on. hue_shift and tint give each universe its look.

uniform float light : hint_range(0.0, 1.0) = 1.0;
uniform float hue_shift = 0.0;
uniform vec3 tint = vec3(1.0);
// 1 during a dance party: coloured disco beams sweep round the planet.
uniform float party = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec3 rotate_hue(vec3 c, float turn) {
	const vec3 axis = vec3(0.57735);
	float a = turn * TAU;
	return c * cos(a) + cross(axis, c) * sin(a) + axis * dot(axis, c) * (1.0 - cos(a));
}

void fragment() {
	vec3 painted = clamp(rotate_hue(texture(TEXTURE, UV).rgb, hue_shift) * tint, 0.0, 1.0);
	float grey = dot(painted, vec3(0.3, 0.59, 0.11));
	float reach = light * 1.5;
	float lit = 1.0 - smoothstep(reach - 0.5, reach, length((UV - 0.5) * vec2(1.4, 1.0)));
	vec3 rgb = mix(grey * vec3(0.10, 0.11, 0.17), painted * mix(0.6, 1.0, light), lit);

	vec2 grid = UV * vec2(63.0, 27.0);
	vec2 cell = floor(grid);
	float pick = hash(cell);
	if (pick < 0.01 + 0.2 * light) {
		vec2 spot = 0.25 + 0.5 * vec2(hash(cell + 7.3), hash(cell + 19.1));
		float glow = 1.0 - smoothstep(0.0, 0.05 + 0.09 * hash(cell + 3.7), length(fract(grid) - spot));
		rgb += vec3(1.0, 0.95, 0.8) * glow * (0.65 + 0.35 * sin(TIME * 1.5 + pick * 400.0));
	}
	vec2 ray = (UV - 0.5) * vec2(3.2, 1.0);
	float turn = atan(ray.y, ray.x) / TAU;
	vec3 disco = 0.5 + 0.5 * cos(TAU * (turn * 2.0 + TIME * 0.2 + vec3(0.0, 0.33, 0.67)));
	rgb += disco * smoothstep(0.2, 0.9, sin(TAU * (turn * 6.0 + TIME * 0.35))) * 0.45 * party;
	COLOR = vec4(rgb, 1.0);
}
