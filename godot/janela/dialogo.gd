class_name Dialogo
extends Control
## Cartão no meio da tela, com o resto escurecido. Esc fecha.

signal fechou

var corpo := VBoxContainer.new()
var pe := HBoxContainer.new()
var erro := Ui.paragrafo("", 14, Ui.TOMATE, 600)
var _rola: Rolagem
var _largura: float
var _fundo := ColorRect.new()
var _meio: Container = CenterContainer.new()
var _moldura: PanelContainer


func _init(titulo: String, largura := 520.0) -> void:
	_largura = largura
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_fundo.color = Color(Ui.TINTA, 0.6)
	_fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_fundo)
	_meio.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_meio)
	corpo.add_theme_constant_override("separation", 14)
	pe.alignment = BoxContainer.ALIGNMENT_END
	erro.visible = false
	# A margem deixa espaço para o contorno de foco e a barra de rolagem.
	var m := MarginContainer.new()
	for l in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + l, 4)
	m.add_child(corpo)
	_rola = Rolagem.new(m, 500)
	var tudo := Ui.coluna([_rola, erro, pe], 14)
	if titulo:
		var t := Ui.linha([Ui.paragrafo(titulo, 22, Ui.TINTA, 850), Ui.fechar(func() -> void: fechar(), "Fechar (Esc)")])
		tudo.add_child(t)
		tudo.move_child(t, 0)
		var nome: String = (get_script() as Script).get_global_name()
		if Ajuda.de(nome):
			var ajuda := Ui.botao("?", explicar, "Leve", "Para que serve esta tela")
			ajuda.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			t.add_child(ajuda)
			t.move_child(ajuda, t.get_child_count() - 2)
	var c := Ui.cartao(tudo, Ui.PAPEL, Vector2(22, 18))
	c.custom_minimum_size.x = largura
	_moldura = c
	_meio.add_child(c)
	resized.connect(_medir)


## Encostado à direita e sem escurecer: a sala continua à vista e aceita cliques.
func ao_lado(largura: float) -> void:
	_fundo.visible = false
	for c in [self, _meio]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meio.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_meio.offset_left = -largura - 18


## Entra crescendo um pouquinho, como um cartão posto na mesa.
func _entrar() -> void:
	_fundo.modulate.a = 0
	_moldura.pivot_offset = _moldura.size / 2
	_moldura.scale = Vector2.ONE * 0.96
	_moldura.modulate.a = 0
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(_moldura, "scale", Vector2.ONE, 0.16)
	t.tween_property(_moldura, "modulate:a", 1.0, 0.1).set_trans(Tween.TRANS_LINEAR)
	t.tween_property(_fundo, "modulate:a", 1.0, 0.12).set_trans(Tween.TRANS_LINEAR)


func _ready() -> void:
	_medir()
	_entrar.call_deferred()
	# O Enter e o Tab não podem agir no que está atrás.
	var f := get_viewport().gui_get_focus_owner()
	if f and not is_ancestor_of(f):
		f.release_focus()


func _medir() -> void:
	_rola.limitar(maxf(size.y - 260, 160))
	_moldura.custom_minimum_size.x = minf(_largura, size.x - 40)


func _unhandled_key_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel") and _por_cima():
		get_viewport().set_input_as_handled()
		fechar()


## A que acabou de fechar ainda está na árvore por um quadro, e não conta.
func _por_cima() -> bool:
	var abertos := get_parent().get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion())
	return not abertos.is_empty() and abertos[-1] == self


func fechar() -> void:
	fechou.emit()
	queue_free()


## Abre por cima a explicação desta tela.
func explicar() -> void:
	var d := Dialogo.new("Para que serve", 460)
	d.corpo.add_child(Ui.paragrafo(Ajuda.de((get_script() as Script).get_global_name())))
	d.pe.add_child(Ui.botao("Entendi", d.fechar))
	get_parent().add_child(d)


func falhar(texto: String) -> void:
	erro.text = texto
	erro.visible = not texto.is_empty()


## Pergunta de sim ou não.
static func confirmar(onde: Node, titulo: String, texto: String, botao: String) -> bool:
	var d := Dialogo.new(titulo, 440)
	var sim := [false]
	d.corpo.add_child(Ui.paragrafo(texto))
	d.pe.add_child(Ui.botao("Cancelar", d.fechar, "Leve"))
	d.pe.add_child(Ui.botao(botao, func() -> void:
		sim[0] = true
		d.fechar(), "Tomate"))
	onde.add_child(d)
	await d.fechou
	return sim[0]


## Pede um texto; vazio se a pessoa desistiu.
static func perguntar(onde: Node, titulo: String, dica: String, linhas: int, valor := "", botao := "Adicionar") -> String:
	var d := Dialogo.new(titulo, 520)
	var campo := Ui.campo(valor, dica, linhas)
	var r := [""]
	var pronto := func() -> void:
		r[0] = str(campo.get("text")).strip_edges()
		d.fechar()
	if campo is LineEdit:
		campo.text_submitted.connect(func(_t: String) -> void: pronto.call())
	d.corpo.add_child(campo)
	d.pe.add_child(Ui.botao("Cancelar", d.fechar, "Leve"))
	d.pe.add_child(Ui.botao(botao, pronto))
	onde.add_child(d)
	campo.grab_focus()
	await d.fechou
	return r[0]
