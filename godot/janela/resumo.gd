class_name TelaResumo
extends Dialogo
## O dia da sala: o que cada um fez, o que ficou pendente e o que foi usado. E o relatório da semana.

const _FEZ := {"entregou": "Entregou: %s", "conferiu": "Conferiu e aprovou: %s", "devolveu": "Conferiu e devolveu: %s",
	"reuniao": "Participou da reunião: %s", "concluiu": "Concluiu a missão: %s", "respondeu": "Respondeu: %s", "falhou": "Deu erro: %s"}
const _MOSTRA := 6
var e: Estado
var _dia := ""
var _titulo := Ui.rotulo("", 17, 800)
var _antes := Ui.botao("‹", _andar.bind(-1), "Leve", "Dia anterior")
var _depois: Button
var _tudo := Ui.coluna([], 14)
var _abertos := {}
var _na_semana := false
var _atras := 0
var _semana := {}
var _modos: Array[Button] = []


func _init(estado: Estado) -> void:
	super("Resumo", 720)
	e = estado
	_depois = Ui.botao("›", _andar.bind(1), "Leve", "Dia seguinte")
	for i in 2:
		_modos.append(Ui.chip(["Dia", "Semana"][i], i == 0, _modo.bind(i == 1)))
	corpo.add_child(Ui.linha([_modos[0], _modos[1]], 6))
	_titulo.custom_minimum_size.x = 190
	_titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	corpo.add_child(Ui.linha([_antes, _titulo, _depois]))
	corpo.add_child(_tudo)
	pe.add_child(Ui.botao("Copiar", func() -> void: DisplayServer.clipboard_set(_em_texto()), "Leve"))
	pe.add_child(Ui.botao("Explicar para mim", _explicar, "Verde", "Um agente professor explica este resumo. Usa uma mensagem do modelo."))
	pe.add_child(Ui.botao("Fechar", fechar))
	_carregar()


func _modo(semana: bool) -> void:
	_na_semana = semana
	for i in 2:
		_modos[i].set_pressed_no_signal(i == int(semana))
	_antes.tooltip_text = "Semana anterior" if semana else "Dia anterior"
	_depois.tooltip_text = "Semana seguinte" if semana else "Dia seguinte"
	_carregar()


func _andar(dias: int) -> void:
	if _na_semana:
		_atras = maxi(0, _atras - dias)
		_carregar()
		return
	if e.resumo.is_empty():
		return
	_dia = Time.get_date_string_from_unix_time(Time.get_unix_time_from_datetime_string(e.resumo.dia) + dias * 86400)
	_abertos.clear()
	_carregar()


func _carregar() -> void:
	if _na_semana:
		var s := await e.ler_semana(_atras)
		if s.is_empty():
			falhar(e.aviso)
			e.aviso = ""
		elif _na_semana:
			falhar("")
			_semana = s
			_mostrar_semana()
		return
	if not await e.carregar_resumo(_dia):
		falhar(e.aviso)
		e.aviso = ""
		return
	falhar("")
	_mostrar()


static func _frase(f: Dictionary) -> String:
	return _FEZ[f.tipo] % Estado.curto(f.texto, 110)


static func _pendente(p: Dictionary) -> String:
	var t := Estado.curto(p.texto, 110)
	match p.tipo:
		"permissao": return "%s espera a sua permissão" % t
		"fila": return ("Trabalhando em: %s" if p.estado == "rodando" else "Na fila: %s") % t
		"rotina": return "A rotina não rodou: %s" % t
	var nome := "Reunião" if p.tipo == "reuniao" else "Missão"
	return "%s %s: %s" % [nome, {"ativa": "em andamento", "parada": "parada", "interrompida": "interrompida", "erro": "parou com um problema"}.get(p.estado, p.estado), t]


