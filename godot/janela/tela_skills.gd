class_name TelaSkills
extends Dialogo
## O botão roxo: todas as skills, quem usa cada uma, e as fotos da equipe para arrastar.

const DE_CADA := 20
## O antivírus pode demorar com muitos arquivos.
const PRAZO := 400.0
## Onde está o ponteiro, para seguir a foto que ele leva.
static var mao := Vector2.ZERO
var e: Estado
var _faixa := Ui.coluna([], 6)
var _fotos := Ui.fluxo([], 8)
var _recado := Ui.paragrafo("", 14, Ui.SUAVE, 600)
var _procura := Ui.campo("", "Procurar uma skill")
var _lista := Ui.coluna([], 10)
var _todas: Array = []
var _escolhido: Agente
var _mais := {}
var _importar: Dialogo
var _trazendo := false
var _equipe := 0


func _init(estado: Estado) -> void:
	super("Skills", 1080)
	e = estado
	_recado.text = "Uma skill ensina um jeito de trabalhar. Arraste a foto de alguém até uma skill para ele usar."
	_faixa.add_child(_recado)
	_faixa.add_child(_fotos)
	var acoes := Ui.fluxo([
		Ui.botao("Importar skill", _abrir_importar, "", "Trazer uma skill do Claude: um arquivo .md, uma pasta ou um .zip"),
		Ui.botao("Pedir ao Claude", func() -> void: get_parent().add_child(TelaCriarSkill.new(e, self)), "Verde", "O Claude escreve a skill em .md e você confere"),
		Ui.botao("Escrever a minha", revisar.bind({}), "Leve", "Escrever uma skill")], 8)
	_procura.custom_minimum_size.x = 230
	_faixa.add_child(Ui.linha([Ui.esticar(acoes), _procura]))
	var tudo := _rola.get_parent()
	tudo.add_child(_faixa)
	tudo.move_child(_faixa, _rola.get_index())
	_faixa.minimum_size_changed.connect(_medir)
	_procura.text_changed.connect(func(_t: String) -> void: _mostrar())
	corpo.add_child(_lista)
	pe.add_child(Ui.botao("Fechar", fechar, "Leve"))
	e.mudou.connect(_ver_equipe)
	_ver_equipe()
	ler()


## As fotos e os botões ficam parados: só a lista rola.
func _medir() -> void:
	super()
	_rola.limitar(maxf(size.y - 260 - _faixa.get_combined_minimum_size().y, 150))


static func rota(s: Dictionary, agente: int) -> String:
	return "/v1/skills/%s/agentes/%d" % [str(s.id).uri_encode(), agente]


static func procurar(todas: Array, texto: String) -> Array:
	var busca := texto.strip_edges().to_lower()
	return todas.filter(func(s: Dictionary) -> bool: return busca.is_empty() or busca in (s.nome + " " + s.descricao).to_lower())


func _ver_equipe() -> void:
	var agora := hash(e.agentes.map(func(a: Agente) -> Array: return [a.id, a.nome, a.modelo, Visual.de(a.dados).chave()]))
	if agora == _equipe or get_viewport() and get_viewport().gui_is_dragging():
		return
	_equipe = agora
	if _escolhido:
		_escolhido = e._agente(_escolhido.id)
	Ui.limpar(_fotos)
	if e.agentes.is_empty():
		_fotos.add_child(Ui.paragrafo("Esta sala ainda não tem ninguém.", 14, Ui.SUAVE))
	for a in e.agentes:
		var f := FotoDeAgente.new(a)
		f.set_pressed_no_signal(a == _escolhido)
		f.pressed.connect(func() -> void: _escolher(null if _escolhido == a else a))
		_fotos.add_child(f)
	if _todas:
		_mostrar()
		ler()


## Alguém que ainda é do Claude tem esta skill.
static func em_uso(s: Dictionary) -> bool:
	return s.agentes.any(func(x: Dictionary) -> bool: return x.usa)


func _escolher(a: Agente) -> void:
	_escolhido = a
	for f in _fotos.get_children():
		if f is FotoDeAgente:
			f.set_pressed_no_signal(f.a == a)
	_dizer("Escolha a skill de %s e clique em Colocar." % a.nome if a else "")
	_mostrar()


func _dizer(texto: String) -> void:
	_recado.text = texto if texto else "Arraste a foto de alguém até uma skill para ele usar."


func ler() -> void:
	var r := await e.programa.pedir("GET", "/v1/skills")
	if not is_inside_tree():
		return
	if not r.certo():
		falhar(r.erro)
		return
	_todas = r.dados
	_mostrar()


