class_name Provador
extends Node3D
## O boneco no centro e as roupas em volta: arrastar até ele veste.

signal terminou

const _ESCALA := 1.24
const _LONGE := Vector3(0, -60, 0)

class Peca:
	extends Node3D
	var campo: String
	var indice: int
	var casa: Vector3
	var nicho: Vector2
	var tamanho: float
	var modelo: MeshInstance3D
	var nome: Label

	func titulo() -> String:
		return Visual.ARMARIO[campo][indice]


var visual: Visual
## Os pontos dos jogos: o que ainda não foi ganho aparece com cadeado.
var pontos := 0
var tela := Control.new()
var _original: Visual
var _confirmar: Callable
var _boneco: Personagem
var _pecas: Array[Peca] = []
var _camera := Camera3D.new()
var _giro := 0.0
var _embalo := 0.0
var _mao: Peca
var _sobre: Peca
var _girando := false
var _perto := false
var _clique := Vector2.ZERO
var _comentar := CheckBox.new()
var _erro := Ui.rotulo("", 14, 600, Ui.TOMATE)
var _botoes: Array[Button] = []
var _penteado := Ui.rotulo("", 15, 600)
var _pe: Control


## `confirmar` recebe (visual, comentar) e devolve a mensagem de erro, ou vazio.
func _init(nome: String, v: Visual, confirmar: Callable, ganhos := 0) -> void:
	pontos = ganhos
	position = _LONGE
	visual = v
	_original = v
	_confirmar = confirmar
	var mat := Pecas.material({"tapete2": Color("b58ad6"), "tapete2_borda": Color("8e5fb8")})
	add_child(Pecas.objeto("cortina", mat))
	for item: Array in [["vitrine_3", -3.02], ["vitrine_4", 3.12]]:
		var o := Pecas.objeto(item[0], mat)
		o.position.x = item[1]
		add_child(o)
	var palco := Pecas.objeto("palco", mat)
	palco.position = Vector3(0, 0.12, 0.35)
	add_child(palco)
	_prateleira(["peca"], 3, 0.98, -3.02)
	_prateleira(["chapeu", "rosto", "costas"], 6, 0.55, 3.12)
	_boneco = Personagem.new(7, visual, Mapa.Lugar.new(Vector2.ZERO, 0), Vector2.ZERO)
	_boneco.frontal = true
	add_child(_boneco)
	_camera.fov = 24
	_camera.near = 1
	_camera.far = 60
	add_child(_camera)
	_montar_tela(nome)


func _prateleira(campos: Array, colunas: int, cw: float, x: float) -> void:
	var k := 0
	for campo: String in campos:
		for i in Visual.ARMARIO[campo].size():
			if Visual.ARMARIO[campo][i] == "":
				continue
			var p := Peca.new()
			p.campo = campo
			p.indice = i
			p.nicho = Vector2(cw, 0.84)
			@warning_ignore("integer_division")
			p.casa = Vector3(x + (k % colunas - (colunas - 1) / 2.0) * cw, (3 - k / colunas) * 0.84 + 0.47, 0.04)
			_montar_peca(p)
			_pecas.append(p)
			add_child(p)
			k += 1


func _montar_peca(p: Peca) -> void:
	p.modelo = Pecas.objeto("%s_%d" % ["roupa" if p.campo == "peca" else p.campo, p.indice], null)
	var caixa := p.modelo.get_aabb()
	if p.campo == "peca":
		var braco := "braco_%d" % p.indice if p.indice > 5 else ("braco_curto" if p.indice == 1 else "braco_longo")
		for l in [-1.0, 1.0]:
			var m := Pecas.objeto(braco, null)
			m.transform = Personagem._ligar(Vector3(l * 0.21, 0.42, 0), Vector3(l * 0.33, 0.06, 0.02))
			p.modelo.add_child(m)
		caixa = caixa.merge(AABB(Vector3(-0.42, 0, -0.1), Vector3(0.84, 0.4, 0.2)))
	p.modelo.position = -caixa.get_center()
	p.tamanho = minf(p.nicho.x * 0.82 / caixa.size.x, p.nicho.y * 0.66 / caixa.size.y)
	p.position = p.casa
	p.scale = Vector3.ONE * p.tamanho
	p.add_child(p.modelo)
	_pintar(p)


