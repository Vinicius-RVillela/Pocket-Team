class_name Qualidade
## Os três níveis de gráfico, cada um com o seu teto de quadros por segundo.

const NIVEIS := {
	"baixa": {"nome": "Baixa", "quadros": 100, "escala": 0.7, "msaa": Viewport.MSAA_DISABLED, "sombra": 1024, "suave": RenderingServer.SHADOW_QUALITY_HARD,
		"espelho": 0.0, "cada": 2, "grama": 0.3, "desfoque": false,
		"dica": "Até 100 quadros por segundo. Sem reflexo nem brilho: o mais fluido e o que menos esquenta."},
	"media": {"nome": "Média", "quadros": 70, "escala": 0.85, "msaa": Viewport.MSAA_2X, "sombra": 2048, "suave": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"espelho": 0.4, "cada": 2, "grama": 0.7, "desfoque": true,
		"dica": "Até 70 quadros por segundo. Reflexo no piso e sombras macias."},
	"ultra": {"nome": "Ultra", "quadros": 60, "escala": 1.0, "msaa": Viewport.MSAA_2X, "sombra": 3072, "suave": RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
		"espelho": 0.6, "cada": 1, "grama": 1.0, "desfoque": true,
		"dica": "60 quadros por segundo com tudo ligado. Na tomada e com placa NVIDIA, também sombra nos cantos e luz que rebate."},
}

static var nivel := "media"


static func dados() -> Dictionary:
	return NIVEIS[nivel]


static func quadros() -> int:
	return dados().quadros


## O nível guardado. Quem vinha das chaves antigas continua no que tinha.
static func de(e: Estado) -> String:
	var n := str(e.pref("qualidade", ""))
	if NIVEIS.has(n):
		return n
	if bool(e.pref("ultra", false)):
		return "ultra"
	return "media" if bool(e.pref("luz_realista", true)) else "baixa"


## O que vale para a janela inteira. A sala, o sol e o reflexo são acertados pelo `Mundo`.
static func aplicar(v: Viewport, n: String) -> void:
	nivel = n
	var d := dados()
	v.msaa_3d = d.msaa
	v.scaling_3d_scale = d.escala
	RenderingServer.directional_shadow_atlas_set_size(d.sombra, d.sombra < 4096)
	RenderingServer.directional_soft_shadow_filter_set_quality(d.suave)
	# Quem segura os quadros é o limite: a sincronia com a tela prenderia 70 e 100 em 60.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = d.quadros
	Efeitos.rarear_grama(d.grama)
