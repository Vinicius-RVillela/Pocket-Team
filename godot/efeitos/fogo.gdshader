shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled;

// Chama do Flame FX, de Binbun3D (CC0), reduzida ao que o fogão precisa.
uniform vec3 fora : source_color = vec3(1.0, 0.42, 0.10);
uniform vec3 dentro : source_color = vec3(1.0, 0.86, 0.35);
uniform sampler2D ruido : repeat_enable;
uniform float forca = 1.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(MAIN_CAM_INV_VIEW_MATRIX[0], MAIN_CAM_INV_VIEW_MATRIX[1], MAIN_CAM_INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.x *= 1.0 + (1.0 - UV.y) * 0.9;
	float n = texture(ruido, UV * vec2(0.5, 0.35) + vec2(0.0, TIME * 0.9)).r;
	float v = max(1.0 - length(p), 0.0) - (1.0 - n) * 0.55 - (1.0 - forca);
	ALBEDO = mix(fora, dentro, smoothstep(0.12, 0.4, v)) * 1.3;
	ALPHA = smoothstep(0.02, 0.1, v);
}
