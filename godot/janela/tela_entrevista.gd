class_name TelaEntrevista
extends TelaDaSala
## O que o coordenador quer saber antes de dividir o trabalho: até três perguntas, numa tela só.

var _missao: int
var _respostas: Array[Dictionary] = []
var _botoes: Array[Button] = []


func _init(estado: Estado) -> void:
	super(estado, "Antes de começar", 620)
	_missao = e.missao.id
	corpo.add_child(Ui.paragrafo("Responda o que quiser. O que ficar em branco, o coordenador decide.", 14, Ui.SUAVE))
	corpo.add_child(Ui.texto_livre(str(e.missao.pedido), 14, Ui.SUAVE))
	for p: Dictionary in e.missao.get("perguntas", []):
		corpo.add_child(_pergunta(p))
	_botoes = [Ui.botao("Pular as perguntas", _mandar.bind(true), "Leve", "O coordenador decide tudo e a equipe começa"),
		Ui.botao("Começar a missão", _mandar.bind(false), "Verde", "Enviar as respostas; a equipe começa em seguida")]
	pe.add_child(_botoes[0])
	pe.add_child(_botoes[1])
	e.mudou.connect(_atualizar)


func _pergunta(p: Dictionary) -> Control:
	var r := {"opcao": "", "campo": Ui.campo("", "Ou escreva do seu jeito")}
	_respostas.append(r)
	var c := Ui.coluna([Ui.paragrafo(str(p.pergunta), 16, Ui.TINTA, 750)], 7)
	var opcoes: Array = p.opcoes if p.get("opcoes") is Array else []
	if opcoes.is_empty():
		(r.campo as LineEdit).placeholder_text = "Sua resposta"
	else:
		var f := Ui.fluxo([])
		for o: Variant in opcoes:
			var b := Ui.botao(str(o), func() -> void: pass, "Chip")
			b.toggle_mode = true
			b.pressed.connect(func() -> void:
				# Clicar de novo desmarca.
				r.opcao = str(o) if b.button_pressed else ""
				for x: Button in f.get_children():
					x.set_pressed_no_signal(x == b and b.button_pressed))
			f.add_child(b)
		c.add_child(f)
	(r.campo as LineEdit).add_theme_stylebox_override("normal", Ui.caixa(Ui.PAPEL, 12, Vector2(13, 10)))
	c.add_child(r.campo)
	return quadradinho(c)


func _atualizar() -> void:
	if (e.missao.get("id") != _missao or not e.entrevista_esperando()) and is_inside_tree():
		fechar()


func _mandar(pular: bool) -> void:
	for b in _botoes:
		b.disabled = true
	var l := []
	if not pular:
		for r in _respostas:
			var escrito: String = r.campo.text.strip_edges()
			l.append(r.opcao if escrito.is_empty() else escrito if r.opcao.is_empty() else "%s. %s" % [r.opcao, escrito])
	var r := await pedir("POST", "/v1/missoes/%d/entrevista" % _missao, {"respostas": l})
	if not r:
		return
	if r.certo():
		fechar()
		return
	for b in _botoes:
		b.disabled = false
