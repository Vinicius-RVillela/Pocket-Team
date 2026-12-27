class_name TelaIdeias
extends TelaDaSala
## O quadro branco aberto, quase na tela toda: a equipe cola ideias, a pessoa vota e escolhe a que vira missão.

const MAXIMO := 5
const VOTOS := 3
const _LARGO := 248.0
## Qual tempestade está no quadro. Zero: a pessoa está escrevendo um tema novo.
var _qual := 0
var _so_votadas := false
var _antes := 0
var _quem: Array = []
var _tema: TextEdit
var _formulario: Control
var _custo: Label
var _pedir: Button
var _pessoas: Array[Button] = []
var _alto := Ui.linha([], 8)
var _quadro := PanelContainer.new()
var _papeis := Ui.fluxo([], 14)
var _minha: LineEdit
var _baixo := Ui.linha([], 8)


func _init(estado: Estado) -> void:
	super(estado, "Quadro de ideias", 4000)
	_qual = int(e.ideias[0].id) if not e.ideias.is_empty() else 0
	_quadro.add_theme_stylebox_override("panel", Ui.caixa(Color("fdfcff"), 14, Vector2(20, 18), 5, Color("cfc6e2")))
	_quadro.size_flags_vertical = Control.SIZE_EXPAND_FILL
	corpo.add_child(_alto)
	corpo.add_child(_quadro)
	# Fora da rolagem: sempre à mão, com o quadro cheio ou vazio.
	pe.get_parent().add_child(_baixo)
	pe.get_parent().move_child(_baixo, pe.get_index())
	pe.visible = false
	_minha = Ui.campo("", "Cole a sua ideia. Ex.: Brinde na primeira compra")
	_minha.text_submitted.connect(func(_t: String) -> void: _colar())
	var livres := e.agentes.filter(func(a: Agente) -> bool: return not a.coordena)
	for a: Agente in (livres if livres.size() > 1 else e.agentes).slice(0, MAXIMO):
		_quem.append(a.id)
	e.mudou.connect(_atualizar)
	_atualizar()


func _medir() -> void:
	super()
	_rola.limitar(maxf(size.y - 210, 200))
	corpo.custom_minimum_size.y = maxf(size.y - 222, 190)
	if is_instance_valid(_formulario):
		_formulario.custom_minimum_size.x = clampf(size.x - 160, 320, 700)


func _esta() -> Dictionary:
	for t: Dictionary in e.ideias:
		if t.id == _qual:
			return t
	return {}


func _atualizar() -> void:
	var t := _esta()
	if t.is_empty() and _qual:
		_qual = int(e.ideias[0].id) if not e.ideias.is_empty() else 0
		t = _esta()
	if t.is_empty():
		if not _tema:
			_novo()
		_contar()
		return
	var agora := hash([t, _so_votadas, e.ideias.map(func(x: Dictionary) -> int: return x.id), e.agentes.map(func(a: Agente) -> Dictionary: return a.dados), e.em_missao(), _quem])
	if agora == _antes:
		return
	# Refazer os papéis no meio de um clique perderia o clique: espera o botão do mouse subir.
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and is_inside_tree():
		get_tree().create_timer(0.1).timeout.connect(_atualizar)
		return
	_antes = agora
	_tema = null
	_mostrar(t)


func _limpar() -> void:
	_pessoas.clear()
	for c: Control in [_alto, _quadro, _baixo]:
		for f in c.get_children():
			c.remove_child(f)
			# O campo da pessoa fica: ela pode estar no meio de uma palavra.
			if f != _minha:
				f.queue_free()


# Um tema novo

