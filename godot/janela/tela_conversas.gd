class_name TelaConversas
extends Dialogo
## Conversas antigas do Claude Code: escolher uma e continuar com um agente desta sala.

const _POR_VEZ := 30
var e: Estado
var _quem: Agente
var _campo: LineEdit
var _lista := Ui.coluna([], 6)
var _vez := 0
var _espera := Timer.new()


## `quem` já vem escolhido quando a tela foi aberta pela conversa dele.
func _init(estado: Estado, quem: Agente = null) -> void:
	super("Trazer uma conversa do Claude Code", 740)
	e = estado
	_quem = quem
	_campo = Ui.campo("", "Procure pelo assunto ou pela pasta")
	corpo.add_child(Ui.paragrafo("São as conversas que você já teve no Claude Code neste computador. A original não muda: um agente continua numa cópia.", 14, Ui.SUAVE))
	corpo.add_child(_campo)
	corpo.add_child(_lista)
	pe.add_child(Ui.botao("Fechar", fechar))
	_espera.one_shot = true
	_espera.wait_time = 0.25
	add_child(_espera)
	_espera.timeout.connect(_carregar)
	_campo.text_changed.connect(func(_t: String) -> void: _espera.start())
	ready.connect(func() -> void: _campo.grab_focus())
	_lista.add_child(Ui.paragrafo("Procurando…", 15, Ui.SUAVE))
	ready.connect(_carregar)


func _carregar() -> void:
	_vez += 1
	var vez := _vez
	var busca := _campo.text.strip_edges()
	var r := await e.programa.pedir("GET", "/v1/claude/sessoes" + ("?busca=" + busca.uri_encode() if busca else ""))
	if vez != _vez or not is_inside_tree():
		return
	falhar(r.erro)
	if not r.certo():
		return
	Ui.limpar(_lista)
	var todas: Array = r.dados
	if todas.is_empty():
		_lista.add_child(Ui.paragrafo("Nenhuma conversa com essas palavras." if busca else "Nenhuma conversa do Claude Code neste computador."))
	for c: Dictionary in todas.slice(0, _POR_VEZ):
		var pasta := str(c.pasta) if c.get("pasta") else "pasta desconhecida"
		var casa := OS.get_environment("HOME")
		if casa and pasta.begins_with(casa):
			pasta = "~" + pasta.trim_prefix(casa)
		var titulo := _uma_linha(Estado.curto(c.titulo, 110), 15, Ui.TINTA, 700)
		var onde := _uma_linha("%s, %s, em %s" % [Ui.quando(Time.get_datetime_string_from_unix_time(int(c.modificada_em_ms / 1000.0))), String.humanize_size(int(c.tamanho_bytes)), pasta], 13, Ui.SUAVE)
		onde.tooltip_text = pasta
		onde.mouse_filter = Control.MOUSE_FILTER_STOP
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Ui.caixa(Ui.LILAS, 12, Vector2(13, 7)))
		p.add_child(Ui.linha([Ui.esticar(Ui.coluna([titulo, onde], 0)), Ui.botao("Continuar", _escolher.bind(c), "Leve", "Continuar: " + Estado.curto(c.titulo, 60))]))
		_lista.add_child(p)
	if todas.size() > _POR_VEZ:
		_lista.add_child(Ui.paragrafo("Mais %d conversas. Use a busca para achar as mais antigas." % (todas.size() - _POR_VEZ), 13, Ui.SUAVE))


static func _uma_linha(texto: String, tamanho: int, cor: Color, peso := 400) -> Label:
	var l := Ui.paragrafo(texto, tamanho, cor, peso)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l


## Com quem e quanto da conversa vem junto.
func _escolher(c: Dictionary) -> void:
	var d := Dialogo.new("Continuar com quem?", 560)
	var quem: Array[Agente] = [_quem]
	var completa := [false]
	var trazer := Ui.botao("Trazer", func() -> void: pass)
	var aviso := Ui.paragrafo("", 13, Ui.SUAVE)
	var modos := Ui.fluxo([])
	var tudo := TelaUso._opcao(modos, "Tudo, com arquivos lidos", false, "m", func() -> void: pass)
	var texto := TelaUso._opcao(modos, "Só o texto", true, "m", func() -> void: pass)
	var ajustar := func() -> void:
		trazer.disabled = quem[0] == null
		var de_fora := quem[0] != null and not Estado.do_claude(quem[0].modelo)
		tudo.disabled = not c.completa or de_fora
		if tudo.disabled and completa[0]:
			completa[0] = false
			texto.set_pressed_no_signal(true)
			tudo.set_pressed_no_signal(false)
		var t := "O agente recebe o que vocês dois escreveram. Gasta pouco."
		if completa[0]:
			t = "O agente lembra de tudo, até dos arquivos que leu, e trabalha na pasta original. O primeiro pedido gasta bem mais do limite."
		elif not c.completa:
			t += " Para trazer tudo, a pasta original precisa existir ainda."
		elif de_fora:
			t += " Trazer tudo só funciona com um agente do Claude."
		if e.projeto.get("privado") != true:
			t += "\nEsta sala é aberta: a conversa pode ir para um agente gratuito ou de outra IA. Se tiver algo pessoal, use uma sala privada."
		if quem[0] and not e._sessao_de(quem[0], false).is_empty():
			t += "\nA conversa atual com %s sai da tela, e continua guardada para a busca geral." % quem[0].nome
		aviso.text = t
	texto.pressed.connect(func() -> void:
		completa[0] = false
		ajustar.call())
	tudo.pressed.connect(func() -> void:
		completa[0] = true
		ajustar.call())
	modos.add_child(texto)
	modos.add_child(tudo)
	var chips := Ui.fluxo([])
	for a in e.agentes:
		chips.add_child(TelaUso._opcao(chips, a.nome, a == _quem, "q", func() -> void:
			quem[0] = a
			ajustar.call()))
	d.corpo.add_child(Ui.paragrafo(Estado.curto(c.titulo, 160), 15, Ui.TINTA, 650))
	d.corpo.add_child(chips)
	d.corpo.add_child(Ui.com_nome("O que vem junto", modos))
	d.corpo.add_child(aviso)
	trazer.pressed.connect(func() -> void:
		trazer.disabled = true
		if await e.trazer_conversa(c.id, quem[0], completa[0]):
			d.fechar()
			fechar()
			return
		trazer.disabled = false
		d.falhar(e.aviso)
		e.aviso = "")
	ajustar.call()
	d.pe.add_child(Ui.botao("Cancelar", d.fechar, "Leve"))
	d.pe.add_child(trazer)
	get_parent().add_child(d)
