class_name TelaEquipe
extends Dialogo
## Quantas pessoas a equipe tem e a profissão de cada uma. Serve à sala nova e à sala vazia.

const MAXIMO := 10
const IAS := [["A indicada para cada um", "", "Sonnet para quase todos e Opus para quem coordena, revisa ou cuida da segurança."],
	["Automática", "auto", "O programa escolhe a cada pedido: tarefa fácil vai para uma IA mais econômica."],
	["Econômica", "haiku", "Todos no Haiku: gasta menos do seu limite e erra mais em trabalho difícil."]]

var e: Estado
var _nova: bool
var _nome: LineEdit
var _papeis: Array[String] = []
var _quantos := 4
var _ia := ""
var _numeros := Ui.fluxo([], 6)
var _lista := Ui.coluna([], 6)
var _aviso := Ui.paragrafo("", 13, Ui.SUAVE)
var _explica := Ui.paragrafo(IAS[0][2], 13, Ui.SUAVE)
var _so_equipe: Array[Control] = []
var _criar: Button
var _tamanho := 0
var _parede := 0
var _cofre := CheckButton.new()
var _nome_do_cofre: LineEdit
var _senhas: Array[LineEdit] = []
var _lembrar := CheckButton.new()
## A sala já nasceu e só faltou o cofre.
var _falta_cofre := 0


func _init(estado: Estado, nova := true) -> void:
	super("Nova sala" if nova else "Montar a equipe", 700)
	e = estado
	_nova = nova
	if nova:
		_nome = Ui.campo("", "Marketing, App de celular…")
		_nome.text_submitted.connect(func(_t: String) -> void: _salvar())
		_nome.text_changed.connect(func(_t: String) -> void: falhar(""))
		corpo.add_child(Ui.com_nome("Nome da sala", _nome))
	var tipos := Ui.fluxo([])
	for m: Dictionary in e.equipes:
		tipos.add_child(TelaUso._opcao(tipos, m.nome, m.tipo == "desenvolvimento", "t", _partir_de.bind(m)))
	if nova:
		tipos.add_child(TelaUso._opcao(tipos, "Vazia", false, "t", _partir_de.bind({})))
	corpo.add_child(Ui.com_nome("Começar com uma equipe de", tipos))
	for i in range(1, MAXIMO + 1):
		var b := TelaUso._opcao(_numeros, str(i), i == _quantos, "n", _mudar_tamanho.bind(i))
		b.tooltip_text = "1 pessoa" if i == 1 else "%d pessoas" % i
		_numeros.add_child(b)
	var ias := Ui.fluxo([])
	for x: Array in IAS:
		ias.add_child(TelaUso._opcao(ias, x[0], x[1] == "", "i", func() -> void:
			_ia = x[1]
			_explica.text = x[2]))
	_so_equipe = [Ui.com_nome("Quantas pessoas fazem parte da equipe? Até %d" % MAXIMO, _numeros), Ui.com_nome("A profissão de cada uma", _lista), _aviso,
		Ui.com_nome("IA da equipe", Ui.coluna([ias, _explica], 4))]
	for c in _so_equipe:
		corpo.add_child(c)
	if nova:
		_casa_e_cofre()
	pe.add_child(Ui.botao("Cancelar", fechar, "Leve"))
	_criar = Ui.botao("Criar", _salvar)
	pe.add_child(_criar)
	if not e.equipes.is_empty():
		_partir_de(e.equipes[0])
	if nova:
		ready.connect(_nome.grab_focus)


func _casa_e_cofre() -> void:
	corpo.add_child(Ui.rotulo("A sala", 17, 800))
	corpo.add_child(Decorar.tamanhos(0, func(i: int) -> void: _tamanho = i))
	corpo.add_child(Ui.amostras("Paredes", Escritorio.PAREDES, 0, func(i: int) -> void: _parede = i, 28))
	_cofre.text = "Criar um cofre do Obsidian para esta sala"
	_cofre.add_theme_font_override("font", Ui.letra(700))
	_nome_do_cofre = Ui.campo("", "Nome do cofre (vazio: o nome da sala)")
	_senhas = [TelaCofre.segredo("Senha do cofre"), TelaCofre.segredo("A mesma senha de novo")]
	_lembrar.text = "Lembrar a senha neste computador"
	var dentro := Ui.coluna([_nome_do_cofre, Ui.linha([_senhas[0], _senhas[1]]), _lembrar, Ui.paragrafo(TelaCofre.AVISO, 13, Ui.SUAVE)], 8)
	dentro.visible = false
	_cofre.toggled.connect(func(v: bool) -> void:
		dentro.visible = v
		falhar(""))
	corpo.add_child(Ui.coluna([_cofre, Ui.paragrafo("A memória e as entregas da equipe viram notas, só suas, protegidas por senha.", 13, Ui.SUAVE), dentro], 6))