## A camiseta e as fantasias aparecem vazias: sem a pele dos braços nem as alças.
func _pintar(p: Peca) -> void:
	var cores := visual.com(p.campo, p.indice).tintas()
	cores.alca = Color.TRANSPARENT
	p.modelo.material_override = Pecas.material(cores)
	if p.campo == "peca":
		cores.pele = Color.TRANSPARENT
		for b: MeshInstance3D in p.modelo.get_children():
			b.material_override = Pecas.material(cores)


func _montar_tela(nome: String) -> void:
	tela.set_anchors_preset(Control.PRESET_FULL_RECT)
	tela.gui_input.connect(_mouse)
	tela.resized.connect(_enquadrar)
	for p in _pecas:
		var falta := Premios.faltam("%s:%d" % [p.campo, p.indice], pontos)
		p.nome = Ui.rotulo("🔒 %d pts" % falta if falta else p.titulo(), 12, 650, Ui.PAPEL)
		p.nome.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		p.nome.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tela.add_child(p.nome)
	var t := Ui.cartao(Ui.coluna([Ui.rotulo("Vestindo " + nome, 19, 800), Ui.rotulo("Arraste uma peça até o boneco, ou clique nela. Arraste o fundo para girar.", 14, 400, Ui.SUAVE)], 2))
	var cima := Ui.atravessa(CenterContainer.new())
	cima.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 14)
	cima.add_child(t)
	tela.add_child(cima)
	var antes := Ui.botao("‹", _pentear.bind(-1), "Leve", "Penteado anterior")
	var depois := Ui.botao("›", _pentear.bind(1), "Leve", "Próximo penteado")
	_penteado.custom_minimum_size.x = 118
	_penteado.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_penteado.text = Visual.ESTILOS[visual.v.estilo]
	var cores: Array[Control] = [Ui.amostras("Roupa", Visual.CORES, visual.v.roupa, func(i: int) -> void: mudar("roupa", i), 26),
		Ui.amostras("Cabelo", Visual.CABELOS, visual.v.cabelo, func(i: int) -> void: mudar("cabelo", i), 26)]
	for c in cores:
		(c.get_child(0) as Control).custom_minimum_size.x = 54
		(c.get_child(1) as Control).custom_minimum_size.x = 252
	_comentar.add_theme_font_override("font", Ui.letra(500))
	_comentar.text = "O agente comenta a roupa (usa uma mensagem do modelo)"
	_comentar.button_pressed = true
	_botoes = [Ui.botao("Cancelar", fechar, "Leve"), Ui.botao("Confirmar", _pronto, "Verde")]
	_pe = Ui.atravessa(CenterContainer.new())
	_pe.add_child(Ui.cartao(Ui.coluna([Ui.linha([cores[0], cores[1], antes, _penteado, depois], 12),
		Ui.linha([_comentar, Ui.esticar(_erro), _botoes[0], _botoes[1]], 10)])))
	_pe.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 16)
	_pe.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tela.add_child(_pe)


func _ready() -> void:
	_camera.make_current()
	_enquadrar.call_deferred()


func _enquadrar() -> void:
	if not _camera.is_inside_tree() or tela.size.y < 1:
		return
	# Sobra espaço embaixo para os comandos.
	var livre := maxf(tela.size.y - 250, 200) / tela.size.y
	var t := tan(deg_to_rad(12))
	var d := maxf(4.0 / 2 / t / livre, 10.9 / 2 / t / (tela.size.x / tela.size.y))
	var meio := 1.78 - (72.0 / tela.size.y) * d * t
	_camera.position = Vector3(0, meio + 0.6, d)
	_camera.look_at(global_position + Vector3(0, meio, 0))
	for p in _pecas:
		var a := _camera.unproject_position(global_position + p.casa + Vector3(-p.nicho.x / 2, -0.42, 0.36))
		var b := _camera.unproject_position(global_position + p.casa + Vector3(p.nicho.x / 2, -0.42, 0.36))
		p.nome.add_theme_font_size_override("font_size", 11 if b.x - a.x < 96 else 12)
		p.nome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		p.nome.size = Vector2(b.x - a.x - 8, 0)
		p.nome.position = Vector2(a.x + 4, a.y - p.nome.get_minimum_size().y - 2)
	_marcar()


func _vestida(p: Peca) -> bool:
	return visual.v[p.campo] == p.indice


