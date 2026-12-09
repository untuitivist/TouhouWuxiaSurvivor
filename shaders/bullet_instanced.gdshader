shader_type canvas_item;

// Single-draw-call GPU instanced orb/bullet shader (GL Compatibility / WebGL 2.0 safe).
// Captures pure instance color in vertex() before fragment() multiplies by TEXTURE!

varying vec4 v_inst_color;

void vertex() {
	v_inst_color = COLOR;
}

void fragment() {
	vec4 m = texture(TEXTURE, UV);
	vec3 col = mix(vec3(0.04, 0.05, 0.07), v_inst_color.rgb, m.r);
	col = mix(col, vec3(1.0, 0.99, 0.96), m.g);
	COLOR = vec4(col, m.a * v_inst_color.a);
}
