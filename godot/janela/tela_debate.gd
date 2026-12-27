class_name TelaDebate
extends TelaReuniao
## Dois agentes defendem lados opostos na mesa de vidro, e um terceiro decide.

var _lados: Array[OptionButton] = []
var _defende: Array[LineEdit] = []
var _juiz: OptionButton
var _replica := true


func _titulo() -> String:
	return "Debate na mesa de vidro"


func _comeca_nova() -> bool:
	return not e.reuniao.get("debate", false)


func _limpar() -> void:
	super()
	_lados.clear()
	_defende.clear()
	_juiz = null


func _lista(marcado: int) -> OptionButton:
	var o := OptionButton.new()
	o.fit_to_longest_item = false
	o.clip_text = true
	for a in e.agentes:
		o.add_item(a.nome, a.id)
	o.select(mini(marcado, o.item_count - 1))
	o.item_selected.connect(func(_i: int) -> void: _contar())
	return Ui.esticar(o)


func _formulario() -> void:
	_limpar()
	corpo.add_child(Ui.paragrafo("Para quando você está em dúvida entre dois caminhos: cada lado defende o seu, um responde ao outro, e o juiz dá o veredito.", 14, Ui.SUAVE))
	_assunto = Ui.campo("", "Ex.: Lançar agora ou esperar o Natal?", 2)
	_assunto.text_changed.connect(_contar)
	corpo.add_child(Ui.com_nome("Assunto", _assunto))
	if e.agentes.size() < 3:
		corpo.add_child(Ui.paragrafo("O debate precisa de três pessoas: duas para defender e uma para julgar. Ponha mais gente em Editar sala, na aba Equipe.", 15, Ui.TINTA, 650))
	else:
		var dois := Ui.linha([], 12)
		for i in 2:
			var quem := _lista(i + 1)
			quem.tooltip_text = "Quem defende o lado " + ["azul", "vermelho"][i]
			var o_que := Ui.campo("", ["A favor", "Contra"][i])
			o_que.tooltip_text = "O que o lado %s defende" % ["azul", "vermelho"][i]
			_lados.append(quem)
			_defende.append(o_que)
			dois.add_child(TelaDaSala.quadradinho(Ui.coluna([Ui.linha([Ui.bolinha([Color("2e86de"), Color("e8432e")][i], 8), Ui.rotulo("Lado " + ["azul", "vermelho"][i], 15, 800)]), quem, o_que], 7),
				[Color("dcebfb"), Color("ffe0d9")][i]))
		corpo.add_child(dois)
		_juiz = _lista(0)
		_juiz.tooltip_text = "Quem dá o veredito"
		corpo.add_child(Ui.com_nome("Juiz: ouve os dois e decide", _juiz))
		var ritmo := Ui.fluxo([])
		for par: Array in [["Com réplica", true], ["Rápido", false]]:
			ritmo.add_child(TelaUso._opcao(ritmo, par[0], _replica == par[1], "r", func() -> void:
				_replica = par[1]
				_contar()))
		corpo.add_child(Ui.com_nome("Ritmo", ritmo))
	_custo = Ui.paragrafo("", 14, Ui.SUAVE)
	corpo.add_child(_custo)
	pe.add_child(Ui.botao("Cancelar", fechar, "Leve"))
	_chamar = Ui.botao("Começar o debate", _comecar, "Verde")
	pe.add_child(_chamar)
	_contar()


func _contar() -> void:
	if not _juiz:
		_chamar.disabled = true
		return
	var tres := [_lados[0].get_selected_id(), _lados[1].get_selected_id(), _juiz.get_selected_id()]
	var pode: bool = tres[0] != tres[1] and tres[1] != tres[2] and tres[0] != tres[2]
	if e.em_missao() or e.em_reuniao():
		_custo.text = "A equipe está ocupada. Espere ela terminar."
	elif not pode:
		_custo.text = "Escolha três pessoas diferentes."
	else:
		var n := 5 if _replica else 3
		var gratis: bool = e.projeto.get("ajuda_gratuita", false) and not e.projeto.get("privado", true)
		_custo.text = "Usa %d pedidos gratuitos." % n if gratis else "Gasta %d mensagens do seu plano." % n
	_chamar.disabled = not pode or e.em_missao() or e.em_reuniao() or _assunto.text.strip_edges().is_empty()


func _pedir() -> bool:
	var lado := func(i: int) -> Dictionary: return {"agente": _lados[i].get_selected_id(), "defende": _defende[i].text.strip_edges()}
	return await e.chamar_debate({"assunto": _assunto.text.strip_edges(), "lado_a": lado.call(0), "lado_b": lado.call(1), "juiz": _juiz.get_selected_id(), "replica": _replica})
