class_name TelaVersoes
extends TelaDaSala
## O Git em português: guardar uma versão, ver o que mudou e voltar.

const _TIPOS := {"novo": "Novo", "mudado": "Mudado", "apagado": "Apagado"}
var _agora := Ui.coluna([], 10)
var _historia := Ui.coluna([], 8)
var _texto: LineEdit
var _fora := {}
var _estado := {}
var _ocupado := false


func _init(estado: Estado) -> void:
	super(estado, "Versões do projeto", 780)
	pe.add_child(Ui.botao("Fechar", fechar))
	if sem_pasta():
		return
	_texto = Ui.campo("", "Ex.: Página inicial nova")
	_texto.text_submitted.connect(func(_t: String) -> void: _salvar(false))
	corpo.add_child(_agora)
	corpo.add_child(_historia)
	e.programa.evento.connect(func(x: Dictionary) -> void:
		if x.tipo == "mudancas" and x.get("projeto_id") == _sala and not _ocupado:
			_carregar())
	_carregar()


func _carregar() -> void:
	var r := await pedir("GET", "git")
	if not r or not r.certo():
		return
	_estado = r.dados
	if _texto.get_parent():
		_texto.get_parent().remove_child(_texto)
	Ui.limpar(_agora)
	match _estado.situacao:
		"sem_git": _agora.add_child(_comecar())
		"dentro_de_outro": _agora.add_child(Ui.paragrafo("A pasta desta sala está dentro de outro projeto que já guarda versões. Para usar aqui, escolha a pasta principal dele em Personalizar."))
		"filtro": _agora.add_child(Ui.paragrafo("Este projeto usa uma configuração especial do Git (como o LFS) que o programa não roda sozinho, por segurança. Salve as versões dele pelo terminal."))
		"pronto": _mudancas()
		_: _agora.add_child(Ui.paragrafo("Escolha a pasta de trabalho da sala em Personalizar."))
	if _estado.situacao == "pronto" and _estado.tem_versoes:
		_ler_historia(0)
	else:
		Ui.limpar(_historia)


func _comecar() -> Control:
	var b := Ui.botao("Começar a guardar versões", func() -> void:
		var r := await pedir("POST", "git")
		if r and r.certo():
			_carregar())
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return Ui.coluna([Ui.paragrafo("Esta pasta ainda não guarda versões. Com elas, dá para voltar o projeto inteiro a qualquer ponto que você salvou. Nada sai deste computador.", 15), b], 10)


func _mudancas() -> void:
	if _estado.get("impedimento"):
		_agora.add_child(quadradinho(Ui.paragrafo(_estado.impedimento, 14, Ui.TINTA, 600), Ui.AMARELO))
	if _estado.arquivos.is_empty():
		_agora.add_child(Ui.paragrafo("Tudo salvo. Quando algo mudar na pasta, aparece aqui.", 15, Ui.TINTA, 600))
		return
	var n: int = _estado.arquivos.size()
	_agora.add_child(Ui.rotulo("Ainda não salvo: " + ("1 arquivo" if n == 1 else "%d arquivos" % n), 16, 800))
	var lista := Ui.coluna([], 4)
	for x: Dictionary in _estado.arquivos:
		var c := CheckBox.new()
		c.tooltip_text = "Incluir " + x.caminho
		c.set_pressed_no_signal(not _fora.has(x.caminho))
		c.toggled.connect(func(v: bool) -> void:
			if v:
				_fora.erase(x.caminho)
			else:
				_fora[x.caminho] = true)
		var a := arquivo(x, _TIPOS.get(x.tipo, x.tipo), func() -> Programa.Resposta: return await pedir("POST", "git/arquivo", {"caminho": x.caminho}), c)
		if x.get("alerta"):
			a.add_child(Ui.paragrafo(x.alerta, 13, Ui.TOMATE, 600))
		lista.add_child(a)
	_agora.add_child(quadradinho(Rolagem.new(lista, 230)))
	if _estado.cortou:
		_agora.add_child(Ui.paragrafo("São muitos arquivos: só os primeiros aparecem na lista. Salvar guarda todos.", 13, Ui.SUAVE))
	if not _estado.get("impedimento"):
		_agora.add_child(Ui.com_nome("O que mudou, em poucas palavras", Ui.linha([_texto, Ui.botao("Salvar versão", _salvar.bind(false), "Verde")])))


