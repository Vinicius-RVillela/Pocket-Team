class_name Painel
extends PanelContainer
## Conversa e atividade de um agente.

signal quer_editar
signal quer_vestir
signal quer_trazer
signal quer_passar(mensagem: int, de: Agente)

const _MAXIMO := 80
var e: Estado
var a: Agente
var _cor: Panel
var _nome := Ui.rotulo("", 18, 800)
var _modelo := Ui.botao("", _trocar_modelo, "Leve", "Trocar o modelo")
var _parar: Button
var _agora := Ui.paragrafo("", 15, Ui.TINTA, 700)
var _feitos := VBoxContainer.new()
var _rola_feitos: Rolagem
var _caixa_agora := PanelContainer.new()
var _abas: Array[Button] = []
var _falas := VBoxContainer.new()
var _rola := ScrollContainer.new()
var _vazio := Ui.paragrafo("", 15, Ui.SUAVE)
var _trazer := Ui.botao("Trazer uma conversa antiga", func() -> void: quer_trazer.emit(), "Leve", "Continuar aqui uma conversa que você teve no Claude Code")
var _parcial: Control
var _texto_parcial: RichTextLabel
var _pe := VBoxContainer.new()
var _escrita: Escrita
## Arquivos soltos na conversa, que vão com a próxima mensagem.
var anexos := PackedStringArray()
## Anexos que já viraram material, para não entrarem duas vezes.
var _postos := {}
var _etiquetas := Ui.fluxo([])
var _lendo := Ui.paragrafo("Lendo o arquivo…", 13, Ui.SUAVE)
var _aviso := Ui.paragrafo("A missão é conduzida pelo coordenador. Para falar com este agente, use a aba Conversa.", 13, Ui.SUAVE)
## Só aparece quando já há notas para aprender.
var _ensinar: PanelContainer
var _ensinar_texto := Ui.paragrafo("", 14, Ui.TINTA, 600)
var _pes_antes := 0
var _mostradas := {}
var _conversa = null
var _feitos_antes := 0
var _menu := PopupMenu.new()


func _init(estado: Estado) -> void:
	e = estado
	add_theme_stylebox_override("panel", Ui.cartao_estilo(Ui.PAPEL, Vector2(14, 12)))
	_cor = Ui.bolinha(Ui.LILAS, 17)
	_nome.clip_text = true
	_nome.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_modelo.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_modelo.clip_text = true
	_modelo.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_modelo.add_theme_font_size_override("font_size", 13)
	for s in ["normal", "hover", "pressed"]:
		_modelo.add_theme_stylebox_override(s, Ui.caixa(Color(Ui.TINTA, 0.0 if s == "normal" else 0.08), 6, Vector2(4, 1)))
	_parar = Ui.botao("Parar", func() -> void: e.parar(a), "Perigo")
	var nome := Ui.esticar(Ui.coluna([_nome, _modelo], 0))
	var topo := Ui.linha([_cor, nome, _parar, Ui.botao("Vestir", func() -> void: quer_vestir.emit(), "Leve", "Trocar de roupa"),
		Ui.botao("Editar", func() -> void: quer_editar.emit(), "Leve", "Editar agente"), Ui.botao("×", func() -> void: e.abrir(null), "Leve", "Fechar")], 2)
	topo.add_theme_constant_override("separation", 4)
	_feitos.add_theme_constant_override("separation", 3)
	_rola_feitos = Rolagem.new(_feitos, 92)
	_caixa_agora.add_child(Ui.coluna([_agora, _rola_feitos], 6))
	for i in 2:
		_abas.append(Ui.esticar(Ui.chip(["Conversa", "Na missão"][i], i == 0, func() -> void: e.abrir(a, i == 1))))
	_rola.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rola.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_falas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_falas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_falas.alignment = BoxContainer.ALIGNMENT_END
	_falas.add_theme_constant_override("separation", 10)
	_rola.add_child(_falas)
	_vazio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vazio.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vazio.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_parcial = _fala("", false, false)
	_texto_parcial = _parcial.find_children("*", "RichTextLabel", true, false)[0]
	_falas.add_child(_parcial)
	_escrita = Escrita.new("", _falar).com_voz(e)
	_pe.add_child(_aviso)
	_etiquetas.visible = false
	_lendo.visible = false
	_pe.add_child(_etiquetas)
	_pe.add_child(_lendo)
	_pe.add_child(_escrita)
	_ensinar = PanelContainer.new()
	_ensinar.add_theme_stylebox_override("panel", Ui.caixa(Ui.AMARELO, 12, Vector2(12, 6)))
	_ensinar.add_child(Ui.linha([Ui.esticar(_ensinar_texto), Ui.botao("Ver o gosto", func() -> void: get_tree().call_group("principal", "abrir", TelaGosto.new(e, a)), "Leve", "O que ele já sabe do seu gosto")]))
	_ensinar.visible = false
	add_child(Ui.coluna([topo, _caixa_agora, Ui.linha([_abas[0], _abas[1]]), _vazio, _trazer, _rola, _ensinar, _pe], 10))
	add_child(_menu)
	_menu.id_pressed.connect(func(i: int) -> void:
		var m: String = _menu.get_item_metadata(i)
		if m.is_empty():
			get_tree().call_group("principal", "abrir", TelaIas.new(e))
		else:
			e.salvar_agente(a, {"modelo": m}))
	e.escreveu.connect(_mostrar_parcial)
	_rola.get_v_scroll_bar().changed.connect(_descer)
	_rola.get_v_scroll_bar().value_changed.connect(_rolou)


