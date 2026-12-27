class_name TelaRotinas
extends Dialogo
## Pedidos com hora marcada.

const DIAS := ["dom", "seg", "ter", "qua", "qui", "sex", "sáb"]
var e: Estado
var _lista := Ui.coluna([], 12)
var _antes := 0


func _init(estado: Estado) -> void:
	super("Rotinas", 720)
	e = estado
	corpo.add_child(Ui.paragrafo("A equipe faz sozinha, na hora marcada. O programa precisa estar aberto, e pode ficar minimizado. Cada vez gasta do seu plano como um pedido normal.", 14, Ui.SUAVE))
	corpo.add_child(_lista)
	pe.add_child(Ui.botao("Fechar", fechar, "Leve"))
	pe.add_child(Ui.botao("Nova rotina", _editar.bind({})))
	e.mudou.connect(_atualizar)
	_carregar()


func _carregar() -> void:
	_certo(await e.carregar_rotinas())
	_antes = 0
	_atualizar()


func _certo(foi: bool) -> bool:
	falhar("" if foi else e.aviso)
	if not foi:
		e.aviso = ""
	return foi


static func dias(d: int) -> String:
	if d == 127:
		return "Todo dia"
	if d == 62:
		return "Segunda a sexta"
	var l := []
	for i in [1, 2, 3, 4, 5, 6, 0]:
		if d >> i & 1:
			l.append(DIAS[i])
	var t := ", ".join(l)
	return t.left(1).to_upper() + t.substr(1)


func _atualizar() -> void:
	var agora := hash(e.rotinas)
	if agora == _antes:
		return
	_antes = agora
	Ui.limpar(_lista)
	if e.rotinas.is_empty():
		_lista.add_child(Ui.paragrafo("Nenhuma ainda. Exemplo: toda segunda às 09:00, pesquisar os concorrentes e deixar um relatório na estante."))
	for r: Dictionary in e.rotinas:
		var liga := CheckButton.new()
		liga.set_pressed_no_signal(r.ativa)
		liga.tooltip_text = "Desligar esta rotina" if r.ativa else "Ligar esta rotina"
		liga.toggled.connect(func(v: bool) -> void:
			if not _certo(await e.salvar_rotina(r, {"ativa": v})) and is_instance_valid(liga):
				liga.set_pressed_no_signal(not v))
		var quem: String = "Equipe" if r.tipo == "equipe" else (r.agente if r.get("agente") else "Ninguém")
		var texto := Ui.coluna([Ui.paragrafo(Estado.curto(r.pedido, 120), 15, Ui.TINTA, 700),
			Ui.paragrafo("%s às %s, para: %s" % [dias(r.dias), r.hora, quem], 14)], 1)
		if r.get("proxima_em"):
			texto.add_child(Ui.paragrafo("Próxima vez: " + Ui.quando(r.proxima_em), 13, Ui.SUAVE))
		if r.get("perdida_em"):
			texto.add_child(Ui.paragrafo("Não rodou em %s. %s" % [Ui.quando(r.perdida_em), r.aviso if r.aviso else "O programa estava fechado ou a equipe, ocupada."], 13, Ui.TOMATE))
		elif r.aviso:
			texto.add_child(Ui.paragrafo(r.aviso, 13, Ui.TOMATE))
		_lista.add_child(Ui.linha([liga, Ui.esticar(texto), Ui.botao("Fazer agora", _agora.bind(r), "Leve"),
			Ui.botao("Editar", _editar.bind(r), "Leve", "Editar a rotina"), Ui.botao("×", _tirar.bind(r), "Leve", "Apagar a rotina")], 6))


func _agora(r: Dictionary) -> void:
	if _certo(await e.rodar_rotina(r)):
		fechar()


func _tirar(r: Dictionary) -> void:
	if await Dialogo.confirmar(get_parent(), "Apagar esta rotina?", Estado.curto(r.pedido, 160), "Apagar"):
		_certo(await e.tirar_rotina(r))


func _editar(r: Dictionary) -> void:
	var d := Dialogo.new("Editar rotina" if r else "Nova rotina", 600)
	var pedido := Ui.campo(str(r.get("pedido", "")), "O que fazer? Ex.: Pesquise os preços dos concorrentes e deixe um relatório na estante.", 4)
	var hora: LineEdit = Ui.campo(str(r.get("hora", "09:00")), "09:00")
	hora.max_length = 5
	hora.custom_minimum_size.x = 90
	hora.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var marcados := [int(r.get("dias", 2))]
	var semana := Ui.fluxo([])
	for i in [1, 2, 3, 4, 5, 6, 0]:
		var b := Ui.botao(DIAS[i], func() -> void: pass, "Chip")
		b.toggle_mode = true
		b.set_pressed_no_signal(marcados[0] >> i & 1)
		b.toggled.connect(func(v: bool) -> void: marcados[0] = marcados[0] | 1 << i if v else marcados[0] & ~(1 << i))
		semana.add_child(b)
	# Zero é a equipe toda; -1, ninguém ainda.
	var quem := [int(r.agente_id) if r.get("agente_id") else (-1 if r.get("tipo") == "agente" else 0)]
	var para := Ui.fluxo([])
	var opcoes := []
	if e.agentes.any(func(a: Agente) -> bool: return a.coordena) and e.agentes.size() > 1:
		opcoes.append(["Equipe", 0])
	for a in e.agentes:
		opcoes.append([a.nome, a.id])
	if not opcoes.any(func(o: Array) -> bool: return o[1] == quem[0]):
		# Quem saiu da sala não vira equipe sozinho: a pessoa escolhe.
		quem[0] = -1 if r or opcoes.is_empty() else opcoes[0][1]
	for o: Array in opcoes:
		var b := Ui.chip(o[0], o[1] == quem[0], func() -> void: quem[0] = o[1])
		b.pressed.connect(func() -> void:
			for x: Button in para.get_children():
				x.set_pressed_no_signal(x == b))
		para.add_child(b)
	d.corpo.add_child(Ui.com_nome("Pedido", pedido))
	d.corpo.add_child(Ui.com_nome("Para quem", para))
	d.corpo.add_child(Ui.linha([Ui.com_nome("Hora", hora), Ui.esticar(Ui.com_nome("Dias", semana))], 18))
	d.corpo.add_child(Ui.paragrafo("Sem você por perto, um pedido de permissão espera 25 minutos e é negado. Depois de criar, use \"Fazer agora\" uma vez e escolha \"Sempre\" no que quiser liberar.", 13, Ui.SUAVE))
	var salvar := Ui.botao("Salvar" if r else "Criar", func() -> void: pass)
	salvar.pressed.connect(func() -> void:
		if quem[0] < 0:
			d.falhar("Escolha para quem é a rotina.")
			return
		salvar.disabled = true
		var foi := await e.salvar_rotina(r, {"pedido": pedido.text, "hora": hora.text.strip_edges(), "dias": marcados[0],
			"tipo": "agente" if quem[0] else "equipe", "agente_id": quem[0] if quem[0] else null})
		salvar.disabled = false
		if foi:
			d.fechar()
			return
		d.falhar(e.aviso)
		e.aviso = "")
	d.pe.add_child(Ui.botao("Cancelar", d.fechar, "Leve"))
	d.pe.add_child(salvar)
	get_parent().add_child(d)
	pedido.grab_focus()
