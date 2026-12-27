class_name TelaGosto
extends TelaDaSala
## O que um agente sabe do gosto da pessoa: as regras, e as notas de onde elas saem.

var a: Agente
var _resumo := Ui.paragrafo("", 15, Ui.TINTA, 650)
var _regras := Ui.coluna([], 6)
var _notas := Ui.coluna([], 6)
var _aprender: Button
var _custo := Ui.paragrafo("", 13, Ui.SUAVE)
var _antes := 0


func _init(estado: Estado, agente: Agente) -> void:
	super(estado, "O seu gosto, para " + agente.nome, 680)
	a = agente
	pe.add_child(Ui.botao("Fechar", fechar, "Leve"))
	corpo.add_child(_resumo)
	_aprender = Ui.botao("Aprender com as notas", _pedir, "Verde")
	_aprender.disabled = true
	corpo.add_child(Ui.linha([_aprender, Ui.esticar(_custo)], 12))
	corpo.add_child(Ui.linha([Ui.esticar(Ui.coluna([Ui.rotulo("Regras que ele segue", 17, 800),
		Ui.paragrafo("As suas ele nunca troca. As que ele aprendeu mudam quando aprende de novo.", 13, Ui.SUAVE)], 0)), Ui.botao("Escrever uma regra", _escrever, "Leve")]))
	corpo.add_child(_regras)
	corpo.add_child(Ui.rotulo("Suas notas", 17, 800))
	corpo.add_child(_notas)
	if not e.projeto.memoria:
		corpo.add_child(Ui.paragrafo("A memória desta sala está desligada: ele não lê nada disto. Ligue em Personalizar, na aba Memória.", 14, Ui.TOMATE, 650))
	e.programa.evento.connect(func(x: Dictionary) -> void:
		if x.tipo in ["avulso", "gosto"] and x.get("projeto_id") == _sala:
			_ler())
	_ler()


func _ler() -> void:
	var r := await e.programa.pedir("GET", "/v1/agentes/%d/gosto" % a.id)
	if not is_inside_tree() or not r.certo() or hash(r.dados) == _antes:
		return
	_antes = hash(r.dados)
	var g: Dictionary = r.dados
	_resumo.text = "Nenhuma resposta dele tem estrelas ainda." if g.quantas == 0 else "Média de %s estrelas em %s." % [("%.1f" % g.media).replace(".", ","), "1 resposta" if g.quantas == 1 else "%d respostas" % g.quantas]
	var aprendendo: bool = g.estado == "fazendo"
	_aprender.disabled = aprendendo or g.faltam > 0
	_aprender.text = "Aprendendo…" if aprendendo else "Aprender com as notas"
	_custo.text = "Falta %s para ele ter de onde aprender." % ("1 nota" if g.faltam == 1 else "dar %d notas" % g.faltam) if g.faltam > 0 else "Gasta uma mensagem dele. As estrelas não gastam nada."
	if g.estado == "falhou" and not aprendendo:
		_custo.text = "Da última vez não deu certo: %s" % g.motivo
	Ui.limpar(_regras)
	for x: Dictionary in g.regras:
		_regras.add_child(Ui.linha([Ui.esticar(Ui.coluna([Ui.paragrafo(x.texto, 15), Ui.paragrafo("Sua" if x.do_usuario else "Ele aprendeu", 13, Ui.SUAVE)], 0)),
			Ui.botao("Corrigir", _corrigir.bind(x), "Leve"), Ui.botao("×", _mandar.bind("DELETE", "/v1/gosto/%d" % x.id), "Leve", "Apagar esta regra")], 6))
	if g.regras.is_empty():
		_regras.add_child(Ui.paragrafo("Nenhuma regra ainda.", 14, Ui.SUAVE))
	Ui.limpar(_notas)
	for n: Dictionary in g.notas:
		var est := Estrelas.new(n.estrelas, 16)
		est.escolheu.connect(func(k: int) -> void: e.dar_estrelas(n.mensagem_id, k, n.texto if k else ""))
		est.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var textos := Ui.coluna([Ui.paragrafo(n.texto if n.texto else "Sem comentário", 15, Ui.TINTA if n.texto else Ui.SUAVE), Ui.paragrafo("%s, %s" % [Estado.curto(n.pedido, 80), Ui.quando(n.criada_em)], 13, Ui.SUAVE)], 0)
		_notas.add_child(Ui.linha([est, Ui.esticar(textos)], 10))
	if g.notas.is_empty():
		_notas.add_child(Ui.paragrafo("Dê estrelas embaixo de cada resposta, na conversa com ele.", 14, Ui.SUAVE))


func _mandar(metodo: String, onde: String, dados: Variant = null) -> void:
	var r := await pedir(metodo, onde, dados)
	if r and r.certo():
		_ler()


func _pedir() -> void:
	_aprender.disabled = true
	_antes = 0
	await _mandar("POST", "/v1/agentes/%d/gosto/aprender" % a.id)
	if is_inside_tree() and erro.visible:
		_ler()


func _escrever() -> void:
	var t := await Dialogo.perguntar(get_parent(), "Uma regra sua", "Ex.: Textos de no máximo cinco linhas", 2)
	if t:
		_mandar("POST", "/v1/agentes/%d/gosto" % a.id, {"texto": t})


func _corrigir(x: Dictionary) -> void:
	var t := await Dialogo.perguntar(get_parent(), "Corrigir a regra", "", 2, x.texto, "Guardar")
	if t:
		_mandar("PATCH", "/v1/gosto/%d" % x.id, {"texto": t})
