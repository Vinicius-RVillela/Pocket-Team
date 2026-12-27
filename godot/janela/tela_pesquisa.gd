class_name TelaPesquisa
extends TelaDaSala
## Uma pergunta para a web, respondida com a lista do que foi lido.

var _missao := {}
var _pergunta: TextEdit
var _quem := OptionButton.new()
var _livre := true
var _tudo := Ui.coluna([], 12)
var _acao: Button
var _antes := 0


func _init(estado: Estado) -> void:
	super(estado, "Pesquisa com fontes", 760)
	corpo.add_child(_tudo)
	_acao = Ui.botao("Pesquisar", _comecar)
	pe.add_child(Ui.botao("Fechar", fechar, "Leve", "A pesquisa continua"))
	pe.add_child(_acao)
	for a in e.agentes:
		if Estado.do_claude(a.modelo):
			_quem.add_item("%s (%s)" % [a.nome, Estado.nome_do_modelo(a.modelo)], a.id)
	_quem.fit_to_longest_item = false
	_quem.custom_minimum_size.y = 42
	e.mudou.connect(_atualizar)
	if e.missao.get("forma") == "pesquisa" and e.missao.estado in ["ativa", "concluida"]:
		_missao = e.missao
		_atualizar()
	else:
		_formulario()


func _formulario() -> void:
	_missao = {}
	_antes = 0
	if _quem.get_parent():
		_quem.get_parent().remove_child(_quem)
	Ui.limpar(_tudo)
	_acao.visible = true
	_acao.disabled = _quem.item_count == 0
	_pergunta = Ui.campo("", "Ex.: Quanto custa registrar uma marca no Brasil em 2026?", 3)
	_tudo.add_child(Ui.com_nome("O que você quer saber", _pergunta))
	_tudo.add_child(Ui.com_nome("Quem pesquisa", Ui.esticar(_quem)) if _quem.item_count else Ui.paragrafo("A pesquisa precisa de um agente do seu plano Claude nesta sala."))
	_tudo.add_child(Ui.chave("Ler sites sem perguntar", "Vale só para esta pesquisa e só para páginas públicas. Desligado, você aprova cada página. Ele não vê os seus arquivos.", _livre, func(v: bool) -> bool:
		_livre = v
		return true))
	_tudo.add_child(Ui.paragrafo("Toda afirmação traz o número da fonte. O programa confere se a página foi mesmo encontrada ou aberta, e avisa quando não foi.", 14, Ui.SUAVE))


func _comecar() -> void:
	if not _pergunta.text.strip_edges():
		falhar("Escreva o que você quer saber.")
		return
	_acao.disabled = true
	var r := await pedir("POST", "pesquisas", {"pergunta": _pergunta.text.strip_edges(), "agente_id": _quem.get_selected_id(), "web_livre": _livre})
	if not r:
		return
	_acao.disabled = false
	if r.certo():
		_missao = r.dados
		_atualizar()
		e._recarregar_sessoes()


func _atualizar() -> void:
	if _missao.is_empty():
		return
	if e.missao.get("id") == _missao.id:
		_missao = e.missao
	var agora := hash([_missao, e.aprovacoes.size()])
	if agora == _antes:
		return
	_antes = agora
	_acao.visible = false
	Ui.limpar(_tudo)
	_tudo.add_child(Ui.texto_livre(str(_missao.pedido), 17, Ui.TINTA, 700))
	if _missao.estado == "ativa":
		var a := e._agente(_missao.tarefas[0].agente_id) if _missao.tarefas else null
		_tudo.add_child(Ui.paragrafo("Pesquisando… Pode fechar: o resultado fica no quadro." if not a or not e.chamando(a) else "Ele espera a sua resposta na sala. Feche esta janela para responder.", 15, Ui.SUAVE))
	else:
		_tudo.add_child(Ui.texto_livre(sem_fontes(str(_missao.resultado)) if _missao.get("resultado") else "A pesquisa não terminou. " + str(_missao.get("erro") if _missao.get("erro") else ""), 15))
	_tudo.add_child(fontes(_missao.get("fontes", [])))
	if _missao.estado != "ativa":
		var outra := Ui.botao("Pesquisar outra coisa", _formulario, "Leve")
		outra.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_tudo.add_child(outra)


## O resultado sem a lista do fim: ela aparece ao lado, com botões.
static func sem_fontes(t: String) -> String:
	var i := t.rfind("\n## Fontes")
	return (t.left(i) if i >= 0 else t).replace("**Atenção:**", "Atenção:").strip_edges()


static func fontes(lista: Array) -> Control:
	var c := Ui.coluna([], 6)
	if lista.is_empty():
		return c
	c.add_child(Ui.rotulo("Fontes", 17, 800))
	var citadas := lista.filter(func(f: Dictionary) -> bool: return f.get("numero") != null)
	for f: Dictionary in citadas:
		c.add_child(_fonte(f))
	var resto := lista.size() - citadas.size()
	if resto > 0:
		c.add_child(Ui.paragrafo("Mais %d %s, mas não %s." % [resto, "página apareceu na busca" if resto == 1 else "páginas apareceram na busca", "foi citada" if resto == 1 else "foram citadas"], 13, Ui.SUAVE))
	return c


static func _fonte(f: Dictionary) -> Control:
	var url := str(f.url)
	var site := url.get_slice("://", 1).get_slice("/", 0)
	var sobre := [site, "página lida" if f.aberta else "só vista na busca, sem abrir"]
	if f.get("publicada"):
		sobre.append("de " + str(f.publicada))
	var c := Ui.coluna([Ui.texto_livre("%d. %s" % [f.numero, f.titulo if f.titulo else url], 14, Ui.TINTA, 650), Ui.paragrafo(", ".join(sobre), 13, Ui.SUAVE if f.aberta else Color("8a5a00"))], 0)
	if f.get("trecho"):
		c.add_child(Ui.texto_livre("“%s”" % f.trecho, 13, Ui.SUAVE))
	return quadradinho(Ui.linha([Ui.esticar(c), Ui.botao("Abrir", abrir.bind(url), "Leve", "Abrir no navegador: " + url)], 6))


## Abre no navegador da pessoa, e só endereços da web.
static func abrir(url: String) -> void:
	if url.begins_with("https://") or url.begins_with("http://"):
		var com := OS.get_environment("EQUIPE_CLAUDIO_ABRIR")
		OS.create_process(com if com else "xdg-open", [url])
