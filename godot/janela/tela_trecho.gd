class_name TelaTrecho
extends Dialogo
## Marcar um pedaço do resultado e dizer o que mudar só ali.

var e: Estado
var _id: int
var _texto := TextEdit.new()
var _pedido: Escrita
var _estado := Ui.paragrafo("", 14, Ui.SUAVE)
var _desfazer: Button
var _antes := 0
var _de := 0
var _ate := 0


func _init(estado: Estado, missao: Dictionary) -> void:
	super("Ajustar só um trecho", 760)
	e = estado
	_id = missao.id
	corpo.add_child(Ui.paragrafo("Arraste o mouse sobre a parte que quer mudar e escreva o que fazer. O resto do texto fica igual, letra por letra.", 14, Ui.SUAVE))
	_texto.editable = false
	_texto.add_theme_color_override("font_readonly_color", Ui.TINTA)
	_texto.add_theme_color_override("selection_color", Color("ffd97a"))
	_texto.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_texto.custom_minimum_size.y = 260
	_texto.tooltip_text = "O resultado da missão"
	_texto.selecting_enabled = true
	_texto.deselect_on_focus_loss_enabled = false
	_texto.caret_changed.connect(_marcou)
	corpo.add_child(_texto)
	corpo.add_child(_estado)
	_pedido = Escrita.new("O que mudar neste trecho? Ex.: deixe mais curto", _mandar).com_voz(e)
	corpo.add_child(_pedido)
	_desfazer = Ui.botao("Desfazer o último ajuste", func() -> void: await _mostrar(await e.programa.pedir("DELETE", "/v1/missoes/%d/trechos" % _id)), "Leve")
	pe.add_child(_desfazer)
	pe.add_child(Ui.esticar(Control.new()))
	pe.add_child(Ui.botao("Fechar", fechar))
	e.mudou.connect(_atualizar)
	_atualizar()


func _missao() -> Dictionary:
	return e.missao if e.missao.get("id") == _id else e.detalhe


func _fazendo() -> bool:
	return _missao().get("trechos", []).any(func(t: Dictionary) -> bool: return t.estado == "fazendo")


## Posição em letras, contando a quebra de cada linha.
func _posicao(linha: int, coluna: int) -> int:
	var n := coluna
	for i in linha:
		n += _texto.get_line(i).length() + 1
	return n


func _marcou() -> void:
	if not _texto.has_selection():
		_de = 0
		_ate = 0
	else:
		_de = _posicao(_texto.get_selection_from_line(), _texto.get_selection_from_column())
		_ate = _posicao(_texto.get_selection_to_line(), _texto.get_selection_to_column())
		falhar("")
	_dizer()


func _dizer() -> void:
	var l: Array = _missao().get("trechos", [])
	if _fazendo():
		_estado.text = "O agente está reescrevendo o trecho…"
	elif _ate > _de:
		_estado.text = "Trecho marcado: “%s”" % Estado.curto(_texto.get_selected_text(), 120)
	elif not l.is_empty() and l[-1].estado == "falhou":
		_estado.text = "Não deu certo: " + str(l[-1].aviso)
	elif not l.is_empty() and l[-1].estado == "feito":
		_estado.text = "Ajuste feito: “%s”. %s" % [Estado.curto(l[-1].pedido, 80), l[-1].aviso]
	else:
		_estado.text = "Nenhum trecho marcado ainda."


func _atualizar() -> void:
	var m := _missao()
	if m.get("id") != _id or hash([m.resultado, m.get("trechos")]) == _antes:
		return
	_antes = hash([m.resultado, m.get("trechos")])
	if _texto.text != str(m.resultado):
		_texto.text = str(m.resultado)
		_de = 0
		_ate = 0
	_desfazer.disabled = _fazendo() or not m.get("trechos", []).any(func(t: Dictionary) -> bool: return t.estado == "feito")
	_dizer()


func _mandar(pedido: String) -> bool:
	if _ate <= _de:
		falhar("Marque antes o trecho no texto.")
		return false
	if _fazendo():
		falhar("Espere o ajuste anterior terminar.")
		return false
	return await _mostrar(await e.programa.pedir("POST", "/v1/missoes/%d/trechos" % _id, {"de": _de, "ate": _ate, "texto": _texto.get_selected_text(), "pedido": pedido}))


func _mostrar(r: Programa.Resposta) -> bool:
	if not is_inside_tree():
		return r.certo()
	falhar(r.erro)
	if r.certo():
		var m := await e.programa.pedir("GET", "/v1/missoes/%d" % _id)
		if m.certo() and is_inside_tree():
			if e.missao.get("id") == _id:
				e.missao = m.dados
			if e.detalhe.get("id") == _id:
				e.detalhe = m.dados
			e.avisar()
	return r.certo()