func _novo() -> void:
	_qual = 0
	_antes = 0
	_limpar()
	if not e.ideias.is_empty():
		_alto.add_child(Ui.botao("Voltar ao quadro", func() -> void:
			_qual = int(e.ideias[0].id)
			_atualizar(), "Leve"))
	_tema = Ui.campo("", "Ex.: Como vender mais canecas no Dia das Mães?", 3)
	_tema.text_changed.connect(_contar)
	_custo = Ui.paragrafo("", 14, Ui.SUAVE)
	_pedir = Ui.botao("Pedir ideias", _comecar, "Verde")
	_pedir.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var c := Ui.coluna([Ui.paragrafo("Sobre o que a equipe deve ter ideias?", 24, Ui.TINTA, 850),
		Ui.paragrafo("Cada um pensa sozinho e cola até seis papéis no quadro. Depois você vota nas melhores e transforma a vencedora em missão.", 15, Ui.SUAVE),
		_tema, Ui.com_nome("Quem participa (até %d)" % MAXIMO, _escolher_gente()), _custo, _pedir], 14)
	_formulario = c
	_medir()
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_quadro.add_child(c)
	_contar()
	if is_inside_tree():
		_tema.grab_focus()
	else:
		_tema.ready.connect(_tema.grab_focus.call_deferred)


func _escolher_gente() -> Control:
	var f := Ui.fluxo([])
	_quem = _quem.filter(func(id: int) -> bool: return e._agente(id) != null)
	for a in e.agentes:
		var b := Ui.botao(a.nome, func() -> void: pass, "Chip", "Participa da tempestade")
		b.toggle_mode = true
		b.set_pressed_no_signal(a.id in _quem)
		b.toggled.connect(func(v: bool) -> void:
			if v:
				_quem.append(a.id)
			else:
				_quem.erase(a.id)
			_contar())
		_pessoas.append(b)
		f.add_child(b)
	return f


## Quanto custa pedir ideias a quem está marcado.
func _preco() -> String:
	var n := _quem.size()
	if e.projeto.get("ajuda_gratuita", false) and not e.projeto.get("privado", true):
		return "Usa 1 pedido gratuito." if n == 1 else "Usa %d pedidos gratuitos." % n
	return "Gasta 1 mensagem do seu plano." if n == 1 else "Gasta %d mensagens do seu plano." % n


func _contar() -> void:
	for b in _pessoas:
		b.disabled = _quem.size() >= MAXIMO and not b.button_pressed
	if not _tema:
		return
	if e.agentes.is_empty():
		_custo.text = "Esta sala ainda não tem ninguém. Monte a equipe primeiro."
	elif _quem.is_empty():
		_custo.text = "Escolha pelo menos uma pessoa."
	else:
		_custo.text = _preco() + " Votar e escolher não gasta nada."
	_pedir.disabled = _quem.is_empty() or _tema.text.strip_edges().is_empty()


func _comecar() -> void:
	_pedir.disabled = true
	var foi := await e.pedir_ideias(_tema.text.strip_edges(), _quem)
	if not is_inside_tree():
		return
	if not _certo(foi):
		_contar()
		return
	_qual = int(e.ideias[0].id)
	_atualizar()


# O quadro

func _certo(foi: bool) -> bool:
	if is_inside_tree():
		falhar("" if foi else e.aviso)
	if not foi:
		e.aviso = ""
	return foi


