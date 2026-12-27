class_name SeletorDeQualidade
extends VBoxContainer
## Baixa, Média ou Ultra, com o que muda em cada uma. Vale na hora.

signal quer_reabrir

var e: Estado
var _botoes := {}
var _dica := Ui.paragrafo("", 13, Ui.SUAVE)
var _reabrir: Button
var _escuro: bool


func _init(estado: Estado, escuro := false) -> void:
	e = estado
	_escuro = escuro
	add_theme_constant_override("separation", 6)
	var linha := Ui.linha([], 6)
	for n: String in Qualidade.NIVEIS:
		var b := Ui.chip(Qualidade.NIVEIS[n].nome, false, _escolher.bind(n))
		b.tooltip_text = Qualidade.NIVEIS[n].dica
		_botoes[n] = b
		linha.add_child(b)
	add_child(linha)
	if escuro:
		_dica.add_theme_color_override("font_color", Color(Ui.PAPEL, 0.85))
	add_child(_dica)
	_reabrir = Ui.botao("Reabrir agora para o Ultra completo", quer_reabrir.emit, "Verde", "Fecha e abre o programa usando a placa NVIDIA")
	_reabrir.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(_reabrir)
	e.mudou.connect(mostrar)
	mostrar()


func _escolher(n: String) -> void:
	await e.mudar_pref({"qualidade": n})
	mostrar()


func mostrar() -> void:
	var n := Qualidade.de(e)
	for k: String in _botoes:
		(_botoes[k] as Button).set_pressed_no_signal(k == n)
	var falta := n == "ultra" and RenderingServer.get_current_rendering_method() != "forward_plus"
	_dica.text = Qualidade.NIVEIS[n].dica
	if falta:
		_dica.text += " A parte da NVIDIA ainda não está ligada: ela pede reabrir o programa com o notebook na tomada."
	# Só há o que reabrir onde alguém ouve o pedido, na tela inicial.
	_reabrir.visible = falta and not quer_reabrir.get_connections().is_empty()
