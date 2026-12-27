class_name MenuPrincipal
extends Control
## A abertura do programa: o nome, as salas e o que dá para fazer. A sala continua viva atrás.

signal quer_sala
signal quer_salas
signal quer_editar
signal quer_ajustes
signal quer_cofres
signal quer_sair
signal quer_atualizar
signal quer_reabrir
signal saiu

const NOME := "Pocket Team"
const ABERTAS := 5
var e: Estado
var sons: Sons
var _cartoes := Ui.coluna([], 10)
var _conta := Ui.paragrafo("", 15, Color(Ui.PAPEL, 0.85), 650)
var _relogio := Ui.rotulo("", 20, 700, Color(Ui.PAPEL, 0.92))
var _versao := Ui.rotulo("", 13, 500, Color(Ui.PAPEL, 0.6))
var _erro := Ui.paragrafo("", 15, Color("ffd9cf"), 650)
var _botoes := Ui.coluna([], 10)
var _direita: Rolagem
var _ao_vivo: Button
var _antes := 0


func _init(estado: Estado, s: Sons) -> void:
	e = estado
	sons = s
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# Escurece mais do lado do nome; a sala aparece no meio.
	var g := Gradient.new()
	g.set_color(0, Color(0.13, 0.09, 0.24, 0.93))
	g.set_color(1, Color(0.13, 0.09, 0.24, 0.5))
	g.add_point(0.42, Color(0.13, 0.09, 0.24, 0.62))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	var fundo := TextureRect.new()
	fundo.texture = gt
	fundo.stretch_mode = TextureRect.STRETCH_SCALE
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	fundo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fundo)
	var nome := Ui.rotulo(NOME, 54, 900, Ui.PAPEL)
	nome.add_theme_color_override("font_shadow_color", Color("7a3ff2"))
	nome.add_theme_constant_override("shadow_offset_x", 0)
	nome.add_theme_constant_override("shadow_offset_y", 5)
	nome.add_theme_constant_override("shadow_outline_size", 6)
	for b: Array in [["Continuar", "play", fechar, "Voltar para a sala"], ["Nova sala", "mais", quer_sala.emit, "Criar uma sala com a equipe, o tamanho e o cofre que você quiser"],
			["Cofres do Obsidian", "cofre", quer_cofres.emit, "A memória de cada sala, com nome e senha"], ["Configurações", "engrenagem", quer_ajustes.emit, "Sons, avisos, gasto, luz e cópia de segurança"],
			["Sair", "sair", quer_sair.emit, "Fechar o programa. Tudo fica salvo"]]:
		_botoes.add_child(_botao(b[0], b[1], b[2], b[3]))
	_botoes.custom_minimum_size.x = 330
	_botoes.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var foto := TextureRect.new()
	foto.texture = preload("res://arte/icones/256.png")
	foto.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	foto.custom_minimum_size = Vector2(168, 168)
	foto.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	foto.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	foto.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var graficos := SeletorDeQualidade.new(estado, true)
	graficos.quer_reabrir.connect(quer_reabrir.emit)
	graficos.custom_minimum_size.x = 330
	graficos.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	graficos.mostrar()
	var esquerda := Ui.coluna([foto, nome, _relogio, _espaco(18), _botoes, _espaco(4), Ui.rotulo("Gráficos", 14, 700, Ui.PAPEL), graficos, Ui.linha([_versao, _atualizar_botao()], 10)], 6)
	esquerda.alignment = BoxContainer.ALIGNMENT_CENTER
	esquerda.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ao_vivo = _botao("Ver ao vivo", "grade", quer_salas.emit, "Todas as salas ao mesmo tempo, em miniatura")
	_ao_vivo.custom_minimum_size.y = 40
	_ao_vivo.add_theme_font_size_override("font_size", 15)
	_erro.visible = false
	_direita = Rolagem.new(_cartoes, 560)
	var dir := Ui.coluna([Ui.linha([Ui.esticar(Ui.rotulo("Suas salas", 24, 850, Ui.PAPEL)), _ao_vivo]), _conta, _erro, _direita], 8)
	dir.custom_minimum_size.x = 500
	dir.alignment = BoxContainer.ALIGNMENT_CENTER
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for l: Array in [["left", 64], ["right", 40], ["top", 28], ["bottom", 28]]:
		m.add_theme_constant_override("margin_" + l[0], l[1])
	m.add_child(Ui.linha([esquerda, dir], 30))
	add_child(m)
	resized.connect(func() -> void:
		foto.visible = size.y > 880
		_direita.limitar(maxf(size.y - 190, 200))
		nome.add_theme_font_size_override("font_size", 54 if size.x > 1200 else 42)
		dir.custom_minimum_size.x = clampf(size.x * 0.4, 400, 560))
	e.mudou.connect(_atualizar)
	_atualizar()


