class_name Comandas
extends ScrollContainer
## Pedidos de permissão, pendurados como as comandas de uma cozinha.

var e: Estado
var _linha := HBoxContainer.new()
var _cartoes := {}
var _altura := 150.0


func _init(estado: Estado) -> void:
	e = estado
	Ui.atravessa(self)
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_linha.add_theme_constant_override("separation", 12)
	Ui.atravessa(_linha)
	add_child(_linha)


func atualizar() -> void:
	var vivos := {}
	for p: Dictionary in e.aprovacoes:
		vivos["a%d" % p.id] = _comanda.bind(p)
	for p: Dictionary in e.perguntas:
		vivos["p%d" % p.id] = _pergunta.bind(p)
	for id: String in vivos:
		if not _cartoes.has(id):
			_cartoes[id] = vivos[id].call()
			_linha.add_child(_cartoes[id])
	for id: String in _cartoes.keys():
		if not vivos.has(id):
			_cartoes[id].queue_free()
			_cartoes.erase(id)
	visible = not vivos.is_empty()


## Em janela baixa, o texto rola num espaço menor e os botões continuam à vista.
func caber(altura: float) -> void:
	if altura == _altura:
		return
	_altura = altura
	for r: Rolagem in _linha.find_children("*", "Rolagem", true, false):
		r.limitar(altura)


## Pergunta em português e o conteúdo exato do que será feito.
static func pergunta(p: Dictionary) -> Array:
	var m: Dictionary = p.detalhe if p.get("detalhe") is Dictionary else {}
	var t := func(c: String) -> String: return str(m[c]) if m.get(c) != null else ""
	match str(p.ferramenta):
		"Bash": return ["Quer rodar este comando", t.call("command")]
		"Write": return ["Quer criar ou trocar este arquivo", t.call("file_path") + "\n\n" + t.call("content")]
		"Edit": return ["Quer editar este arquivo", "%s\n\nTirar:\n%s\n\nPôr:\n%s" % [t.call("file_path"), t.call("old_string"), t.call("new_string")]]
		"Read": return ["Quer ler fora das pastas liberadas", t.call("file_path")]
		"WebSearch": return ["Quer pesquisar na internet", t.call("query")]
		"WebFetch": return ["Quer ler este site", t.call("url")]
		"Firefox: abrir site": return ["Quer abrir este site no Firefox", t.call("url")]
		"Firefox: clicar": return ["Quer clicar em “%s”" % t.call("elemento"), t.call("url")]
		"Firefox: digitar": return ["Quer escrever em “%s”%s" % [t.call("elemento"), " e apertar Enter" if m.get("enter") == true else ""], t.call("texto") + "\n\n" + t.call("url")]
	return ["Quer usar " + str(p.ferramenta), JSON.stringify(p.get("detalhe"), "  ")]


static func _sempre(ferramenta: String) -> String:
	match ferramenta:
		"Bash": return "Sempre este comando"
		"Write", "Edit", "NotebookEdit": return "Sempre editar nestas pastas"
		"WebSearch": return "Sempre pesquisar"
		"Firefox: clicar", "Firefox: digitar": return "Sempre mexer neste site"
	return "Sempre este site"


