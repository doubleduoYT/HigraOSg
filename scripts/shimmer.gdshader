shader_type canvas_item;
// 글자 위로 밝은 띠가 왼쪽에서 오른쪽으로 지나가는 반짝임 (환영 화면 "Swipe to start")
uniform float speed = 260.0;      // 초당 px
uniform float period = 520.0;     // 띠 사이 거리 px
uniform float width = 70.0;       // 띠 너비 px
uniform float base = 0.45;        // 띠 밖 밝기
uniform vec4 shine : source_color = vec4(1.0, 1.0, 1.0, 1.0);

varying float px;

void vertex() {
	px = VERTEX.x + VERTEX.y * 0.35;   // 살짝 기운 띠
}

void fragment() {
	vec4 c = COLOR;
	float d = mod(px - TIME * speed, period) - period * 0.5;
	float band = 1.0 - smoothstep(0.0, width * 0.5, abs(d));
	c.rgb = mix(c.rgb * base + vec3(0.12), shine.rgb, band);
	c.a *= mix(0.6, 1.0, band);
	COLOR = c;
}