func _mostrar() -> void:
	# Trocar a lista no meio do arrasto tiraria o alvo debaixo da mão.
	while is_inside_tree() and get_viewport().gui_is_dragging():
		await get_tree().process_frame
	if not is_inside_tree():
		return
	var onde := _rola.scroll_vertical
	Ui.limpar(_lista)
	var l := procurar(_todas, _procura.text)
	if l.is_empty():
		_lista.add_child(Ui.paragrafo("Nenhuma skill com esse nome." if _todas else "Nenhuma skill ainda. Importe uma, ou peça para o Claude escrever a primeira.", 15))
	for g: Array in [["Ativas", "Em uso por alguém", func(s: Dictionary) -> bool: return s.ativa and em_uso(s)],
			["Disponíveis", "Prontas, mas ninguém está usando", func(s: Dictionary) -> bool: return s.ativa and not em_uso(s)],
			["Desativadas", "Ninguém usa até você ativar de novo", func(s: Dictionary) -> bool: return not s.ativa]]:
		_grupo(g[0], g[1], l.filter(g[2]))
	await get_tree().process_frame
	if is_inside_tree():
		_rola.scroll_vertical = onde


func _grupo(nome: String, sobre: String, l: Array) -> void:
	if l.is_empty():
		return
	# As criadas ou trazidas para cá vêm primeiro.
	l.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return [int(not x.daqui), x.nome.to_lower()] < [int(not y.daqui), y.nome.to_lower()])
	_lista.add_child(Ui.linha([Ui.rotulo("%s (%d)" % [nome, l.size()], 18, 820), Ui.rotulo(sobre, 13, 500, Ui.SUAVE)], 10))
	var g := GridContainer.new()
	g.columns = 2 if size.x > 900 or size.x == 0 else 1
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ate: int = _mais.get(nome, DE_CADA)
	for s: Dictionary in l.slice(0, ate):
		var c := CartaoDeSkill.new(s, e, _escolhido)
		c.chegou.connect(_por.bind(s))
		c.saiu.connect(_tirar.bind(s))
		c.ativou.connect(_ativar.bind(s))
		c.quer_excluir.connect(_excluir.bind(s))
		g.add_child(c)
	if g.get_child_count() == 1 and g.columns == 2:
		g.add_child(Ui.esticar(Control.new()))
	_lista.add_child(g)
	if l.size() > ate:
		_lista.add_child(Ui.botao("Mostrar mais %d" % mini(DE_CADA, l.size() - ate), func() -> void:
			_mais[nome] = ate + DE_CADA
			_mostrar(), "Leve", "Mostrar mais: " + nome))


func _input(x: InputEvent) -> void:
	if x is InputEventMouseMotion:
		mao = (x as InputEventMouseMotion).global_position


## Leva a lista junto quando a foto chega perto da borda.
func _process(dt: float) -> void:
	if not get_viewport().gui_is_dragging():
		return
	var r := _rola.get_global_rect()
	var m := mao
	if m.x < r.position.x or m.x > r.end.x:
		return
	if absf(m.y - r.position.y) < 40:
		_rola.scroll_vertical -= int(700 * dt)
	elif absf(m.y - r.end.y) < 40:
		_rola.scroll_vertical += int(700 * dt)


func _fazer(metodo: String, rota_: String, dados: Variant, certo: String) -> void:
	var r := await e.programa.pedir(metodo, rota_, dados)
	if not is_inside_tree():
		return
	falhar(r.erro)
	if r.certo():
		_dizer(certo)
	await ler()


func _por(agente: int, s: Dictionary) -> void:
	var a := e._agente(agente)
	if a == null:
		return
	if s.agentes.any(func(x: Dictionary) -> bool: return int(x.id) == agente):
		_dizer("%s já usa a skill %s." % [a.nome, s.nome])
		return
	await _fazer("PUT", rota(s, agente), null, "%s agora usa a skill %s." % [a.nome, s.nome] if s.ativa else "%s vai usar a skill %s quando você ativar." % [a.nome, s.nome])


func _tirar(agente: int, s: Dictionary) -> void:
	var a := e._agente(agente)
	await _fazer("DELETE", rota(s, agente), null, "%s não usa mais a skill %s." % [a.nome if a else "Ele", s.nome])


func _ativar(sim: bool, s: Dictionary) -> void:
	await _fazer("PUT", "/v1/skills/%s/ativa" % str(s.id).uri_encode(), {"ativa": sim}, ("A skill %s voltou a valer." if sim else "A skill %s está desativada. Quem usava continua marcado.") % s.nome)


func _excluir(s: Dictionary) -> void:
	if await Dialogo.confirmar(get_parent(), "Excluir a skill \"%s\"?" % s.nome, "Ela some do programa e dos agentes que a usam. Não dá para desfazer.", "Excluir"):
		await _fazer("DELETE", "/v1/skills/" + str(s.id).uri_encode(), null, "A skill %s foi excluída." % s.nome)


# Trazer de fora