func _criar_cofre(sala: int, nome: String) -> void:
	var foi := await e.criar_cofre(sala, _nome_do_cofre.text.strip_edges() if _nome_do_cofre.text.strip_edges() else nome, _senhas[0].text, _lembrar.button_pressed)
	if not is_inside_tree():
		return
	if foi:
		fechar()
		return
	_falta_cofre = sala
	_criar.disabled = false
	_criar.text = "Tentar o cofre de novo"
	falhar("A sala foi criada, mas o cofre não. " + e.aviso)
	e.aviso = ""


## A equipe pronta diz quem entra em cada lugar; o tamanho escolhido continua.
func _partir_de(m: Dictionary) -> void:
	_papeis.assign(m.get("papeis", []))
	for c in _so_equipe:
		c.visible = not m.is_empty()
	_listar()


func _mudar_tamanho(n: int) -> void:
	_quantos = n
	_listar()


func _listar() -> void:
	Ui.limpar(_lista)
	for i in mini(_quantos, _papeis.size()):
		var resumo := Ui.paragrafo("", 13, Ui.SUAVE)
		var o := escolha(e, _papeis[i], func(p: Dictionary) -> void:
			_papeis[i] = p.papel
			resumo.text = p.resumo
			_avisar())
		o.tooltip_text = "Profissão da pessoa %d" % (i + 1)
		o.custom_minimum_size.x = 250
		resumo.text = e.profissao(_papeis[i]).get("resumo", "")
		var n := Ui.rotulo(str(i + 1), 15, 800)
		n.custom_minimum_size.x = 20
		_lista.add_child(Ui.linha([n, o, resumo], 10))
	_avisar()


func _avisar() -> void:
	var l := _papeis.slice(0, _quantos)
	if "coordenador" not in l:
		_aviso.text = "Sem um Coordenador você conversa com cada um, mas a equipe não faz missões juntas."
	elif l.size() == 1:
		_aviso.text = "Só com o Coordenador não dá para fazer missões: ponha mais alguém."
	else:
		_aviso.text = "Só gasta quem recebe trabalho, e o Coordenador chama só quem precisa. Dá para mudar tudo depois."


## Lista de profissões por área. `mudou` recebe a escolhida.
static func escolha(estado: Estado, papel: String, mudou: Callable) -> OptionButton:
	var o := OptionButton.new()
	o.fit_to_longest_item = false
	o.clip_text = true
	var grupo := ""
	for p: Dictionary in estado.profissoes:
		if p.grupo != grupo:
			grupo = p.grupo
			o.add_separator(grupo)
		o.add_item(p.nome)
		o.set_item_metadata(o.item_count - 1, p)
		o.set_item_tooltip(o.item_count - 1, p.resumo)
		if p.papel == papel:
			o.select(o.item_count - 1)
	o.item_selected.connect(func(i: int) -> void: mudou.call(o.get_item_metadata(i)))
	return o


func _salvar() -> void:
	var nome := _nome.text.strip_edges() if _nova else ""
	if _criar.disabled:
		return
	if _nova and nome.is_empty():
		falhar("Dê um nome para a sala.")
		_nome.grab_focus()
		return
	if _cofre.button_pressed:
		var ruim := TelaCofre.conferir(_senhas[0].text, _senhas[1].text)
		if ruim:
			falhar(ruim)
			return
	if _falta_cofre:
		_criar.disabled = true
		await _criar_cofre(_falta_cofre, nome)
		return
	var pessoas := []
	for p in _papeis.slice(0, _quantos):
		pessoas.append({"papel": p, "modelo": _ia} if _ia else {"papel": p})
	_criar.disabled = true
	if await e.criar_equipe(pessoas, nome):
		if _nova and (_tamanho or _parede):
			await e.editar_sala({"aparencia": {"tamanho": _tamanho, "parede": _parede, "tema": Escritorio.tema_do_nome(nome)}})
		if _cofre.button_pressed:
			await _criar_cofre(e.projeto.id, nome)
			return
		fechar()
		return
	_criar.disabled = false
	falhar(e.aviso)
	e.aviso = ""
