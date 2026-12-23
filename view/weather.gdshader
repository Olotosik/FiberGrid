shader_type canvas_item;
uniform float amount = 0.0;
uniform float snow = 0.0;
uniform float wind = 0.2;
uniform float aspect = 2.1;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }

void fragment() {
	float a = 0.0;
	for (int i = 0; i < 3; i++) {
		float k = float(i) + 1.0;
		vec2 uv = vec2(UV.x * aspect, UV.y);
		uv.x += uv.y * wind * mix(1.0, 1.8, snow);
		uv *= mix(vec2(34.0, 5.0), vec2(16.0, 16.0), snow) * (0.6 + 0.35 * k);
		float col = hash(vec2(floor(uv.x), k));
		uv.y -= TIME * mix(13.0, 3.2, snow) * (0.8 + 0.5 * col);
		vec2 cell = floor(uv);
		vec2 f = fract(uv) - 0.5;
		float r = hash(cell + k * 17.0);
		if (r < amount * 0.6) {
			float drop = smoothstep(0.07, 0.0, abs(f.x)) * smoothstep(0.5, 0.1, abs(f.y));
			float flake = smoothstep(0.16, 0.04, length(f - vec2(r - 0.3, 0.0)));
			a += mix(drop * 0.34, flake * 0.5, snow);
		}
	}
	COLOR = vec4(mix(vec3(0.8, 0.9, 1.0), vec3(1.0), snow), clamp(a, 0.0, 0.9));
}
