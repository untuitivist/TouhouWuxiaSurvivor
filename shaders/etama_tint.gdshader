shader_type canvas_item;

// Authentic Touhou etama white-core tint shader (GL Compatibility / WebGL 2.0 safe).
// Captures pure per-instance color in vertex() so TEXTURE doesn't pre-multiply/corrupt it.

varying vec4 v_inst_color;

void vertex() {
	v_inst_color = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	float core = smoothstep(0.84, 0.96, lum);
	vec3 rim = v_inst_color.rgb * clamp(lum * 1.55, 0.35, 1.15);
	vec3 rgb = mix(rim, vec3(1.0, 0.99, 0.96), core);
	COLOR = vec4(rgb, tex.a * v_inst_color.a);
}
