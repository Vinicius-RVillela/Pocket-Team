class_name TelaPlanilha
extends TelaDaSala
## As contas de uma planilha, feitas neste computador, sem IA e sem mudar o arquivo.

const EXTENSOES := ["xlsx", "xlsm", "xls", "xlsb", "ods", "csv", "tsv"]
const _OPS := [["igual", "é igual a"], ["diferente", "é diferente de"], ["contem", "contém"], ["maior", "é maior que"], ["menor", "é menor que"], ["de", "a partir de"], ["ate", "até"]]
const _CONTAS := [["soma", "Soma"], ["media", "Média"], ["contagem", "Quantas linhas"], ["menor", "Menor valor"], ["maior", "Maior valor"]]
var _material := {}
var _aba: Variant = null
var _colunas: Array = []
var _tudo := Ui.coluna([], 14)
var _conta: OptionButton
var _coluna: OptionButton
var _agrupar: OptionButton
var _por: OptionButton
var _filtros := Ui.coluna([], 6)
var _resposta := Ui.coluna([], 6)
var _voltar: Button
var _antes := 0
var _vez := 0


func _init(estado: Estado, material := {}) -> void:
	super(estado, "Planilhas", 860)
	corpo.add_child(_tudo)
	_voltar = Ui.botao("Outra planilha", _escolher, "Leve")
	pe.add_child(_voltar)
	pe.add_child(Ui.botao("Fechar", fechar))
	e.mudou.connect(func() -> void:
		if _material.is_empty():
			_listar())
	if material:
		_abrir(material)
	else:
		_escolher()


static func serve(m: Dictionary) -> bool:
	return m.tipo == "arquivo" and str(m.origem).get_extension().to_lower() in EXTENSOES


func _escolher() -> void:
	_material = {}
	_aba = null
	_antes = 0
	_vez += 1
	_listar()
	e.carregar_materiais()


func _listar() -> void:
	var l := e.materiais.filter(serve)
	var agora := hash([l, 1])
	if agora == _antes:
		return
	_antes = agora
	_voltar.visible = false
	Ui.limpar(_tudo)
	var nova := Ui.botao("Escolher arquivo", _arquivo)
	nova.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_tudo.add_child(Ui.paragrafo("Abra um Excel, LibreOffice ou CSV para ver somas e grupos na hora. O arquivo original não muda, e os agentes da sala também podem consultar.", 15))
	_tudo.add_child(nova)
	for m: Dictionary in l:
		var b := Ui.botao("Abrir", _abrir.bind(m), "Leve", "Abrir planilha: " + m.titulo)
		b.disabled = m.estado == "lendo"
		_tudo.add_child(quadradinho(Ui.linha([Ui.esticar(Ui.paragrafo(m.titulo, 15, Ui.TINTA, 650)), b])))


func _arquivo() -> void:
	var f := FileDialog.new()
	f.use_native_dialog = true
	f.access = FileDialog.ACCESS_FILESYSTEM
	f.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	f.title = "Escolher planilha"
	f.filters = PackedStringArray([", ".join(EXTENSOES.map(func(x: String) -> String: return "*." + x)) + ";Planilhas"])
	f.current_dir = OS.get_environment("HOME")
	f.file_selected.connect(func(c: String) -> void:
		f.queue_free()
		guardar(c))
	f.canceled.connect(f.queue_free)
	add_child(f)
	f.popup_centered(Vector2i(800, 560))


func guardar(caminho: String) -> void:
	var r := await pedir("POST", "materiais", {"caminho": caminho})
	if r and r.certo():
		await e.carregar_materiais()


func _abrir(m: Dictionary) -> void:
	_material = m
	_vez += 1
	var vez := _vez
	var r := await pedir("POST", "/v1/materiais/%d/planilha" % m.id, {"aba": _aba} if _aba else {})
	if not r or vez != _vez:
		return
	_voltar.visible = true
	Ui.limpar(_tudo)
	_antes = 0
	if r.certo():
		_mostrar(r.dados)


func _mostrar(d: Dictionary) -> void:
	_colunas = d.colunas
	_tudo.add_child(Ui.coluna([Ui.paragrafo(_material.titulo, 18, Ui.TINTA, 800), Ui.paragrafo("%s linhas e %d colunas" % [numero(d.linhas_total), _colunas.size()], 14, Ui.SUAVE)], 0))
	if d.abas.size() > 1:
		var abas := Ui.fluxo([])
		for a: String in d.abas:
			abas.add_child(Ui.chip(a, a == d.aba, func() -> void:
				_aba = a
				_abrir(_material)))
		_tudo.add_child(abas)
	for a: String in d.avisos:
		_tudo.add_child(quadradinho(Ui.texto_livre(a, 14, Ui.TINTA, 600), Ui.AMARELO))
	if _colunas.is_empty():
		return
	if TelaCelulas.serve(_material):
		var editar := Ui.botao("Editar células", func() -> void: get_parent().add_child(TelaCelulas.new(e, _material)), "Leve", "Mudar os valores e salvar")
		editar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_tudo.add_child(editar)
	_tudo.add_child(_perguntar())
	_tudo.add_child(Ui.rotulo("Colunas", 17, 800))
	for c: Dictionary in _colunas:
		_tudo.add_child(_resumo(c))
	_tudo.add_child(Ui.rotulo("Primeiras linhas", 17, 800))
	_tudo.add_child(_tabela(d.amostra))
	_calcular()