func _mostrar(t: Dictionary) -> void:
	var tinha := _minha.has_focus()
	_limpar()
	var pensando: bool = t.missao_id != null
	if e.ideias.size() > 1:
		var temas := OptionButton.new()
		temas.fit_to_longest_item = false
		temas.clip_text = true
		temas.tooltip_text = "Quadros guardados"
		for x: Dictionary in e.ideias:
			temas.add_item(Estado.curto(x.tema, 70), x.id)
			if x.id == _qual:
				temas.select(temas.item_count - 1)
		temas.item_selected.connect(func(i: int) -> void:
			_qual = temas.get_item_id(i)
			_atualizar())
		_alto.add_child(Ui.esticar(temas))
	else:
		_alto.add_child(Ui.paragrafo(str(t.tema), 18, Ui.TINTA, 750))
	var votadas: int = t.ideias.filter(func(i: Dictionary) -> bool: return i.votos > 0).size()
	var ver := Ui.botao("Só as votadas (%d)" % votadas, func() -> void:
		_so_votadas = not _so_votadas
		_atualizar(), "Chip", "Esconder as que não receberam voto")
	ver.toggle_mode = true
	ver.set_pressed_no_signal(_so_votadas)
	ver.disabled = votadas == 0 and not _so_votadas
	_alto.add_child(ver)
	_alto.add_child(Ui.botao("Novo tema", _novo, "Leve", "Começar outro quadro. Este fica guardado"))
	if not pensando:
		_alto.add_child(Ui.botao("Apagar", _apagar.bind(t), "Perigo", "Apagar este quadro com todas as ideias"))
	_papeis = Ui.fluxo([], 14)
	var lista: Array = t.ideias.filter(func(i: Dictionary) -> bool: return i.votos > 0 or not _so_votadas)
	if _so_votadas:
		lista.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.votos > b.votos if a.votos != b.votos else a.id < b.id)
	for i: Dictionary in lista:
		_papeis.add_child(_papel(i, t))
	for id: int in t.pensando:
		var a := e._agente(id)
		if a:
			_papeis.add_child(_esperando(a))
	if _papeis.get_child_count() == 0:
		_papeis.add_child(Ui.paragrafo("Nenhuma ideia recebeu voto ainda." if _so_votadas else "O quadro está vazio. Peça ideias à equipe ou cole a sua.", 16, Ui.SUAVE))
	_quadro.add_child(_papeis)
	_baixo.add_child(_minha)
	_baixo.add_child(Ui.botao("Colar", _colar, "Leve", "Pôr a sua ideia no quadro. Não gasta nada"))
	if pensando:
		_baixo.add_child(Ui.botao("Parar", func() -> void: _certo(await e.mexer_nas_ideias("POST", "/v1/missoes/%d/parar" % t.missao_id)), "Perigo", "Parar quem ainda está pensando"))
	else:
		_quem = _quem.filter(func(id: int) -> bool: return e._agente(id) != null)
		var mais := Ui.botao("Mais ideias", _mais.bind(t), "", "Outra rodada, sem repetir o que já está no quadro e puxando para as que você votou")
		mais.disabled = e.agentes.is_empty()
		_baixo.add_child(mais)
	if int(t.falharam) > 0 and not pensando:
		falhar("Um dos participantes não conseguiu dar ideias." if t.falharam == 1 else "%d participantes não conseguiram dar ideias." % t.falharam)
	if tinha and _minha.is_inside_tree():
		_minha.grab_focus()


func _cor(id: Variant) -> Color:
	var a := e._agente(id)
	return (Visual.de(a.dados).cor() if a else Ui.AMARELO).lerp(Color.WHITE, 0.72)


func _papel(i: Dictionary, t: Dictionary) -> Control:
	var p := PanelContainer.new()
	var forte: bool = i.votos > 0
	var caixa := Ui.caixa(_cor(i.agente_id), 6, Vector2(14, 11), 3 if forte else 0, Ui.VERDE)
	caixa.shadow_color = Color(Ui.TINTA, 0.2)
	caixa.shadow_size = 5
	caixa.shadow_offset = Vector2(0, 4)
	p.add_theme_stylebox_override("panel", caixa)
	p.custom_minimum_size = Vector2(_LARGO, 172)
	var detalhe := Ui.paragrafo(str(i.detalhe), 14)
	detalhe.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var votos := Ui.linha([], 0)
	for v in range(1, VOTOS + 1):
		var dados: int = i.votos
		var b := Ui.botao("", func() -> void: _certo(await e.mexer_nas_ideias("POST", "/v1/ideias/%d" % i.id, {"votos": 0 if dados == v else v})), "Leve",
			"Dar %d voto%s a %s" % [v, "" if v == 1 else "s", i.titulo])
		b.icon = Ui.icone("estrela" if dados >= v else "estrela_vazia", Color("c77700"), 22)
		for s in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(s, Ui.caixa(Color(Ui.TINTA, 0.1 if s != "normal" else 0.0), 8, Vector2(3, 3)))
		votos.add_child(b)
	votos.add_child(Ui.esticar(Control.new()))
	votos.add_child(Ui.botao("Virar missão", _virar.bind(i, t), "Verde" if forte else "Leve", "Pedir à equipe para fazer: " + str(i.titulo)))
	var tirar := Ui.fechar(func() -> void: _certo(await e.mexer_nas_ideias("DELETE", "/v1/ideias/%d" % i.id)), "Tirar do quadro: " + str(i.titulo))
	p.add_child(Ui.coluna([Ui.linha([Ui.paragrafo(str(i.titulo), 16, Ui.TINTA, 800), tirar], 4), detalhe,
		Ui.rotulo(i.autor if i.autor else "Você", 13, 650, Color(Ui.TINTA, 0.75)), votos], 5))
	return p


