class_name Decorar
extends Dialogo
## Mudar a sala vendo a sala: cores, tamanho, trinta peças, paredes e piso, com a opinião de quem trabalha nela.

const LARGURA := 452.0
## A vaga escolhida mudou: a sala marca o lugar no chão.
signal olhou(vaga: String)
signal terminou(antes: Dictionary, depois: Dictionary, perguntar: bool)

var e: Estado
var vaga := ""
var obra: Obra
var _moveis := Ui.coluna([], 14)
var _cima := Ui.coluna([], 14)
var _abas: Array[Button] = []
var _vagas: Callable
var _antes: Dictionary
var _onde := OptionButton.new()
var _pecas := Ui.fluxo([], 8)
var _dicas := Ui.coluna([], 6)
var _perguntar := CheckButton.new()
var _acaso := RandomNumberGenerator.new()


## `vagas` devolve os lugares da sala como ela está agora.
## E `sala`, a própria sala.
func _init(estado: Estado, vagas: Callable, sala: Callable) -> void:
	super("Decorar a sala", LARGURA)
	e = estado
	_vagas = vagas
	ao_lado(LARGURA)
	_antes = atual()
	_abas = [Ui.chip("Móveis e cores", true, mudar_aba.bind(false)), Ui.chip("Paredes e piso", false, mudar_aba.bind(true)), Ui.chip("Andar de cima", false, _aba_de_cima)]
	corpo.add_child(Ui.linha([_abas[0], _abas[1], _abas[2]]))
	corpo.add_child(_cima)
	_cima.visible = false
	corpo.add_child(_moveis)
	obra = Obra.new(self, sala)
	obra.visible = false
	corpo.add_child(obra)
	_moveis.add_child(Ui.paragrafo("Clique num lugar da sala ou escolha na lista. Arraste um móvel para mudar de lugar. Tudo muda na hora.", 14, Ui.SUAVE))
	_onde.fit_to_longest_item = false
	_onde.clip_text = true
	_onde.tooltip_text = "Escolher o lugar"
	_onde.item_selected.connect(func(i: int) -> void: escolher(_onde.get_item_metadata(i)))
	_moveis.add_child(Ui.com_nome("Lugar", Ui.esticar(_onde)))
	_moveis.add_child(_pecas)
	_moveis.add_child(Ui.botao("Girar o móvel", func() -> void: girar(vaga), "Leve", "Também com o botão direito em cima dele"))
	_moveis.add_child(_dicas)
	for item: Array in [["Paredes", "parede", Escritorio.PAREDES, 0], ["Piso", "piso", Escritorio.PISOS, 0], ["Sofá", "sofa", Visual.CORES, 4]]:
		_moveis.add_child(Ui.amostras(item[0], item[2], Reacoes._numero(atual(), item[1], item[3]), func(i: int) -> void: _mudar({item[1]: i}), 28))
	_moveis.add_child(tamanhos(Reacoes._numero(atual(), "tamanho"), func(i: int) -> void: _mudar({"tamanho": i})))
	_perguntar.text = "Pedir a opinião de um agente ao terminar"
	_perguntar.tooltip_text = "Gasta 1 pedido. As outras reações são de graça."
	_perguntar.set_pressed_no_signal(e.pref("opiniao_da_casa", true))
	_perguntar.toggled.connect(func(v: bool) -> void: e.mudar_pref({"opiniao_da_casa": v}))
	_moveis.add_child(Ui.botao("Voltar os móveis aos lugares", func() -> void: _mudar({"posicoes": {}}), "Leve"))
	corpo.add_child(Ui.coluna([_perguntar, Ui.paragrafo("Gasta 1 pedido. As outras reações são de graça.", 13, Ui.SUAVE)], 0))
	pe.add_child(Ui.botao("Desfazer tudo", func() -> void: _guardar(_antes), "Leve", "Voltar a sala ao que era antes de abrir esta tela"))
	pe.add_child(Ui.esticar(Control.new()))
	pe.add_child(Ui.botao("Pronto", fechar))
	_listar()


func mudar_aba(da_obra: bool) -> void:
	_abas[0].set_pressed_no_signal(not da_obra)
	_abas[1].set_pressed_no_signal(da_obra)
	_abas[2].set_pressed_no_signal(false)
	_cima.visible = false
	_moveis.visible = not da_obra
	obra.visible = da_obra
	falhar("")
	olhou.emit("" if da_obra else vaga)