func _ready() -> void:
	sons.menu("abre")
	e.ler_panorama()
	modulate.a = 0
	var t := create_tween()
	t.tween_property(self, "modulate:a", 1.0, 0.2)
	for i in _botoes.get_child_count():
		var b: Control = _botoes.get_child(i)
		b.modulate.a = 0
		var x := create_tween()
		x.tween_interval(0.05 * i)
		x.tween_property(b, "modulate:a", 1.0, 0.15)
	(func() -> void:
		# Se outra tela já está por cima, como a de entrar no Claude, o teclado é dela.
		if not _com_tela_por_cima():
			(_botoes.get_child(0) as Control).grab_focus()).call_deferred()


func _com_tela_por_cima() -> bool:
	return get_parent().get_children().any(func(c: Node) -> bool: return c is Dialogo and not c.is_queued_for_deletion())


static func _espaco(alto: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = alto
	return c


func _soa(b: BaseButton) -> void:
	b.set_meta("menu", true)
	b.mouse_entered.connect(sons.menu.bind("passa"))
	b.focus_entered.connect(sons.menu.bind("passa"))
	b.pressed.connect(sons.menu.bind("escolhe"))


func _botao(texto: String, icone: String, acao: Callable, dica: String) -> Button:
	var b := Ui.botao(texto, acao, "Menu", dica)
	b.icon = Ui.icone(icone, Ui.PAPEL)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 54
	b.add_theme_font_size_override("font_size", 19)
	_soa(b)
	return b


func _process(_dt: float) -> void:
	var t := RelogioDaTela.texto()
	if _relogio.text != t:
		_relogio.text = t


func _unhandled_key_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("ui_cancel") and not _com_tela_por_cima():
		get_viewport().set_input_as_handled()
		fechar()


func fechar() -> void:
	saiu.emit()
	queue_free()


func _certo(foi: bool) -> bool:
	_erro.text = "" if foi else e.aviso
	_erro.visible = not foi
	if not foi:
		e.aviso = ""
	return foi


func _atualizar() -> void:
	_versao.text = "Versão " + str(e.atualizacoes.get("atual", "")) if e.atualizacoes.get("atual") else ""
	(_botoes.get_child(0) as Button).disabled = e.projeto.is_empty()
	var agora := hash([e.panorama, e.projeto.get("id"), e.cofres])
	if agora == _antes:
		return
	_antes = agora
	var abertas := e.panorama.filter(func(s: Dictionary) -> bool: return not s.guardada)
	_conta.text = "%d de %d abertas. Todas trabalham ao mesmo tempo, cada uma no seu assunto." % [abertas.size(), ABERTAS]
	if abertas.size() > ABERTAS:
		# Pode vir assim de uma versão antiga, que não tinha limite.
		_conta.text = "%d salas abertas. O limite agora é %d: guarde ou exclua as que não usa para poder criar outras." % [abertas.size(), ABERTAS]
	_ao_vivo.visible = not abertas.is_empty()
	Ui.limpar(_cartoes)
	for s: Dictionary in abertas:
		_cartoes.add_child(_sala(s))
	var guardadas := e.panorama.filter(func(s: Dictionary) -> bool: return s.guardada)
	if not guardadas.is_empty():
		_cartoes.add_child(Ui.rotulo("Guardadas", 17, 800, Ui.PAPEL))
	for s: Dictionary in guardadas:
		_cartoes.add_child(_sala(s))
	if e.panorama.is_empty():
		_cartoes.add_child(Ui.cartao(Ui.paragrafo("Você ainda não tem nenhuma sala. Crie a primeira em Nova sala.")))


func _sala(s: Dictionary) -> Control:
	var aqui: bool = s.id == e.projeto.get("id")
	var cor := Ui.SUAVE if s.guardada else Ui.AMARELO if s.chamando else Ui.VERDE if s.trabalhando else Color("b9b2c9")
	var pessoas := "Sem equipe" if s.pessoas == 0 else "1 pessoa" if s.pessoas == 1 else "%d pessoas" % s.pessoas
	var sobre := Ui.paragrafo(Estado.frase_da_sala(s), 14, Ui.TINTA if s.chamando or s.trabalhando else Ui.SUAVE, 600 if s.chamando else 400)
	var nome := Ui.paragrafo(s.nome, 18, Ui.TINTA, 850)
	nome.autowrap_mode = TextServer.AUTOWRAP_OFF
	nome.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var cofre := e.cofre_da_sala(s.id)
	var linha := Ui.linha([Ui.bolinha(cor, 8), nome, Ui.rotulo(pessoas + ("" if cofre.is_empty() else ", cofre aberto" if cofre.aberto else ", cofre trancado"), 13, 400, Ui.SUAVE)], 10)
	var acoes := Ui.linha([], 4)
	if s.guardada:
		acoes.add_child(Ui.botao("Abrir de novo", func() -> void:
			if _certo(await e.guardar_sala(s.id, false)):
				_entrar(s.id), "Verde", "Abrir de novo a sala " + s.nome))
	else:
		acoes.add_child(Ui.botao("Continuar aqui" if aqui else "Entrar", _entrar.bind(s.id), "", "Entrar na sala " + s.nome))
		acoes.add_child(Ui.botao("Editar", _editar.bind(s.id), "Leve", "Editar a sala " + s.nome))
		acoes.add_child(Ui.botao("Guardar", _guardar.bind(s), "Leve", "Guardar a sala " + s.nome + ": ela para, com tudo salvo, e libera um lugar"))
	acoes.add_child(Ui.esticar(Control.new()))
	acoes.add_child(Ui.botao("Excluir", excluir.bind(s), "Perigo", "Excluir a sala " + s.nome))
	for b: Control in acoes.get_children():
		if b is BaseButton:
			_soa(b)
	return Ui.cartao(Ui.coluna([linha, sobre, acoes], 5), Ui.PAPEL if not s.guardada else Color("e9e4f1"), Vector2(16, 11))


func _achar(id: int) -> Dictionary:
	for p: Dictionary in e.projetos:
		if p.id == id:
			return p
	return {}


func _entrar(id: int) -> void:
	if id == e.projeto.get("id") or _certo(await e.trocar_projeto(_achar(id))):
		if is_inside_tree():
			fechar()


func _editar(id: int) -> void:
	if id == e.projeto.get("id") or _certo(await e.trocar_projeto(_achar(id))):
		quer_editar.emit()


func _guardar(s: Dictionary) -> void:
	_certo(await e.guardar_sala(s.id, true))


func excluir(s: Dictionary) -> void:
	if await confirmar_exclusao(get_parent(), e, s):
		_certo(await e.excluir_sala(s.id))


## Diz o que some e o que fica. O cofre da sala nunca é apagado junto.
static func confirmar_exclusao(onde: Node, e: Estado, s: Dictionary) -> bool:
	var texto := "As conversas, os agentes e os materiais desta sala somem de vez. Os arquivos originais no seu computador ficam."
	var c := e.cofre_da_sala(s.id)
	if not c.is_empty():
		texto += " O cofre \"%s\" continua guardado, trancado com a sua senha." % c.nome
	texto += " Se só quer parar por um tempo, use Guardar."
	return await Dialogo.confirmar(onde, "Excluir \"%s\"?" % s.nome, texto, "Excluir sala")


func _atualizar_botao() -> Button:
	var b := Ui.botao("Atualizar o programa", quer_atualizar.emit, "Leve", "Procura uma versão nova e, antes de trocar, guarda uma cópia de tudo")
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", Ui.PAPEL)
	return b
