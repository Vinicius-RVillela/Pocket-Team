class_name TelaSeguranca
extends TelaDaSala
## O que pode dar errado no código: regras deste computador primeiro, um agente depois.

const _GRAVE := {"alta": ["Grave", Ui.TOMATE], "media": ["Média", Color("8a5a00")], "baixa": ["Leve", Ui.SUAVE]}
var _resumo := Ui.paragrafo("", 15, Ui.TINTA, 650)
var _filtros := Ui.fluxo([])
var _lista := Ui.coluna([], 8)
var _quem := OptionButton.new()
var _revisar: Button
var _consertar: Button
var _varrer: Button
var _procurar: Button
var _dados := {}
var _marcados := {}
var _mostra := "aberto"
var _somente_segredos := false
var _revisando: Variant = null


func _init(estado: Estado) -> void:
	super(estado, "Revisão de segurança", 800)
	pe.add_child(Ui.botao("Fechar", fechar, "Leve"))
	if sem_pasta():
		return
	corpo.add_child(Ui.paragrafo("Procura SQL injection, senhas e criptografia fracas, chaves expostas e outras falhas comuns. A varredura é feita neste computador e não gasta IA.", 14, Ui.SUAVE))
	for a in e.agentes:
		if Estado.do_claude(a.modelo):
			_quem.add_item("%s (%s)" % [a.nome, Estado.nome_do_modelo(a.modelo)], a.id)
			if a.nome == "Revisor":
				_quem.select(_quem.item_count - 1)
	_quem.fit_to_longest_item = false
	_quem.custom_minimum_size = Vector2(210, 42)
	_revisar = Ui.botao("Pedir revisão", _pedir_revisao, "Leve", "Um agente lê o código, confere cada achado e procura o que as regras não veem. Gasta o seu limite")
	_varrer = Ui.botao("Varrer agora", _varredura)
	_procurar = Ui.botao("Procurar senhas", _procurar_senhas)
	corpo.add_child(Ui.fluxo([_varrer, _procurar, _quem, _revisar]))
	corpo.add_child(_resumo)
	corpo.add_child(_filtros)
	corpo.add_child(_lista)
	_consertar = Ui.botao("Consertar", _pedir_conserto, "Verde", "Cria uma missão para a equipe corrigir os marcados")
	pe.add_child(_consertar)
	e.mudou.connect(func() -> void:
		if _revisando != null and not (e.missao.get("id") == _revisando and e.em_missao()) and not _lendo:
			_carregar())
	_mostrar()
	_carregar()


var _lendo := false


func _carregar() -> void:
	_lendo = true
	var r := await pedir("GET", "seguranca")
	_lendo = false
	if r and r.certo():
		_guardar(r.dados)


func _guardar(d: Dictionary) -> void:
	_dados = d
	_revisando = d.revisando
	for id: int in _marcados.keys():
		if not d.achados.any(func(a: Dictionary) -> bool: return a.id == id and a.estado == "aberto"):
			_marcados.erase(id)
	_mostrar()


func _varredura() -> void:
	_varrer.disabled = true
	_varrer.text = "Varrendo…"
	var r := await pedir("POST", "seguranca", null, [], 120)
	if not r:
		return
	_varrer.disabled = false
	_varrer.text = "Varrer de novo"
	if r.certo():
		_mostra = "aberto"
		_somente_segredos = false
		_guardar(r.dados)


func _procurar_senhas() -> void:
	_procurar.disabled = true
	_varrer.disabled = true
	_varrer.text = "Varrendo…"
	var r := await pedir("POST", "seguranca", null, [], 120)
	if not r:
		return
	_procurar.disabled = false
	_varrer.disabled = false
	_varrer.text = "Varrer de novo"
	if r.certo():
		_mostra = "aberto"
		_somente_segredos = true
		_guardar(r.dados)


