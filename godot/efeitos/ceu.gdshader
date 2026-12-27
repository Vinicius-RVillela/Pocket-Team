shader_type spatial;
render_mode unshaded, shadows_disabled;

// Céu da janela: cores e nuvens do Godot Skies, de Binbun3D (CC0). `dia` vai de -1 (noite) a 1 (meio-dia).
// O resto é o tempo lá fora, de 0 a 1.
uniform float dia = 1.0;
uniform sampler2D nuvens : repeat_enable;
uniform float cinza = 0.0;
uniform float neblina = 0.0;
uniform float chuva = 0.0;
uniform float neve = 0.0;
uniform float raio = 0.0;
uniform float frio = 0.0;

float sorte(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// Riscos de chuva, um pouco inclinados.
float riscos(vec2 uv, float quantos, float pressa) {
	uv.x += uv.y * 0.12;
	float coluna = floor(uv.x * quantos);
	float r = sorte(vec2(coluna, quantos));
	float y = fract(uv.y * 1.3 - TIME * pressa * (0.8 + r * 0.5) + r * 7.0);
	float meio = abs(fract(uv.x * quantos) - 0.5);
	return smoothstep(0.62, 0.95, y) * smoothstep(1.0, 0.96, y) * smoothstep(0.16, 0.05, meio) * step(0.35, r);
}

float flocos(vec2 uv, float quantos, float pressa) {
	uv.y -= TIME * pressa;
	uv.x += sin(uv.y * 5.0 + quantos) * 0.03;
	vec2 g = uv * vec2(quantos * 1.33, quantos);
	vec2 casa = floor(g);
	float r = sorte(casa);
	vec2 q = fract(g) - 0.5 - (vec2(r, fract(r * 17.0)) - 0.5) * 0.6;
	return smoothstep(0.17, 0.07, length(q)) * step(0.45, r);
}

void fragment() {
	vec3 alto = mix(vec3(0.10, 0.12, 0.34), vec3(0.16, 0.50, 0.90), clamp(dia, 0.0, 1.0));
	vec3 baixo = mix(vec3(1.0, 0.45, 0.20), vec3(0.62, 0.86, 1.0), clamp(dia * 1.6, 0.0, 1.0));
	float claro = clamp(1.0 + dia * 2.5, 0.0, 1.0);
	alto = mix(vec3(0.012, 0.016, 0.07), alto, claro);
	baixo = mix(vec3(0.05, 0.05, 0.16), baixo, claro);
	alto = mix(alto, mix(vec3(0.035, 0.04, 0.075), vec3(0.30, 0.36, 0.45), claro), cinza);
	baixo = mix(baixo, mix(vec3(0.07, 0.08, 0.13), vec3(0.58, 0.64, 0.70), claro), cinza);
	vec3 c = mix(alto, baixo, pow(UV.y, 1.4));
	vec2 p = UV * vec2(0.42, 0.34);
	float n = texture(nuvens, p + vec2(TIME * 0.006, 0.0)).r * texture(nuvens, p * 1.7 + vec2(TIME * 0.003, 0.4)).r;
	vec3 nuvem = mix(mix(vec3(0.16, 0.17, 0.30), vec3(1.0), claro), mix(vec3(0.10, 0.11, 0.17), vec3(0.72, 0.76, 0.81), claro), cinza);
	float tapa = smoothstep(mix(mix(0.12, 0.24, claro), 0.06, cinza), 0.36, n) * mix(0.45, 0.95, claro);
	c = mix(c, nuvem, tapa);
	vec2 q = fract(UV * vec2(9.0, 7.0)) - 0.5;
	vec2 i = floor(UV * vec2(9.0, 7.0));
	float s = sorte(i);
	c += step(0.72, s) * smoothstep(0.09, 0.02, length(q - (s - 0.86) * 2.0)) * (1.0 - claro) * (0.6 + 0.4 * sin(TIME * 1.5 + s * 40.0)) * (1.0 - cinza);
	vec3 bruma = mix(vec3(0.16, 0.17, 0.23), vec3(0.82, 0.85, 0.88), claro);
	c = mix(c, bruma, neblina * (0.62 + 0.38 * smoothstep(0.1, 0.5, texture(nuvens, UV * vec2(0.3, 0.12) + vec2(TIME * 0.01, 0.2)).r)));
	// O clarão vem em pares, de vez em quando.
	float hora = floor(TIME * 9.0);
	float cai = step(0.93, sorte(vec2(floor(hora / 5.0), 3.0))) * step(0.4, sorte(vec2(hora, 1.0)));
	c = mix(c, vec3(0.93, 0.94, 1.0), raio * cai * 0.8);
	if (chuva > 0.0) {
		vec3 gota = mix(vec3(0.42, 0.48, 0.66), vec3(0.88, 0.94, 1.0), claro);
		c = mix(c, gota, chuva * 0.55 * max(riscos(UV, 26.0, 1.9), 0.7 * riscos(UV + 0.37, 43.0, 1.5)));
		// Gotas paradas no vidro, que escorrem devagar.
		vec2 v = UV * vec2(11.0, 8.0) + vec2(0.0, -TIME * 0.05);
		float r = sorte(floor(v));
		c = mix(c, gota, chuva * 0.6 * smoothstep(0.13, 0.06, length((fract(v) - 0.5 - (r - 0.5) * 0.5) * vec2(1.0, 0.72))) * step(0.72, r));
		// Gotas gordas que descem aos trancos, com o rastro molhado atrás.
		float coluna = floor(UV.x * 7.0);
		float s = sorte(vec2(coluna, 9.0));
		float desce = fract(TIME * (0.07 + s * 0.09) + s * 5.0 + 0.015 * sin(TIME * 3.0 + s * 20.0));
		float torto = (fract(UV.x * 7.0) - 0.5) / 7.0 - 0.012 * sin(UV.y * 17.0 + s * 30.0);
		float bolha = smoothstep(0.030, 0.014, length(vec2(torto, (UV.y - desce) * 0.55)));
		float rastro = smoothstep(0.011, 0.003, abs(torto)) * step(UV.y, desce) * smoothstep(0.45, 0.0, desce - UV.y);
		float brilho = smoothstep(0.012, 0.004, length(vec2(torto + 0.008, (UV.y - desce + 0.012) * 0.55)));
		c = mix(c, gota, chuva * step(0.3, s) * clamp(bolha * 0.75 + rastro * 0.4, 0.0, 1.0));
		c = mix(c, vec3(1.0), chuva * step(0.3, s) * brilho);
	}
	if (neve > 0.0) {
		float f = max(max(flocos(UV, 7.0, 0.13), flocos(UV + 0.31, 11.0, 0.10)), flocos(UV + 0.67, 17.0, 0.07) * 0.7);
		c = mix(c, mix(vec3(0.62, 0.66, 0.82), vec3(1.0), claro), neve * f * 0.95);
	}
	// Geada nos cantos do vidro.
	vec2 borda = abs(UV - 0.5) * 2.0;
	float canto = pow(borda.x, 3.0) + pow(borda.y, 3.0) + texture(nuvens, UV * 1.6).r * 0.75;
	c = mix(c, mix(vec3(0.40, 0.46, 0.64), vec3(0.93, 0.97, 1.0), claro), frio * smoothstep(1.0, 1.75, canto) * 0.85);
	ALBEDO = c;
}
