class_name Estrelas
extends Control
## Cinco estrelas para clicar. Clicar de novo na mesma tira a nota.
## Um desenho só, e não cinco botões: uma conversa longa tem oitenta destas.

signal escolheu(n: int)

const _NOMES := ["Não gostei", "Gostei pouco", "Está bom", "Gostei", "Gostei muito"]
var nota := 0
var _tamanho: int
## A estrela embaixo do mouse, ou a escolhida pelo teclado; zero é nenhuma.
var _sobre := 0
static var _imagens := {}


func _init(n := 0, tamanho := 20) -> void:
	nota = n
	_tamanho = tamanho
	custom_minimum_size = Vector2(5 * (tamanho + 5), tamanho + 8)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_ALL
	# Sem um texto aqui, o Godot nem pergunta a dica de cada estrela.
	tooltip_text = "Dar estrelas"
	mouse_exited.connect(_apontar.bind(0))
	focus_exited.connect(_apontar.bind(0))
	focus_entered.connect(queue_redraw)


func mostrar(n: int) -> void:
	nota = n
	queue_redraw()


## O meio da estrela `n`, para quem clica nela.
func meio(n: int) -> Vector2:
	return Vector2((n - 0.5) * (_tamanho + 5), size.y / 2)


func _qual(onde: Vector2) -> int:
	return clampi(int(onde.x / (_tamanho + 5)) + 1, 1, 5)


func _apontar(n: int) -> void:
	if n != _sobre:
		_sobre = n
		queue_redraw()


func _escolher(n: int) -> void:
	escolheu.emit(0 if n == nota else n)


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		_apontar(_qual(ev.position))
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
		accept_event()
		_escolher(_qual(ev.position))
	elif ev.is_action_pressed("ui_left") or ev.is_action_pressed("ui_right"):
		accept_event()
		_apontar(clampi((_sobre if _sobre else nota) + (1 if ev.is_action_pressed("ui_right") else -1), 1, 5))
	elif ev.is_action_pressed("ui_accept") and _sobre:
		accept_event()
		_escolher(_sobre)


func _get_tooltip(onde: Vector2) -> String:
	var n := _qual(onde)
	return "Tirar a nota" if n == nota else "%d de 5: %s" % [n, _NOMES[n - 1]]


func _draw() -> void:
	var ate := _sobre if _sobre else nota
	for i in 5:
		draw_texture(_imagem(i < ate, _tamanho), (meio(i + 1) - Vector2.ONE * _tamanho / 2).round())
	if has_focus() and _sobre:
		draw_circle(meio(_sobre) + Vector2(0, _tamanho / 2.0 + 2), 1.5, Ui.TINTA)


static func _imagem(cheia: bool, tamanho: int) -> Texture2D:
	var chave := [cheia, tamanho]
	if not _imagens.has(chave):
		_imagens[chave] = Ui.icone("estrela" if cheia else "estrela_vazia", Color("e79a12") if cheia else Ui.SUAVE, tamanho)
	return _imagens[chave]
