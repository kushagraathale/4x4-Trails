// The browser renderer expects ALBEDO encoded as sRGB and does not decode source_color textures; the desktop one works in linear light.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
vec3 to_linear(vec3 c) { return pow(c, vec3(2.2)); }
vec3 to_output(vec3 c) { return pow(max(c, vec3(0.0)), vec3(1.0 / 2.2)); }
#else
vec3 to_linear(vec3 c) { return c; }
vec3 to_output(vec3 c) { return c; }
#endif
