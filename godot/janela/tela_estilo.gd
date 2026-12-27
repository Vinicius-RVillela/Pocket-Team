class_name TelaEstilo
extends TelaDaSala
## O jeito de escrever da pessoa, tirado de textos dela, e quem da equipe escreve assim.

const EXTENSOES := ["txt", "md", "docx", "odt", "pdf"]

var _todos: Array = []
var _id := 0
var _tudo := Ui.coluna([], 12)
var _novo: TextEdit
var _regras: TextEdit


func _init(estado: Estado) -> void:
	super(estado, "Meu estilo", 760)
	corpo.add_child(Ui.paragrafo("Mostre textos que você escreveu, e os agentes que você marcar passam a escrever parecido em e-mails, posts, anúncios e mensagens. O programa mede o seu jeito aqui no computador, sem gastar.", 15))
	corpo.add_child(_tudo)
	corpo.add_child(Ui.paragrafo("Os textos ficam neste computador e só vão para o Claude, junto com os pedidos desses agentes. Os gratuitos e as outras IAs nunca recebem. Senhas que eu reconhecer são cobertas, mas confira antes de colar. Use só textos seus: em conversa copiada, tire o que os outros disseram.", 13, Ui.SUAVE))
	pe.add_child(Ui.botao("Fechar", fechar, "Leve"))
	_ler.call_deferred()


func _ler() -> void:
	var r := await pedir("GET", "/v1/estilos")
	if r and r.certo():
		_todos = r.dados
		_mostrar()


func _este() -> Dictionary:
	for x: Dictionary in _todos:
		if x.id == _id:
			return x
	return _todos[0] if not _todos.is_empty() else {}


## Uma resposta do programa que traz o estilo inteiro de novo.
func _trocar(r: Programa.Resposta) -> bool:
	if not r or not r.certo():
		return false
	_id = r.dados.id
	_todos = _todos.filter(func(x: Dictionary) -> bool: return x.id != _id)
	_todos.append(r.dados)
	_todos.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.id < b.id)
	_mostrar()
	return true


func _criar() -> void:
	var nome := "Meu jeito"
	if not _todos.is_empty():
		nome = await Dialogo.perguntar(get_parent(), "Novo estilo", "Nome. Ex.: Loja, Trabalho", 1, "", "Criar")
	if nome:
		_trocar(await pedir("POST", "/v1/estilos", {"nome": nome}))


func _mostrar() -> void:
	# O que a pessoa estava escrevendo não se perde quando a lista muda.
	var rascunho := _novo.text if is_instance_valid(_novo) else ""
	Ui.limpar(_tudo)
	var x := _este()
	if x.is_empty():
		var b := Ui.botao("Começar", _criar)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_tudo.add_child(b)
		return
	_id = x.id
	var abas := Ui.fluxo([])
	for y: Dictionary in _todos:
		abas.add_child(Ui.chip(y.nome, y.id == _id, func() -> void:
			_id = y.id
			_mostrar()))
	abas.add_child(Ui.botao("+", _criar, "Leve", "Novo estilo"))
	_tudo.add_child(abas)
	_novo = Ui.campo(rascunho, "Cole aqui um texto que você escreveu: e-mail, post, mensagem…", 4)
	_tudo.add_child(_novo)
	_tudo.add_child(Ui.linha([Ui.botao("Usar este texto", _colar), Ui.botao("Escolher arquivo", _arquivo, "Leve", "txt, md, docx, odt ou pdf")]))
	for t: Dictionary in x.textos:
		_tudo.add_child(quadradinho(Ui.linha([Ui.esticar(Ui.coluna([Ui.paragrafo(t.nome, 14, Ui.TINTA, 650), Ui.paragrafo("%d letras. %s" % [t.letras, Estado.curto(t.comeco, 90)], 13, Ui.SUAVE)], 0)),
			Ui.botao("×", _tirar.bind(t), "Leve", "Tirar este texto: " + t.nome)])))
	if not x.jeito.is_empty():
		_tudo.add_child(Ui.com_nome("O que eu percebi", Ui.texto_livre("\n".join(x.jeito.map(func(j: String) -> String: return "• " + j)), 14)))
	elif not x.textos.is_empty():
		_tudo.add_child(Ui.paragrafo("Ainda é pouco para medir. Com três ou mais textos fica melhor.", 14, Ui.SUAVE))
	_regras = Ui.campo(x.regras, "Ex.: nunca uso gíria; termino com “Abraço”", 2)
	_tudo.add_child(Ui.com_nome("O que você quer pedir além disso", Ui.linha([Ui.esticar(_regras), Ui.botao("Salvar", _salvar, "Leve", "Salvar o pedido")])))
	var quem := Ui.fluxo([])
	for a in e.agentes:
		var fora := not Estado.do_claude(a.modelo)
		var b := Ui.botao(a.nome, func() -> void: pass, "Chip", "Só os agentes do Claude recebem os seus textos" if fora else "Escrever no meu estilo: " + a.nome)
		b.toggle_mode = true
		b.disabled = fora
		b.set_pressed_no_signal(x.agentes.any(func(i: Variant) -> bool: return int(i) == a.id))
		b.toggled.connect(func(_v: bool) -> void: _marcar(quem))
		b.set_meta("agente", a.id)
		quem.add_child(b)
	_tudo.add_child(Ui.com_nome("Quem desta sala escreve assim", quem))
	if x.letras_por_pedido > 0:
		_tudo.add_child(Ui.paragrafo("Cada pedido deles leva umas %d letras a mais." % x.letras_por_pedido, 13, Ui.SUAVE))
	var apagar := Ui.botao("Apagar este estilo", _apagar.bind(x), "Leve")
	apagar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_tudo.add_child(apagar)


