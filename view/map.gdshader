shader_type canvas_item;
// Zwykle trojkaty: UV.x ile sniegu przyjmuje powierzchnia, UV.y ile jesiennego koloru.
// Obrazki z Blendera: UV.x = 2 + u, UV.y = v, COLOR.rgb kolor dachu lub odcien drzewa, COLOR.a numer koloru scian.
uniform float snow = 0.0;
uniform float autumn = 0.0;
uniform float emergency = 0.0;
uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform sampler2D mask : filter_linear_mipmap;
varying vec4 data;

const vec3 WALLS[8] = vec3[8](
	vec3(1.0, 0.95, 0.84), vec3(0.98, 0.97, 0.94), vec3(0.95, 0.87, 0.68), vec3(0.90, 0.83, 0.74),
	vec3(0.83, 0.60, 0.48), vec3(1.0, 0.90, 0.76), vec3(0.86, 0.90, 0.84), vec3(0.84, 0.86, 0.90));

void vertex() {
	data = COLOR;
}

void fragment() {
	vec3 c = data.rgb;
	float a = data.a;
	float take_snow = UV.x;
	float take_autumn = UV.y;
	if (UV.x > 1.5) {
		vec2 uv = vec2(UV.x - 2.0, UV.y);
		vec4 t = texture(atlas, uv);
		vec3 m = texture(mask, uv).rgb;
		c = t.rgb;
		c = mix(c, c * data.rgb * 1.22, m.r);
		c = mix(c, c * WALLS[int(data.a * 7.0 + 0.5)] * 1.06, m.g);
		c = mix(c, c * data.rgb * 1.15, min(1.0, m.b * 2.0));
		a = t.a;
		take_snow = max(m.r * 0.95, m.b * 0.62);
		take_autumn = smoothstep(0.6, 0.95, m.b);
	}
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	// Kazde drzewo zolknie inaczej: od rudego przez zloty po zielonkawy.
	float kind = UV.x > 1.5 ? clamp((data.b - 0.8) / 0.06, 0.0, 1.0) : 0.35;
	vec3 leaf = mix(vec3(1.2, 0.56, 0.26), vec3(1.12, 0.98, 0.34), kind);
	c = mix(c, leaf * (l + 0.12), autumn * take_autumn * (1.0 - 0.45 * smoothstep(0.75, 1.0, kind)));
	c = mix(c, vec3(0.93, 0.95, 0.99) * (0.72 + 0.35 * l), snow * take_snow);
	l = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 dark = mix(vec3(l), c, 0.35) * vec3(0.25, 0.33, 0.44) + vec3(0.015, 0.03, 0.06);
	COLOR = vec4(mix(c, dark, emergency), a);
}
