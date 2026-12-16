shader_type spatial;
#include "compat.gdshaderinc"
uniform sampler2D height_tex : filter_nearest, repeat_disable;
uniform sampler2D normal_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D mask_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool outer = false; uniform bool turned = false;
varying vec3 wp; varying vec3 wn;
void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (!outer) {
		float skirt = VERTEX.y;
		ivec2 c = clamp(ivec2(round((p.xz + 512.0) * 2.0)), ivec2(0), ivec2(2048));
		p.y = texelFetch(height_tex, c, 0).r + skirt; VERTEX.y = p.y;
		wn = vec3(0.0, 1.0, 0.0);
	} else { wn = NORMAL; }
	wp = p;
}
void fragment() {
	vec2 uv = (wp.xz + 512.0) / 1024.0 * (2048.0 / 2049.0) + 0.5 / 2049.0;
	vec3 n; vec4 m;
	if (outer) { n = normalize(wn); m = vec4(0.0, 0.0, 0.5, 0.0); }
	else { vec2 q = texture(normal_tex, uv).rg * 2.0 - 1.0; if (turned) q.y = -q.y; n = normalize(vec3(q.x, sqrt(max(0.02, 1.0 - dot(q, q))), q.y)); m = texture(mask_tex, uv); }
	float flat_ = n.y;
	float n0 = texture(detail, wp.xz * 0.0071).r, n1 = texture(detail, wp.xz * 0.061 + 0.3).r;
	vec4 d2 = texture(detail, wp.xz * 0.42); vec4 d3 = texture(detail, wp.zx * 0.93 + 0.2);
	float away = smoothstep(60.0, 320.0, -VERTEX.z); float n2 = mix(d2.g, 0.5, away); float n3 = mix(d3.g, 0.5, away);
	if (outer) m.b = smoothstep(0.45, 0.62, n0 * 0.6 + n1 * 0.4) * smoothstep(0.72, 0.88, flat_);
	float road = smoothstep(0.25, 0.75, m.r + (n1 - 0.5) * 0.5 + (n2 - 0.5) * 0.3), rut = m.g;
	vec3 soil = mix(vec3(0.165, 0.112, 0.064), vec3(0.295, 0.212, 0.132), n1);
	soil = mix(soil, vec3(0.35, 0.265, 0.170), smoothstep(0.45, 0.8, n2) * 0.7);
	soil = mix(soil, vec3(0.10, 0.075, 0.052), smoothstep(0.55, 0.8, n3) * 0.5);
	vec3 packed = mix(vec3(0.250, 0.178, 0.108), vec3(0.370, 0.278, 0.178), n1);
	packed = mix(packed, vec3(0.43, 0.335, 0.222), smoothstep(0.45, 0.8, n2) * 0.6);
	packed = mix(packed, vec3(0.160, 0.108, 0.062), rut * smoothstep(0.35, 0.62, n1) * 0.75);
	vec3 turf = mix(vec3(0.068, 0.062, 0.022), vec3(0.185, 0.150, 0.062), n2 * 0.6 + n1 * 0.4);
	turf = mix(turf, vec3(0.075, 0.085, 0.028), smoothstep(0.42, 0.65, n0));
	vec3 rock = mix(vec3(0.095, 0.080, 0.066), vec3(0.255, 0.215, 0.175), mix(texture(detail, vec2(wp.x + wp.z, wp.y * 2.2) * 0.11).r, texture(detail, vec2(wp.x + wp.z * 0.7, wp.y * 1.7 + wp.z * 0.3) * 0.0043).r, away));
	rock *= 0.75 + 0.5 * mix(texture(detail, vec2(wp.x - wp.z, wp.y) * 0.5).g, texture(detail, vec2(wp.x * 0.8 - wp.z, wp.y * 1.3 + wp.x * 0.2) * 0.017).r, away);
	float g = smoothstep(0.25, 0.6, m.b + (n2 - 0.5) * 0.5);
	vec3 c = mix(soil, turf, g);
	float steep = smoothstep(0.84, 0.70, flat_ + (n1 - 0.5) * 0.22);
	c = mix(c, rock, steep);
	vec3 earth = mix(vec3(0.118, 0.082, 0.052), vec3(0.305, 0.232, 0.156), texture(detail, vec2(wp.x + wp.z, wp.y * 1.6) * 0.23).r);
	c = mix(c, earth, m.a * smoothstep(0.97, 0.82, flat_) * 0.85);
	c = mix(c, packed, road);
	float peb = max(d2.b * step(0.25, d2.b), d3.b * 0.8) * (1.0 - g * 0.85) * (1.0 - rut * 0.6);
	c = mix(c, mix(vec3(0.135, 0.115, 0.098), vec3(0.40, 0.345, 0.280), d2.a), smoothstep(0.12, 0.45, peb) * 0.75);
	float far_ = smoothstep(25.0, 140.0, -VERTEX.z);
	vec3 t2 = texture(detail_n, wp.xz * 0.42).xyz * 2.0 - 1.0, t3 = texture(detail_n, wp.xz * 0.06).xyz * 2.0 - 1.0;
	vec3 wnm = normalize(n + vec3(t2.x, 0.0, t2.y) * mix(0.75, 0.0, far_) + vec3(t3.x, 0.0, t3.y) * mix(0.6, 0.0, away));
	NORMAL = normalize((VIEW_MATRIX * vec4(wnm, 0.0)).xyz);
	ALBEDO = to_output(c); ROUGHNESS = 0.95 - rut * 0.12; SPECULAR = 0.25;
	AO = mix(1.0, 0.75 + 0.25 * smoothstep(0.2, 0.6, n2), 1.0 - far_); AO_LIGHT_AFFECT = 0.3;
}
