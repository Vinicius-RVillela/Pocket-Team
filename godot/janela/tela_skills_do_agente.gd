class_name TelaSkillsDoAgente
extends Dialogo
## As skills de um agente, para marcar e desmarcar.

const MAXIMO := 8
var e: Estado
var a: Agente
var _lista := Ui.coluna([], 8)
var _procura := Ui.campo("", "Procurar")
var _todas: Array = []
var _ligadas: Array = []
var _conta := Ui.paragrafo("", 14, Ui.SUAVE)


func _init(estado: Estado, agente: Agente) -> void:
	super("Skills de " + agente.nome, 720)
	e = estado
	a = agente
	corpo.add_child(Ui.paragrafo("Uma skill ensina um jeito de trabalhar, passo a passo. Para importar ou criar uma, use o botão roxo da sala.", 14, Ui.SUAVE))
	corpo.add_child(_conta)
	corpo.add_child(_procura)
	_procura.text_changed.connect(func(_t: String) -> void: _mostrar())
	corpo.add_child(_lista)
	pe.add_child(Ui.botao("Fechar", fechar))
	_ler()


func _ler() -> void:
	var r := await e.programa.pedir("GET", "/v1/skills")
	if r.certo():
		var l := await e.programa.pedir("GET", "/v1/agentes/%d/skills" % a.id)
		if l.certo():
			_ligadas = l.dados
	if not is_inside_tree():
		return
	falhar(r.erro)
	if r.certo():
		_todas = r.dados
		_mostrar()


func _mostrar() -> void:
	Ui.limpar(_lista)
	_conta.text = "%d de %d ligadas" % [_ligadas.size(), MAXIMO]
	var l := TelaSkills.procurar(_todas, _procura.text)
	# Primeiro as ligadas, depois as suas.
	l.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return [int(x.id not in _ligadas), int(not x.daqui), x.nome.to_lower()] < [int(y.id not in _ligadas), int(not y.daqui), y.nome.to_lower()])
	if l.is_empty():
		_lista.add_child(Ui.paragrafo("Nenhuma skill com esse nome." if _procura.text else "Nenhuma skill ainda.", 15))
	for s: Dictionary in l.slice(0, 40):
		var c := CheckButton.new()
		c.tooltip_text = "Usar a skill " + s.nome
		c.set_pressed_no_signal(s.id in _ligadas)
		c.toggled.connect(_ligar.bind(s))
		var nome: String = s.nome + ("" if s.ativa else " (desativada)")
		_lista.add_child(TelaDaSala.quadradinho(Ui.linha([Ui.esticar(Ui.coluna([Ui.paragrafo(nome, 15, Ui.TINTA, 700), Ui.paragrafo(Estado.curto(s.descricao, 170), 13, Ui.SUAVE)], 0)), c], 6)))
	if l.size() > 40:
		_lista.add_child(Ui.paragrafo("Mais %d. Procure pelo nome." % (l.size() - 40), 13, Ui.SUAVE))


func _ligar(sim: bool, s: Dictionary) -> void:
	var r := await e.programa.pedir("PUT" if sim else "DELETE", TelaSkills.rota(s, a.id))
	if not is_inside_tree():
		return
	falhar(r.erro)
	if r.certo():
		_ligadas.erase(s.id)
		if sim:
			_ligadas.append(s.id)
	_mostrar()
