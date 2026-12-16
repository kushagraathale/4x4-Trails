shader_type spatial;
#include "compat.gdshaderinc"
render_mode cull_disabled, diffuse_lambert_wrap, shadows_disabled;
uniform sampler2D height_tex : filter_nearest, repeat_disable;
uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform vec3 car_pos = vec3(0.0);
varying vec3 col;
float hgt(vec2 p) {
	vec2 q = clamp((p + 512.0) * 2.0, vec2(0.0), vec2(2047.0)); ivec2 i = ivec2(floor(q)); vec2 f = q - vec2(i);
	return mix(mix(texelFetch(height_tex, i, 0).r, texelFetch(height_tex, i + ivec2(1, 0), 0).r, f.x), mix(texelFetch(height_tex, i + ivec2(0, 1), 0).r, texelFetch(height_tex, i + ivec2(1, 1), 0).r, f.x), f.y);
}
float hash(vec2 p) { vec3 a = fract(vec3(p.xyx) * 0.1031); a += dot(a, a.yzx + 33.33); return fract((a.x + a.y) * a.z); }
void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float r = hash(floor(o.xz * 37.0)), r2 = hash(floor(o.zx * 23.0) + 7.0);
	float m = textureLod(mask_tex, (o.xz + 512.0) / 1024.0, 0.0).b;
	float dist = distance(o.xz, CAMERA_POSITION_WORLD.xz);
	float s = step(r, m * 1.15 - 0.12) * (0.7 + 0.8 * r2) * (1.0 - smoothstep(30.0, 44.0, dist + r * 8.0));
	vec3 v = VERTEX * s; float tip = VERTEX.y * VERTEX.y;
	vec3 w = mat3(MODEL_MATRIX) * v;
	w.xz += vec2(sin(TIME * 1.7 + o.x * 0.35 + o.z * 0.2), cos(TIME * 1.3 + o.z * 0.3)) * 0.10 * tip * s;
	vec2 away = o.xz - car_pos.xz; float cl = 1.0 - smoothstep(0.6, 1.3, length(away)); w.y *= 1.0 - 0.7 * cl;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(o + w + vec3(0.0, hgt(o.xz) - o.y, 0.0), 1.0)).xyz;
	if (s <= 0.0) VERTEX = vec3(0.0, -9999.0, 0.0);
	col = COLOR.rgb * mix(vec3(0.38, 0.52, 0.42), vec3(0.64, 0.64, 0.62), r2);
}
void fragment() { NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + VIEW * 0.15); ALBEDO = to_output(col); ROUGHNESS = 0.9; SPECULAR = 0.15; BACKLIGHT = to_output(col * 0.35); }
