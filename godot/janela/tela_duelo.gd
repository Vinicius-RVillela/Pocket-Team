class_name TelaDuelo
extends TelaDaSala
## O mesmo pedido feito por dois agentes, lado a lado, para a pessoa escolher.

var _missao := {}
var _pedido: TextEdit
var _quem: Array[OptionButton] = []
var _tudo := Ui.coluna([], 12)
var _acao: Button
var _mostrado := 0
var _vez := 0


func _init(estado: Estado, missao := {}) -> void:
	super(estado, "Duas soluções", 900)
	corpo.add_child(_tudo)
	_acao = Ui.botao("Começar", _comecar)
	pe.add_child(Ui.botao("Fechar", fechar, "Leve"))
	pe.add_child(_acao)
	_missao = missao
	if missao.is_empty() and e.missao.get("forma") == "duelo" and not e.missao.tarefas.any(func(t: Dictionary) -> bool: return t.escolhida) and e.missao.estado in ["ativa", "concluida"]:
		_missao = e.missao
	e.mudou.connect(_atualizar)
	if _missao.is_empty():
		_formulario()
	else:
		_atualizar()


func _formulario() -> void:
	_missao = {}
	_mostrado = 0
	Ui.limpar(_tudo)
	_acao.visible = true
	if e.agentes.size() < 2:
		_acao.disabled = true
		_tudo.add_child(Ui.paragrafo("Precisa de dois agentes nesta sala."))
		return
	_pedido = Ui.campo("", "Ex.: Refaça a página inicial, com foco em vender mais.", 4)
	_quem.clear()
	var l := Ui.linha([], 12)
	for i in 2:
		var o := OptionButton.new()
		o.fit_to_longest_item = false
		o.custom_minimum_size.y = 42
		o.clip_text = true
		for a in e.agentes:
			o.add_item("%s (%s)" % [a.nome, Estado.nome_do_modelo(a.modelo)], a.id)
		# Quem coordena fica de fora da sugestão, se houver gente.
		o.select(mini(i + (1 if e.agentes.size() > 2 else 0), e.agentes.size() - 1))
		_quem.append(o)
		l.add_child(Ui.esticar(Ui.com_nome(["Primeiro", "Segundo"][i], Ui.esticar(o))))
	_tudo.add_child(Ui.com_nome("O que os dois devem fazer", _pedido))
	_tudo.add_child(l)
	_tudo.add_child(Ui.paragrafo("Cada um trabalha numa cópia da pasta, sem ver a do outro. O seu projeto só muda quando você escolher. Gasta cerca do dobro de um pedido comum.", 14, Ui.SUAVE))


func _comecar() -> void:
	if not _pedido.text.strip_edges():
		falhar("Escreva o que os dois devem fazer.")
		return
	if _quem[0].get_selected_id() == _quem[1].get_selected_id():
		falhar("Escolha dois agentes diferentes.")
		return
	_acao.disabled = true
	var r := await pedir("POST", "duelos", {"pedido": _pedido.text.strip_edges(), "agentes": [_quem[0].get_selected_id(), _quem[1].get_selected_id()]}, [], 120)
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
	for m: Dictionary in [e.missao, e.detalhe]:
		if m.get("id") == _missao.id:
			_missao = m
	var agora := hash([_missao, e.aprovacoes.size(), e.perguntas.size()])
	if agora == _mostrado:
		return
	_mostrado = agora
	_vez += 1
	var vez := _vez
	var mudou := {}
	var escolhida: bool = _missao.tarefas.any(func(t: Dictionary) -> bool: return t.escolhida)
	if _missao.estado == "concluida" and not escolhida:
		var r := await e.programa.pedir("GET", "/v1/missoes/%d/solucoes" % _missao.id, null, 60)
		if vez != _vez or not is_instance_valid(_tudo):
			return
		falhar(r.erro)
		if r.certo():
			for s: Dictionary in r.dados:
				mudou[s.tarefa_id] = s
	_acao.visible = false
	Ui.limpar(_tudo)
	_tudo.add_child(Ui.texto_livre(str(_missao.pedido), 15, Ui.TINTA, 600))
	var lado := Ui.linha([], 12)
	for t: Dictionary in _missao.tarefas:
		lado.add_child(_solucao(t, mudou.get(t.id, {}), escolhida))
	_tudo.add_child(lado)
	if _missao.estado != "ativa":
		var outra := Ui.botao("Fazer outra comparação", _formulario, "Leve")
		outra.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_tudo.add_child(outra)


func _solucao(t: Dictionary, s: Dictionary, escolhida: bool) -> Control:
	var estado := "Trabalhando…" if t.estado in ["pendente", "fazendo"] else ("Não terminou" if t.estado != "entregue" else "Pronta")
	if t.escolhida:
		estado = "Escolhida por você"
	var c := Ui.coluna([Ui.paragrafo(str(t.agente) if t.get("agente") else "Ex-colega", 17, Ui.TINTA, 800),
		Ui.paragrafo(estado + (", com " + Estado.nome_do_modelo(str(t.modelo)) if t.get("modelo") else ""), 13, Ui.VERDE if t.escolhida else Ui.SUAVE)], 6)
	var a := e._agente(t.agente_id)
	if a and t.estado == "fazendo" and e.chamando(a):
		c.add_child(quadradinho(Ui.coluna([Ui.paragrafo("Espera a sua resposta na sala.", 14, Ui.TINTA, 650), Ui.botao("Ir responder", fechar, "Leve", "Fecha esta janela; a comparação continua")], 2), Ui.AMARELO))
	if t.get("resultado"):
		c.add_child(Ui.texto_livre(str(t.resultado), 14))
	if s.get("erro"):
		c.add_child(Ui.paragrafo(s.erro, 13, Ui.TOMATE))
	elif s.has("arquivos"):
		c.add_child(Ui.paragrafo("Não mudou arquivos." if s.arquivos.is_empty() else "Arquivos", 14, Ui.TINTA, 700))
		for x: Dictionary in s.arquivos:
			var conta: String = {"novo": "Novo", "apagado": "Apagado"}.get(x.tipo, "Editado") + ", +%d e −%d linhas" % [x.mais, x.menos]
			c.add_child(arquivo(x, conta, func() -> Programa.Resposta: return await pedir("POST", "/v1/missoes/%d/solucoes/%d" % [_missao.id, t.id], {"caminho": x.caminho})))
	if t.estado == "entregue" and not escolhida and _missao.estado == "concluida":
		var b := Ui.botao("Ficar com esta", _escolher.bind(t.id, false), "Verde", "Ficar com a solução de " + str(t.agente))
		c.add_child(b)
	var p := quadradinho(c, Color("d5f2df") if t.escolhida else Ui.LILAS)
	p.size_flags_stretch_ratio = 1
	p.custom_minimum_size.x = 300
	return p


func _escolher(tarefa: int, forcar: bool) -> void:
	var r := await pedir("POST", "/v1/missoes/%d/escolher" % _missao.id, {"tarefa_id": tarefa, "forcar": forcar}, ["mudou_depois"])
	if not r:
		return
	if r.codigo == "mudou_depois":
		if await Dialogo.confirmar(get_parent(), "O projeto mudou enquanto eles trabalhavam", r.erro, "Usar mesmo assim") and is_inside_tree():
			_escolher(tarefa, true)
		return
	if r.certo():
		await e.ver_missao_antiga(_missao.id)
		if is_inside_tree():
			_atualizar()
