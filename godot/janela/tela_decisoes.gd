class_name TelaDecisoes
extends TelaDaSala
## O que foi decidido na sala, por quê e o que ficou de fora.

var _busca: LineEdit
var _antigas := false
var _lista := Ui.coluna([], 10)
var _todas: Array = []
var _chips := Ui.fluxo([])


func _init(estado: Estado) -> void:
	super(estado, "Decisões da sala", 760)
	pe.add_child(Ui.botao("Fechar", fechar, "Leve"))
	corpo.add_child(Ui.linha([Ui.esticar(Ui.paragrafo("Cada decisão guarda o motivo. A equipe segue as que valem e também anota as que toma com você.", 14, Ui.SUAVE)),
		Ui.botao("Nova decisão", _abrir.bind({}, 0))], 12))
	_busca = Ui.campo("", "Procurar por palavra, motivo ou assunto")
	_busca.text_changed.connect(func(_t: String) -> void: _montar())
	for i in 2:
		_chips.add_child(Ui.chip("", i == 0, func() -> void:
			_antigas = i == 1
			for o: Button in _chips.get_children():
				o.set_pressed_no_signal(o.get_index() == i)
			_montar()))
	corpo.add_child(_busca)
	corpo.add_child(_chips)
	corpo.add_child(_lista)
	if not e.projeto.memoria:
		corpo.add_child(Ui.paragrafo("A memória desta sala está desligada: a equipe não lê as decisões. Ligue em Personalizar, na aba Memória.", 14, Ui.TOMATE, 650))
	e.programa.evento.connect(func(x: Dictionary) -> void:
		if x.tipo == "decisao" and x.get("projeto_id") == _sala:
			_ler())
	_ler()


func _ler() -> void:
	var r := await pedir("GET", "decisoes")
	# Refazer a lista igual engoliria um clique no meio.
	if r and r.certo() and (r.dados != _todas or _lista.get_child_count() == 0):
		_todas = r.dados
		_montar()


## Sem acento e sem maiúscula: "nao" acha "Não".
static func _simples(t: String) -> String:
	t = t.to_lower()
	for par: Array in [["áàâã", "a"], ["éê", "e"], ["í", "i"], ["óôõ", "o"], ["úü", "u"], ["ç", "c"]]:
		for l: String in par[0]:
			t = t.replace(l, par[1])
	return t


func _combina(d: Dictionary) -> bool:
	var tudo := _simples("%s %s %s %s" % [d.decisao, d.motivo, d.descartado, d.assunto])
	return Array(_simples(_busca.text).split(" ", false)).all(func(p: String) -> bool: return tudo.contains(p))


func _montar() -> void:
	var valem := _todas.filter(func(d: Dictionary) -> bool: return d.valendo)
	(_chips.get_child(0) as Button).text = "Valendo (%d)" % valem.size()
	(_chips.get_child(1) as Button).text = "Antigas (%d)" % (_todas.size() - valem.size())
	Ui.limpar(_lista)
	var mostra := _todas.filter(func(d: Dictionary) -> bool: return d.valendo != _antigas and _combina(d))
	for d: Dictionary in mostra:
		_lista.add_child(_cartao(d))
	if mostra.is_empty():
		_lista.add_child(Ui.paragrafo("Nada encontrado." if _busca.text.strip_edges() else "Nenhuma decisão antiga." if _antigas else "Nenhuma decisão guardada ainda.", 15, Ui.SUAVE))


func _cartao(d: Dictionary) -> Control:
	var quem: String = "Você" if d.do_usuario else (d.agente if d.get("agente") else "Ex-colega")
	var c := Ui.coluna([Ui.paragrafo(d.decisao, 16, Ui.TINTA, 750), Ui.paragrafo("Por quê: " + str(d.motivo), 15)], 4)
	if d.descartado:
		c.add_child(Ui.paragrafo("Ficou de fora: " + str(d.descartado), 14, Ui.SUAVE))
	if d.get("trocada_por") != null:
		for n: Dictionary in _todas:
			if n.id == d.trocada_por:
				c.add_child(Ui.paragrafo("Trocada por: " + str(n.decisao), 14, Ui.TOMATE, 600))
	var botoes := Ui.linha([Ui.esticar(Ui.paragrafo("%s%s, %s" % [str(d.assunto) + ". " if d.assunto else "", quem, Ui.quando(d.criada_em)], 13, Ui.SUAVE))], 2)
	if d.valendo:
		botoes.add_child(Ui.botao("Trocar", _abrir.bind({}, d.id), "Leve", "Decidir outra coisa no lugar. Esta fica nas antigas"))
		botoes.add_child(Ui.botao("Corrigir", _abrir.bind(d, 0), "Leve"))
		botoes.add_child(Ui.botao("Não vale mais", _mandar.bind("PATCH", d.id, {"valendo": false}), "Leve"))
	else:
		botoes.add_child(Ui.botao("Voltar a valer", _mandar.bind("PATCH", d.id, {"valendo": true}), "Leve"))
	botoes.add_child(Ui.botao("×", _apagar.bind(d), "Leve", "Apagar esta decisão"))
	c.add_child(botoes)
	return quadradinho(c, Color("eeeaf6") if _antigas else Ui.LILAS)


func _mandar(metodo: String, id: int, dados: Variant = null) -> void:
	var r := await pedir(metodo, "/v1/decisoes/%d" % id, dados)
	if r and r.certo():
		_ler()


func _apagar(d: Dictionary) -> void:
	if await Dialogo.confirmar(get_parent(), "Apagar esta decisão?", "\"%s\" some da lista, e não dá para desfazer. Para só deixar de valer, use Não vale mais." % Estado.curto(d.decisao, 90), "Apagar"):
		_mandar("DELETE", d.id)


## Vazia, uma nova. `troca` é a que ela substitui.
func _abrir(d: Dictionary, troca: int) -> void:
	var t := Dialogo.new("Trocar a decisão" if troca else "Corrigir a decisão" if d else "Nova decisão", 560)
	var campos := {}
	for c: Array in [["decisao", "O que ficou decidido?", "Ex.: O site vai ser azul", 2], ["motivo", "Por quê?", "Ex.: É a cor da marca e combina com o uniforme", 3],
			["descartado", "O que ficou de fora? (se quiser)", "Ex.: Verde, porque parecia site de banco", 2], ["assunto", "Assunto (se quiser)", "Ex.: Cores", 1]]:
		campos[c[0]] = Ui.campo(str(d.get(c[0], "")), c[2], c[3])
		t.corpo.add_child(Ui.com_nome(c[1], campos[c[0]]))
	var guardar := Ui.botao("Guardar", func() -> void:
		var dados := {}
		for k: String in campos:
			dados[k] = str(campos[k].get("text")).strip_edges()
		if troca:
			dados.no_lugar_de = troca
		var r := await e.programa.pedir("PATCH", "/v1/decisoes/%d" % d.id, dados) if d else await e.programa.pedir("POST", "/v1/projetos/%d/decisoes" % _sala, dados)
		if not is_instance_valid(t):
			return
		t.falhar(r.erro)
		if r.certo():
			t.fechar()
			_ler())
	t.pe.add_child(Ui.botao("Cancelar", t.fechar, "Leve"))
	t.pe.add_child(guardar)
	get_parent().add_child(t)
	campos.decisao.grab_focus()
