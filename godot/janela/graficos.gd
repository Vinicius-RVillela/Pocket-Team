class_name Graficos
## Desenhos do quadro de uso. Uma cor só: aqui a cor não identifica ninguém, o nome ao lado sim.

const COR := Color("7a5cff")
const LINHA := Color("e4dcf0")


static func dinheiro(v: float) -> String:
	if v > 0 and v < 0.005:
		return "< US$ 0,01"
	return ("US$ %.2f" % v).replace(".", ",")


## Um número redondo, um pouco acima do maior valor.
static func teto_do_eixo(v: float) -> float:
	if v <= 0:
		return 1
	var p := pow(10, floorf(log(v) / log(10)))
	for k: float in [1, 2, 4, 5, 10]:
		if v <= k * p * 1.0001:
			return k * p
	return 10 * p


## Uma coluna por dia. `dados`: [{nome, valor, dica}].
class Colunas extends Control:
	var dados: Array = []:
		set(v):
			dados = v
			queue_redraw()
	var _qual := -1

	func _init() -> void:
		custom_minimum_size.y = 170
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_exited.connect(func() -> void:
			_qual = -1
			queue_redraw())

	func _faixa(i: int) -> Rect2:
		var larg := (size.x - 62) / maxf(dados.size(), 1)
		return Rect2(62 + i * larg, 22, larg, size.y - 46)

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseMotion:
			var q := -1
			for i in dados.size():
				var f := _faixa(i)
				if ev.position.x >= f.position.x and ev.position.x < f.end.x:
					q = i
			if q != _qual:
				_qual = q
				queue_redraw()

	func _get_tooltip(_onde: Vector2) -> String:
		return dados[_qual].dica if _qual >= 0 and _qual < dados.size() else ""

	func _draw() -> void:
		var fonte := Ui.letra()
		var maior := 0.0
		for d: Dictionary in dados:
			maior = maxf(maior, d.valor)
		var topo := Graficos.teto_do_eixo(maior)
		var alto := size.y - 46
		for k in 3:
			var y := 22 + alto * (1 - k / 2.0)
			draw_line(Vector2(62, y), Vector2(size.x, y), Graficos.LINHA, 1)
			var v := topo * k / 2.0
			var t := ("0" if k == 0 else (("%.2f" if topo < 10 else "%.0f") % v).replace(".", ","))
			draw_string(fonte, Vector2(0, y + 4), t, HORIZONTAL_ALIGNMENT_RIGHT, 54, 12, Ui.SUAVE)
		var ultimo := dados.size() - 1
		var alvo := ultimo
		for i in dados.size():
			if dados[i].valor == maior:
				alvo = i
		# Perto demais do maior dia, o número de hoje fica só na dica.
		var hoje := alvo == ultimo or _faixa(ultimo).get_center().x - _faixa(alvo).get_center().x > 125
		var pulo := ceili(dados.size() / maxf((size.x - 62) / 46, 1))
		for i in dados.size():
			var f := _faixa(i)
			var h: float = alto * dados[i].valor / topo
			if h > 0:
				var larg := minf(24, f.size.x - 2)
				var s := Ui.caixa(Graficos.COR.darkened(0.2) if i == _qual else Graficos.COR, 0, Vector2.ZERO)
				s.corner_radius_top_left = int(minf(4, h))
				s.corner_radius_top_right = s.corner_radius_top_left
				draw_style_box(s, Rect2(f.get_center().x - larg / 2, 22 + alto - maxf(h, 2), larg, maxf(h, 2)))
			# O número aparece no maior dia, em hoje e onde o ponteiro está.
			if dados[i].valor > 0 and (i == _qual or (_qual < 0 and (i == alvo or (i == ultimo and hoje)))):
				draw_string(Ui.letra(700), Vector2(clampf(f.get_center().x - 50, 0, size.x - 100), 22 + alto - h - 6), Graficos.dinheiro(dados[i].valor), HORIZONTAL_ALIGNMENT_CENTER, 100, 12, Ui.TINTA)
			if (dados.size() - 1 - i) % pulo == 0:
				draw_string(fonte, Vector2(f.get_center().x - 30, size.y - 4), dados[i].nome, HORIZONTAL_ALIGNMENT_CENTER, 60, 12, Ui.TINTA if i == dados.size() - 1 else Ui.SUAVE)


## Barra deitada. Com `limite`, uma linha tracejada marca onde ele fica.
class Barra extends Control:
	var valor := 0.0
	var maximo := 1.0
	var limite := 0.0
	var cor := Graficos.COR

	func _init(v: float, m: float, l := 0.0, c := Graficos.COR) -> void:
		valor = v
		maximo = maxf(m, 0.000001)
		limite = l
		cor = c
		custom_minimum_size.y = 14
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		Ui.atravessa(self)

	func _draw() -> void:
		draw_style_box(Ui.caixa(Ui.LILAS, 4, Vector2.ZERO), Rect2(0, 2, size.x, 10))
		if valor > 0:
			draw_style_box(Ui.caixa(cor, 4, Vector2.ZERO), Rect2(0, 2, maxf(size.x * minf(valor / maximo, 1), 4), 10))
		if limite > 0:
			var x := minf(size.x * limite / maximo, size.x - 1)
			draw_dashed_line(Vector2(x, -1), Vector2(x, 15), Ui.TINTA, 1.5, 4)
