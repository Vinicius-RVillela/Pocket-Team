class_name TelaMudancas
extends Dialogo
## O que os agentes mudaram nos arquivos, com desfazer e refazer.

const _FUNDO := {"+": Color("d5f2df"), "-": Color("ffdcd3")}
var e: Estado
var _lista := Ui.coluna([], 14)
var _mudancas: Array = []
## Só as desta missão; zero mostra todas as da sala.
var _missao := 0
var _abertas := {}
var _vez := 0
var _sala := {}


func _init(estado: Estado, missao := {}) -> void:
	super("Mudanças nos arquivos" if missao.is_empty() else "Arquivos mudados nesta missão", 780)
	e = estado
	_missao = missao.get("id", 0)
	_sala = e.projeto
	for p: Dictionary in e.projetos:
		if p.id == missao.get("projeto_id"):
			_sala = p
	corpo.add_child(Ui.paragrafo("Antes de um agente mudar um arquivo, o programa guarda uma cópia por 30 dias. O que muda por comandos do terminal fica de fora: confira esses à parte.", 14, Ui.SUAVE))
	corpo.add_child(_lista)
	_lista.add_child(Ui.paragrafo("Abrindo…", 15, Ui.SUAVE))
	pe.add_child(Ui.botao("Fechar", fechar))
	e.programa.evento.connect(_chegou)
	_carregar()


func _chegou(x: Dictionary) -> void:
	if x.tipo == "mudancas" and x.get("projeto_id") == _sala.id:
		_carregar()


func _carregar() -> void:
	_vez += 1
	var vez := _vez
	var r := await e.programa.pedir("GET", "/v1/projetos/%d/mudancas" % _sala.id)
	if vez != _vez or not is_inside_tree():
		return
	if not r.certo():
		falhar(r.erro)
		return
	_mudancas = r.dados.filter(func(m: Dictionary) -> bool: return not _missao or m.get("missao_id") == _missao)
	_montar()


## Onde o arquivo está, a partir da pasta da sala ou da pasta pessoal.
func _onde(caminho: String) -> String:
	var pasta := str(_sala.pasta) if _sala.get("pasta") else ""
	if pasta and (caminho + "/").begins_with(pasta + "/"):
		return "pasta da sala" + caminho.trim_prefix(pasta)
	var casa := OS.get_environment("HOME")
	return "~" + caminho.trim_prefix(casa) if casa and caminho.begins_with(casa + "/") else caminho


func _montar() -> void:
	Ui.limpar(_lista)
	if _mudancas.is_empty():
		_lista.add_child(Ui.paragrafo("Nenhum arquivo mudado por aqui. Quando um agente criar ou editar um arquivo, ele aparece nesta lista."))
		return
	# Um cartão por pedido, na ordem em que vieram.
	var pedidos := {}
	for m: Dictionary in _mudancas:
		pedidos.get_or_add(m.execucao_id, []).append(m)
	for grupo: Array in pedidos.values():
		_lista.add_child(_pedido(grupo))


func _pedido(grupo: Array) -> Control:
	var m: Dictionary = grupo[0]
	var c := Ui.coluna([], 6)
	var topo := Ui.linha([Ui.esticar(Ui.coluna([Ui.paragrafo(m.agente if m.get("agente") else "Ex-colega", 16, Ui.TINTA, 800),
		Ui.paragrafo("%s, %s" % [Ui.quando(m.criada_em), "1 arquivo" if grupo.size() == 1 else "%d arquivos" % grupo.size()], 13, Ui.SUAVE)], 0))])
	var volta := func(x: Dictionary) -> bool: return not x.sem_copia and x.get("terminada_em") != null
	var por_desfazer := grupo.filter(func(x: Dictionary) -> bool: return volta.call(x) and not x.desfeita)
	if por_desfazer.size() > 1:
		topo.add_child(Ui.botao("Desfazer todos", _voltar.bind(por_desfazer, false), "Perigo", "Voltar os %d arquivos ao que eram antes deste pedido" % por_desfazer.size()))
	c.add_child(topo)
	for x: Dictionary in grupo:
		c.add_child(_arquivo(x, volta.call(x)))
	return c


