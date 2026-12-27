class_name TelaCriarSkill
extends TelaDaSala
## Um agente do Claude escreve a skill em .md; a pessoa salva o arquivo ou já adiciona.

var _skills: TelaSkills
var _texto: TextEdit
var _quem := OptionButton.new()
var _mandar: Button
var _feitas := Ui.coluna([], 10)
var _antes := 0


func _init(estado: Estado, skills: TelaSkills) -> void:
	super(estado, "Pedir uma skill ao Claude", 700)
	_skills = skills
	pe.add_child(Ui.botao("Fechar", fechar, "Leve"))
	var do_claude := e.agentes.filter(func(a: Agente) -> bool: return Estado.do_claude(a.modelo))
	if do_claude.is_empty():
		corpo.add_child(Ui.paragrafo("Esta sala não tem ninguém do Claude para escrever a skill. Crie um agente do Claude e volte aqui."))
		return
	_texto = Ui.campo("", "Ex.: escrever descrição de produto do meu jeito, curta, com medida e preço no fim", 4)
	_texto.text_changed.connect(_ver)
	corpo.add_child(Ui.com_nome("O que a skill deve ensinar?", _texto))
	# Quem é do ramo; senão, o Sonnet, que escreve bem e gasta menos que o Opus.
	var melhor := 0
	for i in do_claude.size():
		if "sonnet" in do_claude[i].modelo:
			melhor = i
			break
	for i in do_claude.size():
		var a: Agente = do_claude[i]
		_quem.add_item("%s (%s)" % [a.nome, Estado.nome_do_modelo(a.modelo)], a.id)
		if str(a.dados.papel) == "criador de skills":
			melhor = i
	_quem.select(melhor)
	_quem.fit_to_longest_item = false
	_quem.custom_minimum_size = Vector2(280, 42)
	_quem.tooltip_text = "Quem escreve"
	_mandar = Ui.botao("Escrever skill", _pedir)
	corpo.add_child(Ui.linha([_quem, Ui.esticar(Ui.paragrafo("Gasta uma mensagem do seu plano.", 13, Ui.SUAVE)), _mandar]))
	corpo.add_child(_feitas)
	e.programa.evento.connect(func(x: Dictionary) -> void:
		if x.tipo == "avulso" and x.get("projeto_id") == _sala:
			_ler())
	_ver()
	_ler()


func _ver() -> void:
	_mandar.disabled = _texto.text.strip_edges().is_empty()


func _pedir() -> void:
	_mandar.disabled = true
	var r := await pedir("POST", "avulsos", {"agente_id": _quem.get_selected_id(), "acao": "skill", "texto": _texto.text})
	if not r:
		return
	if r.certo():
		_texto.text = ""
		_ler()
	_ver()


func _ler() -> void:
	var r := await e.programa.pedir("GET", "/v1/projetos/%d/avulsos" % _sala)
	if not is_inside_tree() or not r.certo():
		return
	var l: Array = r.dados.filter(func(x: Dictionary) -> bool: return x.acao == "skill")
	if hash(l) == _antes:
		return
	_antes = hash(l)
	Ui.limpar(_feitas)
	for x: Dictionary in l:
		var titulo := Ui.linha([Ui.paragrafo("Skill escrita por " + x.agente if x.estado == "pronto" else "%s está escrevendo…" % x.agente if x.estado == "fazendo" else "%s não conseguiu escrever" % x.agente, 15, Ui.TINTA, 750)], 4)
		if x.estado != "fazendo":
			titulo.add_child(Ui.botao("×", func() -> void:
				if (await pedir("DELETE", "/v1/avulsos/%d" % x.id)) != null:
					_ler(), "Leve", "Apagar este pedido"))
		var c := Ui.coluna([titulo, Ui.paragrafo("“%s”" % Estado.curto(x.origem, 140), 13, Ui.SUAVE)], 6)
		if x.estado == "pronto":
			c.add_child(Ui.linha([Ui.botao("Conferir e adicionar", _adicionar.bind(x), "Verde"), Ui.botao("Salvar .md", _salvar.bind(x), "Leve", "Guardar o arquivo no computador")]))
		elif x.estado == "falhou":
			c.add_child(Ui.paragrafo(str(x.resultado) if x.resultado else "Tente de novo.", 14, Ui.TOMATE))
		_feitas.add_child(quadradinho(c))


func _rascunho(x: Dictionary) -> Dictionary:
	var r := await pedir("POST", "/v1/rascunho-de-skill", {"texto": str(x.resultado)})
	return r.dados if r and r.certo() else {}


func _adicionar(x: Dictionary) -> void:
	var s := await _rascunho(x)
	if s and is_instance_valid(_skills):
		fechar()
		_skills.revisar(s)


func _salvar(x: Dictionary) -> void:
	var s := await _rascunho(x)
	if s.is_empty():
		return
	var f := FileDialog.new()
	f.use_native_dialog = true
	f.access = FileDialog.ACCESS_FILESYSTEM
	f.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	f.title = "Salvar a skill"
	f.add_filter("*.md", "Skill em .md")
	f.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	f.current_file = (str(s.nome).validate_filename() if s.nome else "skill") + ".md"
	f.file_selected.connect(func(c: String) -> void:
		f.queue_free()
		gravar(c, s.md))
	f.canceled.connect(f.queue_free)
	add_child(f)
	f.popup_centered(Vector2i(800, 560))


func gravar(caminho: String, md: String) -> void:
	var a := FileAccess.open(caminho if caminho.get_extension() else caminho + ".md", FileAccess.WRITE)
	if a == null:
		falhar("Não deu para salvar aí. Escolha outra pasta.")
		return
	a.store_string(md)
	a.close()
	falhar("")