func _mostrar() -> void:
	var por := {"aberto": [], "ignorado": [], "resolvido": []}
	for a: Dictionary in _dados.get("achados", []):
		if _somente_segredos and a.regra != "segredo":
			continue
		por[a.estado].append(a)
	_revisar.disabled = _revisando != null or _quem.item_count == 0
	_revisar.text = "Revisando…" if _revisando != null else "Pedir revisão"
	if not _dados.get("em"):
		_resumo.text = "Ainda não foi varrido." if _dados else "Abrindo…"
	else:
		var graves: int = por.aberto.filter(func(a: Dictionary) -> bool: return a.gravidade == "alta" and a.parecer != "falso").size()
		_resumo.text = "Nada encontrado pelas regras. Isso não garante que está seguro: elas só veem falhas conhecidas." if por.aberto.is_empty() else \
			"%d para olhar%s." % [por.aberto.size(), ", sendo %d %s" % [graves, "grave" if graves == 1 else "graves"] if graves else ""]
		if _dados.has("arquivos"):
			_resumo.text += " 1 arquivo lido." if _dados.arquivos == 1 else " %d arquivos lidos." % _dados.arquivos
			if _dados.cortou:
				_resumo.text += " Uma parte ficou de fora, por ser muita coisa ou por não abrir."
	Ui.limpar(_filtros)
	_filtros.visible = not (por.ignorado.is_empty() and por.resolvido.is_empty())
	for f: Array in [["aberto", "Para olhar"], ["ignorado", "Ignorados"], ["resolvido", "Resolvidos"]]:
		var b := Ui.chip("%s: %d" % [f[1], por[f[0]].size()], _mostra == f[0], func() -> void:
			_mostra = f[0]
			_mostrar())
		_filtros.add_child(b)
	Ui.limpar(_lista)
	for a: Dictionary in por[_mostra]:
		_lista.add_child(_achado(a))
	_contar()


func _contar() -> void:
	var n := _marcados.size()
	_consertar.visible = n > 0
	_consertar.text = "Consertar 1" if n == 1 else "Consertar %d" % n
	_consertar.disabled = n > 30


func _achado(a: Dictionary) -> Control:
	var g: Array = _GRAVE[a.gravidade]
	var titulo := Ui.paragrafo(a.titulo, 15, Ui.TINTA, 700)
	var topo := Ui.linha([Ui.esticar(Ui.coluna([titulo, Ui.linha([Ui.rotulo(g[0], 13, 800, g[1]), Ui.esticar(Ui.paragrafo("%s, linha %d" % [a.arquivo, a.linha], 13, Ui.SUAVE))], 8)], 0))], 6)
	var falso: bool = a.parecer == "falso"
	if a.estado == "aberto":
		var c := CheckBox.new()
		c.tooltip_text = "Marcar: %s em %s" % [a.titulo, a.arquivo]
		c.set_pressed_no_signal(_marcados.has(a.id))
		c.toggled.connect(func(v: bool) -> void:
			if v:
				_marcados[a.id] = true
			else:
				_marcados.erase(a.id)
			_contar())
		topo.add_child(c)
		topo.move_child(c, 0)
	if a.estado != "resolvido":
		var ignorar: bool = a.estado == "aberto"
		topo.add_child(Ui.botao("Ignorar" if ignorar else "Olhar de novo", func() -> void:
			var r := await pedir("PATCH", "/v1/achados/%d" % a.id, {"ignorar": ignorar})
			if r and r.certo():
				_carregar(), "Leve", ("Ignorar: %s em %s" if ignorar else "Olhar de novo: %s em %s") % [a.titulo, a.arquivo]))
	var c := Ui.coluna([topo], 5)
	if a.trecho and a.regra != "segredo":
		var t := Ui.texto_livre(a.trecho, 13)
		t.add_theme_font_override("normal_font", Ui.letra(0))
		c.add_child(t)
	if a.regra == "agente":
		c.add_child(Ui.paragrafo("Achado por um agente, lendo o código.", 13, Ui.SUAVE, 600))
	elif a.parecer:
		c.add_child(Ui.texto_livre(("Um agente conferiu e acha que é alarme falso: " if falso else "Um agente conferiu e confirma: ") + a.motivo, 14, Ui.VERDE if falso else Ui.TOMATE, 600))
	c.add_child(Ui.texto_livre(a.porque, 14))
	c.add_child(Ui.texto_livre("Como corrigir: " + a.como, 14, Ui.SUAVE))
	return quadradinho(c)


func _pedir_revisao() -> void:
	var r := await pedir("POST", "seguranca/revisar", {"agente_id": _quem.get_selected_id()})
	if r and r.certo():
		await e._recarregar_sessoes()
		if is_inside_tree():
			_carregar()


func _pedir_conserto() -> void:
	var r := await pedir("POST", "seguranca/consertar", {"ids": _marcados.keys()})
	if r and r.certo():
		e._recarregar_sessoes()
		fechar()