func anexar(arquivos: PackedStringArray) -> void:
	for c in arquivos:
		if c not in anexos:
			anexos.append(c)
	_listar_anexos()


func _listar_anexos() -> void:
	Ui.limpar(_etiquetas)
	for c in anexos:
		_etiquetas.add_child(Ui.botao(Estado.curto(c.get_file(), 30) + "  ×", func() -> void:
			anexos.remove_at(anexos.find(c))
			_postos.erase(c)
			_listar_anexos(), "Chip", "Tirar da mensagem. O que for enviado fica nos materiais da sala, que toda a equipe lê."))
	_etiquetas.visible = not anexos.is_empty()


## Com anexo, ele vira material da sala e a mensagem só segue depois de lido.
func _falar(texto: String) -> bool:
	var quem := a
	var vao := anexos.duplicate()
	if not vao.is_empty():
		var nomes: Array[String] = []
		_lendo.text = "Lendo o arquivo…"
		_lendo.visible = true
		for c in vao:
			# Já entrou na tentativa anterior: só falta terminar de ler.
			if c in _postos and e.material_vivo(c):
				nomes.append(c.get_file())
				continue
			if not await e.novo_material({"caminho": c}):
				_lendo.visible = false
				return false
			_postos[c] = true
			nomes.append(c.get_file())
		var ruim := await e.esperar_materiais(vao)
		_lendo.text = ruim
		_lendo.visible = not ruim.is_empty()
		if not ruim.is_empty():
			return false
		texto += "\n\nAnexei aos materiais da sala: " + ", ".join(nomes) + ". Leia antes de responder."
	if not await e.falar(quem, texto):
		return false
	for c in vao:
		var i := anexos.find(c)
		if i >= 0:
			anexos.remove_at(i)
		_postos.erase(c)
	_listar_anexos()
	return true


## Fica no fim da conversa, a não ser que a pessoa tenha subido para ler.
var _colado := true
func _descer() -> void:
	if _colado:
		(func() -> void: _rola.scroll_vertical = int(_rola.get_v_scroll_bar().max_value)).call_deferred()


func _rolou(_valor: float) -> void:
	var b := _rola.get_v_scroll_bar()
	_colado = b.max_value - b.page - b.value < 60


## Escolhe quem continua a partir desta resposta.
func _passar(mensagem: int) -> void:
	quer_passar.emit(mensagem, a)


func _fala(texto: String, minha: bool, interna: bool, id := 0) -> Control:
	var t := Ui.texto_livre(texto, 13 if interna else 15, Ui.PAPEL if minha else (Ui.SUAVE if interna else Ui.TINTA))
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.caixa(Ui.TINTA if minha else (Color.TRANSPARENT if interna else Ui.LILAS), 14, Vector2(13, 10), 2 if interna else 0, Ui.LILAS))
	p.add_child(t)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 36 if minha else 0)
	m.add_theme_constant_override("margin_right", 8 if minha else 24)
	# Fala curta ganha um balão curto. A que ainda está sendo escrita usa a largura toda.
	var larg := Ui.letra().get_multiline_string_size(texto, 0, -1, 13 if interna else 15).x + 4
	if texto and larg < 300:
		t.custom_minimum_size.x = larg
		p.size_flags_horizontal = Control.SIZE_SHRINK_END if minha else Control.SIZE_SHRINK_BEGIN
	if not id:
		m.add_child(p)
		return m
	var pe := PeDaFala.new(e, id, _passar.bind(id) if e.agentes.size() > 1 else Callable())
	m.set_meta("pe", pe)
	m.add_child(Ui.coluna([p, pe], 1))
	return m


func _mostrar_parcial() -> void:
	if not visible:
		return
	var t := e.escrevendo()
	_parcial.visible = not t.is_empty()
	if _parcial.visible:
		_vazio.visible = false
		_trazer.visible = false
		_rola.visible = true
		if _texto_parcial.text != t:
			_texto_parcial.text = t


