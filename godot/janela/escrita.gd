class_name Escrita
extends HBoxContainer
## Campo de texto: Enter envia, Shift+Enter pula linha. Segurar o microfone dita.

## O texto mudou, por qualquer caminho.
signal mexeu(texto: String)

var campo := TextEdit.new()
var _botao: Button
var _enviar: Callable
var _enviando := false
var _ativo := true
## Até quantas linhas o campo cresce; depois, rola.
var linhas := 5:
	set(v):
		if v != linhas:
			linhas = v
			_altura()
var _dica := ""
var _verbo := "Enviar"
var _microfone: Button
var _tradutor: Button
var _traduzindo := false
var _e: Estado
## Número da gravação em andamento ou virando texto.
var _gravacao := 0
var _segurando := false
var _ouvindo := false


## `enviar` recebe o texto e devolve se deu certo.
func _init(dica: String, enviar: Callable) -> void:
	_enviar = enviar
	_dica = dica
	campo.placeholder_text = dica
	campo.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	campo.scroll_fit_content_height = true
	campo.custom_minimum_size.y = 42
	campo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	campo.gui_input.connect(_tecla)
	campo.text_changed.connect(_altura)
	_botao = Ui.botao("Enviar", mandar)
	_botao.size_flags_vertical = Control.SIZE_SHRINK_END
	add_child(campo)
	add_child(_botao)


## Põe o botão de falar. O texto entra no campo, e quem envia é a pessoa.
func com_voz(e: Estado) -> Escrita:
	_e = e
	_microfone = Ui.botao("", func() -> void: pass, "Leve", "Segure para falar")
	_microfone.icon = Ui.microfone(Ui.TINTA)
	_microfone.size_flags_vertical = Control.SIZE_SHRINK_END
	_microfone.focus_mode = Control.FOCUS_NONE
	_microfone.button_down.connect(_apertou)
	_microfone.button_up.connect(_soltou)
	add_child(_microfone)
	move_child(_microfone, 1)
	e.ouviu.connect(_ouviu)
	e.programa.caiu.connect(_calar)
	_por_tradutor()
	return self


## Traduz o que está escrito. Quem confere e envia é a pessoa.
func _por_tradutor() -> void:
	_tradutor = Ui.botao("EN/PT", func() -> void: pass, "Leve", "Traduzir o que está escrito (gasta 1 pedido)")
	_tradutor.size_flags_vertical = Control.SIZE_SHRINK_END
	_tradutor.focus_mode = Control.FOCUS_NONE
	_tradutor.add_theme_font_size_override("font_size", 12)
	var menu := PopupMenu.new()
	menu.add_item("Traduzir para inglês", 0)
	menu.add_item("Traduzir para português", 1)
	menu.id_pressed.connect(func(i: int) -> void: _traduzir("en" if i == 0 else "pt"))
	_tradutor.add_child(menu)
	_tradutor.pressed.connect(func() -> void:
		menu.position = Vector2i(_tradutor.get_screen_position()) - Vector2i(0, menu.get_contents_minimum_size().y as int)
		menu.popup())
	add_child(_tradutor)
	move_child(_tradutor, 2)
	# Só ocupa lugar quando há o que traduzir.
	_tradutor.visible = false
	mexeu.connect(func(t: String) -> void: _tradutor.visible = not t.strip_edges().is_empty())


func _traduzir(lingua: String) -> void:
	var antes := campo.text
	if antes.strip_edges().is_empty() or _traduzindo:
		return
	_traduzindo = true
	_tradutor.disabled = true
	_tradutor.text = "…"
	var t := await _e.traduzir(antes, lingua, _e.aberto)
	if not is_inside_tree():
		return
	_traduzindo = false
	_tradutor.disabled = false
	_tradutor.text = "EN/PT"
	# Se a pessoa mexeu enquanto isso, o texto dela fica.
	if t and campo.text == antes:
		campo.text = t
		_altura()


