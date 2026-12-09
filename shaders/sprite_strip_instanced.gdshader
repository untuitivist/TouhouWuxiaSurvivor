shader_type canvas_item;

// Single-draw-call GPU instanced horizontal sprite-strip animator (GL Compatibility / WebGL 2.0 safe).
// Captures pure instance color in vertex() (preventing raw strip alpha from masking the sliced frame!).
// v_inst_color.a > 1.5 triggers bright hit-flash without needing extra vertex attributes.

uniform int frame_count = 4;
uniform float anim_fps = 8.0;

varying vec4 v_inst_color;

void vertex() {
	v_inst_color = COLOR;
}

void fragment() {
	float fc = max(1.0, float(frame_count));
	float idx = floor(mod(TIME * anim_fps, fc));
	vec2 uv = vec2((UV.x + idx) / fc, UV.y);
	vec4 tex = texture(TEXTURE, uv);
	float flash = step(1.5, v_inst_color.a);
	vec3 rgb = mix(tex.rgb * v_inst_color.rgb, vec3(1.0, 0.97, 0.92), flash * 0.78);
	COLOR = vec4(rgb, tex.a * min(v_inst_color.a, 1.0));
}
