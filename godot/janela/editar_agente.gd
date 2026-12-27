class_name EditarAgente
extends Dialogo
## Cria (sem `a`) ou edita um boneco.

var e: Estado
var a: Agente
var visual: Visual
var _nome: LineEdit
var _instrucoes: TextEdit
var _modelos := OptionButton.new()
var _modelo := "sonnet"
var _explica := Ui.paragrafo("Fácil vai para o gratuito ou o Haiku, médio para o Sonnet e difícil para o Opus. O motivo da escolha aparece na atividade dele.", 13, Ui.SUAVE)
var _esforco := ""
var _estilos := OptionButton.new()
var _estilo := 0
var _nivel: Control
var _quadro_estilo: Control
var _papel := ""
var _resumo := Ui.paragrafo("", 13, Ui.SUAVE)
var _botoes: Array[Button] = []
var _retrato: Retrato
var _skills: Control
var _fora := Ui.paragrafo("Lê a pasta da sala e escreve entregas, mas não muda arquivos nem roda comandos. O que ele lê vai para a empresa dessa IA.", 13, Ui.SUAVE)
var _tipos := Ui.fluxo([])
var _boneco_do_muse: Control
var _so_de_gente := Ui.coluna([], 12)
var _penteados := Ui.fluxo([])
var _sobre_roupa := Ui.paragrafo("", 13, Ui.SUAVE)


