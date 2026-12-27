shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;

// Um material só para tudo: a cor vem gravada em cada ponto (CUSTOM0) ou, quando
// UV.x não é zero, da paleta de quem usa a peça. UV.y é a aspereza; de 2 em diante acende.
uniform vec4 paleta[28] : source_color;
uniform float acesa = 1.0;
// Só no jardim: a cor da estação nas folhas e o vento que balança o alto das árvores.
uniform vec3 folhagem : source_color = vec3(0.0);
uniform float quanto_tingir = 0.0;
uniform float vento = 0.0;
// O que imita o traçado de raios: o reflexo no piso e a cor que o chão devolve nas coisas.
uniform sampler2D espelho : hint_default_black, filter_linear;
uniform float reflexo = 0.0;
// No Ultra o reflexo sai mais nítido e sem serrilhado: oito leituras em vez de quatro.
uniform bool fino = false;
uniform vec3 rebote : source_color = vec3(0.0);

// Câmera virada: a sala (x0, z0, x1, z1) e para que lado está quem olha.
global uniform vec4 corte_sala;
global uniform vec2 corte_vista;
// O jardim não é parede: não se corta.
uniform bool sem_corte = false;
varying vec3 no_mundo;

varying flat vec3 cor;
// O que as mechas claras somam à cor do cabelo (tinta 4).
varying vec3 mechas;
varying float luz_solta;
varying flat vec3 jeito;
varying float virado;

void vertex() {
	int t = int(UV.x + 0.5);
	vec4 p = paleta[t];
	vec3 c = CUSTOM0.rgb;
	cor = t > 0 ? p.rgb : c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
	mechas = t == 4 ? (paleta[27].rgb - p.rgb) * c.r : vec3(0.0);
	luz_solta = CUSTOM0.a;
	if (quanto_tingir > 0.0 && cor.g > cor.r * 1.15 && cor.g > cor.b * 1.1) {
		cor = mix(cor, folhagem * clamp(cor.g * 2.2, 0.5, 1.4), quanto_tingir);
	}
	jeito = vec3(min(UV.y, 1.0), max(UV.y - 2.0, 0.0) * (t == 12 ? acesa : 1.0), t >= 14 && t <= 16 ? 1.0 : 0.0);
	vec3 mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	no_mundo = mundo;
	// Perto do chão e virado para baixo ou para os lados, recebe a cor do piso.
	virado = clamp(0.55 - normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y * 0.75, 0.0, 1.0) * exp(-max(mundo.y, 0.0) * 0.75) * step(-0.02, mundo.y);
	if (vento > 0.0) {
		float alto = clamp(mundo.y * 0.45, 0.0, 1.6);
		float onda = sin(TIME * 1.4 + mundo.x * 0.4 + mundo.z * 0.3) + 0.35 * sin(TIME * 3.3 + mundo.x * 1.3);
		VERTEX.x += onda * vento * alto * alto;
		VERTEX.z += onda * vento * 0.4 * alto * alto;
	}
	if (t > 0 && p.a < 0.5) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	// A parede entre a câmera e a sala fica só com o rodapé.
	// A mini câmera (camada 19) filma sempre a sala inteira, e sem o reflexo da outra câmera.
	bool filmando = (CAMERA_VISIBLE_LAYERS & 262144u) != 0u;
	if (!filmando && !sem_corte && no_mundo.y > 0.55 && dot(corte_vista, corte_vista) > 0.5) {
		// Só a faixa da própria parede: o que está mais para fora continua inteiro.
		vec4 d = vec4(no_mundo.z - corte_sala.y, corte_sala.w - no_mundo.z, no_mundo.x - corte_sala.x, corte_sala.z - no_mundo.x);
		bvec4 frente = bvec4(corte_vista.y < -0.35, corte_vista.y > 0.35, corte_vista.x < -0.35, corte_vista.x > 0.35);
		bool na_frente = (frente.x && d.x > -0.5 && d.x < 0.35) || (frente.y && d.y > -0.5 && d.y < 0.35)
			|| (frente.z && d.z > -0.5 && d.z < 0.35) || (frente.w && d.w > -0.5 && d.w < 0.35);
		if (na_frente) {
			discard;
		}
	}
	float ao = mix(0.42, 1.0, luz_solta);
	vec3 tom = cor + mechas;
	ALBEDO = tom * mix(vec3(0.80, 0.74, 0.86), vec3(1.0), ao);
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = jeito.x;
	SPECULAR = 0.4;
	// Um fio de luz no contorno, como em boneco de massinha de verdade.
	RIM = 0.22;
	RIM_TINT = 0.6;
	float borda = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	EMISSION = tom * (jeito.y * 1.6 + borda * borda * borda * 0.22 * ao) + cor * rebote * virado * ao;
	if (!filmando && jeito.z * reflexo > 0.0) {
		// Quatro leituras em volta: a madeira é encerada, não é um espelho.
		vec2 o = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y);
		vec2 e = 1.4 / vec2(textureSize(espelho, 0));
		vec3 r = texture(espelho, o + e * vec2(0.5, 1.0)).rgb + texture(espelho, o + e * vec2(-1.0, 0.5)).rgb
			+ texture(espelho, o + e * vec2(1.0, -0.5)).rgb + texture(espelho, o + e * vec2(-0.5, -1.0)).rgb;
		if (fino) {
			vec3 perto = texture(espelho, o + e * vec2(0.45, 0.0)).rgb + texture(espelho, o + e * vec2(-0.45, 0.0)).rgb
				+ texture(espelho, o + e * vec2(0.0, 0.45)).rgb + texture(espelho, o + e * vec2(0.0, -0.45)).rgb;
			r = r * 0.35 + perto * 0.65;
		}
		float f = reflexo * mix(0.55, 1.0, borda) * ao;
		ALBEDO *= 1.0 - f * 0.75;
		EMISSION += r * 0.25 * f;
	}
}
