class_name Mundo
extends Node3D
## Luz e ar. O sol anda conforme o relógio do notebook, e o piso reflete a sala.

## hora: [cor do sol, força, altura, cor da sombra, força da sombra, cor da luz que o chão devolve]
const _DIA := [
	[0.0, Color("8ea6ff"), 0.30, 58.0, Color("5a5aa6"), 0.40],
	[5.2, Color("8ea6ff"), 0.28, 50.0, Color("5a5aa6"), 0.42],
	[6.4, Color("ffb07a"), 0.62, 24.0, Color("b69ccc"), 0.52],
	[8.5, Color("ffe3bb"), 0.98, 42.0, Color("d9d2ff"), 0.60],
	[12.0, Color("fff3de"), 1.08, 60.0, Color("dcd6ff"), 0.62],
	[16.0, Color("ffe8c2"), 1.03, 45.0, Color("dcd2f6"), 0.60],
	[17.8, Color("ff9d5e"), 0.82, 24.0, Color("c39cc0"), 0.52],
	[19.0, Color("8c86dc"), 0.34, 38.0, Color("6c62a8"), 0.44],
	[24.0, Color("8ea6ff"), 0.30, 58.0, Color("5a5aa6"), 0.40],
]
var ambiente := Environment.new()
var sol := DirectionalLight3D.new()
## Luz fraca e fria vinda de trás, que recorta os bonecos e os móveis do fundo.
var contra := DirectionalLight3D.new()
## Forward+ na placa dedicada: dá para somar as sombras de canto e a luz que rebate.
var dedicada := RenderingServer.get_current_rendering_method() == "forward_plus"
## Reflexo no piso, brilho e facho das janelas.
var bonito := true
## 0 de dia, 1 de noite: quanto as lâmpadas acendem.
var noite := 0.0
## Como está o tempo lá fora: {graus, tipo}, ou vazio.
var tempo := {}
## Quanto cada tempo cobre o sol.
const CINZA := {"nuvens": 0.55, "neblina": 0.8, "chuva": 0.9, "tempestade": 1.0, "neve": 0.75}
var _espelho: SubViewport
var _olho: Camera3D
var _vez := 0
var _desde := 0.0


func _init() -> void:
	ambiente.background_mode = Environment.BG_COLOR
	ambiente.background_color = Escritorio.FUNDOS[0]
	ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambiente.ambient_light_color = Color("dcd6ff")
	ambiente.ambient_light_energy = 0.62
	ambiente.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	ambiente.tonemap_exposure = 0.9
	ambiente.tonemap_white = 4.0
	ambiente.adjustment_enabled = true
	ambiente.adjustment_contrast = 1.1
	ambiente.adjustment_saturation = 1.12
	ambiente.glow_intensity = 0.7
	ambiente.glow_bloom = 0.0
	ambiente.glow_hdr_threshold = 1.05
	ambiente.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	var w := WorldEnvironment.new()
	w.environment = ambiente
	add_child(w)
	sol.rotation = Vector3(deg_to_rad(-56), deg_to_rad(34), 0)
	sol.light_color = Color("fff0d8")
	sol.light_energy = 1.05
	sol.light_angular_distance = 1.0
	sol.shadow_enabled = true
	sol.shadow_opacity = 0.9
	sol.shadow_blur = 1.5
	sol.shadow_normal_bias = 1.2
	sol.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sol.directional_shadow_max_distance = 54
	add_child(sol)
	contra.rotation = Vector3(deg_to_rad(-28), deg_to_rad(-148), 0)
	contra.light_color = Color("b9c8ff")
	contra.light_specular = 0.6
	add_child(contra)
	if dedicada:
		ambiente.ssao_radius = 0.9
		ambiente.ssao_intensity = 4.0
		ambiente.ssil_radius = 3.0
		ambiente.ssil_intensity = 0.8
		# Meia resolução: na 3050 o ganho é grande e a diferença, quase nenhuma.
		RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 50, 300)
		RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_LOW, true, 0.5, 2, 50, 300)


## A hora do notebook. Os testes escolhem outra com EQUIPE_CLAUDIO_HORA=21:30.
static func agora() -> Dictionary:
	var t := OS.get_environment("EQUIPE_CLAUDIO_HORA")
	var d := Time.get_datetime_dict_from_system()
	if t.contains(":"):
		d.hour = int(t.get_slice(":", 0))
		d.minute = int(t.get_slice(":", 1))
	return d


