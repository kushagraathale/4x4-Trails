shader_type sky;
#include "compat.gdshaderinc"
uniform sampler2D pano : source_color, filter_linear, repeat_enable, hint_default_black;
uniform float strength = 1.0;
void sky() {
	vec3 d = normalize(vec3(EYEDIR.x, max(EYEDIR.y, -0.02) - 0.028, EYEDIR.z)); // drop the painted horizon slightly
	vec3 b = vec3(d.x, -d.z, d.y);
	vec2 uv = vec2(0.5 + atan(b.x, b.y) / TAU, acos(clamp(b.z, -1.0, 1.0)) / PI);
	COLOR = to_output(to_linear(textureLod(pano, uv, 0.0).rgb) * strength);
	if (LIGHT0_ENABLED && !AT_CUBEMAP_PASS) { COLOR += LIGHT0_COLOR * 18.0 * smoothstep(0.99988, 0.99995, dot(EYEDIR, LIGHT0_DIRECTION)); }
}
