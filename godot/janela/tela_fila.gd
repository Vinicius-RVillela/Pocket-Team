class_name TelaFila
extends Dialogo
## Missões anotadas: a equipe faz uma depois da outra.

var e: Estado
var _lista := Ui.coluna([], 8)
var _novo: TextEdit
var _antes := 0
var _de_noite := false
var _ligada := CheckButton.new()
var _quando := Ui.paragrafo("", 13, Ui.SUAVE)


func _init(estado: Estado) -> void:
	super("Fila de missões", 680)
	e = estado
	_novo = Ui.campo("", "Anote mais uma missão", 2)
	corpo.add_child(Ui.paragrafo("Quando uma missão termina, a próxima começa sozinha. Se você parar a equipe ou algo der errado, a fila espera por você.", 14, Ui.SUAVE))
	corpo.add_child(_lista)
	corpo.add_child(Ui.linha([_novo, Ui.botao("Anotar", _anotar)]))
	var chips := Ui.fluxo([])
	for par: Array in [["Fazer assim que der", false], ["Deixar para a noite", true]]:
		chips.add_child(TelaUso._opcao(chips, par[0], par[1] == false, "n", func() -> void:
			_de_noite = par[1]))
	_ligada.text = "Continuar a partir do resultado da anterior"
	_ligada.tooltip_text = "Esta missão só começa quando a anterior terminar bem, e recebe o que ela entregou"
	corpo.add_child(chips)
	corpo.add_child(_ligada)
	corpo.add_child(_quando)
	pe.add_child(Ui.botao("Modo noturno", _noite, "Leve", "Horário e o que ficou pronto de noite"))
	pe.add_child(Ui.esticar(Control.new()))
	pe.add_child(Ui.botao("Fechar", fechar))
	e.mudou.connect(_atualizar)
	_atualizar()


func _noite() -> void:
	var onde := get_parent()
	fechar()
	onde.add_child(TelaNoite.new(e))


func _certo(foi: bool) -> bool:
	falhar("" if foi else e.aviso)
	if not foi:
		e.aviso = ""
	return foi


func _anotar() -> void:
	var t := _novo.text.strip_edges()
	if t and _certo(await e.anotar_na_fila(t, _de_noite, _ligada.button_pressed)):
		_novo.text = ""
		_ligada.set_pressed_no_signal(false)


func _atualizar() -> void:
	_quando.text = "De noite: das %s às %s, com o notebook na tomada e o limite folgado." % [e.noite.get("de", "23:00"), e.noite.get("ate", "07:00")]
	var agora := hash([e.noite.get("de"), e.fila_missoes, e.em_missao(), e.em_reuniao()])
	if agora == _antes:
		return
	_antes = agora
	Ui.limpar(_lista)
	var itens: Array = e.fila_missoes.get("itens", [])
	if itens.is_empty():
		_lista.add_child(Ui.paragrafo("Nenhuma missão esperando."))
		return
	var ocupada := e.em_missao() or e.em_reuniao()
	if e.fila_missoes.get("motivo"):
		var c := PanelContainer.new()
		c.add_theme_stylebox_override("panel", Ui.caixa(Color("fdeeb8"), 12, Vector2(14, 9)))
		c.add_child(Ui.linha([Ui.paragrafo("Fila parada. " + str(e.fila_missoes.motivo), 14, Ui.TINTA, 600), Ui.botao("Continuar a fila", func() -> void: _certo(await e.continuar_fila()))]))
		_lista.add_child(c)
	elif ocupada and not itens.all(func(x: Dictionary) -> bool: return x.noite):
		_lista.add_child(Ui.paragrafo("A primeira começa quando a equipe terminar o que está fazendo.", 14, Ui.SUAVE))
	for i in itens.size():
		var x: Dictionary = itens[i]
		var sobe := Ui.botao("↑", func() -> void: _certo(await e.mudar_da_fila(x.id, {"mover": -1})), "Leve", "Fazer antes")
		var desce := Ui.botao("↓", func() -> void: _certo(await e.mudar_da_fila(x.id, {"mover": 1})), "Leve", "Fazer depois")
		sobe.disabled = i == 0
		desce.disabled = i == itens.size() - 1
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Ui.caixa(Ui.LILAS, 12, Vector2(13, 7)))
		p.add_child(Ui.linha([Ui.rotulo("%d" % (i + 1), 17, 800), Ui.esticar(_texto(x)), sobe, desce,
			Ui.botao("Fazer já" if x.noite else "De noite", func() -> void: _certo(await e.mudar_da_fila(x.id, {"noite": not x.noite})), "Leve", ("Não esperar a noite: " if x.noite else "Esperar a noite: ") + Estado.curto(x.pedido, 60)),
			Ui.botao("Editar", _editar.bind(x), "Leve", "Editar a missão da fila"), Ui.botao("×", func() -> void: _certo(await e.tirar_da_fila(x.id)), "Leve", "Tirar da fila")], 4))
		_lista.add_child(p)


func _texto(x: Dictionary) -> Control:
	var c := Ui.coluna([Ui.paragrafo(Estado.curto(x.pedido, 220), 15)], 0)
	if x.get("depois_de"):
		c.add_child(Ui.paragrafo("Ligada: usa o resultado de “%s”" % Estado.curto(x.depois_de, 90), 13, Ui.ROXO, 650))
	if x.noite:
		c.add_child(Ui.paragrafo("Começa a partir das %s" % e.noite.get("de", "23:00"), 13, Ui.SUAVE, 650))
	return c


func _editar(x: Dictionary) -> void:
	var t := await Dialogo.perguntar(get_parent(), "Editar a missão", "O que a equipe deve fazer?", 5, str(x.pedido), "Salvar")
	if t and t != x.pedido:
		_certo(await e.mudar_da_fila(x.id, {"pedido": t}))
