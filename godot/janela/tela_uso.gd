class_name TelaUso
extends Dialogo
## O quadro branco de perto: quem gasta mais, por dia, agente e sala. Muda sozinho enquanto a equipe trabalha.

const _SEMANA := ["dom", "seg", "ter", "qua", "qui", "sex", "sáb"]
var e: Estado
var _so_aqui := false
var _antes := 0
var _limites := Ui.coluna([], 8)
var _agora := Ui.coluna([], 4)
var _total := Ui.rotulo("", 26, 800)
var _por_dia := Graficos.Colunas.new()
var _agentes := Ui.coluna([], 11)
var _salas := Ui.coluna([], 11)


func _init(estado: Estado) -> void:
	super("Uso da equipe", 780)
	e = estado
	var filtros := Ui.fluxo([])
	for n: int in [7, 14, 30]:
		filtros.add_child(_opcao(filtros, "%d dias" % n, n == e.uso_dias, "d", func() -> void:
			if not await e.carregar_uso(n):
				falhar("Não deu para ler o uso.")))
	filtros.add_child(Ui.atravessa(Control.new()))
	filtros.get_child(-1).custom_minimum_size.x = 14
	for s in [false, true]:
		filtros.add_child(_opcao(filtros, "Só esta sala" if s else "Todas as salas", not s, "s", func() -> void:
			_so_aqui = s
			_antes = 0
			_atualizar()))
	corpo.add_child(filtros)
	corpo.add_child(_agora)
	corpo.add_child(_limites)
	corpo.add_child(Ui.coluna([_total, Ui.paragrafo("É uma estimativa do quanto isso custaria fora do seu plano. Nada é cobrado: serve para comparar quem gasta mais.", 13, Ui.SUAVE)], 0))
	corpo.add_child(Ui.coluna([Ui.rotulo("Por dia, em dólares", 16, 800), _por_dia], 2))
	corpo.add_child(Ui.coluna([Ui.rotulo("Por agente", 16, 800), _agentes], 8))
	corpo.add_child(Ui.coluna([Ui.rotulo("Por sala", 16, 800), Ui.paragrafo("A linha tracejada é o teto. Ao chegar nele, a sala para e avisa você.", 13, Ui.SUAVE), _salas], 8))
	pe.add_child(Ui.botao("Fechar", fechar))
	e.mudou.connect(_atualizar)
	_atualizar()
	e.carregar_uso()


static func _opcao(onde: Control, texto: String, ligada: bool, grupo: String, acao: Callable) -> Button:
	var b := Ui.chip(texto, ligada, acao)
	b.set_meta("grupo", grupo)
	b.pressed.connect(func() -> void:
		for o: Control in onde.get_children():
			if o is Button and o.get_meta("grupo") == grupo:
				o.set_pressed_no_signal(o == b))
	return b


static func _dia(iso: String) -> String:
	return "%s/%s" % [iso.substr(8, 2), iso.substr(5, 2)]


static func _falta(quando: Variant) -> String:
	if not (quando is int or quando is float) or quando - Time.get_unix_time_from_system() > 8 * 86400:
		return ""
	@warning_ignore("integer_division")
	var m := maxi(int(quando - Time.get_unix_time_from_system()) / 60, 0)
	@warning_ignore("integer_division")
	return ", renova em %d h %02d min" % [m / 60, m % 60] if m < 1440 else ", renova em %d dias" % (m / 1440)


static func _pedidos(n: int) -> String:
	return "1 pedido" if n == 1 else "%d pedidos" % n


