shader_type canvas_item;
// Old gun-camera film: brown and grainy, with dark corners and a few scratches.

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float clock = 0.0;
uniform float strength : hint_range(0.0, 1.0) = 0.75;

float noise(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 real = texture(screen, SCREEN_UV).rgb;
	float light = dot(real, vec3(0.35, 0.5, 0.15));
	light = clamp((light - 0.5) * 1.25 + 0.52, 0.0, 1.0);
	vec3 film = mix(vec3(0.09, 0.06, 0.04), vec3(1.0, 0.92, 0.76), light);
	vec3 tone = mix(real, film, strength);
	float frame = floor(clock * 14.0);
	tone += (noise(floor(SCREEN_UV * vec2(640.0, 360.0)) + frame) - 0.5) * 0.09;
	float scratch = noise(vec2(frame, 3.0));
	tone += 0.16 * step(0.55, noise(vec2(frame, 9.0))) * smoothstep(0.0012, 0.0, abs(SCREEN_UV.x - scratch));
	tone *= 0.95 + 0.05 * noise(vec2(frame, 1.0));
	vec2 off = (SCREEN_UV - 0.5) * vec2(1.0, 0.95);
	tone *= 1.0 - smoothstep(0.36, 0.74, length(off)) * 0.75;
	COLOR = vec4(tone, 1.0);
}
