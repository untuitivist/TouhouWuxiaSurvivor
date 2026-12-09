shader_type canvas_item;

// Single-draw-call GPU instanced danmaku bullet shader (GL Compatibility / WebGL 2.0 safe).
// Texture channels:
//   R = saturated colored rim mask (tinted by per-instance COLOR.rgb)
//   G = pure high-contrast white core mask
//   A = silhouette alpha (outer dark 1px outline wherever A > 0 and R+G == 0)

void fragment() {
	vec4 m = texture(TEXTURE, UV);
	vec3 col = mix(vec3(0.04, 0.05, 0.07), COLOR.rgb, m.r);
	col = mix(col, vec3(1.0, 0.99, 0.96), m.g);
	COLOR = vec4(col, m.a * COLOR.a);
}
