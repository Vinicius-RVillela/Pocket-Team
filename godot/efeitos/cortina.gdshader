shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

// Pano com pregas, preso em cima: quanto mais embaixo, mais o vento leva.
uniform vec3 pano : source_color = vec3(0.98, 0.76, 0.42);
uniform float lado = 1.0;
varying float prega;

void vertex() {
	float solto = UV.y * UV.y;
	prega = sin(UV.x * 25.0);
	float sopro = sin(TIME * 1.3 + lado * 1.7) * 0.6 + 0.4 * sin(TIME * 2.9 + UV.y * 3.0);
	VERTEX.z += prega * 0.025 + max(sopro, -0.3) * 0.09 * solto;
	VERTEX.x += sopro * 0.035 * solto * -lado;
}

void fragment() {
	ALBEDO = pano * (0.86 + 0.14 * prega);
	ROUGHNESS = 1.0;
}