func _atualizar() -> void:
	if e.uso.is_empty():
		return
	var agora := hash([e.uso, e.limites, _so_aqui, e.projeto.get("id")])
	if agora == _antes:
		return
	_antes = agora
	var daqui := func(x: Dictionary) -> bool: return not _so_aqui or x.projeto_id == e.projeto.get("id")
	Ui.limpar(_agora)
	var nomes := {}
	for s: Dictionary in e.uso.salas:
		nomes[s.id] = s.nome
	var rodando: Array = e.uso.rodando.filter(daqui)
	if rodando.is_empty():
		_agora.add_child(Ui.linha([Ui.bolinha(Color("cfc6e2"), 6), Ui.paragrafo("Ninguém trabalhando agora.", 14, Ui.SUAVE)]))
	for r: Dictionary in rodando:
		_agora.add_child(Ui.linha([Ui.bolinha(Ui.VERDE, 6), Ui.paragrafo("%s está trabalhando em %s, com %s" % [r.agente if r.get("agente") else "Um agente", nomes.get(r.projeto_id, "outra sala"),
			Estado.nome_do_modelo(str(r.modelo))], 14, Ui.TINTA, 600)]))
	Ui.limpar(_limites)
	for par: Array in [["five_hour", "Limite de 5 horas"], ["seven_day", "Limite da semana"]]:
		var v: Variant = e.limite(par[0])
		if v == null:
			continue
		var cor := Ui.TOMATE if v >= 0.9 else (Color("e08a00") if v >= 0.7 else Ui.VERDE)
		_limites.add_child(Ui.coluna([Ui.paragrafo("%s: %d%% usado%s" % [par[1], roundi(v * 100), _falta(Estado._dic(e.limites.unifiedWindows[par[0]]).get("resetsAt"))], 14, Ui.TINTA, 650), Graficos.Barra.new(v, 1, 0, cor)], 3))
	# Por dia.
	var dias := {}
	var quantos := {}
	for d: Dictionary in e.uso.por_dia.filter(daqui):
		dias[d.dia] = dias.get(d.dia, 0.0) + d.custo_usd
		quantos[d.dia] = quantos.get(d.dia, 0) + d.pedidos
	var total := 0.0
	var colunas := []
	for d: String in e.uso.dias:
		var v: float = dias.get(d, 0.0)
		total += v
		var nome: String = _dia(d)
		if d == e.uso.dias[-1]:
			nome = "hoje"
		elif e.uso.dias.size() <= 7:
			nome = _SEMANA[Time.get_datetime_dict_from_datetime_string(d, true).weekday]
		colunas.append({"nome": nome, "valor": v, "dica": "%s\n%s\n%s" % [_dia(d), Graficos.dinheiro(v), _pedidos(quantos.get(d, 0))]})
	_por_dia.dados = colunas
	_total.text = "%s em %d dias" % [Graficos.dinheiro(total), e.uso.dias.size()]
	# Por agente.
	Ui.limpar(_agentes)
	var lista: Array = e.uso.agentes.filter(daqui)
	lista.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.custo_usd > b.custo_usd or (a.custo_usd == b.custo_usd and a.pedidos > b.pedidos))
	if lista.is_empty():
		_agentes.add_child(Ui.paragrafo("Ninguém trabalhou nesses dias.", 14, Ui.SUAVE))
	for a: Dictionary in lista:
		var conta := [_pedidos(a.pedidos)]
		if a.gratuitos:
			conta.append("%d de graça" % a.gratuitos)
		if a.get("externas"):
			conta.append("%d em outras IAs" % a.externas)
		if a.economizados:
			conta.append("%d no modo econômico" % a.economizados)
		conta.append("%d tokens" % a.tokens if a.tokens < 1000 else ("%.1f mil tokens" % (a.tokens / 1000.0)).replace(".", ","))
		var nome: String = a.nome if a.get("nome") else ("Quem já saiu" if a.get("agente_id") else "Conversas sem agente")
		if not _so_aqui and nomes.size() > 1:
			nome += " (%s)" % nomes.get(a.projeto_id, "outra sala")
		_agentes.add_child(_linha(nome, ", ".join(conta), a.custo_usd, lista[0].custo_usd))
	# Por sala.
	Ui.limpar(_salas)
	var salas: Array = e.uso.salas.filter(func(s: Dictionary) -> bool: return not _so_aqui or s.id == e.projeto.get("id"))
	var maior := 0.0
	for s: Dictionary in salas:
		maior = maxf(maior, maxf(s.gasto_usd, s.teto_usd))
	for s: Dictionary in salas:
		var cheia: bool = s.teto_usd > 0 and s.gasto_usd >= s.teto_usd
		var texto := "Sem teto. Gasto na semana" if s.teto_usd <= 0 else "Teto de %s por %s%s" % [Graficos.dinheiro(s.teto_usd), s.teto_periodo, ". Chegou ao limite e parou" if cheia else ""]
		_salas.add_child(_linha(s.nome, texto, s.gasto_usd, maior, s.teto_usd, Ui.TOMATE if cheia else Graficos.COR,
			Ui.botao("Teto", func() -> void: get_parent().add_child(teto(e, s)), "Leve", "Mudar o teto de " + s.nome)))


static func _linha(nome: String, conta: String, valor: float, maior: float, limite := 0.0, cor := Graficos.COR, botao: Control = null) -> Control:
	var n := Ui.paragrafo(nome, 15, Ui.TINTA, 700)
	n.autowrap_mode = TextServer.AUTOWRAP_OFF
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var v := Ui.rotulo(Graficos.dinheiro(valor), 15, 700)
	var topo := Ui.linha([n, v])
	if botao:
		topo.add_child(botao)
	return Ui.coluna([topo, Graficos.Barra.new(valor, maior, limite, cor), Ui.paragrafo(conta, 13, Ui.SUAVE)], 2)


## Escolhe até quanto a sala pode gastar.
static func teto(e: Estado, s: Dictionary) -> Dialogo:
	var d := Dialogo.new("Teto de gasto: " + str(s.nome), 480)
	var escolha := ["" if s.teto_usd <= 0 else str(s.teto_periodo)]
	var valor: LineEdit = Ui.campo("" if s.teto_usd <= 0 else ("%.2f" % s.teto_usd).replace(".", ","), "Ex.: 2,50")
	var caixa := Ui.com_nome("Até quantos dólares", valor)
	caixa.visible = escolha[0] != ""
	var chips := Ui.fluxo([])
	for par: Array in [["Sem teto", ""], ["Por dia", "dia"], ["Por semana", "semana"]]:
		chips.add_child(_opcao(chips, par[0], par[1] == escolha[0], "p", func() -> void:
			escolha[0] = par[1]
			caixa.visible = par[1] != ""))
	d.corpo.add_child(chips)
	d.corpo.add_child(caixa)
	d.corpo.add_child(Ui.paragrafo("O valor é a mesma estimativa do gráfico, e nada é cobrado. No limite, a sala termina o que já começou, para e avisa. Os agentes gratuitos continuam.", 13, Ui.SUAVE))
	var salvar := Ui.botao("Salvar", func() -> void:
		var texto := valor.text.strip_edges().replace(",", ".")
		if escolha[0] and (not texto.is_valid_float() or texto.to_float() <= 0):
			d.falhar("Escreva um valor maior que zero, como 2,50.")
			return
		if await e.mudar_teto(s.id, texto.to_float() if escolha[0] else 0.0, escolha[0] if escolha[0] else str(s.teto_periodo)):
			d.fechar()
			return
		d.falhar(e.aviso)
		e.aviso = "")
	valor.text_submitted.connect(func(_t: String) -> void: salvar.pressed.emit())
	d.pe.add_child(Ui.botao("Cancelar", d.fechar, "Leve"))
	d.pe.add_child(salvar)
	return d
