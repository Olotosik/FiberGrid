shader_type canvas_item;
// Dym z komina: jeden prostokat na dom, klebki plyna w gore i rozchodza sie z wiatrem.
uniform float amount = 0.0;
uniform float share = 0.4;
uniform float night = 0.0;
varying flat float seed;

void vertex() {
	seed = INSTANCE_CUSTOM.r;
	if (INSTANCE_CUSTOM.g > share) {
		VERTEX = vec2(0.0);
	}
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float up = UV.y;
	float t = TIME * 0.55 + seed * 40.0;
	float mid = 0.2 + 0.52 * pow(up, 1.35) + 0.05 * sin(t * 1.3 + up * 5.0) * up;
	float wide = 0.045 + 0.2 * up;
	float d = abs(UV.x - mid) / wide;
	float n = noise(vec2(UV.x * 7.0 + seed * 19.0, UV.y * 9.0 - t * 2.2)) * 0.65 + noise(vec2(UV.x * 15.0, UV.y * 19.0 - t * 3.7)) * 0.35;
	float a = smoothstep(1.15, 0.1, d + (n - 0.5) * 1.1 * (0.3 + up)) * smoothstep(1.0, 0.55, up) * smoothstep(0.0, 0.05, up);
	vec3 c = mix(vec3(0.56, 0.59, 0.65), vec3(0.80, 0.82, 0.86), n);
	c = mix(c, c * vec3(0.62, 0.68, 0.9), night);
	COLOR = vec4(c, a * amount * (0.72 + 0.28 * n));
}
