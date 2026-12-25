shader_type canvas_item;
// Swiecace okna domow z internetem gracza. TEXTURE to atlas, maska okien siedzi w kanale alfa mask.png (0 = okno).
uniform sampler2D mask : filter_linear_mipmap;
uniform float night = 0.0;
// 1: obrazek kafla, maska lezy w dolnej 1/3 tej samej tekstury.
uniform float own_mask = 0.0;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	float w = 1.0 - (own_mask > 0.5 ? texture(TEXTURE, vec2(UV.x * 0.5, 2.0 / 3.0 + UV.y * 0.5)).a : texture(mask, UV).a);
	COLOR = vec4(tint.rgb * 1.15, w * night * tint.a);
}