func _arquivo(m: Dictionary, volta: bool) -> Control:
	var nome := Ui.paragrafo(str(m.caminho).get_file(), 15, Ui.TINTA, 650)
	nome.autowrap_mode = TextServer.AUTOWRAP_OFF
	nome.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nome.tooltip_text = m.caminho
	nome.mouse_filter = Control.MOUSE_FILTER_STOP
	var conta := "Mudando agora…"
	if m.sem_copia:
		conta = "Grande demais para guardar cópia. Não dá para desfazer."
	elif m.get("terminada_em") != null:
		conta = "%s, %s e %s" % ["Arquivo novo" if m.novo else "Editado", "1 linha a mais" if m.mais == 1 else "%d linhas a mais" % m.mais, "1 a menos" if m.menos == 1 else "%d a menos" % m.menos]
		if m.desfeita:
			conta = "Desfeito. " + conta
	var l := Ui.linha([Ui.esticar(Ui.coluna([nome, Ui.paragrafo(_onde(str(m.caminho).get_base_dir()), 13, Ui.SUAVE), Ui.paragrafo(conta, 13, Ui.TOMATE if m.sem_copia else Ui.SUAVE)], 0))], 4)
	var dentro := Ui.coluna([], 6)
	dentro.visible = false
	if volta:
		var ver := Ui.botao("Ver", func() -> void: pass, "Leve", "Ver o que mudou em " + m.caminho.get_file())
		ver.pressed.connect(func() -> void:
			_abertas[m.id] = not _abertas.get(m.id, false)
			_mostrar(m, ver, dentro))
		l.add_child(ver)
		l.add_child(Ui.botao("Refazer" if m.desfeita else "Desfazer", _voltar.bind([m], m.desfeita), "Leve" if m.desfeita else "Perigo",
			"Pôr de novo a mudança do agente" if m.desfeita else ("Apagar o arquivo que o agente criou" if m.novo else "Voltar ao que era antes")))
		_mostrar(m, ver, dentro)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.caixa(Ui.LILAS, 12, Vector2(13, 8)))
	p.add_child(Ui.coluna([l, dentro], 6))
	return p


## As linhas que saíram e as que entraram.
func _mostrar(m: Dictionary, ver: Button, dentro: VBoxContainer) -> void:
	dentro.visible = _abertas.get(m.id, false)
	ver.text = "Esconder" if dentro.visible else "Ver"
	if not dentro.visible or dentro.get_child_count():
		return
	var r := await e.programa.pedir("GET", "/v1/mudancas/%d" % m.id)
	if not is_instance_valid(dentro) or dentro.get_child_count():
		return
	if not r.certo():
		falhar(r.erro)
		return
	diferencas(dentro, r.dados)


## Põe em `dentro` as linhas que saíram e as que entraram.
static func diferencas(dentro: VBoxContainer, dados: Dictionary) -> void:
	if not dados.get("linhas") is Array:
		dentro.add_child(Ui.paragrafo("Não é um arquivo de texto, então não dá para mostrar aqui. Desfazer funciona do mesmo jeito.", 14))
		return
	var t := Ui.texto_livre("", 13)
	t.add_theme_font_override("normal_font", Ui.letra(0))
	for x: Array in dados.linhas:
		if _FUNDO.has(x[0]):
			t.push_bgcolor(_FUNDO[x[0]])
		elif x[0] == "…":
			t.push_color(Ui.SUAVE)
		else:
			t.push_color(Ui.TINTA)
		t.add_text("%s %s" % [x[0], x[1]])
		t.pop()
		t.newline()
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", Ui.caixa(Ui.PAPEL, 10, Vector2(12, 9)))
	c.add_child(t)
	dentro.add_child(c)
	if dados.get("cortou"):
		dentro.add_child(Ui.paragrafo("O arquivo é grande: só o começo das diferenças aparece aqui.", 13, Ui.SUAVE))


func _voltar(quais: Array, refazer: bool, forcar := false) -> void:
	var ids := quais.map(func(m: Dictionary) -> int: return m.id)
	var r := await e.programa.pedir("POST", "/v1/mudancas/voltar", {"ids": ids, "refazer": refazer, "forcar": forcar})
	if not is_inside_tree():
		return
	falhar("" if r.codigo == "mudou_depois" else r.erro)
	if r.codigo == "mudou_depois":
		if await Dialogo.confirmar(get_parent(), "O arquivo mudou depois", r.erro, "Continuar mesmo assim"):
			_voltar(quais, refazer, true)
		return
	_carregar()
