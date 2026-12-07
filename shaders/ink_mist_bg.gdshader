shader_type canvas_item;

// GL Compatibility (WebGL 2.0 / OpenGL ES 3.0) safe ink-night atmosphere shader.
// Renders soft layered sky ink wash, drifting mountain mist, subtle xuan-paper grain,
// and an optional brief crimson boundary crack flash (respects reduced_motion).

uniform float u_time = 0.0;
uniform float u_glitch = 0.0; // 0.0 normally, briefly spikes to ~0.35 on subtle anomaly pulse
uniform vec4 u_top_color : source_color = vec4(0.035, 0.055, 0.082, 1.0);
uniform vec4 u_mid_color : source_color = vec4(0.075, 0.118, 0.145, 1.0);
uniform vec4 u_low_color : source_color = vec4(0.045, 0.068, 0.086, 1.0);
uniform vec4 u_mist_color : source_color = vec4(0.68, 0.74, 0.72, 1.0);
uniform vec4 u_moon_color : source_color = vec4(0.92, 0.90, 0.84, 1.0);
uniform vec4 u_crack_color : source_color = vec4(0.78, 0.16, 0.19, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		v += amp * noise(p);
		p *= 2.03;
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV;

	// Vertical ink-wash sky gradient
	vec3 sky = mix(u_top_color.rgb, u_mid_color.rgb, smoothstep(0.0, 0.62, uv.y));
	sky = mix(sky, u_low_color.rgb, smoothstep(0.62, 1.0, uv.y));

	// Pale moon & halo on upper right (aspect-corrected roughly for 16:9)
	vec2 aspect_uv = vec2(uv.x * 1.777, uv.y);
	vec2 moon_center = vec2(0.74 * 1.777, 0.27);
	float d_moon = length(aspect_uv - moon_center);
	float halo = exp(-d_moon * 3.4) * 0.34 + exp(-d_moon * 10.0) * 0.28;
	float moon_disc = smoothstep(0.095, 0.088, d_moon);
	vec3 moon_tint = mix(u_moon_color.rgb, u_crack_color.rgb, u_glitch * 0.55);
	sky += moon_tint * halo;
	sky = mix(sky, moon_tint, moon_disc * 0.92);

	// Drifting low-altitude ink mist bands
	vec2 mist_uv1 = vec2(uv.x * 2.4 + u_time * 0.018, uv.y * 3.2);
	vec2 mist_uv2 = vec2(uv.x * 3.8 - u_time * 0.012, uv.y * 4.5 + 1.7);
	float m1 = fbm(mist_uv1);
	float m2 = fbm(mist_uv2);
	float mist_band = smoothstep(0.35, 0.85, uv.y) * smoothstep(1.05, 0.58, uv.y);
	float mist = clamp((m1 * 0.6 + m2 * 0.4 - 0.36) * 1.45, 0.0, 1.0) * mist_band;
	sky = mix(sky, u_mist_color.rgb, mist * 0.22);

	// Subtle xuan-paper fiber grain
	float grain = (hash21(floor(FRAGCOORD.xy * 0.5)) - 0.5) * 0.025;
	sky += grain;

	// Rare souls-like boundary fissure pulse across the moon
	if (u_glitch > 0.01) {
		float line_wave = sin(uv.y * 28.0 + u_time * 30.0) * 0.008;
		float seam = abs((uv.x - 0.74) + (uv.y - 0.27) * 0.38 + line_wave);
		float crack = smoothstep(0.009, 0.001, seam) * smoothstep(0.55, 0.08, abs(uv.y - 0.27));
		sky = mix(sky, u_crack_color.rgb * 1.25, crack * u_glitch * 1.4);
	}

	// Soft ink vignette framing
	float vig = smoothstep(1.02, 0.34, length((uv - 0.5) * vec2(1.25, 1.15)));
	sky *= mix(0.62, 1.0, vig);

	COLOR = vec4(sky, 1.0);
}
