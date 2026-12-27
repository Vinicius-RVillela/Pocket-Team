class_name TelaCopiado
extends TelaDaSala
## Traduz, resume ou responde o texto copiado. Só olha a área de transferência quando a pessoa pede.

const ACOES := [["traduzir", "Traduzir", "Para qual língua? Vazio: português"], ["resumir", "Resumir", ""], ["responder", "Responder", "O que a resposta precisa dizer? Ex.: aceito, mas só na sexta"],
	["corrigir", "Corrigir", ""], ["explicar", "Explicar", ""]]
const _FEITO := {"traduzir": "Tradução", "resumir": "Resumo", "responder": "Resposta", "corrigir": "Correção", "explicar": "Explicação"}
const LETRAS := 40000
static var _acao := 0
var _texto: TextEdit
var _extra: LineEdit
var _quem := OptionButton.new()
var _custo := Ui.paragrafo("", 13, Ui.SUAVE)
var _mandar: Button
var _feitos := Ui.coluna([], 10)
var _antes := 0
var _vivo := false


func _init(estado: Estado) -> void:
	super(estado, "Texto copiado", 760)
	pe.add_child(Ui.botao("Fechar", fechar, "Leve"))
	if e.agentes.is_empty():
		corpo.add_child(Ui.paragrafo("Esta sala ainda não tem ninguém para ler o texto. Crie um agente e volte aqui."))
		return
	var copiado := DisplayServer.clipboard_get()
	_texto = Ui.campo(copiado.left(LETRAS), "Copie um texto em qualquer programa e clique em Colar", 7)
	_texto.text_changed.connect(_ver)
	corpo.add_child(Ui.linha([Ui.paragrafo("Confira antes de mandar. Senhas e chaves conhecidas vão cobertas." + (" O texto era longo e foi cortado." if copiado.length() > LETRAS else ""), 14, Ui.SUAVE), Ui.botao("Colar", func() -> void:
		_texto.text = DisplayServer.clipboard_get().left(LETRAS)
		_ver(), "Leve", "Pegar de novo o que está copiado")]))
	corpo.add_child(_texto)
	var chips := Ui.fluxo([])
	for i in ACOES.size():
		chips.add_child(Ui.chip(ACOES[i][1], i == _acao, func() -> void:
			_acao = i
			for o: Button in chips.get_children():
				o.set_pressed_no_signal(o.get_index() == i)
			_ver()))
	corpo.add_child(chips)
	_extra = Ui.campo("", "")
	corpo.add_child(_extra)
	for a in e.agentes:
		_quem.add_item("%s (%s)" % [a.nome, Estado.nome_do_modelo(a.modelo)], a.id)
	# Traduzir e resumir são leves: começa pelo modelo que gasta menos.
	for m in ["haiku", "sonnet"]:
		var achou := e.agentes.filter(func(a: Agente) -> bool: return m in a.modelo)
		if achou:
			_quem.select(_quem.get_item_index(achou[0].id))
			break
	_quem.fit_to_longest_item = false
	_quem.custom_minimum_size = Vector2(300, 42)
	_quem.tooltip_text = "Quem faz"
	_quem.item_selected.connect(func(_i: int) -> void: _ver())
	_mandar = Ui.botao("Mandar", _pedir)
	corpo.add_child(Ui.linha([_quem, Ui.esticar(_custo), _mandar]))
	corpo.add_child(_feitos)
	e.programa.evento.connect(_evento)
	_ver()
	_ler()


func _evento(x: Dictionary) -> void:
	if x.tipo == "avulso" and x.get("projeto_id") == _sala:
		_ler()


func _ver() -> void:
	var dica: String = ACOES[_acao][2]
	_extra.visible = not dica.is_empty()
	_extra.placeholder_text = dica
	_mandar.text = ACOES[_acao][1]
	_mandar.disabled = _texto.text.strip_edges().is_empty()
	var a := e._agente(_quem.get_selected_id())
	var fora := a != null and not Estado.do_claude(a.modelo)
	_custo.text = "O texto sai para outra empresa, que pode guardar o que lê." if fora else "Gasta uma mensagem do seu plano."
	_custo.add_theme_color_override("font_color", Ui.TOMATE if fora else Ui.SUAVE)


func _pedir() -> void:
	_mandar.disabled = true
	var r := await pedir("POST", "avulsos", {"agente_id": _quem.get_selected_id(), "acao": ACOES[_acao][0], "texto": _texto.text, "extra": _extra.text.strip_edges() if _extra.visible else ""})
	if not r:
		return
	_mandar.disabled = false
	if r.certo():
		_ler()


func _ler() -> void:
	var r := await e.programa.pedir("GET", "/v1/projetos/%d/avulsos" % _sala)
	if not is_inside_tree() or not r.certo():
		return
	# As skills escritas pelo Claude aparecem na tela delas.
	var l: Array = r.dados.filter(func(x: Dictionary) -> bool: return x.acao != "skill")
	if hash(l) == _antes:
		return
	_antes = hash(l)
	Ui.limpar(_feitos)
	for x: Dictionary in l:
		var titulo := Ui.linha([Ui.paragrafo("%s, por %s" % [_FEITO.get(x.acao, x.acao), x.agente], 15, Ui.TINTA, 750)], 4)
		if x.estado == "pronto":
			var copiar := Ui.botao("Copiar", func() -> void: pass, "", "Copiar o resultado")
			copiar.pressed.connect(func() -> void:
				DisplayServer.clipboard_set(str(x.resultado))
				copiar.text = "Copiado")
			titulo.add_child(copiar)
		titulo.add_child(Ui.botao("×", func() -> void:
			if (await pedir("DELETE", "/v1/avulsos/%d" % x.id)) != null:
				_ler(), "Leve", "Apagar este texto"))
		var fim: Control = Ui.texto_livre(str(x.resultado), 15) if x.resultado else Ui.paragrafo("Fazendo…" if x.estado == "fazendo" else "Não deu certo. Tente de novo.", 14, Ui.SUAVE)
		_feitos.add_child(quadradinho(Ui.coluna([titulo, Ui.paragrafo("“%s”" % Estado.curto(x.origem, 110), 13, Ui.SUAVE), fim], 5)))
