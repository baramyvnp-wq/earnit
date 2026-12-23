shader_type spatial;
// Festival crowd: one multimesh, every villager bobs on their own beat.
uniform float hype = 0.12;
varying vec3 tint;
void vertex() {
	float r = INSTANCE_CUSTOM.a;
	float t = TIME * (5.0 + r * 3.0) + r * 40.0;
	VERTEX.y += abs(sin(t)) * hype;
	VERTEX.x += sin(t * 0.5) * hype * 0.35 * VERTEX.y;
	tint = COLOR.a < 0.5 ? INSTANCE_CUSTOM.rgb : COLOR.rgb;
}
void fragment() {
	ALBEDO = pow(tint, vec3(2.2));
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
