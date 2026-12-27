class_name TelaRodar
extends TelaDaSala
## Liga o projeto da sala para a pessoa ver funcionando, e desliga.

var _comando: LineEdit
var _ideias := Ui.fluxo([])
var _estado := Ui.paragrafo("", 15, Ui.TINTA, 700)
var _saida := RichTextLabel.new()
var _acao: Button
var _ver: Button
var _dados := {}
var _lendo := false
var _de_novo := false


func _init(estado: Estado) -> void:
	super(estado, "Rodar o projeto", 740)
	pe.add_child(Ui.botao("Fechar", fechar, "Leve", "O projeto continua ligado"))
	if sem_pasta():
		return
	_comando = Ui.campo("", "Ex.: npm run dev")
	_comando.add_theme_font_override("font", Ui.letra(0))
	_comando.add_theme_color_override("font_uneditable_color", Ui.TINTA)
	_comando.text_submitted.connect(func(_t: String) -> void: _apertar())
	corpo.add_child(Ui.com_nome("Comando que abre o projeto", _comando))
	corpo.add_child(_ideias)
	corpo.add_child(Ui.paragrafo("Só você escolhe o comando. Ele roda na pasta da sala, com as suas permissões, até você parar ou fechar o programa.", 13, Ui.SUAVE))
	corpo.add_child(_estado)
	_saida.bbcode_enabled = false
	_saida.fit_content = true
	_saida.selection_enabled = true
	_saida.add_theme_font_override("normal_font", Ui.letra(0))
	_saida.add_theme_font_size_override("normal_font_size", 13)
	_saida.add_theme_color_override("default_color", Ui.TINTA)
	var r := Rolagem.new(_saida, 240)
	_saida.minimum_size_changed.connect(func() -> void: r.set_deferred("scroll_vertical", 1000000))
	corpo.add_child(quadradinho(r))
	_ver = Ui.botao("Abrir no navegador", func() -> void: pedir("POST", "rodar/abrir"), "")
	_acao = Ui.botao("Rodar", _apertar, "Verde")
	pe.add_child(_ver)
	pe.add_child(_acao)
	e.programa.evento.connect(func(x: Dictionary) -> void:
		if x.tipo == "rodar" and x.get("projeto_id") == _sala:
			_carregar())
	_mostrar()
	_carregar()


func _carregar() -> void:
	# Um projeto que escreve muito manda muitos avisos: um pedido por vez, com respiro.
	if _lendo:
		_de_novo = true
		return
	_lendo = true
	var r := await e.programa.pedir("GET", "/v1/projetos/%d/rodar" % _sala, null, 20)
	if not is_inside_tree():
		return
	if r.certo():
		var primeira := _dados.is_empty()
		_dados = r.dados
		if primeira:
			_comando.text = _dados.comando if _dados.comando else (_dados.sugestoes[0] if _dados.sugestoes else "")
			for s: String in _dados.sugestoes:
				_ideias.add_child(Ui.botao(s, func() -> void: _comando.text = s, "Leve", "Usar este comando"))
	else:
		falhar(r.erro)
	_mostrar()
	await get_tree().create_timer(0.3).timeout
	_lendo = false
	if _de_novo and is_inside_tree():
		_de_novo = false
		_carregar()


func _mostrar() -> void:
	var ligado: bool = _dados.get("estado") == "rodando"
	var url: Variant = _dados.get("url")
	match _dados.get("estado", ""):
		"rodando": _estado.text = "Ligado em " + str(url) if url else "Ligado. Esperando o endereço aparecer…"
		"caiu": _estado.text = "Parou sozinho" + (", com o erro %d" % _dados.codigo if _dados.get("codigo") else "") + ". Veja abaixo o que ele escreveu."
		_: _estado.text = "Desligado."
	_comando.editable = not ligado
	_ideias.visible = not ligado and _dados.get("sugestoes", []).size() > 1
	_ver.visible = ligado and url != null
	_acao.text = "Parar" if ligado else "Rodar"
	_acao.disabled = _dados.is_empty()
	var texto := str(_dados.get("saida", "")).strip_edges()
	_saida.text = texto if texto else "O que o projeto escrever aparece aqui."


func _apertar() -> void:
	if _acao.disabled:
		return
	_acao.disabled = true
	if _dados.estado == "rodando":
		await pedir("POST", "rodar/parar")
	else:
		var c := _comando.text.strip_edges()
		if not c:
			falhar("Escreva o comando que abre o projeto.")
			_acao.disabled = false
			return
		var r := await pedir("PATCH", "/v1/projetos/%d" % _sala, {"rodar_comando": c})
		if r and r.certo():
			await pedir("POST", "rodar")
	if is_inside_tree():
		_carregar()
