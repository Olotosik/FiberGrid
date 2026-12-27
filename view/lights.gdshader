shader_type canvas_item;
// Sznur lampek: UV.x metry wzdluz sznura, UV.y -1..1 w poprzek, COLOR.r styl, COLOR.g przesuniecie.
uniform float amount = 0.0;
uniform float night = 0.0;
uniform float zoom = 4.0;
varying vec4 data;

void vertex() {
	data = COLOR;
}

void fragment() {
	const float STEP = 0.9;
	const float HALF = 0.85;
	float k = floor(UV.x / STEP);
	vec2 p = vec2((fract(UV.x / STEP) - 0.5) * STEP, UV.y * HALF);
	float d = length(p);
	vec3 c = vec3(1.0, 0.80, 0.42);
	if (data.r > 0.75) {
		float i = mod(k, 4.0);
		c = i < 0.5 ? vec3(1.0, 0.27, 0.22) : i < 1.5 ? vec3(1.0, 0.78, 0.25) : i < 2.5 ? vec3(0.3, 0.9, 0.42) : vec3(0.35, 0.62, 1.0);
	} else if (data.r > 0.5) {
		c = vec3(0.62, 0.82, 1.0);
	}
	float blink = 0.78 + 0.22 * sin(TIME * 1.7 + k * 2.1 + data.g * 40.0);
	float bulb = smoothstep(0.23, 0.12, d);
	float glow = pow(max(0.0, 1.0 - d / HALF), 2.0);
	// Z daleka pojedyncze lampki zlewaja sie w swietlna linie.
	float far = smoothstep(4.5, 2.2, zoom);
	float line = pow(max(0.0, 1.0 - abs(UV.y)), 2.0) * 0.8;
	float a = mix(max(bulb, glow * 0.8 * night), line * (0.45 + 0.55 * night), far) * mix(0.75, 1.0, night) * blink;
	c = mix(c, vec3(1.0), bulb * (1.0 - far) * 0.45 * night);
	COLOR = vec4(c, clamp(a, 0.0, 1.0) * amount);
}