## Quanto há de sol agora: 1 ao meio-dia, 0 no nascer e no pôr, -1 à meia-noite.
static func dia() -> float:
	var h := agora()
	return -cos((h.hour + h.minute / 60.0) / 24.0 * TAU)


## Acerta o sol, a sombra e as lâmpadas pela hora de agora.
func acertar(sala: Escritorio) -> void:
	var d := agora()
	var h: float = d.hour + d.minute / 60.0
	var i := 0
	while _DIA[i + 1][0] < h:
		i += 1
	var a: Array = _DIA[i]
	var b: Array = _DIA[i + 1]
	var k := smoothstep(0, 1, (h - a[0]) / (b[0] - a[0]))
	sol.light_color = (a[1] as Color).lerp(b[1], k)
	sol.light_energy = lerpf(a[2], b[2], k) * 1.05
	# Nasce à direita e se põe à esquerda; a lua fica alta.
	var lado := lerpf(62, -62, clampf((h - 6) / 12.5, 0, 1)) if h > 5.6 and h < 19 else 34.0
	sol.rotation = Vector3(deg_to_rad(-lerpf(a[3], b[3], k)), deg_to_rad(lado), 0)
	ambiente.ambient_light_color = (a[4] as Color).lerp(b[4], k)
	ambiente.ambient_light_energy = lerpf(a[5], b[5], k) * 0.66
	contra.light_energy = lerpf(a[2], b[2], k) * 0.3
	var cinza: float = CINZA.get(str(tempo.get("tipo", "")), 0.0)
	# Nublado, o sol enfraquece e esfria, mas a sala continua clara.
	sol.light_energy *= 1 - 0.3 * cinza
	sol.light_color = sol.light_color.lerp(Color("cfd9ea"), 0.55 * cinza)
	noite = clampf(0.5 - dia() * 2.2, 0, 1)
	if sala:
		sala.iluminar(noite, dia(), tempo)
		# Com a câmera mais longe, a sombra tem de alcançar.
		sol.directional_shadow_max_distance = maxf(54, sala.longe + 14)


## Liga ou desliga o que imita o traçado de raios.
func enfeitar(sim: bool, sala: Escritorio) -> void:
	bonito = sim
	ambiente.glow_enabled = sim
	var cantos := dedicada and Qualidade.nivel == "ultra"
	ambiente.ssao_enabled = cantos
	ambiente.ssil_enabled = cantos
	# O reflexo de tela (SSR) ficava invisível no piso fosco e custava quase 1 ms: o espelho faz melhor.
	var ultra := Qualidade.nivel == "ultra"
	ambiente.glow_intensity = 0.95 if ultra else 0.7
	ambiente.glow_bloom = 0.04 if ultra else 0.0
	ambiente.ssil_intensity = 1.15
	if sim and not _espelho:
		_espelho = SubViewport.new()
		_espelho.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_espelho.msaa_3d = Viewport.MSAA_DISABLED
		_espelho.positional_shadow_atlas_size = 0
		_espelho.gui_disable_input = true
		_olho = Camera3D.new()
		# Grama, letreiros e miudezas não valem o preço no reflexo.
		_olho.cull_mask = 1
		_espelho.add_child(_olho)
		add_child(_espelho)
	elif not sim and _espelho:
		_espelho.queue_free()
		_espelho = null
	if sala:
		sala.refletir(_espelho.get_texture() if _espelho else null)
		sala.brincar(ultra)


## A câmera do reflexo é a da sala vista do outro lado do piso.
func andar(dt: float, sala: Escritorio) -> void:
	_desde += dt
	if _desde > 20:
		_desde = 0
		acertar(sala)
	if not _espelho or not sala.is_visible_in_tree():
		return
	var tela := Vector2(get_viewport().get_visible_rect().size)
	var t := Vector2i((tela * float(Qualidade.dados().espelho)).max(Vector2(64, 64)))
	if _espelho.size != t:
		_espelho.size = t
	_vez += 1
	# Fora do Ultra, quadro sim, quadro não: o reflexo é fosco, ninguém nota.
	if _vez % int(Qualidade.dados().cada):
		return
	var c := sala.camera
	var b := c.global_basis
	var vira := func(v: Vector3) -> Vector3: return Vector3(v.x, -v.y, v.z)
	_olho.global_transform = Transform3D(Basis(vira.call(b.x), -vira.call(b.y), vira.call(b.z)), vira.call(c.global_position))
	_olho.fov = c.fov
	_olho.near = c.near
	_olho.far = c.far
	_olho.h_offset = c.h_offset
	_espelho.render_target_update_mode = SubViewport.UPDATE_ONCE