func _resumo(c: Dictionary) -> Control:
	var partes := []
	if c.get("contas"):
		var k: Dictionary = c.contas
		for x: Array in [["Soma", "soma"], ["média", "media"], ["menor", "menor"], ["maior", "maior"]]:
			if k.get(x[1]) != null:
				partes.append("%s %s" % [x[0], numero(k[x[1]], c.unidade)])
	elif c.get("comuns"):
		partes = c.comuns.slice(0, 4).map(func(x: Array) -> String: return "%s (%s)" % [Estado.curto(str(x[0]), 30), numero(x[1])])
	var falta := []
	if c.vazias:
		falta.append("%s vazias" % numero(c.vazias))
	if c.nao_entendidas:
		falta.append("%s fora das contas, por não serem %s" % [numero(c.nao_entendidas), "data" if c.tipo == "data" else "número"])
	var col := Ui.coluna([Ui.paragrafo(c.nome, 14, Ui.TINTA, 700), Ui.texto_livre(", ".join(partes) if partes else "Sem valores", 14)], 0)
	if falta:
		col.add_child(Ui.paragrafo(", ".join(falta), 13, Ui.TOMATE if c.nao_entendidas else Ui.SUAVE))
	return quadradinho(col)


func _tabela(linhas: Array) -> Control:
	var g := GridContainer.new()
	var n := mini(_colunas.size(), 30)
	g.columns = n
	g.add_theme_constant_override("h_separation", 18)
	g.add_theme_constant_override("v_separation", 3)
	for i in n:
		g.add_child(Ui.rotulo(Estado.curto(_colunas[i].nome, 24), 13, 800))
	for l: Array in linhas.slice(0, 20):
		for i in n:
			var v: Variant = l[i]
			var r := Ui.rotulo("" if v == null else (Estado.curto(v, 28) if v is String else numero(v, _colunas[i].unidade)), 13)
			if _colunas[i].tipo == "numero":
				r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			g.add_child(r)
	var s := ScrollContainer.new()
	s.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.add_child(g)
	return quadradinho(s)


func _menu(itens: Array, dica: String) -> OptionButton:
	var o := OptionButton.new()
	o.fit_to_longest_item = false
	o.clip_text = true
	o.custom_minimum_size = Vector2(120, 42)
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.tooltip_text = dica
	for i: Array in itens:
		o.add_item(i[1])
		o.set_item_metadata(o.item_count - 1, i[0])
	return o


func _perguntar() -> Control:
	var todas := _colunas.map(func(c: Dictionary) -> Array: return [c.nome, c.nome])
	var numeros := _colunas.filter(func(c: Dictionary) -> bool: return c.tipo == "numero").map(func(c: Dictionary) -> Array: return [c.nome, c.nome])
	_conta = _menu(_CONTAS if numeros else [_CONTAS[2]], "Qual conta fazer")
	_coluna = _menu(numeros, "De qual coluna")
	# A última coluna de número costuma ser o total.
	_coluna.select(numeros.size() - 1)
	_agrupar = _menu([[null, "Sem separar"]] + todas, "Separar por")
	_por = _menu([["dia", "por dia"], ["mes", "por mês"], ["ano", "por ano"]], "Período")
	_por.select(1)
	_filtros = Ui.coluna([], 6)
	_resposta = Ui.coluna([], 6)
	for o: OptionButton in [_conta, _coluna, _agrupar, _por]:
		o.item_selected.connect(func(_i: int) -> void: _calcular())
	var filtro := Ui.botao("Pôr filtro", _filtrar, "Leve", "Contar só algumas linhas")
	filtro.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return Ui.coluna([Ui.linha([Ui.esticar(Ui.com_nome("Conta", _conta)), Ui.esticar(Ui.com_nome("Coluna", _coluna)), Ui.esticar(Ui.com_nome("Separar por", Ui.linha([_agrupar, _por])))], 12), _filtros, filtro, _resposta], 10)


