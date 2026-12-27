shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;

// O piso de uma sala com obra: tábuas desenhadas aqui, com a cor de cada quadrado da planta.
// UV é o ponto da planta em metros da grade; UV2, o ponto do chão em metros de verdade.
uniform sampler2D cores : source_color, filter_nearest, repeat_disable;
uniform sampler2D sombra : filter_linear, repeat_disable, hint_default_white;
uniform vec2 comeco;
uniform vec2 tamanho;
uniform sampler2D espelho : hint_default_black, filter_linear;
uniform float reflexo = 0.0;

void fragment() {
	vec2 onde = (UV - comeco) / tamanho;
	vec3 piso = texture(cores, onde).rgb;
	float l = floor(UV2.y / 0.72);
	float x = UV2.x + mod(l * 1.37, 2.6);
	float c = floor(x / 2.6);
	float tom = mod(l * 5.0 + c * 7.0, 3.0);
	piso = tom < 0.5 ? mix(piso, vec3(1.0), 0.07) : (tom < 1.5 ? piso : piso * 0.88);
	vec2 borda2 = vec2(x - c * 2.6, UV2.y - l * 0.72);
	borda2 = min(borda2, vec2(2.6, 0.72) - borda2);
	vec2 fino = max(fwidth(UV2), vec2(0.004));
	float fresta = max(1.0 - smoothstep(0.009, 0.009 + fino.x, borda2.x), 1.0 - smoothstep(0.009, 0.009 + fino.y, borda2.y));
	piso = mix(piso, piso * 0.45, fresta * 0.85);
	float ao = mix(0.42, 1.0, texture(sombra, onde).r);
	ALBEDO = piso * mix(vec3(0.80, 0.74, 0.86), vec3(1.0), ao);
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = 0.5;
	SPECULAR = 0.35;
	float borda = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	EMISSION = piso * borda * borda * borda * 0.22 * ao;
	// A mini câmera (camada 19) não usa o reflexo, que é o da câmera principal.
	if (reflexo > 0.0 && (CAMERA_VISIBLE_LAYERS & 262144u) == 0u) {
		// Como no piso de sempre: quatro leituras em volta, porque madeira encerada não é espelho.
		vec2 o = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y);
		vec2 e = 1.4 / vec2(textureSize(espelho, 0));
		vec3 r = texture(espelho, o + e * vec2(0.5, 1.0)).rgb + texture(espelho, o + e * vec2(-1.0, 0.5)).rgb
			+ texture(espelho, o + e * vec2(1.0, -0.5)).rgb + texture(espelho, o + e * vec2(-0.5, -1.0)).rgb;
		float f = reflexo * mix(0.55, 1.0, borda) * ao;
		ALBEDO *= 1.0 - f * 0.75;
		EMISSION += r * 0.25 * f;
	}
}
