shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled, cull_disabled;

// Tufos que balançam com o vento. Feita aqui, na linha do Godot Grass de Binbun3D.
uniform vec3 raiz : source_color = vec3(0.46, 0.70, 0.34);
uniform vec3 ponta : source_color = vec3(0.70, 0.90, 0.46);
varying float alto;
varying float tom;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	alto = UV.y;
	tom = fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float v = sin(TIME * 1.7 + o.x * 0.55 + o.z * 0.35) + 0.4 * sin(TIME * 3.9 + o.x * 1.7);
	VERTEX.x += v * 0.055 * alto * alto;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = mix(raiz, ponta, alto * (0.65 + 0.35 * tom));
	ROUGHNESS = 1.0;
}