func _apertou() -> void:
	if _ouvindo or _gravacao:
		return
	_segurando = true
	if not await _e.tem_voz():
		_segurando = false
		get_tree().call_group("principal", "abrir", Cartoes.preparar_voz(_e))
		return
	_ouvindo = true
	_mostrar_voz()
	_gravacao = await _e.comecar_voz()
	if not _gravacao:
		_calar()
	elif not _ouvindo:
		# Desistiram enquanto o microfone ligava.
		var id := _gravacao
		_gravacao = 0
		_e.terminar_voz(id, true)
	elif not _segurando:
		_soltou()


func _soltou() -> void:
	_segurando = false
	if _ouvindo and _gravacao:
		_ouvindo = false
		_mostrar_voz()
		_e.terminar_voz(_gravacao)


## Esquece a fala em andamento.
func desistir_da_voz() -> void:
	if _gravacao:
		_e.terminar_voz(_gravacao, true)
	_calar()


func _calar() -> void:
	_gravacao = 0
	_ouvindo = false
	_mostrar_voz()


func _ouviu(id: int, texto: String, erro: String) -> void:
	if id != _gravacao:
		return
	_calar()
	if erro:
		_e.aviso = erro
		_e.avisar()
	if texto:
		campo.text = (campo.text.strip_edges(false) + " " + texto).strip_edges(true, false)
		_altura()
		campo.grab_focus()
		campo.set_caret_line(campo.get_line_count() - 1)
		campo.set_caret_column(campo.get_line(campo.get_line_count() - 1).length())


func _mostrar_voz() -> void:
	if is_inside_tree():
		get_tree().call_group("sons", "calar", _ouvindo)
		if _ouvindo:
			get_tree().call_group("vozes", "calar")
	_microfone.icon = Ui.microfone(Ui.TOMATE if _ouvindo else Ui.TINTA)
	_microfone.modulate.a = 0.4 if _gravacao and not _ouvindo else 1.0
	campo.placeholder_text = "Ouvindo… Solte quando terminar." if _ouvindo else ("Escrevendo o que você disse…" if _gravacao else _dica)


func _notification(o_que: int) -> void:
	# Sem a janela na frente, o botão pode nunca avisar que foi solto.
	if o_que == NOTIFICATION_APPLICATION_FOCUS_OUT and _segurando:
		_soltou()


## Cresce até cinco linhas e depois rola.
func _altura() -> void:
	var muitas := campo.get_total_visible_line_count() > linhas
	var altura := (128 if linhas > 1 else 62) if muitas else 42
	if campo.scroll_fit_content_height == muitas or campo.custom_minimum_size.y != altura:
		campo.scroll_fit_content_height = not muitas
		campo.custom_minimum_size.y = altura
	mexeu.emit(campo.text)


func mudar(dica: String, enviar: Callable, ativo := true, verbo := "Enviar") -> void:
	_enviar = enviar
	_verbo = verbo
	if not _enviando:
		_botao.text = verbo
	_ativo = ativo
	_dica = dica
	if _microfone:
		if not ativo and _segurando:
			# Desligado no meio, o botão não avisa que foi solto.
			_soltou()
		_microfone.disabled = not ativo
	if not _ouvindo and not _gravacao:
		campo.placeholder_text = dica
	campo.editable = ativo
	_botao.disabled = _enviando or not ativo


func _tecla(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.keycode in [KEY_ENTER, KEY_KP_ENTER] and not e.shift_pressed:
		campo.accept_event()
		if not e.echo:
			mandar()


func mandar() -> void:
	var t := campo.text.strip_edges()
	if t.is_empty() or _enviando or not _ativo:
		return
	_enviando = true
	_botao.disabled = true
	_botao.text = "Enviando"
	# Limpar o campo pode trocar para quem ele envia.
	var enviar := _enviar
	# Limpa já: o que for digitado durante o envio não pode se perder.
	campo.text = ""
	_altura()
	var certo: bool = await enviar.call(t)
	if not is_inside_tree():
		return
	if not certo:
		campo.text = t if campo.text.is_empty() else t + "\n" + campo.text
		_altura()
	_enviando = false
	_botao.text = _verbo
	_botao.disabled = not _ativo
	campo.grab_focus()
