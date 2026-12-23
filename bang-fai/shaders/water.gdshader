shader_type spatial;
uniform vec3 deep : source_color = vec3(0.10, 0.42, 0.44);
uniform vec3 light_c : source_color = vec3(0.35, 0.72, 0.66);
uniform vec3 foam : source_color = vec3(1.0, 0.93, 0.80);
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = w.xz * vec2(0.35, 0.9);
	float a = sin(p.x * 2.0 + TIME * 0.9 + sin(p.y * 2.3 + TIME * 0.5) * 1.4);
	float b = sin(p.y * 3.1 - TIME * 0.7 + sin(p.x * 1.7 - TIME * 0.4) * 1.6);
	float m = a * b;
	ALBEDO = mix(deep, light_c, smoothstep(-0.2, 0.7, m) * 0.6);
	ALBEDO = mix(ALBEDO, foam, smoothstep(0.86, 0.92, m) * 0.8);
	ROUGHNESS = 0.25;
	SPECULAR = 0.5;
}
