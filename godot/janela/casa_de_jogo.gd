class_name CasaDeJogo
extends Button
## Uma casa de tabuleiro, com o desenho por cima.

## "", "x", "o", "ficha", "dama", "carta", "navio", "agua", "fogo", "p1" a "p6" (peças de xadrez)
## ou um número de figura.
var desenho := ""
var cor := Color.WHITE


func _init(lado: float, fundo := Ui.LILAS) -> void:
	custom_minimum_size = Vector2(lado, lado)
	focus_mode = Control.FOCUS_NONE
	pintar(fundo)


func pintar(fundo: Color) -> void:
	for e: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(e, Ui.caixa(fundo.darkened(0.08) if e == "hover" else fundo, 6, Vector2.ZERO))


func por(d: String, c := Color.WHITE) -> void:
	if d != desenho or c != cor:
		desenho = d
		cor = c
		queue_redraw()


func _draw() -> void:
	var m := size / 2
	var r := size.x * 0.34
	match desenho:
		"x":
			for s: float in [-1.0, 1.0]:
				draw_line(m + Vector2(-r, -r * s), m + Vector2(r, r * s), cor, size.x * 0.11, true)
		"o":
			draw_arc(m, r, 0, TAU, 40, cor, size.x * 0.11, true)
		"ficha", "dama":
			draw_circle(m + Vector2(0, 2), r * 1.12, Color(0, 0, 0, 0.3))
			draw_circle(m, r * 1.12, cor)
			draw_arc(m, r * 0.8, 0, TAU, 32, cor.lightened(0.35), 2, true)
			if desenho == "dama":
				var coroa := PackedVector2Array()
				for p: Vector2 in [Vector2(-0.6, 0.35), Vector2(-0.6, -0.4), Vector2(-0.25, 0), Vector2(0, -0.55), Vector2(0.25, 0), Vector2(0.6, -0.4), Vector2(0.6, 0.35)]:
					coroa.append(m + p * r)
				draw_colored_polygon(coroa, Color("ffd23f"))
		"navio":
			draw_rect(Rect2(m - Vector2(r, r * 0.6), Vector2(r * 2, r * 1.2)), cor)
		"agua":
			draw_circle(m, r * 0.35, cor)
		"fogo":
			for s: float in [-1.0, 1.0]:
				draw_line(m + Vector2(-r, -r * s), m + Vector2(r, r * s), cor, size.x * 0.16, true)
		"p1", "p2", "p3", "p4", "p5", "p6":
			_peca(int(desenho.substr(1)), m, size.x * 0.42)
		_ when desenho.is_valid_int():
			_figura(int(desenho), m, r)


