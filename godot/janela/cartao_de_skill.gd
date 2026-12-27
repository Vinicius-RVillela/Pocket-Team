class_name CartaoDeSkill
extends PanelContainer
## Uma skill na lista. Soltar a foto de um agente aqui faz ele usar esta skill.

signal chegou(agente: int)
signal saiu(agente: int)
signal ativou(sim: bool)
signal quer_excluir

var s: Dictionary
var _em_cima := false
var _normal: StyleBoxFlat
var _alvo: StyleBoxFlat
var _pronto: StyleBoxFlat


## `escolhido`: quem foi clicado na faixa de fotos, para quem não quer arrastar.
func _init(skill: Dictionary, e: Estado, escolhido: Agente) -> void:
	s = skill
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cor := Ui.LILAS if s.ativa else Color("e9e6ee")
	_normal = Ui.caixa(cor, 14, Vector2(14, 11), 2, cor)
	_alvo = Ui.caixa(Color("f6f0ff"), 14, Vector2(14, 11), 2, Color("a77be8"))
	_pronto = Ui.caixa(Color("e5d3ff"), 14, Vector2(14, 11), 2, Color("8b35d6"))
	add_theme_stylebox_override("panel", _normal)
	var chave := CheckButton.new()
	chave.set_pressed_no_signal(s.ativa)
	chave.tooltip_text = ("Desativar a skill %s para todos" if s.ativa else "Ativar a skill %s") % s.nome
	chave.toggled.connect(func(sim: bool) -> void: ativou.emit(sim))
	var topo := Ui.linha([Ui.esticar(Ui.paragrafo(s.nome, 16, Ui.TINTA if s.ativa else Ui.SUAVE, 780)), chave], 4)
	if s.daqui:
		topo.add_child(Ui.botao("Excluir", func() -> void: quer_excluir.emit(), "Perigo", "Excluir a skill " + s.nome))
	var sobre := Ui.paragrafo(Estado.curto(s.descricao, 150) if s.descricao else "Sem descrição: os agentes não sabem quando usar.", 13, Ui.SUAVE)
	sobre.tooltip_text = s.descricao
	sobre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var quem := Ui.fluxo([], 8)
	var fora := 0
	var tem := false
	for x: Dictionary in s.agentes:
		var a := e._agente(int(x.id))
		if a == null:
			fora += 1
			continue
		tem = tem or a == escolhido
		quem.add_child(_rosto(a, x.usa))
	if fora:
		var salas := {}
		for x: Dictionary in s.agentes:
			if e._agente(int(x.id)) == null:
				salas["%s (%s)" % [x.nome, x.sala]] = true
		var mais := Ui.rotulo("e mais %d em outra sala" % fora if fora == 1 else "e mais %d em outras salas" % fora, 13, 600, Ui.SUAVE)
		mais.tooltip_text = ", ".join(salas.keys())
		mais.mouse_filter = Control.MOUSE_FILTER_PASS
		quem.add_child(mais)
	if escolhido and not tem:
		quem.add_child(Ui.botao("Colocar %s aqui" % escolhido.nome, func() -> void: chegou.emit(escolhido.id), "", "Dar a skill %s para %s" % [s.nome, escolhido.nome]))
	elif s.agentes.is_empty():
		quem.add_child(Ui.rotulo("Arraste alguém para cá", 13, 600, Ui.SUAVE))
	add_child(Ui.coluna([topo, sobre, quem], 6))
	_deixar_passar(self)


## O que está dentro não pode segurar a foto que a pessoa solta em cima.
func _deixar_passar(c: Node) -> void:
	for f in c.get_children():
		if f is Control and f.mouse_filter == Control.MOUSE_FILTER_STOP:
			f.mouse_filter = Control.MOUSE_FILTER_PASS
		_deixar_passar(f)


func _rosto(a: Agente, usa: bool) -> Control:
	var b := Ui.fechar(func() -> void: saiu.emit(a.id), "Tirar %s da skill %s" % [a.nome, s.nome])
	var foto := FotoDeAgente.retrato(a, 38)
	var nome := Ui.rotulo(a.nome if usa else "%s (não usa agora)" % a.nome, 13, 650, Ui.TINTA if usa else Ui.SUAVE)
	if not usa:
		foto.modulate = Color(1, 1, 1, 0.45)
		nome.mouse_filter = Control.MOUSE_FILTER_PASS
		nome.tooltip_text = "%s está com %s, e só agentes do Claude usam skills" % [a.nome, Estado.nome_do_modelo(a.modelo)]
	return Ui.linha([foto, nome, b], 4)


func _can_drop_data(_onde: Vector2, d: Variant) -> bool:
	if not (d is Dictionary and d.has("agente")):
		return false
	if not _em_cima:
		_em_cima = true
		add_theme_stylebox_override("panel", _pronto)
	return true


func _drop_data(_onde: Vector2, d: Variant) -> void:
	chegou.emit(int(d.agente))


func _notification(o_que: int) -> void:
	match o_que:
		NOTIFICATION_DRAG_BEGIN:
			var d: Variant = get_viewport().gui_get_drag_data()
			if d is Dictionary and d.has("agente"):
				add_theme_stylebox_override("panel", _alvo)
		NOTIFICATION_DRAG_END:
			_em_cima = false
			add_theme_stylebox_override("panel", _normal)


func _process(_dt: float) -> void:
	if _em_cima and not get_global_rect().has_point(TelaSkills.mao):
		_em_cima = false
		add_theme_stylebox_override("panel", _alvo)
