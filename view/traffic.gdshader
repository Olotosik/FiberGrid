shader_type canvas_item;
// Pojazdy: gorne 2/3 obrazka to auta, dolna 1/3 to maska w polowie rozmiaru (R lakier, G swiatla i okna). COLOR: kolor lakieru.
uniform float night = 0.0;
uniform float emergency = 0.0;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	vec3 m = texture(TEXTURE, vec2(UV.x * 0.5, 2.0 / 3.0 + UV.y * 0.5)).rgb;
	vec3 c = mix(t.rgb, t.rgb * tint.rgb * 1.1, m.r);
	c = mix(c, c * vec3(0.36, 0.44, 0.68), night);
	// Ten sam mrok co na mapie przy awarii.
	c = mix(c, mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, 0.35) * vec3(0.3, 0.38, 0.5), emergency * (1.0 - 0.6 * night));
	c = mix(c, t.rgb.r > t.rgb.b * 1.8 ? vec3(1.0, 0.16, 0.12) : vec3(1.0, 0.88, 0.6), m.g * night * 0.95);
	COLOR = vec4(c, t.a * tint.a);
}
