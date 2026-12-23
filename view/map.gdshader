shader_type canvas_item;
// UV.x: ile sniegu przyjmuje powierzchnia, UV.y: ile jesiennego koloru.
uniform float snow = 0.0;
uniform float autumn = 0.0;
uniform float emergency = 0.0;

void fragment() {
	vec3 c = COLOR.rgb;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(c, vec3(1.15, 0.72, 0.3) * (l + 0.12), autumn * UV.y);
	c = mix(c, vec3(0.93, 0.95, 0.99) * (0.72 + 0.35 * l), snow * UV.x);
	l = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 dark = mix(vec3(l), c, 0.35) * vec3(0.25, 0.33, 0.44) + vec3(0.015, 0.03, 0.06);
	COLOR = vec4(mix(c, dark, emergency), COLOR.a);
}
