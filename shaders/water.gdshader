shader_type spatial;
#include "compat.gdshaderinc"
render_mode cull_disabled, shadows_disabled;
uniform sampler2D detail_n : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 a = texture(detail_n, wp.xz * 0.035 + TIME * vec2(0.006, 0.004)).xy * 2.0 - 1.0, b = texture(detail_n, wp.zx * 0.11 - TIME * vec2(0.010, 0.013)).xy * 2.0 - 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(a.x * 0.10 + b.x * 0.07, 1.0, a.y * 0.10 + b.y * 0.07)), 0.0)).xyz);
	float dz = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	dz = dz * 2.0 - 1.0;
#endif
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, dz, 1.0); float deep = max(0.0, VERTEX.z - p.z / p.w);
	float t = 1.0 - exp(-deep * 0.55);
	ALBEDO = to_output(mix(vec3(0.10, 0.14, 0.11), vec3(0.010, 0.040, 0.046), t)); ROUGHNESS = 0.06; SPECULAR = 0.6; METALLIC = 0.0; ALPHA = clamp(t * 1.15 + 0.05, 0.0, 0.97);
}