func atualizar() -> void:
	visible = e.aberto != null
	if not visible:
		if _conversa != null:
			_escrita.desistir_da_voz()
		_conversa = null
		return
	if a != e.aberto:
		_escrita.campo.text = ""
		anexos.clear()
		_postos.clear()
		_listar_anexos()
		_lendo.visible = false
		# O que foi dito para um não pode ir para o outro.
		_escrita.desistir_da_voz()
	a = e.aberto
	(_cor.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = Visual.de(a.dados).cor()
	_nome.text = a.nome
	var usando := ""
	if a.modelo == "auto":
		for x: Dictionary in a.execucoes.values():
			if x.estado == "rodando":
				usando = ", agora " + Estado.nome_do_modelo(str(x.modelo))
	_modelo.text = Estado.nome_do_modelo(a.modelo) + usando + "  ▾"
	_parar.visible = e.humor(a) != Personagem.Humor.LIVRE
	_agora.text = "Agora: " + e.fazendo(a)
	if not a.execucoes.is_empty():
		_agora.text += "\n" + e.costuma_levar(a.id)
	_caixa_agora.add_theme_stylebox_override("panel", Ui.caixa(Ui.AMARELO if e.chamando(a) else Ui.LILAS, 12, Vector2(12, 10)))
	var feitos := hash([a.id, a.feitos.size(), a.feitos.slice(0, 1)])
	if feitos != _feitos_antes:
		_feitos_antes = feitos
		Ui.limpar(_feitos)
		for f in a.feitos.slice(0, 30):
			_feitos.add_child(Ui.paragrafo("%s  %s" % [f.hora, f.texto], 13, Ui.TOMATE if f.erro else Ui.SUAVE))
		_rola_feitos.visible = not a.feitos.is_empty()
	_abas[0].set_pressed_no_signal(not e.ver_missao)
	_abas[1].set_pressed_no_signal(e.ver_missao)
	_aviso.visible = e.ver_missao
	_escrita.visible = not e.ver_missao
	_escrita.mudar("Fale com " + a.nome, _falar)
	var conversa := [a.id, e.ver_missao, e.sessao_aberta().get("id")]
	if conversa != _conversa:
		_conversa = conversa
		_colado = true
		for n: Control in _mostradas.values():
			n.queue_free()
		_mostradas.clear()
	var novas := false
	for m: Dictionary in e.mensagens.slice(-_MAXIMO):
		if not _mostradas.has(m.id):
			novas = true
			var interna: bool = m.get("automatica") == true
			_mostradas[m.id] = _fala(str(m.texto), m.autor == "usuario" and not interna, interna, m.id if m.autor == "agente" and not interna else 0)
			_falas.add_child(_mostradas[m.id])
	var pes := hash([e.estrelas, e.passagens])
	if pes != _pes_antes:
		_pes_antes = pes
		for n: Control in _mostradas.values():
			if n.has_meta("pe"):
				n.get_meta("pe").mostrar()
	var chegaram: int = e.gosto.get("novas", 0)
	_ensinar.visible = not e.ver_missao and (chegaram >= 5 or e.gosto.get("estado") == "fazendo")
	_ensinar_texto.text = "Aprendendo o seu gosto…" if e.gosto.get("estado") == "fazendo" else "%d notas suas ainda não viraram regra." % chegaram
	if novas:
		# A resposta pode ter chegado antes de o resto da conversa carregar.
		var ordem := _mostradas.keys()
		ordem.sort()
		var certas := {}
		for id: int in ordem:
			certas[id] = _mostradas[id]
			_falas.move_child(_mostradas[id], -1)
		_mostradas = certas
	while _mostradas.size() > _MAXIMO:
		var velho: int = _mostradas.keys()[0]
		_mostradas[velho].queue_free()
		_mostradas.erase(velho)
	_falas.move_child(_parcial, -1)
	_vazio.text = "%s ainda não participou de uma missão." % a.nome if e.ver_missao else "Escreva abaixo para começar a conversa com %s." % a.nome
	_vazio.visible = _mostradas.is_empty()
	_trazer.visible = _mostradas.is_empty() and not e.ver_missao
	_rola.visible = not _mostradas.is_empty()
	_mostrar_parcial()


func _trocar_modelo() -> void:
	var l := await e.modelos()
	if l.is_empty() or not visible:
		return
	_menu.clear()
	var privado: bool = e.projeto.get("privado") == true
	var antes := ""
	for m in l:
		var grupo := Estado.grupo(m)
		if grupo != antes:
			_menu.add_separator(grupo)
			antes = grupo
		var i := _menu.item_count
		var falta := e.impede(m)
		_menu.add_radio_check_item(Estado.nome_do_modelo(m) + (" (falta conectar)" if falta == "falta conectar" else ""), i)
		_menu.set_item_metadata(i, m)
		_menu.set_item_checked(i, m == a.modelo)
		_menu.set_item_disabled(i, not falta.is_empty())
	if privado:
		_menu.add_item("Para usar outras IAs: Personalizar, desligue Sala privada.", _menu.item_count)
		_menu.set_item_disabled(-1, true)
	_menu.add_separator()
	_menu.add_item("Conectar ChatGPT, Gemini, Grok ou Muse…", _menu.item_count)
	_menu.set_item_metadata(-1, "")
	_menu.reset_size()
	var tela := get_viewport_rect().size
	_menu.max_size = Vector2i(500, int(tela.y * 0.7))
	var onde := _modelo.get_screen_position() + Vector2(0, _modelo.size.y + 2)
	# Alinha pela direita do painel, sem sair da janela.
	onde.x -= maxf(_modelo.global_position.x + _menu.get_contents_minimum_size().x + 16 - tela.x, 0)
	_menu.popup(Rect2i(onde, Vector2i.ZERO))
