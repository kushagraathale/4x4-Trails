shader_type spatial;
render_mode shadows_disabled;
uniform sampler2D color_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : filter_linear_mipmap_anisotropic, repeat_disable;
void fragment() {
	vec3 q = texture(normal_tex, UV).xyz * 2.0 - 1.0;                 // x east, y north, z up in the source map
	vec3 n = normalize(vec3(q.x, q.z, -q.y));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = texture(color_tex, UV).rgb; ROUGHNESS = 0.92; SPECULAR = 0.2;
}