func _esperando(a: Agente) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.caixa(Color(_cor(a.id), 0.5), 6, Vector2(14, 11), 2, Color(Visual.de(a.dados).cor(), 0.6)))
	p.custom_minimum_size = Vector2(_LARGO, 172)
	var l := Ui.paragrafo(a.nome + " está pensando…", 15, Ui.SUAVE, 650)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_child(l)
	return p


func _colar() -> void:
	var texto := _minha.text.strip_edges()
	if texto.is_empty():
		_minha.grab_focus()
		return
	# "Título: explicação", como a equipe escreve.
	var titulo := texto.get_slice(": ", 0)
	if _certo(await e.mexer_nas_ideias("POST", "/v1/tempestades/%d/ideias" % _qual, {"titulo": titulo, "detalhe": texto.substr(titulo.length() + 2)})) and is_inside_tree():
		_minha.text = ""


func _mais(t: Dictionary) -> void:
	var d := Dialogo.new("Mais ideias", 520)
	var custo := Ui.paragrafo("", 14, Ui.SUAVE)
	var votou: bool = t.ideias.any(func(i: Dictionary) -> bool: return i.votos > 0)
	d.corpo.add_child(Ui.paragrafo("A equipe não repete o que já está no quadro" + (" e vai pelo caminho das que você votou." if votou else ". Se você votar antes, ela vai pelo caminho das suas preferidas.")))
	_pessoas.clear()
	d.corpo.add_child(Ui.com_nome("Quem participa (até %d)" % MAXIMO, _escolher_gente()))
	d.corpo.add_child(custo)
	var ir := Ui.botao("Pedir", func() -> void:
		if _certo(await e.pedir_ideias("", _quem, t.id)):
			d.fechar()
		elif is_instance_valid(d):
			d.falhar(erro.text), "Verde", "Começar outra rodada")
	var contar := func(_v := false) -> void:
		custo.text = "Escolha pelo menos uma pessoa." if _quem.is_empty() else _preco()
		ir.disabled = _quem.is_empty()
	for b in _pessoas:
		b.toggled.connect(contar)
	contar.call()
	_contar()
	d.pe.add_child(Ui.botao("Cancelar", d.fechar, "Leve"))
	d.pe.add_child(ir)
	d.fechou.connect(_pessoas.clear)
	get_parent().add_child(d)


## A pessoa ainda ajusta o pedido antes de a equipe começar.
func _virar(i: Dictionary, t: Dictionary) -> void:
	var ocupada := e.em_missao() or e.em_reuniao()
	var texto := "%s%s\n\nVeio da nossa tempestade de ideias sobre: %s" % [i.titulo, ": " + i.detalhe if i.detalhe else "", t.tema]
	var pedido := await Dialogo.perguntar(get_parent(), "Anotar para depois" if ocupada else "Transformar em missão", "O que a equipe deve fazer?", 6, texto, "Pôr na fila" if ocupada else "Começar a missão")
	if pedido.is_empty():
		return
	var foi := await e.anotar_na_fila(pedido) if ocupada else await e.pedir_equipe(pedido)
	if _certo(foi) and is_inside_tree():
		fechar()


func _apagar(t: Dictionary) -> void:
	if await Dialogo.confirmar(get_parent(), "Apagar este quadro?", "As %d ideias sobre \"%s\" somem de vez." % [t.ideias.size(), Estado.curto(t.tema, 80)], "Apagar o quadro"):
		_certo(await e.mexer_nas_ideias("DELETE", "/v1/tempestades/%d" % t.id))