func _marcar() -> void:
	for p in _pecas:
		var sim := _vestida(p)
		p.nome.add_theme_color_override("font_color", Ui.TINTA if sim else Ui.PAPEL)
		p.nome.add_theme_stylebox_override("normal", Ui.caixa(Ui.AMARELO if sim else Color(Ui.TINTA, 0.82), 8, Vector2(4, 2)))


func mudar(campo: String, valor: int) -> void:
	visual = visual.com(campo, valor)
	_boneco.vestir(visual)
	_penteado.text = Visual.ESTILOS[visual.v.estilo]
	if campo == "roupa":
		for p in _pecas:
			_pintar(p)
	_marcar()


func _pentear(passo: int) -> void:
	mudar("estilo", posmod(visual.v.estilo + passo, Visual.ESTILOS.size()))


## Clicar no que já está vestido tira, menos a roupa do corpo.
func usar(p: Peca) -> void:
	var falta := Premios.faltam("%s:%d" % [p.campo, p.indice], pontos)
	if falta:
		_erro.text = "%s é prêmio dos jogos: faltam %d pontos." % [p.titulo(), falta]
		return
	if not _vestida(p):
		mudar(p.campo, p.indice)
		_boneco.reagir(0.7)
		Efeitos.estrelas(self, Vector3(0, 1.5, 1.0), visual.cor(), 0.9)
	elif p.campo != "peca":
		mudar(p.campo, 0)


func _no_plano(tela_pos: Vector2, z: float) -> Vector3:
	var o := _camera.project_ray_origin(tela_pos) - global_position
	var d := _camera.project_ray_normal(tela_pos)
	return o + d * ((z - o.z) / d.z)


func onde_fica(p: Peca) -> Vector2:
	return _camera.unproject_position(global_position + p.casa)


func onde_fica_o_boneco() -> Vector2:
	return _camera.unproject_position(global_position + Vector3(0, 1.3, 0.35))


func peca(campo: String, indice: int) -> Peca:
	for p in _pecas:
		if p.campo == campo and p.indice == indice:
			return p
	return null


func _qual(onde: Vector2) -> Peca:
	var q := _no_plano(onde, 0.2)
	for p in _pecas:
		if absf(q.x - p.casa.x) < p.nicho.x / 2 and absf(q.y - p.casa.y) < p.nicho.y / 2:
			return p
	return null


func _mouse(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			_clique = ev.position
			_mao = _qual(ev.position)
			_girando = _mao == null
			return
		_girando = false
		if _mao:
			var p := _mao
			_mao = null
			if ev.position.distance_to(_clique) < 6:
				usar(p)
			elif _perto and not _vestida(p):
				usar(p)
		_perto = false
	elif ev is InputEventMouseMotion:
		_sobre = _qual(ev.position)
		tela.mouse_default_cursor_shape = Control.CURSOR_DRAG if _sobre or _mao else Control.CURSOR_ARROW
		if _girando:
			_embalo = ev.relative.x * 0.35
			_giro += ev.relative.x * 0.012
		elif _mao and ev.position.distance_to(_clique) >= 6:
			var q := _no_plano(ev.position, 1.3)
			_mao.position = q
			_perto = absf(q.x) < 1.15


func _process(dt: float) -> void:
	if not _girando:
		_giro += _embalo * dt
		_embalo *= exp(-dt * 4)
	_boneco.posar(dt, _giro)
	_boneco.scale = Vector3.ONE * Personagem.ESCALA * _ESCALA * (1.03 if _perto else 1.0)
	_boneco.position = Vector3(0, 0.14, 0.35)
	var k := 1 - exp(-dt * 12)
	for p in _pecas:
		var na_mao := p == _mao and p.position != p.casa
		if not na_mao:
			p.position = p.position.lerp(p.casa, k)
		var alvo := Personagem.ESCALA * _ESCALA if na_mao else p.tamanho * (1.12 if p == _sobre and not _mao else 1.0)
		p.scale = p.scale.lerp(Vector3.ONE * alvo, k)
		p.rotation.y = lerp_angle(p.rotation.y, sin(Time.get_ticks_msec() * 0.004) * 0.5 if p == _sobre and not _mao else 0.22, k)


func _unhandled_key_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		fechar()


func _pronto() -> void:
	for b in _botoes:
		b.disabled = true
	var erro: String = await _confirmar.call(visual, _comentar.button_pressed)
	if erro:
		_erro.text = erro
		for b in _botoes:
			b.disabled = false
		return
	fechar()


func fechar() -> void:
	terminou.emit()
	tela.queue_free()
	queue_free()