func _abrir_importar() -> void:
	_importar = Dialogo.new("Importar skill", 600)
	_importar.corpo.add_child(TelaLixeira.area_de_soltar("Solte a skill aqui", "Vale um arquivo .md, a pasta inteira da skill ou o .zip dela. O detetive examina antes, e nada é executado.", _importar, receber, [] as Array[Button]))
	_importar.corpo.add_child(Ui.paragrafo("As skills da pasta do Claude Code já aparecem na lista sozinhas. Se o Claude mandou uma skill em .md na conversa, salve o arquivo e escolha aqui.", 14, Ui.SUAVE))
	_importar.pe.add_child(Ui.botao("Cancelar", _importar.fechar, "Leve"))
	get_parent().add_child(_importar)


## Também o que a pessoa solta na janela com esta tela aberta.
func receber(caminhos: PackedStringArray) -> void:
	if is_instance_valid(_importar):
		_importar.fechar()
	if _trazendo:
		return
	_trazendo = true
	for c in caminhos:
		await _trazer(c)
		if not is_inside_tree():
			return
	_trazendo = false


func _trazer(caminho: String) -> void:
	var p := {"caminho": caminho}
	while true:
		falhar("")
		_dizer("O detetive está examinando %s…" % caminho.get_file())
		var r := await e.programa.pedir("POST", "/v1/importar-skill", p, PRAZO)
		if not is_inside_tree():
			return
		_dizer("")
		if r.codigo == "skill_suspeita":
			if not await Dialogo.confirmar(get_parent(), "Adicionar mesmo assim?", r.erro + " Só continue se você confia em quem fez a skill.", "Adicionar mesmo assim"):
				return
			p["confirmado"] = true
		elif r.codigo == "skill_existe":
			if not await _trocar(r.erro):
				return
			p["trocar"] = true
		elif not r.certo():
			falhar(r.erro)
			return
		elif r.dados.tipo == "rascunho":
			await revisar(r.dados.rascunho, r.dados.aviso).fechou
			return
		else:
			var ficaram: Array = r.dados.ficaram
			_dizer("A skill %s entrou.%s %s" % [r.dados.skill.nome, " Ficaram de fora %d arquivos que não são texto." % ficaram.size() if ficaram.size() > 1 else " Ficou de fora %s, que não é texto." % ficaram[0] if ficaram else "", r.dados.aviso])
			await ler()
			return
		if not is_inside_tree():
			return


func _trocar(erro_: String) -> bool:
	return await Dialogo.confirmar(get_parent(), "Trocar a que já existe?", erro_ + " A nova fica no lugar dela, com os mesmos agentes.", "Trocar")


## A pessoa confere e completa antes de guardar. Vazio: escreve do zero.
func revisar(s: Dictionary, aviso := "") -> Dialogo:
	var d := Dialogo.new("Confira a skill" if s else "Nova skill", 640)
	var nome: LineEdit = Ui.campo(s.get("nome", ""), "Ex.: Legenda para Instagram")
	var quando: TextEdit = Ui.campo(s.get("descricao", ""), "Ex.: Quando pedirem um texto para o Instagram", 2)
	var texto: TextEdit = Ui.campo(s.get("texto", ""), "Ex.: 1. Comece com uma pergunta. 2. Use frases curtas. 3. Termine com um convite.", 10)
	if aviso:
		d.corpo.add_child(TelaDaSala.quadradinho(Ui.paragrafo(aviso, 14, Ui.TINTA, 600), Color("fff1cc")))
	d.corpo.add_child(Ui.com_nome("Nome", nome))
	d.corpo.add_child(Ui.com_nome("Quando usar", quando))
	d.corpo.add_child(Ui.com_nome("Como fazer, passo a passo", texto))
	d.pe.add_child(Ui.botao("Cancelar", d.fechar, "Leve"))
	var salvar := Ui.botao("Salvar skill", func() -> void: pass)
	salvar.pressed.connect(func() -> void:
		var p := {"nome": nome.text.strip_edges(), "descricao": quando.text.strip_edges(), "texto": texto.text.strip_edges()}
		salvar.disabled = true
		var r := await e.programa.pedir("POST", "/v1/skills", p)
		if is_instance_valid(d) and r.codigo == "skill_existe" and await _trocar(r.erro):
			p["trocar"] = true
			r = await e.programa.pedir("POST", "/v1/skills", p)
		if not is_instance_valid(d) or not d.is_inside_tree():
			return
		salvar.disabled = false
		d.falhar(r.erro)
		if r.certo():
			d.fechar()
			if is_inside_tree():
				_dizer("A skill %s está pronta. Arraste a foto de alguém até ela." % r.dados.nome)
				ler())
	d.pe.add_child(salvar)
	get_parent().add_child(d)
	nome.grab_focus()
	return d
