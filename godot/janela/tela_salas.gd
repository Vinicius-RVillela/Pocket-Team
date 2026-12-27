class_name TelaSalas
extends Dialogo
## Todas as salas abertas ao mesmo tempo, em miniatura e ao vivo. Clicar em uma entra nela.

signal entrou

## Enquanto uma tela deste grupo está aberta, a sala grande não é desenhada.
const GRUPO := "no_lugar_da_sala"
const _HUMOR := {"livre": Personagem.Humor.LIVRE, "esperando": Personagem.Humor.ESPERANDO, "trabalhando": Personagem.Humor.TRABALHANDO, "chamando": Personagem.Humor.CHAMANDO}
## Mais que isso vira só texto: ninguém enxerga oito salas ao vivo, e a placa sente.
const VIVAS := 6
const _RODAPE := 104.0
var e: Estado
var _cartoes := HFlowContainer.new()
var _salas := {}
var _vez := 0
var _antes := 0
var _desde := 0.0
var _lendo := false


## Um cartão com a sala dentro.
class Janelinha:
	extends PanelContainer
	signal entrar
	var id: int
	var sala: Escritorio
	var mundo: Mundo
	var olho: SubViewport
	var botao := Button.new()
	var jeito := 0
	var acumulado := 0.0
	var _imagem := TextureRect.new()
	var _abrindo := Ui.rotulo("Abrindo a sala…", 14, 600, Ui.PAPEL)
	var _nome := Ui.paragrafo("", 17, Ui.TINTA, 850)
	var _sobre := Ui.coluna([], 2)
	var _aqui := Ui.rotulo("Você está aqui", 13, 650, Ui.ROXO)

	func _init(numero: int, ao_vivo: bool) -> void:
		id = numero
		add_theme_stylebox_override("panel", Ui.caixa(Ui.LILAS, 14, Vector2(8, 8)))
		botao.add_theme_stylebox_override("normal", Ui.caixa(Color("3a3354"), 10, Vector2.ZERO))
		botao.add_theme_stylebox_override("hover", Ui.caixa(Color("3a3354"), 10, Vector2.ZERO))
		botao.add_theme_stylebox_override("pressed", Ui.caixa(Color("3a3354"), 10, Vector2.ZERO))
		botao.size_flags_vertical = Control.SIZE_EXPAND_FILL
		botao.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		botao.clip_contents = true
		botao.visible = ao_vivo
		botao.pressed.connect(entrar.emit)
		_imagem.set_anchors_preset(Control.PRESET_FULL_RECT)
		_imagem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_imagem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_imagem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_abrindo.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		_abrindo.grow_horizontal = Control.GROW_DIRECTION_BOTH
		botao.add_child(_abrindo)
		botao.add_child(_imagem)
		_nome.autowrap_mode = TextServer.AUTOWRAP_OFF
		_nome.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_sobre.custom_minimum_size.y = 58
		var ir := Ui.botao("Entrar", entrar.emit, "Leve")
		ir.name = "Ir"
		add_child(Ui.coluna([botao, Ui.linha([_nome, _aqui, ir], 6), _sobre], 4))

	func escrever(s: Dictionary, aqui: bool) -> void:
		_nome.text = s.projeto.nome
		_aqui.visible = aqui
		botao.tooltip_text = "Entrar na sala " + str(s.projeto.nome)
		var ir: Button = _nome.get_parent().get_node("Ir")
		ir.text = "Voltar" if aqui else "Entrar"
		ir.tooltip_text = ("Voltar para " if aqui else "Ir para ") + str(s.projeto.nome)
		Ui.limpar(_sobre)
		var ativos: Array = s.agentes.filter(func(a: Dictionary) -> bool: return a.estado != "livre")
		ativos.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _HUMOR[a.estado] > _HUMOR[b.estado])
		for a: Dictionary in ativos.slice(0, 2 if ativos.size() > 3 else 3):
			var feito := "precisa de você" if a.estado == "chamando" else "na fila" if a.estado == "esperando" else str(a.fazendo if a.get("fazendo") else "trabalhando").replace("\n", " ")
			var l := Ui.rotulo("%s: %s" % [a.nome, feito], 13, 650 if a.estado == "chamando" else 400)
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_sobre.add_child(Ui.linha([Ui.bolinha(Ui.AMARELO if a.estado == "chamando" else Ui.VERDE if a.estado == "trabalhando" else Color("b9b2c9"), 5), l], 6))
		if ativos.size() > 3:
			_sobre.add_child(Ui.rotulo("e mais %d" % (ativos.size() - 2), 13, 400, Ui.SUAVE))
		if ativos.is_empty():
			_sobre.add_child(Ui.rotulo("Sem equipe ainda" if s.agentes.is_empty() else "Todos livres", 13, 400, Ui.SUAVE))

	func montar(s: Dictionary, tempo: Dictionary) -> void:
		if not olho:
			olho = SubViewport.new()
			olho.own_world_3d = true
			olho.gui_disable_input = true
			olho.msaa_3d = Viewport.MSAA_2X
			olho.positional_shadow_atlas_size = 0
			olho.render_target_update_mode = SubViewport.UPDATE_DISABLED
			mundo = Mundo.new()
			mundo.sol.shadow_enabled = false
			mundo.ambiente.glow_enabled = false
			olho.add_child(mundo)
			add_child(olho)
			_imagem.texture = olho.get_texture()
		var onde := {}
		if sala:
			for p in sala.pessoas:
				onde[p.id] = p.onde
			sala.queue_free()
		var jeitos: Dictionary = Escritorio.aparencia_de(s.projeto)
		jeitos["jardim"] = false
		sala = Escritorio.new(s.agentes.map(func(a: Dictionary) -> Array: return [int(a.id), Visual.de(a)]), jeitos, onde)
		olho.add_child(sala)
		sala.camera.make_current()
		mundo.tempo = tempo
		mundo.acertar(sala)
		mundo.ambiente.background_color = Escritorio.FUNDOS[int(jeitos.get("fundo", 0)) % Escritorio.FUNDOS.size()].darkened(mundo.noite * 0.55)

	func humores(s: Dictionary) -> void:
		for a: Dictionary in s.agentes:
			var p := sala.pessoa(a.id)
			if p:
				p.humor = _HUMOR[a.estado]

	## Um quadro desta sala.
	func quadro() -> void:
		var t := Vector2i(botao.size.max(Vector2(64, 64)))
		if olho.size != t:
			olho.size = t
		sala.andar(acumulado)
		acumulado = 0
		sala.enquadrar(float(t.x) / t.y, 0.97)
		olho.render_target_update_mode = SubViewport.UPDATE_ONCE
		_abrindo.visible = false


