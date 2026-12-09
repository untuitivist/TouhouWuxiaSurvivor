shader_type canvas_item;

// Authentic Touhou etama white-core tint shader (GL Compatibility / WebGL 2.0 safe).
// Tints the outer glowing ring of unpacked Touhou etama sprites to COLOR.rgb
// while preserving the pure-white high-contrast center for maximum bullet readability.

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	float core = smoothstep(0.84, 0.96, lum);
	vec3 rim = COLOR.rgb * clamp(lum * 1.65, 0.25, 1.15);
	vec3 rgb = mix(rim, vec3(1.0, 0.99, 0.96), core);
	COLOR = vec4(rgb, tex.a * COLOR.a);
}
