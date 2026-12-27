shader_type spatial;
render_mode diffuse_lambert_wrap;

// Para os cachorros que vieram sem esqueleto: o que está abaixo do quadril balança como quatro patas.
uniform sampler2D cor : source_color, filter_linear_mipmap;
uniform sampler2D relevo : hint_normal, filter_linear_mipmap;
// Altura do quadril, e o z das patas da frente e das de trás, na medida do modelo.
uniform float quadril = 0.0;
uniform float frente = 0.3;
uniform float tras = -0.3;
uniform float meio_x = 0.0;
// Frente esquerda, frente direita, trás esquerda, trás direita: ângulo e quanto levanta.
uniform vec4 angulos = vec4(0.0);
uniform vec4 levanta = vec4(0.0);

void vertex() {
	float peso = smoothstep(quadril, quadril - abs(frente - tras) * 0.22, VERTEX.y);
	if (peso > 0.0) {
		bool na_frente = VERTEX.z > (frente + tras) * 0.5;
		int i = (na_frente ? 0 : 2) + (VERTEX.x > meio_x ? 0 : 1);
		float a = angulos[i] * peso;
		vec2 eixo = vec2(quadril, na_frente ? frente : tras);
		vec2 d = VERTEX.yz - eixo;
		VERTEX.yz = eixo + vec2(cos(a) * d.x + sin(a) * d.y, -sin(a) * d.x + cos(a) * d.y);
		VERTEX.y += levanta[i] * peso;
	}
}

void fragment() {
	ALBEDO = texture(cor, UV).rgb;
	NORMAL_MAP = texture(relevo, UV).rgb;
	ROUGHNESS = 0.85;
	RIM = 0.2;
}