## As peças do xadrez, desenhadas: `u` é metade da altura que ocupam.
func _peca(tipo: int, m: Vector2, u: float) -> void:
	var contorno := cor.darkened(0.6) if cor.get_luminance() > 0.5 else cor.lightened(0.6)
	var forma := func(pontos: Array) -> void:
		var p := PackedVector2Array()
		for v: Vector2 in pontos:
			p.append(m + v * u)
		draw_colored_polygon(p, cor)
		p.append(p[0])
		draw_polyline(p, contorno, 1.5, true)
	var bola := func(onde: Vector2, raio: float) -> void:
		draw_circle(m + onde * u, raio * u, cor)
		draw_arc(m + onde * u, raio * u, 0, TAU, 24, contorno, 1.5, true)
	forma.call([Vector2(-0.6, 0.9), Vector2(-0.6, 0.66), Vector2(0.6, 0.66), Vector2(0.6, 0.9)])
	match tipo:
		1:
			forma.call([Vector2(-0.4, 0.66), Vector2(-0.14, -0.1), Vector2(0.14, -0.1), Vector2(0.4, 0.66)])
			bola.call(Vector2(0, -0.3), 0.3)
		2:
			forma.call([Vector2(-0.4, 0.66), Vector2(-0.2, 0.05), Vector2(-0.62, 0.12), Vector2(-0.68, -0.22), Vector2(-0.12, -0.68), Vector2(0.02, -0.92), Vector2(0.18, -0.68), Vector2(0.5, -0.3), Vector2(0.46, 0.66)])
			draw_circle(m + Vector2(-0.08, -0.4) * u, 0.07 * u, contorno)
		3:
			forma.call([Vector2(-0.42, 0.66), Vector2(-0.16, 0.1), Vector2(-0.34, -0.22), Vector2(0, -0.68), Vector2(0.34, -0.22), Vector2(0.16, 0.1), Vector2(0.42, 0.66)])
			bola.call(Vector2(0, -0.8), 0.13)
			draw_line(m + Vector2(-0.1, -0.16) * u, m + Vector2(0.14, -0.44) * u, contorno, 1.5, true)
		4:
			forma.call([Vector2(-0.44, 0.66), Vector2(-0.34, -0.3), Vector2(-0.56, -0.3), Vector2(-0.56, -0.78), Vector2(-0.3, -0.78), Vector2(-0.3, -0.56), Vector2(-0.13, -0.56), Vector2(-0.13, -0.78),
				Vector2(0.13, -0.78), Vector2(0.13, -0.56), Vector2(0.3, -0.56), Vector2(0.3, -0.78), Vector2(0.56, -0.78), Vector2(0.56, -0.3), Vector2(0.34, -0.3), Vector2(0.44, 0.66)])
		5:
			forma.call([Vector2(-0.44, 0.66), Vector2(-0.66, -0.52), Vector2(-0.3, -0.06), Vector2(-0.24, -0.66), Vector2(0, -0.1), Vector2(0.24, -0.66), Vector2(0.3, -0.06), Vector2(0.66, -0.52), Vector2(0.44, 0.66)])
			for p: Vector2 in [Vector2(-0.66, -0.6), Vector2(-0.24, -0.76), Vector2(0.24, -0.76), Vector2(0.66, -0.6)]:
				bola.call(p, 0.11)
		6:
			forma.call([Vector2(-0.44, 0.66), Vector2(-0.6, -0.08), Vector2(-0.36, -0.34), Vector2(0, -0.14), Vector2(0.36, -0.34), Vector2(0.6, -0.08), Vector2(0.44, 0.66)])
			forma.call([Vector2(-0.09, -0.14), Vector2(-0.09, -0.56), Vector2(-0.3, -0.56), Vector2(-0.3, -0.74), Vector2(-0.09, -0.74), Vector2(-0.09, -0.96),
				Vector2(0.09, -0.96), Vector2(0.09, -0.74), Vector2(0.3, -0.74), Vector2(0.3, -0.56), Vector2(0.09, -0.56), Vector2(0.09, -0.14)])


## Oito figuras que não se confundem, na memória.
func _figura(n: int, m: Vector2, r: float) -> void:
	var tinta: Color = [Ui.TOMATE, Ui.VERDE, Color("2f80ed"), Ui.AMARELO.darkened(0.15), Color("9b51e0"), Color("eb5fa6"), Color("12a5a5"), Ui.TINTA][n % 8]
	var pontos := func(quantos: int, curto: float, giro: float) -> PackedVector2Array:
		var l := PackedVector2Array()
		for i in quantos:
			var raio := r * (curto if i % 2 and curto < 1 else 1.0)
			l.append(m + Vector2.from_angle(giro + TAU * i / quantos) * raio)
		return l
	match n % 8:
		0:
			draw_circle(m, r, tinta)
		1:
			draw_colored_polygon(pontos.call(3, 1.0, -PI / 2), tinta)
		2:
			draw_rect(Rect2(m - Vector2(r, r) * 0.8, Vector2(r, r) * 1.6), tinta)
		3:
			draw_colored_polygon(pontos.call(10, 0.45, -PI / 2), tinta)
		4:
			draw_colored_polygon(pontos.call(4, 1.0, 0.0), tinta)
		5:
			draw_arc(m, r * 0.8, 0, TAU, 40, tinta, r * 0.4, true)
		6:
			draw_colored_polygon(pontos.call(6, 1.0, 0.0), tinta)
		7:
			for d: Vector2 in [Vector2(1, 0), Vector2(0, 1)]:
				draw_line(m - d * r, m + d * r, tinta, r * 0.45)