func _aba_de_cima() -> void:
	mudar_aba(false)
	_abas[0].set_pressed_no_signal(false)
	_abas[2].set_pressed_no_signal(true)
	_moveis.visible = false
	_cima.visible = true
	_listar_cima()
	olhou.emit("")


## O tamanho, as paredes, as cores e os computadores do segundo andar.
func _listar_cima() -> void:
	Ui.limpar(_cima)
	var d := atual()
	var ha: bool = d.get("andar", true)
	_cima.add_child(_escolha("Andar", ["Só o térreo", "Com segundo andar"], int(ha), func(i: int) -> void: _mudar({"andar": i == 1})))
	if not ha:
		return
	var c := AndarDeCima.escolhas(d)
	_cima.add_child(_escolha("Tamanho", AndarDeCima.TAMANHOS, Reacoes._numero(c, "tamanho"), func(i: int) -> void: _mudar_cima("tamanho", i)))
	var paredes: Dictionary = c.get("paredes") if c.get("paredes") is Dictionary else {}
	for lado: Array in AndarDeCima.LADOS:
		_cima.add_child(_escolha(lado[1], ["Grade", "Parede"], int(bool(paredes.get(lado[0], false))), func(i: int) -> void:
			var novas := paredes.duplicate()
			novas[lado[0]] = i == 1
			_mudar_cima("paredes", novas)))
	_cima.add_child(Ui.amostras("Paredes", Escritorio.PAREDES, Reacoes._numero(c, "cor"), func(i: int) -> void: _mudar_cima("cor", i), 28))
	_cima.add_child(Ui.amostras("Piso", Escritorio.PISOS, Reacoes._numero(c, "piso"), func(i: int) -> void: _mudar_cima("piso", i), 28))
	var nomes: Array = []
	for i in AndarDeCima.cabem(d) + 1:
		nomes.append(str(i))
	_cima.add_child(_escolha("Computadores", nomes, AndarDeCima.quantos(d), func(i: int) -> void: _mudar_cima("computadores", i)))
	_cima.add_child(Ui.paragrafo("Os móveis de lá ficam na aba Móveis e cores, nos lugares que começam com “lá em cima”; dá para arrastar, assim como as mesas. A porta abre e fecha com um clique nela. Para levar alguém na hora, arraste o boneco até lá.", 13, Ui.SUAVE))


func _escolha(nome: String, opcoes: Array, atual_i: int, mudou: Callable) -> Control:
	var l := Ui.fluxo([])
	for i in opcoes.size():
		l.add_child(TelaUso._opcao(l, opcoes[i], i == atual_i, "c", mudou.bind(i)))
	var r := Ui.rotulo(nome, 15, 600)
	r.custom_minimum_size.x = 104
	return Ui.linha([r, Ui.esticar(l)])


func _mudar_cima(campo: String, valor: Variant) -> void:
	var c := AndarDeCima.escolhas(atual()).duplicate(true)
	c[campo] = valor
	await _mudar({"cima": c})


static func tamanhos(agora: int, mudou: Callable) -> Control:
	var l := Ui.fluxo([])
	for i in Escritorio.TAMANHOS.size():
		l.add_child(TelaUso._opcao(l, Escritorio.TAMANHOS[i], i == agora, "t", mudou.bind(i)))
	var r := Ui.rotulo("Tamanho", 15, 600)
	r.custom_minimum_size.x = 72
	return Ui.linha([r, l])


func atual() -> Dictionary:
	var d: Dictionary = e.projeto.aparencia.duplicate(true) if e.projeto.get("aparencia") is Dictionary else {}
	return d


func _guardar(d: Dictionary) -> void:
	if not await e.editar_sala({"aparencia": d}):
		falhar(e.aviso)
		e.aviso = ""
		return
	if is_inside_tree():
		# A sala nova só existe depois que a janela se atualiza.
		await get_tree().process_frame
		await get_tree().process_frame
		if is_inside_tree():
			_listar()
			if _cima.visible:
				_listar_cima()


func _mudar(d: Dictionary) -> void:
	var tudo := atual()
	tudo.merge(d, true)
	await _guardar(tudo)


## Um quarto de volta no móvel do lugar. Mesas e quadros não giram.
func girar(onde: String) -> void:
	if not Decoracao.postas(atual()).has(onde):
		falhar("Só os móveis da decoração giram: escolha um lugar com móvel.")
		return
	falhar("")
	var antes: Variant = atual().get("giros")
	var giros: Dictionary = antes.duplicate() if antes is Dictionary else {}
	giros[onde] = (Reacoes._numero(giros, onde) + 1) % 4
	await _mudar({"giros": giros})


