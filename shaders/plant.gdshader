shader_type spatial;
#include "compat.gdshaderinc"
render_mode cull_disabled, diffuse_lambert_wrap;
uniform float sway = 0.05; uniform float light_through = 0.35;
varying vec3 col;
void vertex() {
	col = COLOR.rgb; vec3 w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	VERTEX.x += sin(TIME * 1.3 + w.x * 0.2 + VERTEX.y * 0.6) * sway * VERTEX.y * 0.1;
}
void fragment() { if (!FRONT_FACING) NORMAL = -NORMAL; ALBEDO = to_output(col); ROUGHNESS = 0.85; SPECULAR = 0.2; BACKLIGHT = to_output(col * light_through); }
