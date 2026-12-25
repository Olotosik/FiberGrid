shader_type canvas_item;
// COLOR.rg: normalna linii w ukladzie sceny, UV.x: odleglosc w metrach, UV.y: strona (-1..1).
uniform vec4 tint : source_color = vec4(0.2, 0.9, 1.0, 1.0);
uniform float half_width = 4.0;
uniform float speed = 26.0;
uniform float dash = 0.0;
uniform float glow = 1.0;
uniform float progress = 1.0;
uniform float length_m = 1.0;
uniform float fade = 1.0;
// COLOR.b: pas kabla w wiazce (0.5 to srodek), lane_gap: odstep pasow w metrach.
uniform float lane_gap = 1.0;
// 1: kabel wybrany z wiazki, rysowany na pelna grubosc.
uniform float solo = 0.0;
varying vec2 nrm;
varying float thin;

void vertex() {
	// COLOR.a: 0 w wiazce (cienszy kabel z ciemna obwodka), 1 pojedynczy.
	thin = (1.0 - COLOR.a) * (1.0 - solo);
	nrm = COLOR.rg * 2.0 - 1.0;
	VERTEX += nrm * half_width * mix(1.0, 0.72, thin) + nrm * UV.y * (COLOR.b * 2.0 - 1.0) * 8.0 * lane_gap;
}

void fragment() {
	float d = abs(UV.y);
	float core = 1.0 - smoothstep(0.22, 0.36, d);
	float halo = pow(max(0.0, 1.0 - d), 2.0) * 0.5 * glow * (1.0 - 0.75 * thin);
	float wave = fract(UV.x / 34.0 - TIME * speed / 34.0);
	float pulse = smoothstep(0.75, 0.97, wave) * (1.0 - smoothstep(0.97, 1.0, wave)) * step(0.01, abs(speed));
	float gap = mix(1.0, step(0.4, fract(UV.x / 9.0)), dash);
	vec3 c = mix(tint.rgb, vec3(1.0), pulse * core * 0.85);
	float a = (core * gap + halo * (0.55 + pulse)) * tint.a;
	float rim = thin * smoothstep(0.7, 0.5, d) * (1.0 - core) * 0.75;
	c = mix(c, vec3(0.03, 0.13, 0.2), rim);
	a = max(a, rim * tint.a);
	a *= mix(0.28, 1.0, step(UV.x, progress * length_m));
	COLOR = vec4(c, clamp(a, 0.0, 1.0) * fade);
}