func _filtrar() -> void:
	if _filtros.get_child_count() >= 5:
		return
	var valor: LineEdit = Ui.campo("", "Valor do filtro")
	valor.text_submitted.connect(func(_t: String) -> void: _calcular())
	valor.focus_exited.connect(_calcular)
	var qual := _menu(_colunas.map(func(c: Dictionary) -> Array: return [c.nome, c.nome]), "Coluna do filtro")
	var op := _menu(_OPS, "Comparação do filtro")
	var l := Ui.linha([qual, op, valor])
	l.add_child(Ui.botao("×", func() -> void:
		_filtros.remove_child(l)
		l.queue_free()
		_calcular(), "Leve", "Tirar o filtro"))
	for o: OptionButton in [qual, op]:
		o.item_selected.connect(func(_i: int) -> void: _calcular())
	l.set_meta("ler", func() -> Dictionary: return {"coluna": qual.get_selected_metadata(), "op": op.get_selected_metadata(), "valor": valor.text.strip_edges()})
	_filtros.add_child(l)
	valor.grab_focus()


func _calcular() -> void:
	if not is_inside_tree() or _material.is_empty():
		return
	var conta: String = _conta.get_selected_metadata()
	_coluna.disabled = conta == "contagem"
	var grupo: Variant = _agrupar.get_selected_metadata()
	var datas: bool = grupo != null and _colunas[_agrupar.selected - 1].tipo == "data"
	_por.visible = datas
	var q := {"conta": conta, "filtros": []}
	for l in _filtros.get_children():
		var f: Dictionary = l.get_meta("ler").call()
		if f.valor:
			q.filtros.append(f)
	if conta != "contagem":
		q.coluna = _coluna.get_selected_metadata()
	if grupo != null:
		q.agrupar = grupo
		q.limite = 20
		q.ordem = "nome" if datas else "valor"
		if datas:
			q.por = _por.get_selected_metadata()
	_vez += 1
	var vez := _vez
	var d := {"consulta": q}
	if _aba:
		d.aba = _aba
	var r := await pedir("POST", "/v1/materiais/%d/planilha" % _material.id, d)
	if not r or vez != _vez:
		return
	Ui.limpar(_resposta)
	if r.certo():
		_responder(r.dados, conta)


func _responder(d: Dictionary, conta: String) -> void:
	var un := str(d.unidade) if d.get("unidade") and conta != "contagem" else ""
	if d.get("grupos") == null:
		_resposta.add_child(Ui.paragrafo(numero(d.total, un) if d.get("total") != null else "Sem valores para essa conta", 30, Ui.TINTA, 800))
		_resposta.add_child(Ui.paragrafo("de %s linhas" % numero(d.linhas) + (", %s com valor" % numero(d.usadas) if d.get("usadas") != null and d.usadas != d.linhas else ""), 14, Ui.SUAVE))
		return
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 5)
	var maior := 0.0
	var negativo := false
	for x: Dictionary in d.grupos:
		if x.valor is float or x.valor is int:
			maior = maxf(maior, x.valor)
			negativo = negativo or x.valor < 0
	for x: Dictionary in d.grupos:
		var nome := Ui.rotulo(Estado.curto(str(x.nome), 34), 14, 600)
		nome.tooltip_text = "%s: %s linhas" % [x.nome, numero(x.linhas)]
		nome.mouse_filter = Control.MOUSE_FILTER_STOP
		g.add_child(nome)
		# Barra só compara valores positivos.
		g.add_child(Graficos.Barra.new(x.valor, maior) if not negativo and maior > 0 and x.valor != null else Ui.esticar(Control.new()))
		var v := Ui.rotulo("sem valor" if x.valor == null else numero(x.valor, un), 14, 700)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		g.add_child(v)
	_resposta.add_child(g)
	if d.grupos_total > d.grupos.size():
		_resposta.add_child(Ui.paragrafo("Mostrando %d de %s grupos." % [d.grupos.size(), numero(d.grupos_total)], 13, Ui.SUAVE))


## Do jeito brasileiro: 1.234,56, com R$ na frente ou % atrás.
static func numero(v: Variant, unidade: Variant = "") -> String:
	if not (v is float or v is int):
		return str(v)
	var u := str(unidade) if unidade else ""
	var n := absf(v)
	var casas := 2 if u and u != "%" or absf(n - roundf(n)) >= 0.005 else 0
	var t := "%.*f" % [casas, n]
	var inteiro := t.get_slice(".", 0)
	var s := ""
	while inteiro.length() > 3:
		s = "." + inteiro.right(3) + s
		inteiro = inteiro.left(-3)
	s = inteiro + s + ("," + t.get_slice(".", 1) if casas else "")
	if v < 0:
		s = "-" + s
	return s + "%" if u == "%" else (u + " " + s if u else s)
