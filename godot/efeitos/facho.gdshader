shader_type spatial;
render_mode unshaded, shadows_disabled, blend_add, cull_disabled, depth_draw_never;

// Facho de sol: mais forte junto da janela, some antes do meio da sala.
uniform float forca = 0.0;
uniform vec3 cor : source_color = vec3(1.0, 0.86, 0.6);

void fragment() {
	float lado = smoothstep(0.0, 0.3, UV.x) * smoothstep(1.0, 0.7, UV.x);
	ALBEDO = cor;
	ALPHA = forca * lado * UV.y * UV.y * 0.16;
}
