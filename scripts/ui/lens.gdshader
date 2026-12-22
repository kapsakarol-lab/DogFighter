shader_type canvas_item;
// Shows the close-up picture inside a circle. The middle is evenly magnified and
// the rim squeezes back to the outside scale, so a plane crossing the edge
// slides in instead of vanishing and reappearing.

uniform sampler2D close_up : filter_linear, repeat_disable;
uniform float power = 2.0;
uniform float flat_share = 0.6;
uniform vec4 ring_color : source_color = vec4(0.85, 0.7, 0.35, 1.0);
uniform float ring_share = 0.015;

// The same sum as View._seen_to_plain().
float seen_to_plain(float seen) {
	if (seen <= flat_share) {
		return seen / power;
	}
	float span = 1.0 - flat_share;
	float t = (seen - flat_share) / span;
	float start = flat_share / power;
	return start + span / power * t + (1.0 - start - span / power) * t * t;
}

void fragment() {
	vec2 away = UV * 2.0 - 1.0;
	float r = length(away);
	float pixel = fwidth(r);
	vec2 spot = r > 0.0001 ? away / r * seen_to_plain(min(r, 1.0)) : vec2(0.0);
	vec3 tone = texture(close_up, spot * 0.5 + 0.5).rgb;
	tone *= 1.0 - 0.28 * smoothstep(0.86, 1.0, r);  // glass darkens at its rim
	float ring = smoothstep(1.0 - ring_share - pixel, 1.0 - ring_share, r);
	tone = mix(tone, ring_color.rgb, ring);
	COLOR = vec4(tone, 1.0 - smoothstep(1.0 - pixel, 1.0, r));
}