func _colar() -> void:
	var t := _novo.text.strip_edges()
	if not t:
		falhar("Cole um texto primeiro.")
		return
	var r := await pedir("POST", "/v1/estilos/%d/textos" % _id, {"texto": t})
	if r and r.certo():
		_novo.text = ""
		_trocar(r)


func _arquivo() -> void:
	var f := FileDialog.new()
	f.use_native_dialog = true
	f.access = FileDialog.ACCESS_FILESYSTEM
	f.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	f.title = "Escolher um texto seu"
	f.filters = PackedStringArray([", ".join(EXTENSOES.map(func(x: String) -> String: return "*." + x)) + ";Textos"])
	f.current_dir = OS.get_environment("HOME")
	f.file_selected.connect(func(c: String) -> void:
		f.queue_free()
		guardar(c))
	f.canceled.connect(f.queue_free)
	add_child(f)
	f.popup_centered(Vector2i(800, 560))


func guardar(caminho: String) -> void:
	_trocar(await pedir("POST", "/v1/estilos/%d/textos" % _id, {"caminho": caminho}))


func _tirar(t: Dictionary) -> void:
	var r := await pedir("DELETE", "/v1/estilos/textos/%d" % t.id)
	if r and r.certo():
		_ler()


func _salvar() -> void:
	_trocar(await pedir("PATCH", "/v1/estilos/%d" % _id, {"regras": _regras.text}))


func _marcar(quem: Control) -> void:
	var l := []
	for b: Button in quem.get_children():
		if b.button_pressed:
			l.append(b.get_meta("agente"))
	var r := await pedir("POST", "/v1/estilos/%d/agentes" % _id, {"projeto_id": _sala, "agentes": l})
	if r and r.certo():
		for a in e.agentes:
			if a.id in l:
				a.dados.estilo_id = _id
			elif a.dados.get("estilo_id") == _id:
				a.dados.estilo_id = null
	_ler()


func _apagar(x: Dictionary) -> void:
	if await Dialogo.confirmar(get_parent(), "Apagar o estilo “%s”?" % x.nome, "Os textos guardados aqui somem, e os agentes voltam a escrever do jeito deles. Os seus arquivos não mudam.", "Apagar"):
		var r := await pedir("DELETE", "/v1/estilos/%d" % x.id)
		if r and r.certo():
			for a in e.agentes:
				if a.dados.get("estilo_id") == x.id:
					a.dados.estilo_id = null
			_id = 0
			_ler()
