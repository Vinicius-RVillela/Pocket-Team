shader_type spatial;
render_mode blend_mix, cull_back, shadows_disabled, specular_schlick_ggx;

// Uma poça: água escura e lisa, de borda irregular, com anéis onde a chuva cai.
uniform float molhado = 1.0;
uniform float pingando = 1.0;

float sorte(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float a = atan(q.y, q.x);
	float borda = 0.82 + 0.1 * sin(a * 3.0 + 1.3) + 0.07 * sin(a * 5.0);
	float dentro = smoothstep(borda, borda - 0.12, length(q));
	float anel = 0.0;
	for (int i = 0; i < 3; i++) {
		float t = TIME * 0.9 + float(i) * 0.37;
		vec2 k = vec2(float(i), floor(t));
		vec2 onde = (vec2(sorte(k), sorte(k + 7.0)) - 0.5) * 1.1;
		float r = fract(t);
		anel += smoothstep(0.045, 0.0, abs(length(q - onde) - r * 0.42)) * (1.0 - r);
	}
	ALBEDO = mix(vec3(0.10, 0.16, 0.26), vec3(0.85, 0.93, 1.0), clamp(anel * pingando, 0.0, 1.0));
	ROUGHNESS = 0.04;
	METALLIC = 0.35;
	SPECULAR = 0.8;
	ALPHA = dentro * molhado * (0.55 + 0.35 * anel * pingando);
}
