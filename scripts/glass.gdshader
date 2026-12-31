shader_type canvas_item;
// 뒤 화면을 흐리게 + 살짝 어둡게, 둥근 모서리 (위젯·토스트 카드 뒤)
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float radius_px = 22.0;
uniform float blur = 3.0;
uniform vec4 tint : source_color = vec4(0.06, 0.09, 0.16, 0.35);
// 창·독 (v1.3.0g): 크기를 스크립트가 넣는다 (0이면 텍스처 크기)
uniform vec2 rect_size = vec2(0.0);

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * blur;
	vec4 c = vec4(0.0);
	float w = 0.0;
	for (int x = -3; x <= 3; x++) {
		for (int y = -3; y <= 3; y++) {
			float k = exp(-float(x * x + y * y) / 8.0);
			c += texture(screen_tex, SCREEN_UV + vec2(float(x), float(y)) * px) * k;
			w += k;
		}
	}
	c /= w;
	c.rgb = mix(c.rgb, tint.rgb, tint.a);
	vec2 size = rect_size.x > 0.0 ? rect_size : 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 p = UV * size;
	vec2 q = abs(p - size * 0.5) - (size * 0.5 - vec2(radius_px));
	float d = length(max(q, 0.0)) - radius_px;
	c.a = clamp(0.5 - d, 0.0, 1.0);
	COLOR = c;
}
