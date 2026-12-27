shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled;

// Estrela de quatro pontas do Hit FX, de Binbun3D (CC0).
void vertex() {
	mat4 m = mat4(MAIN_CAM_INV_VIEW_MATRIX[0], MAIN_CAM_INV_VIEW_MATRIX[1], MAIN_CAM_INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float k = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * m * mat4(vec4(k, 0, 0, 0), vec4(0, k, 0, 0), vec4(0, 0, k, 0), vec4(0, 0, 0, 1));
}

void fragment() {
	vec2 uv = abs(UV * 2.0 - 1.0);
	float v = smoothstep(0.98, 0.72, pow(uv.x, 0.55) + pow(uv.y, 0.55));
	ALBEDO = mix(COLOR.rgb, vec3(1.0), v * 0.6) * v;
	ALPHA = v * COLOR.a;
}