func _comanda(p: Dictionary) -> Control:
	var q := pergunta(p)
	var detalhe := Ui.texto_livre(str(q[1]).strip_edges(), 13)
	detalhe.add_theme_font_override("normal_font", Ui.letra(0))
	detalhe.mouse_filter = Control.MOUSE_FILTER_PASS
	var fundo := PanelContainer.new()
	fundo.add_theme_stylebox_override("panel", Ui.caixa(Ui.LILAS, 8, Vector2(10, 9)))
	fundo.add_child(Rolagem.new(detalhe, _altura))
	var botoes: Array[Button] = []
	var responder := func(permitir: bool, lembrar: bool) -> void:
		for b in botoes:
			b.disabled = true
		if not await e.responder(p, permitir, lembrar):
			for b in botoes:
				if is_instance_valid(b):
					b.disabled = false
	botoes.append(Ui.esticar(Ui.botao("Permitir", responder.bind(true, false), "Verde")))
	botoes.append(Ui.esticar(Ui.botao("Negar", responder.bind(false, false), "Tomate")))
	var c := Ui.coluna([Ui.paragrafo(str(p.agente) if p.get("agente") else "Um agente", 17, Ui.TINTA, 800), Ui.paragrafo(q[0], 15, Ui.TINTA, 600),
		fundo, Ui.linha([botoes[0], botoes[1]])], 8)
	# O que o comando faz, em português: o original continua logo acima.
	var faz: Array = p.get("explicacao", [])
	if not faz.is_empty():
		var linhas := faz.slice(0, 4).map(func(f: String) -> String: return "• " + Estado.curto(f, 160))
		if faz.size() > 4:
			linhas.append("• e mais %d partes: leia o comando todo." % (faz.size() - 4))
		var texto := "O que ele faz:\n" + "\n".join(linhas)
		if get_viewport().get_visible_rect().size.y >= 760:
			var t := Ui.paragrafo(texto, 13, Ui.SUAVE)
			c.add_child(t)
			c.move_child(t, 3)
		else:
			# Em janela baixa, a explicação abre ao passar o mouse ou clicar, sem crescer o cartão.
			var nome: Control = c.get_child(0)
			c.remove_child(nome)
			var b := PeDaFala._leve(Ui.botao("O que faz?", func() -> void: pass, "Leve", "\n".join(linhas)))
			b.pressed.connect(func() -> void: Dialogo.confirmar(get_tree().get_first_node_in_group("principal").tela, "O que o comando faz", texto, "Entendi"))
			var l := Ui.linha([Ui.esticar(nome), b])
			c.add_child(l)
			c.move_child(l, 0)
	if p.get("perigo"):
		var alerta := PanelContainer.new()
		alerta.add_theme_stylebox_override("panel", Ui.caixa(Color("fde3dc"), 8, Vector2(10, 7), 2, Ui.TOMATE))
		alerta.add_child(Ui.paragrafo("Cuidado: " + str(p.perigo), 14, Color("a32c10"), 700))
		c.add_child(alerta)
		c.move_child(alerta, 2)
	if p.get("pode_lembrar") == true:
		botoes.append(Ui.botao(_sempre(str(p.ferramenta)), responder.bind(true, true), "Leve"))
		c.add_child(botoes[2])
	return _pendurar(c)


## A dúvida de um agente: um clique numa opção ou uma resposta escrita.
func _pergunta(p: Dictionary) -> Control:
	var c := Ui.coluna([Ui.paragrafo((str(p.agente) if p.get("agente") else "Um agente") + " pergunta", 17, Ui.TINTA, 800),
		Rolagem.new(Ui.texto_livre(str(p.texto), 15, Ui.TINTA, 600), _altura)], 8)
	var opcoes := Ui.coluna([], 5)
	for o: Variant in p.opcoes:
		var b := Ui.botao(str(o), func() -> void:
			for x: Button in opcoes.get_children():
				x.disabled = true
			if not await e.responder_pergunta(p, str(o)):
				for x: Node in opcoes.get_children():
					x.disabled = false, "Verde")
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.tooltip_text = str(o)
		opcoes.add_child(b)
	c.add_child(opcoes)
	c.add_child(Escrita.new("Outra resposta" if p.opcoes else "Sua resposta", func(t: String) -> bool: return await e.responder_pergunta(p, t)))
	return _pendurar(c)


## O cartão com o prendedor em cima.
static func _pendurar(c: Control) -> Control:
	var cartao := Ui.cartao(c)
	cartao.custom_minimum_size.x = 330
	# O prendedor da comanda.
	var prende := Panel.new()
	prende.custom_minimum_size = Vector2(54, 11)
	prende.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var s := Ui.caixa(Ui.TINTA, 0, Vector2.ZERO)
	s.corner_radius_top_left = 8
	s.corner_radius_top_right = 8
	prende.add_theme_stylebox_override("panel", s)
	var tudo := Ui.coluna([prende, cartao, Ui.atravessa(Control.new())], 0)
	tudo.get_child(2).custom_minimum_size.y = 8
	Ui.atravessa(tudo)
	return tudo