func por(onde: String, peca: String) -> void:
	if onde.begins_with("c_"):
		var antes: Variant = atual().get("moveis_cima")
		var cima: Dictionary = antes.duplicate() if antes is Dictionary else {}
		cima[onde] = peca
		vaga = onde
		await _mudar({"moveis_cima": cima})
		return
	var postas := Decoracao.postas(atual())
	if peca:
		postas[onde] = peca
	else:
		postas.erase(onde)
	vaga = onde
	await _mudar({"moveis": postas})


func escolher(qual: String) -> void:
	vaga = qual
	_listar()


func _listar() -> void:
	var vagas: Array[Decoracao.Vaga] = _vagas.call()
	if vagas.is_empty():
		return
	if not vagas.any(func(v: Decoracao.Vaga) -> bool: return v.id == vaga):
		vaga = vagas[0].id
	var postas := Decoracao.postas(atual())
	_onde.clear()
	var esta: Decoracao.Vaga
	for v in vagas:
		_onde.add_item("%s: %s" % [v.nome.left(1).to_upper() + v.nome.substr(1), Decoracao.nome_na_frase(postas[v.id]) if postas.has(v.id) else "vazio"])
		_onde.set_item_metadata(_onde.item_count - 1, v.id)
		if v.id == vaga:
			esta = v
			_onde.select(_onde.item_count - 1)
	Ui.limpar(_pecas)
	_pecas.add_child(_opcao("", "Vazio", not postas.has(vaga)))
	for p: String in Decoracao.PECAS:
		if Decoracao.PECAS[p][2] == esta.tipo:
			_pecas.add_child(_opcao(p, Decoracao.nome(p), postas.get(vaga) == p))
	Ui.limpar(_dicas)
	if e.sugestao.has("peca"):
		var s := e.sugestao
		for v in vagas:
			if v.tipo == Decoracao.PECAS[s.peca][2] and not postas.has(v.id) and s.peca not in postas.values():
				_dicas.add_child(_dica(s.agente, "Que tal: %s?" % Decoracao.nome_na_frase(s.peca), v.id, s.peca))
				break
	if not e.agentes.is_empty():
		_acaso.seed = hash([e.projeto.id, postas])
		for s: Dictionary in Reacoes.sugerir(atual(), vagas, 2, _acaso):
			_dicas.add_child(_dica(e.agentes[_acaso.randi() % e.agentes.size()].nome, s.texto, s.vaga, s.peca))
	if _dicas.get_child_count():
		_dicas.add_child(Ui.rotulo("Ideias da equipe", 15, 700))
		_dicas.move_child(_dicas.get_child(-1), 0)
	olhou.emit("" if obra.visible or _cima.visible else vaga)


func _dica(quem: String, texto: String, onde: String, peca: String) -> Control:
	return TelaDaSala.quadradinho(Ui.linha([Ui.esticar(Ui.coluna([Ui.paragrafo(quem, 13, Ui.TINTA, 700), Ui.paragrafo(texto, 14)], 0)),
		Ui.botao("Pôr", por.bind(onde, peca), "Verde", "Pôr na sala: " + Decoracao.nome(peca))]), Color("fdf3cf"))


func _opcao(peca: String, nome: String, posta: bool) -> Button:
	var falta := Premios.faltam("m_" + peca, int(e.pref("pontos", 0)))
	var b := Ui.botao("", por.bind(vaga, peca), "Peca", "Prêmio dos jogos da pausa: faltam %d pontos" % falta if falta else nome)
	b.disabled = falta > 0 and not posta
	if falta:
		nome = "🔒 %d pts" % falta
	b.toggle_mode = true
	b.set_pressed_no_signal(posta)
	b.custom_minimum_size = Vector2(126, 122)
	var n := Ui.paragrafo(nome, 12, Ui.TINTA, 650)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.max_lines_visible = 2
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dentro := Ui.coluna([Miniatura.new(peca) if peca else Control.new(), n], 0)
	(dentro.get_child(0) as Control).custom_minimum_size.y = 80
	dentro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5)
	dentro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(dentro)
	return b


func fechar() -> void:
	terminou.emit(_antes, atual(), _perguntar.button_pressed)
	super()
