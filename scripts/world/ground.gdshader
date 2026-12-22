shader_type canvas_item;
// The old world, miles below. Noise turned into sea, shore, fields, woods and hills.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec2 camera_ft;
uniform vec2 view_ft;
uniform vec4 haze : source_color;
uniform float haze_amount;
uniform float closeness;  // 0 from high up, 1 just over the treetops

void fragment() {
	vec2 ft = camera_ft + (UV - 0.5) * view_ft;
	float land = texture(noise, ft / 52000.0).r * 0.72 + texture(noise, ft / 13000.0 + 0.37).r * 0.28;
	land += (texture(noise, ft / 2300.0).r - 0.5) * 0.035 + (texture(noise, ft / 700.0).r - 0.5) * 0.012 * closeness;  // ragged coasts
	float detail = texture(noise, ft / 3600.0).r;
	float patches = texture(noise, floor(ft / 420.0) / 23.0).r;
	vec3 sea = mix(vec3(0.13, 0.31, 0.42), vec3(0.22, 0.47, 0.55), smoothstep(0.30, 0.47, land));
	vec3 field = mix(vec3(0.42, 0.52, 0.27), vec3(0.67, 0.61, 0.34), step(0.52, patches));
	vec3 wood = vec3(0.21, 0.35, 0.22);
	vec3 ground = mix(field, wood, smoothstep(0.5, 0.6, detail));
	ground = mix(vec3(0.80, 0.74, 0.55), ground, smoothstep(0.475, 0.495, land));
	ground = mix(ground, vec3(0.47, 0.41, 0.35), smoothstep(0.60, 0.68, land + (detail - 0.5) * 0.12));
	ground = mix(ground, vec3(0.94, 0.95, 0.97), smoothstep(0.70, 0.74, land + (detail - 0.5) * 0.12));
	// Trees and ploughed furrows appear as you get low: the warning that this is solid.
	float trees = smoothstep(0.60, 0.64, texture(noise, ft / 900.0).r);
	float furrows = step(0.5, fract((ft.x * 0.6 + ft.y * (patches - 0.5) * 3.0) / 34.0));
	ground *= 1.0 - closeness * 0.10 * furrows * step(detail, 0.5);
	ground = mix(ground, vec3(0.10, 0.22, 0.13), trees * closeness * 0.85);
	sea += closeness * 0.05 * smoothstep(0.55, 0.62, texture(noise, ft / 700.0 + TIME * 0.004).r);
	vec3 colour = mix(sea + (detail - 0.5) * 0.04, ground, smoothstep(0.465, 0.475, land));
	COLOR = vec4(mix(colour, haze.rgb, haze_amount), 1.0);
}
