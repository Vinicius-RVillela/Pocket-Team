class_name Tutorial
extends Control
## Alguém da sala mostra onde fica cada coisa, e a pessoa experimenta de verdade. Não gasta IA.

signal acabou

## Cada passo: titulo, texto, alvo (Callable que devolve o retângulo na tela), ir (para onde o guia anda) e clicar (a pessoa precisa clicar no alvo).
var passos: Array[Dictionary] = []
var qual := -1
var guia := ""
## A janela principal diz se há outra tela por cima.
var ocupada: Callable
## Chamado a cada passo novo.
var mudou_de_passo: Callable
var _cartao: PanelContainer
var _titulo := Ui.paragrafo("", 19, Ui.TINTA, 850)
var _texto := Ui.paragrafo("", 15)
var _quem := Ui.rotulo("", 13, 700, Ui.ROXO)
var _conta := Ui.rotulo("", 13, 600, Ui.SUAVE)
var _ir: Button
var _voltar: Button
var _alvo := Rect2()
var _tempo := 0.0
var _clicou := -1.0


func _init(nome_do_guia: String, lista: Array[Dictionary]) -> void:
	guia = nome_do_guia
	passos = lista
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_voltar = Ui.botao("Voltar", func() -> void: ir_para(qual - 1), "Leve", "Voltar um passo do tutorial")
	_ir = Ui.botao("Próximo", func() -> void: ir_para(qual + 1), "Verde")
	var sair := Ui.botao("Sair do tutorial", sair_dele, "Leve", "Dá para rever em Configurações")
	_quem.text = guia
	_quem.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cartao = Ui.cartao(Ui.coluna([Ui.linha([_quem, _conta]), _titulo, _texto, Ui.linha([sair, Ui.esticar(Control.new()), _voltar, _ir], 6)], 9), Ui.PAPEL, Vector2(18, 14))
	_cartao.custom_minimum_size.x = 440
	add_child(_cartao)


func _ready() -> void:
	ir_para(0)


func passo() -> Dictionary:
	return passos[qual] if qual >= 0 and qual < passos.size() else {}


func ir_para(n: int) -> void:
	if n >= passos.size():
		sair_dele()
		return
	qual = maxi(n, 0)
	_clicou = -1
	var p := passo()
	_titulo.text = p.titulo
	_texto.text = p.texto
	_conta.text = "%d de %d" % [qual + 1, passos.size()]
	_voltar.visible = qual > 0
	var clica: bool = p.get("clicar", false)
	_ir.text = "Vamos lá" if qual == 0 else "Terminar" if qual == passos.size() - 1 else "Pular este" if clica else "Próximo"
	_ir.theme_type_variation = "Leve" if clica else "Verde"
	if mudou_de_passo.is_valid():
		mudou_de_passo.call(p)
	_cartao.reset_size()
	if visible and not clica:
		_ir.grab_focus.call_deferred()


func sair_dele() -> void:
	if is_queued_for_deletion():
		return
	acabou.emit()
	queue_free()


## No alvo do clique, o mouse atravessa e chega à sala.
func _has_point(ponto: Vector2) -> bool:
	return not (passo().get("clicar", false) and _alvo.has_point(ponto))


func _input(ev: InputEvent) -> void:
	if visible and ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and not ev.pressed and passo().get("clicar", false) and _alvo.has_point(ev.position) and not _cartao.get_global_rect().has_point(ev.position):
		_clicou = 0.0


func _unhandled_key_input(ev: InputEvent) -> void:
	if visible and ev.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		sair_dele()


func _process(dt: float) -> void:
	_tempo += dt
	visible = not ocupada.call()
	if not visible:
		return
	if _clicou >= 0:
		_clicou += dt
		# Espera a pessoa ver o que aconteceu, ou fechar a tela que abriu.
		if _clicou > float(passo().get("olhar", 0.5)):
			ir_para(qual + 1)
			return
	var alvo := Rect2()
	if passo().has("alvo"):
		alvo = (passo().alvo as Callable).call()
		if alvo.has_area():
			alvo = alvo.grow(8).intersection(Rect2(Vector2(6, 6), size - Vector2(12, 12)))
	_alvo = alvo
	_cartao.size = Vector2(440, 0)
	_cartao.position = _onde_cabe(_cartao.size)
	queue_redraw()


## Perto do alvo, sem cobri-lo.
func _onde_cabe(t: Vector2) -> Vector2:
	if not _alvo.has_area():
		return (size - t) / 2
	var c := _alvo.get_center()
	var tela := Rect2(Vector2(12, 12), size - Vector2(24, 24))
	var limite := func(v: Vector2) -> Vector2: return Vector2(clampf(v.x, 12, maxf(12, size.x - t.x - 12)), clampf(v.y, 12, maxf(12, size.y - t.y - 12)))
	for v: Vector2 in [Vector2(c.x - t.x / 2, _alvo.end.y + 16), Vector2(c.x - t.x / 2, _alvo.position.y - t.y - 16), Vector2(_alvo.end.x + 16, c.y - t.y / 2), Vector2(_alvo.position.x - t.x - 16, c.y - t.y / 2)]:
		var r := Rect2(limite.call(v), t)
		if tela.encloses(r) and not r.intersects(_alvo):
			return r.position
	return limite.call(Vector2(c.x - t.x / 2, size.y))


func _draw() -> void:
	var sombra := Color(Ui.TINTA, 0.52)
	if not _alvo.has_area():
		draw_rect(Rect2(Vector2.ZERO, size), sombra)
		return
	var a := _alvo
	draw_rect(Rect2(0, 0, size.x, a.position.y), sombra)
	draw_rect(Rect2(0, a.end.y, size.x, size.y - a.end.y), sombra)
	draw_rect(Rect2(0, a.position.y, a.position.x, a.size.y), sombra)
	draw_rect(Rect2(a.end.x, a.position.y, size.x - a.end.x, a.size.y), sombra)
	var pulsa := 3.0 + sin(_tempo * 5) * 2.5
	var s := Ui.caixa(Color.TRANSPARENT, 14, Vector2.ZERO, 4, Ui.AMARELO)
	s.draw_center = false
	draw_style_box(s, a.grow(pulsa))
