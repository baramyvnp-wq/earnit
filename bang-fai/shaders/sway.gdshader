shader_type spatial;
render_mode cull_disabled;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float k = VERTEX.y * VERTEX.y;
	VERTEX.x += sin(TIME * 1.7 + w.x * 0.35 + w.z * 0.5) * 0.16 * k;
	VERTEX.z += cos(TIME * 1.3 + w.x * 0.5) * 0.08 * k;
}
void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
