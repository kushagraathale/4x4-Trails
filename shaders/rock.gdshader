shader_type spatial;
#include "compat.gdshaderinc"
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
varying vec3 op; varying vec3 on; varying float rnd;
void vertex() { vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz; rnd = fract(sin(dot(o.xz, vec2(12.99, 78.23))) * 4375.5); op = mat3(MODEL_MATRIX) * VERTEX + rnd * 17.0; on = normalize(mat3(MODEL_MATRIX) * NORMAL); }
void fragment() {
	vec3 w = pow(abs(on), vec3(4.0)); w /= w.x + w.y + w.z;
	vec4 a = texture(detail, op.zy * 0.23) * w.x + texture(detail, op.xz * 0.23) * w.y + texture(detail, op.xy * 0.23) * w.z;
	vec4 b = texture(detail, op.zy * 1.1) * w.x + texture(detail, op.xz * 1.1) * w.y + texture(detail, op.xy * 1.1) * w.z;
	vec3 c = mix(mix(vec3(0.120, 0.104, 0.090), vec3(0.205, 0.178, 0.150), rnd), vec3(0.28, 0.245, 0.20), smoothstep(0.35, 0.65, a.r));
	c *= 0.62 + 0.76 * b.g; c = mix(c, vec3(0.30, 0.24, 0.17), smoothstep(0.55, 0.95, on.y) * 0.45 * smoothstep(0.35, 0.6, b.g));
	ALBEDO = to_output(c); ROUGHNESS = 0.93; SPECULAR = 0.25;
}
