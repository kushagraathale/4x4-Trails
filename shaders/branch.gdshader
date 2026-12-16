shader_type spatial;
#include "compat.gdshaderinc"
render_mode cull_disabled, diffuse_lambert_wrap;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
void vertex() { vec3 w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz; VERTEX.xz += vec2(sin(TIME * 1.1 + w.x * 0.2 + VERTEX.y * 0.5), cos(TIME * 0.9 + w.z * 0.2)) * 0.0045 * VERTEX.y * (0.3 + UV.x); }
void fragment() {
	vec4 t = texture(tex, UV); vec2 px = UV * vec2(textureSize(tex, 0)); vec2 dx = dFdx(px), dy = dFdy(px);
	float lod = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy)))); ALPHA = t.a * (1.0 + lod * 0.28); ALPHA_SCISSOR_THRESHOLD = 0.42;   // keeps branches full at a distance
	if (!IN_SHADOW_PASS && fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) > smoothstep(1.0, 3.2, length(VERTEX))) discard;   // melt away when right in front of the camera
	if (!FRONT_FACING) NORMAL = -NORMAL;
	vec3 c = to_linear(t.rgb) * COLOR.rgb * 0.95; ALBEDO = to_output(c); ROUGHNESS = 0.9; SPECULAR = 0.15; BACKLIGHT = to_output(c * 0.45);
}