func _init(estado: Estado, agente: Agente) -> void:
	super("Editar " + agente.nome if agente else "Novo agente", 640)
	e = estado
	a = agente
	_nome = Ui.campo(a.nome if a else "", "Nome")
	_instrucoes = Ui.campo(str(a.dados.instrucoes) if a and a.dados.get("instrucoes") else "", "Descreva o trabalho dele", 4)
	if a:
		_modelo = a.modelo
		_esforco = str(a.dados.get("esforco", ""))
		_estilo = int(a.dados.estilo_id) if a.dados.get("estilo_id") else 0
		_papel = str(a.dados.papel)
	visual = Visual.de(a.dados if a else {"id": e.agentes.size()})
	_retrato = Retrato.new(visual)
	_resumo.text = e.profissao(_papel).get("resumo", "")
	var funcoes := TelaEquipe.escolha(e, _papel, _profissao)
	if _resumo.text.is_empty():
		funcoes.select(-1)
		funcoes.text = _papel.left(1).to_upper() + _papel.substr(1) if _papel else "Escolher"
	funcoes.tooltip_text = "Escolher a profissão"
	corpo.add_child(Ui.linha([Ui.esticar(Ui.coluna([Ui.com_nome("Nome", _nome), Ui.com_nome("Profissão", Ui.coluna([funcoes, _resumo], 4))], 12)), _retrato], 16))
	corpo.add_child(Ui.com_nome("Como ele deve trabalhar", _instrucoes))
	_modelos.fit_to_longest_item = false
	_modelos.clip_text = true
	_modelos.item_selected.connect(func(i: int) -> void:
		_modelo = _modelos.get_item_metadata(i)
		_explica.visible = _modelo == "auto"
		_nivel.visible = Estado.do_claude(_modelo)
		if _skills:
			_skills.visible = _nivel.visible
		_quadro_estilo.visible = _nivel.visible and _estilos.item_count > 1
		visual = visual.do_muse(_modelo.begins_with("muse:"))
		_vestir())
	corpo.add_child(Ui.com_nome("Quem ele é: Claude, gratuita ou de outra conta sua", Ui.linha([Ui.esticar(_modelos),
		Ui.botao("Contas de IA", func() -> void: get_parent().add_child(TelaIas.new(e)), "Leve", "Conectar ChatGPT, Gemini, Grok e Muse")])))
	_fora.visible = false
	corpo.add_child(_fora)
	_explica.visible = _modelo == "auto"
	corpo.add_child(_explica)
	var niveis := Ui.fluxo([])
	for n: String in Estado.NIVEIS:
		niveis.add_child(Ui.chip(Estado.NIVEIS[n], n == _esforco, func() -> void:
			_esforco = n
			for o: Button in niveis.get_children():
				o.set_pressed_no_signal(o.text == Estado.NIVEIS[n])))
	_nivel = Ui.com_nome("Nível: quanto ele pensa. Baixo é mais rápido e gasta menos", niveis)
	# Só o Claude tem níveis.
	_nivel.visible = Estado.do_claude(_modelo)
	corpo.add_child(_nivel)
	_estilos.item_selected.connect(func(i: int) -> void: _estilo = _estilos.get_item_id(i))
	_quadro_estilo = Ui.com_nome("Como ele escreve por você", Ui.esticar(_estilos))
	_quadro_estilo.visible = false
	corpo.add_child(_quadro_estilo)
	if e.projeto.privado:
		corpo.add_child(Ui.paragrafo("Para escolher uma IA gratuita ou de outra conta, desligue Sala privada em Personalizar.", 13, Ui.SUAVE))
	_listar(["auto", "opus", "sonnet", "haiku"])
	if a:
		_skills = Ui.linha([Ui.paragrafo("Skills ensinam a ele um jeito de trabalhar, passo a passo.", 13, Ui.SUAVE), Ui.botao("Escolher skills", func() -> void: get_parent().add_child(TelaSkillsDoAgente.new(e, a)), "Leve")])
		_skills.visible = _nivel.visible
		corpo.add_child(_skills)
	if a:
		corpo.add_child(Ui.linha([Ui.paragrafo("As estrelas que você dá viram regras que ele segue.", 13, Ui.SUAVE), Ui.botao("Ver o gosto", func() -> void: get_parent().add_child(TelaGosto.new(e, a)), "Leve")]))
	if a and str(a.dados.papel) == "estagiario":
		corpo.add_child(_estagio())
	for i in 2:
		_tipos.add_child(Ui.chip(["Menina", "Fantasma"][i], i == visual.v.fantasma, _tipo.bind(i)))
	_boneco_do_muse = Ui.com_nome("Boneco do Muse", _tipos)
	corpo.add_child(_boneco_do_muse)
	corpo.add_child(Ui.amostras("Roupa", Visual.CORES, visual.v.roupa, _mudar.bind("roupa")))
	corpo.add_child(_so_de_gente)
	_so_de_gente.add_child(Ui.amostras("Pele", Visual.PELES, visual.v.pele, _mudar.bind("pele")))
	_so_de_gente.add_child(Ui.amostras("Cabelo", Visual.CABELOS, visual.v.cabelo, _mudar.bind("cabelo")))
	var estilos := _penteados
	for i in Visual.ESTILOS.size():
		var b := Ui.chip(Visual.ESTILOS[i], i == visual.v.estilo, func() -> void:
			_mudar(i, "estilo")
			for o: Button in estilos.get_children():
				o.set_pressed_no_signal(o.get_index() == i))
		estilos.add_child(b)
	_so_de_gente.add_child(estilos)
	corpo.add_child(_sobre_roupa)
	_vestir()
	if a:
		var tirar := Ui.botao("Tirar da sala", _tirar, "Perigo")
		_botoes.append(tirar)
		pe.add_child(tirar)
		pe.add_child(Ui.esticar(Control.new()))
	_botoes.append(Ui.botao("Cancelar", fechar, "Leve"))
	_botoes.append(Ui.botao("Salvar", _salvar))
	pe.add_child(_botoes[-2])
	pe.add_child(_botoes[-1])


## A prova do estágio: quem julga é o coordenador, e só quando a pessoa manda.
func _estagio() -> Control:
	var texto := Ui.paragrafo("Estagiário: lendo…", 13, Ui.SUAVE)
	var botao := Ui.botao("Fazer a prova", Callable(), "Verde", "Gasta uma mensagem do coordenador")
	botao.disabled = true
	var ler := func() -> void:
		var r := await e.programa.pedir("GET", "/v1/agentes/%d/estagio" % a.id)
		if not is_inside_tree() or not r.certo():
			return
		var x: Dictionary = r.dados
		botao.disabled = x.estado == "fazendo" or x.faltam > 0
		botao.text = "Fazendo a prova…" if x.estado == "fazendo" else "Fazer a prova"
		if x.resultado and x.estado != "fazendo":
			texto.text = str(x.resultado)
		elif x.faltam > 0:
			texto.text = "Estagiário: faltam %d respostas dele para o coordenador poder testar." % x.faltam
		else:
			texto.text = "Já pode fazer a prova. O coordenador decide se ele sai do estágio."
	botao.pressed.connect(func() -> void:
		botao.disabled = true
		var r := await e.programa.pedir("POST", "/v1/agentes/%d/estagio" % a.id)
		if not r.certo():
			texto.text = r.erro
		else:
			ler.call())
	e.programa.evento.connect(func(x: Dictionary) -> void:
		if x.tipo == "avulso" and is_inside_tree():
			ler.call())
	ler.call_deferred()
	return Ui.coluna([Ui.paragrafo("Uniforme verde até passar na prova.", 13, Ui.SUAVE), texto, botao], 6)