func _salvar(assim_mesmo: bool) -> void:
	if _ocupado:
		return
	if not _texto.text.strip_edges():
		falhar("Escreva em poucas palavras o que mudou.")
		return
	var d := {"texto": _texto.text.strip_edges(), "assim_mesmo": assim_mesmo}
	if not _fora.is_empty():
		d.caminhos = _estado.arquivos.map(func(x: Dictionary) -> String: return x.caminho).filter(func(c: String) -> bool: return not _fora.has(c))
	_ocupado = true
	var r := await pedir("POST", "git/salvar", d, ["tem_segredo"], 120)
	_ocupado = false
	if not r:
		return
	if r.codigo == "tem_segredo":
		if await Dialogo.confirmar(get_parent(), "Parece haver uma senha ou chave", r.erro, "Salvar assim mesmo") and is_inside_tree():
			_salvar(true)
	elif r.certo():
		_texto.text = ""
		_fora.clear()
		_carregar()


func _ler_historia(pular: int) -> void:
	var r := await pedir("GET", "git/versoes?pular=%d" % pular)
	if not r or not r.certo():
		return
	if pular == 0:
		Ui.limpar(_historia)
		_historia.add_child(Ui.rotulo("Versões salvas", 16, 800))
	for v: Dictionary in r.dados:
		_historia.add_child(_versao(v, pular == 0 and v == r.dados[0]))
	if r.dados.size() == 50:
		var mais := Ui.botao("Ver mais antigas", func() -> void: pass, "Leve")
		mais.pressed.connect(func() -> void:
			mais.queue_free()
			_ler_historia(pular + 50))
		_historia.add_child(mais)


func _versao(v: Dictionary, atual: bool) -> Control:
	var dentro := Ui.coluna([], 4)
	dentro.visible = false
	var ver := Ui.botao("Ver", func() -> void: pass, "Leve", "Ver a versão: " + v.titulo)
	ver.pressed.connect(func() -> void:
		dentro.visible = not dentro.visible
		ver.text = "Esconder" if dentro.visible else "Ver"
		if not dentro.visible or dentro.get_child_count():
			return
		var r := await pedir("GET", "git/versoes/" + v.versao)
		if r and r.certo() and is_instance_valid(dentro) and dentro.get_child_count() == 0:
			if v.texto:
				dentro.add_child(Ui.texto_livre(v.texto, 13, Ui.SUAVE))
			for x: Dictionary in r.dados:
				dentro.add_child(arquivo(x, _TIPOS.get(x.tipo, x.tipo), func() -> Programa.Resposta: return await pedir("POST", "git/arquivo", {"caminho": x.caminho, "versao": v.versao}))))
	var l := Ui.linha([Ui.esticar(Ui.coluna([Ui.paragrafo(v.titulo, 15, Ui.TINTA, 650), Ui.paragrafo("%s, %s%s" % [_quando(v.em), v.autor, ", a mais nova" if atual else ""], 13, Ui.SUAVE)], 0)), ver], 4)
	if not _estado.get("impedimento"):
		l.add_child(Ui.botao("Voltar a esta", _voltar.bind(v, false), "Leve", "Voltar o projeto à versão: " + v.titulo))
	return quadradinho(Ui.coluna([l, dentro], 6))


## O Git guarda a hora com o fuso escrito no fim; a hora de lá é a que vale.
static func _quando(iso: String) -> String:
	return "%s/%s/%s %s" % [iso.substr(8, 2), iso.substr(5, 2), iso.left(4), iso.substr(11, 5)]


func _voltar(v: Dictionary, assim_mesmo: bool) -> void:
	if not assim_mesmo and not await Dialogo.confirmar(get_parent(), "Voltar a “%s”?" % v.titulo,
			"Os arquivos do projeto ficam como estavam nessa versão. O que você tem agora é salvo antes, então dá para desfazer.", "Voltar"):
		return
	if not is_inside_tree():
		return
	_ocupado = true
	var r := await pedir("POST", "git/voltar", {"versao": v.versao, "assim_mesmo": assim_mesmo}, ["tem_segredo"], 120)
	_ocupado = false
	if not r:
		return
	if r.codigo == "tem_segredo":
		if await Dialogo.confirmar(get_parent(), "Parece haver uma senha ou chave", r.erro + "\n\nPara voltar, o programa salva antes o que está na pasta.", "Continuar assim mesmo") and is_inside_tree():
			_voltar(v, true)
	elif r.certo():
		_carregar()