func _init(estado: Estado) -> void:
	super("Todas as salas", 4000)
	e = estado
	# A sala grande some atrás: nada de aparecer um fundo vazio.
	_fundo.color = Color("2b2340")
	corpo.add_child(_cartoes)
	_cartoes.alignment = FlowContainer.ALIGNMENT_CENTER
	_cartoes.add_theme_constant_override("h_separation", 12)
	_cartoes.add_theme_constant_override("v_separation", 12)
	pe.visible = false
	add_to_group(GRUPO)
	_ler()


func _medir() -> void:
	super()
	_rola.limitar(maxf(size.y - 116, 200))
	_arrumar()


## Todas do mesmo tamanho, sem precisar rolar até seis.
func _arrumar() -> void:
	var n := _salas.size()
	if n == 0 or size.x < 100:
		return
	var colunas := 1 if n == 1 else 2 if n <= 4 else 3
	var linhas := mini(ceili(float(n) / colunas), 2)
	var cada := Vector2((size.x - 40 - 60 - 12 * (colunas - 1)) / colunas, (size.y - 126 - 12 * (linhas - 1)) / linhas).floor()
	# Nem tão achatada que a sala suma, nem tão alta que sobre parede.
	cada.y = clampf(cada.y, 210, cada.x * 0.62 + _RODAPE)
	for id: int in _salas:
		(_salas[id] as Janelinha).custom_minimum_size = cada


func _ler() -> void:
	if _lendo:
		return
	_lendo = true
	var r := await e.programa.pedir("GET", "/v1/salas/vivas")
	_lendo = false
	if not is_inside_tree():
		return
	falhar(r.erro)
	if r.certo():
		_mostrar(r.dados)


func _mostrar(vivas: Array) -> void:
	var agora := hash([vivas, e.projeto.get("id")])
	if agora == _antes:
		return
	_antes = agora
	var ids := vivas.map(func(s: Dictionary) -> int: return int(s.projeto.id))
	for id: int in _salas.keys():
		if id not in ids:
			_salas[id].queue_free()
			_salas.erase(id)
	for s: Dictionary in vivas:
		var id := int(s.projeto.id)
		if not _salas.has(id):
			var j := Janelinha.new(id, _salas.size() < VIVAS)
			j.entrar.connect(_ir_para.bind(id))
			_salas[id] = j
			_cartoes.add_child(j)
		var x: Janelinha = _salas[id]
		x.set_meta("dados", s)
		x.escrever(s, id == e.projeto.get("id"))
		if x.sala and x.jeito == _jeito(s):
			x.humores(s)
	_arrumar()


static func _jeito(s: Dictionary) -> int:
	return hash([Escritorio.aparencia_de(s.projeto), s.agentes.map(func(a: Dictionary) -> Array: return [a.id, Visual.de(a).chave()])])


func _process(dt: float) -> void:
	_desde += dt
	if _desde > 1.0:
		_desde = 0
		_ler()
	var vivas := _salas.values().filter(func(j: Janelinha) -> bool: return j.botao.visible)
	for j: Janelinha in vivas:
		j.acumulado += dt
	# Montar é o que mais pesa: uma por quadro.
	for j: Janelinha in vivas:
		var s: Dictionary = j.get_meta("dados")
		var jeito := _jeito(s) if not j.sala or j.get_meta("visto", 0) != _antes else j.jeito
		j.set_meta("visto", _antes)
		if not j.sala or jeito != j.jeito:
			j.jeito = jeito
			j.montar(s, e.tempo())
			j.humores(s)
			return
	# As salas se revezam: em cada quadro, no máximo duas são desenhadas.
	for i in mini(2, vivas.size()):
		_vez = (_vez + 1) % vivas.size()
		(vivas[_vez] as Janelinha).quadro()


func _ir_para(id: int) -> void:
	if id != e.projeto.get("id"):
		for p: Dictionary in e.projetos:
			if p.id == id and not await e.trocar_projeto(p):
				falhar(e.aviso)
				e.aviso = ""
				return
	if is_inside_tree():
		entrou.emit()
		fechar()
