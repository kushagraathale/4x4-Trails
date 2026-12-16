shader_type spatial;
#include "compat.gdshaderinc"
uniform sampler2D color_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic;             // ao, roughness, clearcoat
uniform vec4 repaint = vec4(0.0);                                        // another body colour; the dust stays as it is
void fragment() {
	vec3 c = to_linear(texture(color_tex, UV).rgb), o = texture(orm_tex, UV).rgb;
	float yellow = smoothstep(0.45, 0.80, 1.0 - c.b / max(c.r, 0.002)) * repaint.a; c = mix(c, repaint.rgb * c.r * 1.45, yellow);
	c = max(mix(vec3(dot(c, vec3(0.3, 0.6, 0.1))), c, 1.12), 0.0) * 0.80;          // keeps its colour in full sun
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);
	ALBEDO = to_output(mix(c, c * vec3(0.68, 0.56, 0.45), f * 0.8 * o.b));         // deeper colour at glancing angles
	float open = smoothstep(0.45, 0.95, o.r) * smoothstep(0.02, 0.24, dot(NORMAL, VIEW));                               // no sky reflections down inside the panel gaps
	ROUGHNESS = clamp(o.g, 0.25, 1.0); CLEARCOAT = o.b * o.b * 0.65 * open * (1.0 - 0.55 * f); CLEARCOAT_ROUGHNESS = 0.10 + (1.0 - o.b) * 0.5; SPECULAR = 0.30 * open * (1.0 - 0.5 * f);
	AO = o.r; AO_LIGHT_AFFECT = 0.25;
}
