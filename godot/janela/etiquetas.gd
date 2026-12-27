class_name Etiquetas
extends Control
## Nome e balão de cada boneco, desenhados à mão: mudam de lugar a todo quadro.

const _LARGO := 214.0
var _prontas := {}
var _subiu := {}
## O retângulo de cada nome na tela, para o clique.
var caixas := {}
var _fundo := Ui.caixa(Ui.PAPEL, 13, Vector2.ZERO, 2)
var _fundo_aberto := Ui.caixa(Ui.TINTA, 13, Vector2.ZERO, 2)
var _balao := Ui.caixa(Ui.PAPEL, 12, Vector2.ZERO, 2)
var _balao_chama := Ui.caixa(Ui.AMARELO, 12, Vector2.ZERO, 2)
var _lista: Array[Dictionary] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _texto(id: int, nome: String, fala: String) -> Dictionary:
	var p: Dictionary = _prontas.get(id, {})
	if p.get("nome") != nome:
		p.nome = nome
		p.linha = TextLine.new()
		p.linha.add_string(nome, Ui.letra(700), 14)
		p.linha.width = _LARGO - 40
		p.linha.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		p.largura = minf(Ui.letra(700).get_string_size(nome, 0, -1, 14).x, _LARGO - 40)
	if p.get("fala") != fala:
		p.fala = fala
		p.balao = null
		if fala:
			var t := TextParagraph.new()
			t.width = minf(ceilf(Ui.letra(550).get_string_size(fala, 0, -1, 13).x) + 2, _LARGO - 22)
			t.max_lines_visible = 5
			t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			t.alignment = HORIZONTAL_ALIGNMENT_CENTER
			t.add_string(fala, Ui.letra(550), 13)
			p.balao = t
	_prontas[id] = p
	return p


## `lista`: {id, nome, fala, cor, onde (na tela), fundo (distância), chama, aberto}.
func mostrar(lista: Array[Dictionary]) -> void:
	# Quem está na frente escolhe primeiro o lugar; os outros sobem o que for preciso.
	lista.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.fundo > b.fundo)
	var postos: Array[Rect2] = []
	caixas.clear()
	for i in lista:
		var p := _texto(i.id, i.nome, i.fala)
		var larg: float = p.largura + 36
		var alt := 27.0
		if p.balao:
			larg = maxf(larg, p.balao.width + 22)
			alt += p.balao.get_size().y + 16
		var r := Rect2(i.onde.x - larg / 2, i.onde.y - alt, larg, alt)
		r.position.y = maxf(r.position.y, 64)
		# Perto da borda, chega para dentro; quem está fora da tela continua fora.
		if i.onde.x > 0 and i.onde.x < size.x:
			r.position.x = clampf(r.position.x, 6, maxf(6, size.x - larg - 6))
		var livre := r
		for k in postos.size() + 1:
			var bate := false
			for o in postos:
				if o.intersects(livre):
					livre.position.y = o.position.y - alt - 4
					bate = true
			if not bate:
				break
		postos.append(livre)
		var sobe: float = r.position.y - livre.position.y
		_subiu[i.id] = lerpf(_subiu.get(i.id, sobe), sobe, 0.2)
		r.position.y -= _subiu[i.id]
		i.caixa = r
		i.pronta = p
		caixas[i.id] = r
	_lista = lista
	queue_redraw()


func _draw() -> void:
	var item := get_canvas_item()
	for k in range(_lista.size() - 1, -1, -1):
		var i := _lista[k]
		var r: Rect2 = i.caixa
		var p: Dictionary = i.pronta
		var meio := r.get_center().x
		var nome := Rect2(meio - p.largura / 2 - 18, r.end.y - 27, p.largura + 36, 27)
		draw_style_box(_fundo_aberto if i.aberto else _fundo, nome)
		draw_circle(nome.position + Vector2(14, 13.5), 5.5, i.cor, true, -1, true)
		p.linha.draw(item, nome.position + Vector2(25, 5), Ui.PAPEL if i.aberto else Ui.TINTA)
		if p.balao:
			var tam: Vector2 = p.balao.get_size()
			var b := Rect2(meio - p.balao.width / 2 - 11, r.position.y, p.balao.width + 22, tam.y + 11)
			draw_style_box(_balao_chama if i.chama else _balao, b)
			p.balao.draw(item, b.position + Vector2(11, 5), Ui.TINTA)
