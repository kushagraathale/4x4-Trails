shader_type canvas_item;
uniform sampler2D relief : filter_linear; uniform sampler2D fog : filter_linear;
uniform vec2 centre = vec2(0.5); uniform float span = 1.0; uniform bool round_ = false;
void fragment() {
	vec2 q = UV - 0.5; vec2 uv = centre + q * span; vec3 c = texture(relief, uv).rgb; float seen = texture(fog, uv).r;
	// unexplored land shows only as a faint old sketch
	vec3 paper = (vec3(0.16, 0.15, 0.13) * 0.75 + vec3(dot(c, vec3(0.33))) * vec3(0.30, 0.27, 0.22)) * (0.92 + 0.08 * sin((uv.x + uv.y) * 900.0)); c = mix(paper, c, smoothstep(0.15, 0.7, seen));
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) c = vec3(0.08);
	float a = 0.96; if (round_) { float r = length(q); a = 0.92 * smoothstep(0.5, 0.49, r); c = mix(c, vec3(0.05), smoothstep(0.475, 0.485, r)); }
	COLOR = vec4(c, a);
}
