shader_type spatial;
render_mode unshaded, shadows_disabled;

// Um desenho colorido passando na TV: faixas, uma bola que quica e chuvisco leve.
uniform sampler2D ruido : repeat_enable;

void fragment() {
	float cena = floor(TIME * 0.22);
	vec3 a = 0.5 + 0.5 * cos(6.28 * (vec3(0.0, 0.33, 0.67) + cena * 0.37));
	vec3 b = 0.5 + 0.5 * cos(6.28 * (vec3(0.1, 0.45, 0.8) + cena * 0.61));
	vec3 c = mix(a, b, smoothstep(0.35, 0.75, UV.y + 0.12 * sin(UV.x * 7.0 + TIME)));
	vec2 p = vec2(0.5 + 0.34 * sin(TIME * 0.9), 0.72 - 0.42 * abs(sin(TIME * 2.6)));
	c = mix(c, vec3(1.0, 0.95, 0.8), smoothstep(0.11, 0.09, length((UV - p) * vec2(1.6, 1.0))));
	c += (texture(ruido, UV * 2.0 + TIME).r - 0.5) * 0.12;
	ALBEDO = c * (0.85 + 0.15 * sin(UV.y * 260.0)) * 1.15;
}
