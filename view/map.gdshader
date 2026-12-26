shader_type canvas_item;
// Zwykle trojkaty: UV.x ile sniegu przyjmuje powierzchnia, UV.y ile jesiennego koloru.
// Obrazki z Blendera: UV.x = 2 + u, UV.y = v, COLOR.rgb kolor dachu lub odcien drzewa, COLOR.a numer koloru scian.
uniform float snow = 0.0;
uniform float autumn = 0.0;
uniform float emergency = 0.0;
uniform float night = 0.0;
uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform sampler2D mask : filter_linear_mipmap;
// Prawdziwe domy: UV.x od 4 to strona 1, od 6 strona 2, od 8 strona 3.
uniform sampler2D atlas1 : source_color, filter_linear_mipmap;
uniform sampler2D mask1 : filter_linear_mipmap;
uniform sampler2D atlas2 : source_color, filter_linear_mipmap;
uniform sampler2D mask2 : filter_linear_mipmap;
uniform sampler2D atlas3 : source_color, filter_linear_mipmap;
uniform sampler2D mask3 : filter_linear_mipmap;
// Drzewa: dwie pory roku o tym samym ukladzie, plynnie zamieniane.
uniform sampler2D trees_a : source_color, filter_linear_mipmap;
uniform sampler2D trees_b : source_color, filter_linear_mipmap;
uniform float trees_mix = 0.0;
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
	float window = 0.0;
	float lit = 0.0;
	if (UV.x < -0.5) {
		// Szyba w zwyklej scianie: UV.y to losowa liczba budynku.
		window = 1.0;
		lit = UV.y;
		take_snow = 0.0;
		take_autumn = 0.0;
	}
	if (UV.x > 19.5) {
		vec2 uv = vec2(UV.x - 20.0, UV.y);
		vec4 t = mix(texture(trees_a, uv), texture(trees_b, uv), trees_mix);
		c = t.rgb * data.rgb;
		a = t.a;
		take_snow = 0.0;
		take_autumn = 0.0;
	} else if (UV.x > 1.5) {
		float page = floor(UV.x * 0.5) - 1.0;
		vec2 uv = vec2(UV.x - 2.0 - 2.0 * page, UV.y);
		vec4 t;
		vec4 mm;
		if (page < 0.5) {
			t = texture(atlas, uv);
			mm = texture(mask, uv);
		} else if (page < 1.5) {
			t = texture(atlas1, uv);
			mm = texture(mask1, uv);
		} else if (page < 2.5) {
			t = texture(atlas2, uv);
			mm = texture(mask2, uv);
		} else if (page > 3.5) {
			// Obrazek kafla: gorne 2/3 to domy, dolna 1/3 to maska w polowie rozmiaru.
			t = texture(TEXTURE, uv);
			mm = texture(TEXTURE, vec2(uv.x * 0.5, 2.0 / 3.0 + uv.y * 0.5));
		} else {
			t = texture(atlas3, uv);
			mm = texture(mask3, uv);
		}
		vec3 m = mm.rgb;
		window = 1.0 - mm.a;
		lit = fract(dot(data, vec4(41.3, 17.7, 73.1, 5.3)));
		if (page > 0.5) {
			vec2 cell = floor(uv * vec2(178.0, 150.0));
			lit = fract(lit + fract(sin(dot(cell, vec2(12.99, 78.23))) * 4375.5) * 0.6);
		}
		c = t.rgb;
		c = mix(c, c * data.rgb * 1.22, m.r);
		c = mix(c, c * WALLS[int(data.a * 7.0 + 0.5)] * 1.06, m.g);
		// Zimowe obrazki domow maja w niebieskim kanale maski znacznik: snieg jest juz namalowany.
		float painted = page > 3.5 ? m.b : 0.0;
		if (page > 3.5)
			m.b = 0.0;
		c = mix(c, c * data.rgb * 1.15, min(1.0, m.b * 2.0));
		a = t.a;
		take_snow = max(m.r * 0.95, m.b * 0.62);
		take_autumn = smoothstep(0.6, 0.95, m.b);
		take_snow *= 1.0 - painted;
	}
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	// Kazde drzewo zolknie inaczej: od rudego przez zloty po zielonkawy.
	float kind = UV.x > 1.5 ? clamp((data.b - 0.8) / 0.06, 0.0, 1.0) : 0.35;
	vec3 leaf = mix(vec3(1.2, 0.56, 0.26), vec3(1.12, 0.98, 0.34), kind);
	c = mix(c, leaf * (l + 0.12), autumn * take_autumn * (1.0 - 0.45 * smoothstep(0.75, 1.0, kind)));
	c = mix(c, vec3(0.93, 0.95, 0.99) * (0.72 + 0.35 * l), snow * take_snow);
	l = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 dark = mix(vec3(l), c, 0.35) * vec3(0.25, 0.33, 0.44) + vec3(0.015, 0.03, 0.06);
	c = mix(c, c * vec3(0.33, 0.41, 0.66), night);
	c = mix(c, dark, emergency * (1.0 - 0.6 * night));
	// Zmierzch: okna zapalaja sie po kolei, czesc domow zostaje ciemna.
	float on = smoothstep(lit * 0.75, lit * 0.75 + 0.12, night) * step(lit, 0.72);
	c = mix(c, vec3(1.0, 0.80, 0.42), window * on * 0.95);
	COLOR = vec4(c, a);
}
