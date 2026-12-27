class_name PedraDeDomino
extends Button
## Uma pedra de dominó, deitada, com os pontos desenhados.

const _PONTOS := [[], [4], [0, 8], [0, 4, 8], [0, 2, 6, 8], [0, 2, 4, 6, 8], [0, 3, 6, 2, 5, 8]]

var lados: Array


func _init(pedra: Array, largura := 84.0) -> void:
	lados = pedra
	custom_minimum_size = Vector2(largura, largura / 2)
	focus_mode = Control.FOCUS_NONE
	tooltip_text = "%d e %d" % [pedra[0], pedra[1]]
	for e in ["normal", "hover", "pressed", "disabled"]:
		var cor := Color("fffdf6") if e != "hover" else Color("ffe9a8")
		add_theme_stylebox_override(e, Ui.caixa(cor, 7, Vector2.ZERO))


func _draw() -> void:
	var meio := size.x / 2
	draw_rect(Rect2(Vector2.ZERO, size), Color("2b2340"), false, 1.5)
	draw_line(Vector2(meio, 4), Vector2(meio, size.y - 4), Color("2b2340"), 1.5)
	for i in 2:
		for p: int in _PONTOS[lados[i]]:
			var c := Vector2(i * meio + meio * (0.25 + 0.25 * (p % 3)), size.y * (0.25 + 0.25 * (p / 3)))
			draw_circle(c, size.y * 0.085, Color("2b2340"))