func _profissao(p: Dictionary) -> void:
	if _nome.text.is_empty() or e.profissoes.any(func(x: Dictionary) -> bool: return x.nome == _nome.text):
		_nome.text = p.nome
	_papel = p.papel
	_resumo.text = p.resumo
	_instrucoes.text = p.instrucoes


func _ready() -> void:
	super()
	_ler_estilos()
	var l := await e.modelos()
	if l.is_empty() or not is_inside_tree():
		return
	_listar(l)
	# Conectou uma conta com esta tela aberta: ela já aparece na lista.
	var antes := [hash(e.ias)]
	e.mudou.connect(func() -> void:
		if hash(e.ias) != antes[0]:
			antes[0] = hash(e.ias)
			_listar(l))


func _ler_estilos() -> void:
	var r := await e.programa.pedir("GET", "/v1/estilos")
	if not r.certo() or not is_inside_tree() or r.dados.is_empty():
		return
	_estilos.add_item("Do jeito dele", 0)
	for x: Dictionary in r.dados:
		_estilos.add_item("No meu estilo: " + x.nome, x.id)
		if x.id == _estilo:
			_estilos.select(_estilos.item_count - 1)
	_quadro_estilo.visible = _nivel.visible


func _listar(l: Array) -> void:
	if _modelo not in l:
		l.append(_modelo)
	_modelos.clear()
	var antes := ""
	for m: String in l:
		var grupo := Estado.grupo(m)
		if grupo != antes:
			_modelos.add_separator(grupo)
			antes = grupo
		var i := _modelos.item_count
		var falta := e.impede(m)
		_modelos.add_item(Estado.nome_do_modelo(m) + (" (falta conectar)" if falta == "falta conectar" else ""))
		_modelos.set_item_metadata(i, m)
		_modelos.set_item_disabled(i, not falta.is_empty() and m != _modelo)
		if m == _modelo:
			_modelos.select(i)


func _mudar(i: int, campo: String) -> void:
	visual = visual.com(campo, i)
	_vestir()


func _tipo(i: int) -> void:
	if i == 0 and visual.v.fantasma == 1:
		# A menina começa de cabelo comprido, onde as mechas claras aparecem mais.
		visual = visual.com("estilo", 4)
		for o: Button in _penteados.get_children():
			o.set_pressed_no_signal(o.get_index() == 4)
	visual = visual.com("fantasma", i)
	for o: Button in _tipos.get_children():
		o.set_pressed_no_signal(o.get_index() == i)
	_vestir()


func _vestir() -> void:
	_retrato.vestir(visual)
	_boneco_do_muse.visible = visual.muse
	_so_de_gente.visible = not visual.fantasma()
	_sobre_roupa.text = "O fantasma flutua e trabalha como os outros. Por enquanto ele não veste roupas nem acessórios, e a cor só muda o tom dele." if visual.fantasma() else "Roupas e acessórios ficam no armário da sala: arraste o boneco até ele."
	_fora.visible = not Estado.do_claude(_modelo) and not Estado.e_gratis(_modelo)


func _fazer(acao: Callable) -> void:
	for b in _botoes:
		b.disabled = true
	if await acao.call():
		fechar()
		return
	falhar(e.aviso)
	e.aviso = ""
	for b in _botoes:
		b.disabled = false


func _salvar() -> void:
	_fazer(e.salvar_agente.bind(a, {"nome": _nome.text.strip_edges(), "papel": _papel, "modelo": _modelo, "esforco": _esforco, "estilo_id": _estilo,
		"instrucoes": _instrucoes.text.strip_edges(), "aparencia": visual.v}))


func _tirar() -> void:
	if await Dialogo.confirmar(get_parent(), "Tirar %s da sala?" % a.nome, "O agente some da equipe. As conversas dele continuam guardadas.", "Tirar"):
		_fazer(e.tirar_agente.bind(a))