func _uso() -> String:
	var r := e.resumo
	var l := ["1 mensagem do seu plano" if r.do_plano == 1 else "%d mensagens do seu plano" % r.do_plano]
	if r.gratuitos:
		l.append("%d com modelos gratuitos" % r.gratuitos)
	if r.get("externas"):
		l.append("%d com as suas outras contas de IA" % r.externas)
	if r.arquivos:
		l.append("1 arquivo na estante" if r.arquivos == 1 else "%d arquivos na estante" % r.arquivos)
	var t := ", ".join(l) + "."
	var uso = Estado._dic(Estado._dic(e.limites.get("unifiedWindows")).get("five_hour")).get("utilization")
	if r.hoje and uso != null:
		t += " O limite de 5 horas está em %d%%." % roundi(uso * 100)
	return t


func _data() -> String:
	var p: PackedStringArray = e.resumo.dia.split("-")
	return ("Hoje, %s/%s" if e.resumo.hoje else "%s/%s/" + p[0]) % [p[2], p[1]]


func _mostrar() -> void:
	var r := e.resumo
	_titulo.text = _data()
	_depois.disabled = r.hoje
	Ui.limpar(_tudo)
	_tudo.add_child(Ui.paragrafo(_uso(), 15, Ui.SUAVE))
	if not r.pendentes.is_empty():
		var c := Ui.coluna([Ui.rotulo("Pendente", 16, 800)], 4)
		for p: Dictionary in r.pendentes:
			var l := Ui.linha([Ui.paragrafo(_pendente(p), 14)])
			if p.estado in ["parada", "interrompida", "erro"]:
				var b := Ui.botao("Continuar", _continuar.bind(p), "Leve", "Retoma de onde parou")
				b.disabled = e.em_missao() or e.em_reuniao()
				l.add_child(b)
			c.add_child(l)
		var caixa := PanelContainer.new()
		caixa.add_theme_stylebox_override("panel", Ui.caixa(Color("fdeeb8"), 12, Vector2(14, 11)))
		caixa.add_child(c)
		_tudo.add_child(caixa)
	var alguem := false
	for a: Dictionary in r.agentes:
		if a.feitos.is_empty():
			continue
		alguem = true
		var nome: String = a.nome if a.get("nome") else "Quem já saiu da sala"
		var c := Ui.coluna([Ui.rotulo(nome, 16, 800)], 3)
		var todos: bool = _abertos.get(nome, false)
		for f: Dictionary in a.feitos if todos else a.feitos.slice(0, _MOSTRA):
			c.add_child(Ui.paragrafo("%s  %s" % [Ui.quando(f.quando).right(5), _frase(f)], 14, Ui.TOMATE if f.tipo == "falhou" else Ui.TINTA))
		if a.feitos.size() > _MOSTRA and not todos:
			var b := Ui.botao("Mostrar mais %d" % (a.feitos.size() - _MOSTRA), func() -> void:
				_abertos[nome] = true
				_mostrar(), "Leve")
			b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			c.add_child(b)
		_tudo.add_child(c)
	if not alguem:
		_tudo.add_child(Ui.paragrafo("Ninguém entregou nada ainda hoje." if r.hoje else "Ninguém trabalhou nesse dia."))


func _explicar() -> void:
	var texto := _em_texto()
	if texto.is_empty():
		return
	if await e.pedir_ao_professor(texto):
		fechar()
		return
	falhar(e.aviso)
	e.aviso = ""


func _continuar(p: Dictionary) -> void:
	if await e.continuar_missao(p.missao_id):
		fechar()
		return
	falhar(e.aviso)
	e.aviso = ""


static func _curta(dia: String) -> String:
	return "%s/%s" % [dia.substr(8, 2), dia.substr(5, 2)]


static func _plural(n: int, um: String, muitos: String) -> String:
	return "%d %s" % [n, um if n == 1 else muitos]


static func _total(s: Dictionary, campo: String) -> float:
	var t := 0.0
	for a: Dictionary in s.agentes:
		t += float(a[campo])
	return t


