shader_type canvas_item;

// Single-draw-call GPU instanced horizontal sprite-strip animator (GL Compatibility / WebGL 2.0 safe).
// Animates hundreds of Touhou fairies/spirits on GPU with zero CPU per-frame UV work.
// COLOR.rgb tints normally (white = original sprite colors); COLOR.a > 1.0 triggers bright hit-flash!

uniform int frame_count = 4;
uniform float anim_fps = 8.0;

void fragment() {
	float fc = max(1.0, float(frame_count));
	float idx = floor(mod(TIME * anim_fps, fc));
	vec2 uv = vec2((UV.x + idx) / fc, UV.y);
	vec4 tex = texture(TEXTURE, uv);
	float flash = step(1.5, COLOR.a);
	vec3 rgb = mix(tex.rgb * COLOR.rgb, vec3(1.0, 0.97, 0.92), flash * 0.78);
	COLOR = vec4(rgb, tex.a * min(COLOR.a, 1.0));
}
