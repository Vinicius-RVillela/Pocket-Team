class_name PeDaFala
extends VBoxContainer
## Embaixo de cada resposta: a nota dela, o porquê e passar adiante.

var e: Estado
var _id: int
var _estrelas := Estrelas.new(0, 18)
var _porque: Button
var _ouvir: Button
var _traducao := VBoxContainer.new()
static var _estilos := {}
var _aviso := Ui.paragrafo("", 13, Ui.SUAVE, 600)


func _init(estado: Estado, mensagem: int, passar: Callable) -> void:
	e = estado
	_id = mensagem
	add_theme_constant_override("separation", 1)
	_estrelas.escolheu.connect(func(n: int) -> void:
		await e.dar_estrelas(_id, n, _texto() if n else "")
		if n:
			_porque.tooltip_text = "Anotado. O agente leva esta nota em conta nos próximos pedidos"
			get_tree().call_group("principal", "dizer", "Anotado: o agente leva esta nota em conta nos próximos pedidos."))
	_porque = _leve(Ui.botao("Dizer por quê", _perguntar, "Leve", "O agente lê isto nos próximos pedidos"))
	var l := Ui.linha([_estrelas, _porque], 2)
	if passar.is_valid():
		var b := _leve(Ui.botao("Passar adiante ›", passar, "Leve", "Outro agente continua a partir desta resposta"))
		l.add_child(b)
	for lingua: String in ["en", "pt"]:
		var t := _leve(Ui.botao(lingua.to_upper(), func() -> void: pass, "Leve", "Traduzir esta resposta para %s (gasta 1 pedido)" % Estado.LINGUAS[lingua]))
		t.pressed.connect(_traduzir.bind(lingua, t))
		l.add_child(t)
	_ouvir = _leve(Ui.botao("Ouvir", _ler, "Leve", "Ler esta resposta em voz alta"))
	l.add_child(_ouvir)
	add_child(l)
	_traducao.visible = false
	add_child(_traducao)
	add_child(_aviso)
	mostrar()


static func _leve(b: Button) -> Button:
	b.add_theme_font_size_override("font_size", 12)
	# Os mesmos para todas as falas: criar um para cada pesa numa conversa longa.
	if _estilos.is_empty():
		for s in ["normal", "hover", "pressed"]:
			_estilos[s] = Ui.caixa(Color(Ui.TINTA, 0.0 if s == "normal" else 0.08), 6, Vector2(6, 2))
	for s: String in _estilos:
		b.add_theme_stylebox_override(s, _estilos[s])
	b.add_theme_color_override("font_color", Ui.SUAVE)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


func _ler() -> void:
	if not Vozes.tem():
		_aviso.visible = true
		_aviso.text = "Falta instalar as vozes: rode vozes.sh na pasta do programa (baixa uns 250 MB, uma vez)."
		return
	var v: Vozes = get_tree().get_first_node_in_group("vozes")
	if not v.mudou.is_connected(_falando):
		v.mudou.connect(_falando)
	for m: Dictionary in e.mensagens:
		if m.id == _id:
			v.ler(_id, str(m.texto), maxi(e.agentes.find(e.aberto), 0))


func _falando(id: int) -> void:
	_ouvir.text = "Parar de ouvir" if id == _id else "Ouvir"


func _traduzir(lingua: String, botao: Button) -> void:
	var original := ""
	for m: Dictionary in e.mensagens:
		if m.id == _id:
			original = str(m.texto)
	if original.is_empty():
		return
	botao.disabled = true
	botao.text = "…"
	var t := await e.traduzir(original, lingua, e.aberto)
	botao.disabled = false
	botao.text = lingua.to_upper()
	if t:
		_traducao.visible = true
		Ui.limpar(_traducao)
		var texto := Ui.texto_livre(t, 14, Ui.TINTA)
		texto.custom_minimum_size.x = 260
		_traducao.add_child(texto)


func _texto() -> String:
	var n := e.nota_da_resposta(_id)
	return str(n[1]) if n else ""


func _perguntar() -> void:
	var t := await Dialogo.perguntar(get_tree().get_first_node_in_group("principal").tela, "Por que essa nota?", "Ex.: Gostei do tom direto, mas ficou longo.", 3, _texto(), "Guardar")
	if t:
		await e.dar_estrelas(_id, _estrelas.nota, t)


func mostrar() -> void:
	var n := e.nota_da_resposta(_id)
	if _estrelas.nota != (int(n[0]) if n else 0):
		_estrelas.mostrar(int(n[0]) if n else 0)
	_porque.visible = not n.is_empty()
	_porque.text = "Mudar o porquê" if _texto() else "Dizer por quê"
	var p := e.passagem_da_resposta(_id)
	var t := ""
	match p.get("estado"):
		"resumindo": t = "Escrevendo o resumo para %s…" % p.para_nome
		"passada": t = "Passado para %s%s" % [p.para_nome, " com resumo." if p.resumo else ". " + str(p.motivo)]
		"parada": t = "A passagem para %s foi parada." % p.para_nome
		"falhou": t = "Não chegou a %s: %s" % [p.para_nome, p.motivo]
	_aviso.visible = not t.is_empty()
	if _aviso.text != t:
		_aviso.text = t