static func _linhas_da_semana(s: Dictionary) -> PackedStringArray:
	var custo := _total(s, "custo")
	var l := PackedStringArray([
		"%s, %s, %s." % [_plural(int(_total(s, "mensagens")), "mensagem", "mensagens"), _plural(int(_total(s, "entregas")), "tarefa entregue", "tarefas entregues"), _plural(int(s.missoes), "missão concluída", "missões concluídas")],
		"Gasto estimado: US$ %.2f (no plano não é cobrado; serve para comparar)." % custo])
	if float(s.custo_anterior) > 0:
		var muda := roundi((custo / float(s.custo_anterior) - 1) * 100)
		l.append("Na semana anterior: US$ %.2f (%s)." % [s.custo_anterior, "igual" if muda == 0 else "esta usou %d%% %s" % [absi(muda), "a mais" if muda > 0 else "a menos"]])
	return l


func _mostrar_semana() -> void:
	var s := _semana
	_titulo.text = ("Esta semana" if s.atual else "Semana") + ", %s a %s" % [_curta(s.de), _curta(s.ate)]
	_depois.disabled = s.atual
	Ui.limpar(_tudo)
	for t in _linhas_da_semana(s):
		_tudo.add_child(Ui.paragrafo(t, 15, Ui.SUAVE))
	if s.agentes.is_empty():
		_tudo.add_child(Ui.paragrafo("Ninguém trabalhou nessa semana."))
		return
	# Um risco por dia, de segunda a domingo.
	var maximo := 0.000001
	for d: Variant in s.dias:
		maximo = maxf(maximo, float(d))
	var dias := Ui.coluna([Ui.rotulo("Gasto por dia", 16, 800)], 4)
	for i in 7:
		var nome := Ui.rotulo(["Seg", "Ter", "Qua", "Qui", "Sex", "Sáb", "Dom"][i], 13, 700)
		nome.custom_minimum_size.x = 40
		var barra := ColorRect.new()
		barra.color = Ui.ROXO
		barra.custom_minimum_size = Vector2(maxf(2.0, 420.0 * float(s.dias[i]) / maximo), 12)
		barra.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dias.add_child(Ui.linha([nome, barra, Ui.rotulo("US$ %.2f" % s.dias[i], 12, 600, Ui.SUAVE)], 8))
	_tudo.add_child(dias)
	var quem := Ui.coluna([Ui.rotulo("Por agente", 16, 800)], 4)
	for a: Dictionary in s.agentes:
		var texto := "%s: %s, %s, US$ %.2f" % [a.nome if a.get("nome") else "Sem agente", _plural(int(a.mensagens), "mensagem", "mensagens"), _plural(int(a.entregas), "entrega", "entregas"), a.custo]
		if a.falhas:
			texto += ", %s" % _plural(int(a.falhas), "erro", "erros")
		quem.add_child(Ui.paragrafo(texto, 14))
	_tudo.add_child(quem)


func _em_texto() -> String:
	if _na_semana:
		if _semana.is_empty():
			return ""
		var t := PackedStringArray(["Relatório da sala %s, de %s a %s." % [e.projeto.nome, _curta(_semana.de), _curta(_semana.ate)]])
		t.append_array(_linhas_da_semana(_semana))
		for a: Dictionary in _semana.agentes:
			t.append("- %s: %d mensagens, %d entregas, US$ %.2f" % [a.nome if a.get("nome") else "Sem agente", a.mensagens, a.entregas, a.custo])
		return "\n".join(t)
	if e.resumo.is_empty():
		return ""
	var l := ["Resumo da sala %s. %s" % [e.projeto.nome, _data()], _uso()]
	if not e.resumo.pendentes.is_empty():
		l.append("\nPendente")
		for p: Dictionary in e.resumo.pendentes:
			l.append("- " + _pendente(p))
	for a: Dictionary in e.resumo.agentes:
		if not a.feitos.is_empty():
			l.append("\n" + (a.nome if a.get("nome") else "Quem já saiu da sala"))
			for f: Dictionary in a.feitos:
				l.append("- %s %s" % [Ui.quando(f.quando).right(5), _frase(f)])
	return "\n".join(l)
