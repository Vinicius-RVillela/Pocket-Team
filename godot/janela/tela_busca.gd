class_name TelaBusca
extends Dialogo
## Busca geral: procura neste computador na hora, e um agente gratuito lê o que achou e responde.

const _TIPOS := {"conversa": "Conversa", "missao": "Missão", "tarefa": "Tarefa", "arquivo": "Arquivo", "material": "Material", "memoria": "Memória", "fila": "Na fila"}
## Abre o resultado no lugar dele. Quem faz é a janela principal.
signal quer_abrir(achado: Dictionary)

static var _ultima := ""
var e: Estado
var _campo: LineEdit
var _botao: Button
var _caixa := PanelContainer.new()
var _resposta := Ui.coluna([], 6)
var _lista := Ui.coluna([], 6)
var _vez := 0
var _antes := 0


func _init(estado: Estado) -> void:
	super("Busca geral", 760)
	e = estado
	_campo = Ui.campo(_ultima, "O que você procura? Ex.: onde falamos do preço do frete?")
	_botao = Ui.botao("Buscar", buscar, "Tomate")
	corpo.add_child(Ui.linha([_campo, _botao]))
	corpo.add_child(Ui.paragrafo("Procura em todas as salas. Sua pergunta e os trechos das salas abertas vão para um agente gratuito, que responde. O que é de sala privada não sai deste computador.", 13, Ui.SUAVE))
	_caixa.add_theme_stylebox_override("panel", Ui.caixa(Color("fdeeb8"), 12, Vector2(15, 11)))
	_caixa.add_child(_resposta)
	_caixa.visible = false
	corpo.add_child(_caixa)
	corpo.add_child(_lista)
	pe.add_child(Ui.botao("Fechar", fechar))
	_campo.text_submitted.connect(func(_t: String) -> void: buscar())
	ready.connect(func() -> void:
		_campo.grab_focus()
		_campo.select_all())


func buscar() -> void:
	var t := _campo.text.strip_edges()
	if t.is_empty():
		return
	_ultima = t
	_vez += 1
	var vez := _vez
	falhar("")
	Ui.limpar(_resposta)
	_resposta.add_child(Ui.paragrafo("O agente gratuito está procurando…", 15, Ui.TINTA, 650))
	_caixa.visible = true
	var r := await e.programa.pedir("POST", "/v1/busca", {"texto": t})
	if vez != _vez or not is_inside_tree():
		return
	if not r.certo():
		_caixa.visible = false
		falhar(r.erro)
		return
	_mostrar(r.dados)
	r = await e.programa.pedir("POST", "/v1/busca/agente", {"texto": t}, 160)
	if vez != _vez or not is_inside_tree():
		return
	Ui.limpar(_resposta)
	if not r.certo():
		_resposta.add_child(Ui.paragrafo("O agente gratuito não respondeu: %s O que foi achado aqui continua abaixo." % r.erro, 14))
		return
	var d: Dictionary = r.dados
	_mostrar(d)
	if d.get("aviso"):
		_resposta.add_child(Ui.paragrafo("%s Abaixo está o que foi achado neste computador." % d.aviso, 14))
		return
	if d.get("resposta"):
		_resposta.add_child(Ui.texto_livre(str(d.resposta), 15))
		_resposta.add_child(Ui.paragrafo("Respondido por %s, que leu %s. Confira nos resultados abaixo." % [Estado.nome_do_modelo(str(d.modelo)), "1 trecho" if d.lidos == 1 else "%d trechos" % d.lidos], 12, Ui.SUAVE))
	elif d.achados.is_empty():
		_resposta.add_child(Ui.paragrafo("Não achei nada, nem com palavras parecidas. Tente de outro jeito."))
	else:
		_resposta.add_child(Ui.paragrafo("Tudo o que achei está em sala privada, então o agente não leu. Os resultados estão abaixo."))
	if d.get("so_aqui", 0) and d.get("resposta"):
		_resposta.add_child(Ui.paragrafo("%s de sala privada, que o agente não leu." % ("1 resultado é" if d.so_aqui == 1 else "%d resultados são" % d.so_aqui), 13))


func _mostrar(d: Dictionary) -> void:
	# O agente quase sempre confirma a mesma lista: refazê-la perderia um clique no meio.
	var agora := hash([d.achados, d.total])
	if agora == _antes and _lista.get_child_count() > 0:
		return
	_antes = agora
	Ui.limpar(_lista)
	var n: int = d.achados.size()
	_lista.add_child(Ui.rotulo("Nenhum resultado" if n == 0 else ("1 resultado" if d.total == 1 else ("%d resultados" % d.total if d.total <= n else "Os %d melhores de %d resultados" % [n, d.total])), 16, 800))
	for i in n:
		var a: Dictionary = d.achados[i]
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Ui.caixa(Ui.LILAS, 12, Vector2(13, 8)))
		var titulo := Ui.paragrafo("[%d] %s" % [i + 1, Estado.curto(a.titulo, 90)], 15, Ui.TINTA, 700)
		var onde := "%s, sala %s, %s%s" % [_TIPOS.get(a.tipo, a.tipo), a.sala, Ui.quando(a.quando), "" if a.publico else ", só neste computador"]
		p.add_child(Ui.linha([Ui.esticar(Ui.coluna([titulo, Ui.paragrafo(onde, 12, Ui.SUAVE), Ui.texto_livre(Estado.curto(a.trecho, 260), 14)], 2)),
			Ui.botao("Abrir", func() -> void: quer_abrir.emit(a), "Leve", "Abrir o resultado %d" % (i + 1))]))
		_lista.add_child(p)


## Uma conversa antiga ou importada, só para ler, em volta da mensagem achada.
static func leitor(e: Estado, mensagem: int) -> Dialogo:
	var d := Dialogo.new("Conversa", 680)
	d.pe.add_child(Ui.botao("Fechar", d.fechar))
	var carregar := func() -> void:
		var r := await e.programa.pedir("GET", "/v1/mensagens/%d/em_volta" % mensagem)
		if not is_instance_valid(d):
			return
		if not r.certo():
			d.falhar(r.erro)
			return
		d.corpo.add_child(Ui.paragrafo("%s, sala %s" % [r.dados.titulo, r.dados.sala], 14, Ui.SUAVE))
		for m: Dictionary in r.dados.mensagens:
			var p := PanelContainer.new()
			var achada: bool = m.id == mensagem
			p.add_theme_stylebox_override("panel", Ui.caixa(Color("fdeeb8") if achada else Ui.LILAS, 12, Vector2(14, 10), 2 if achada else 0))
			p.add_child(Ui.coluna([Ui.rotulo("Você" if m.autor == "usuario" else "Agente", 13, 700, Ui.SUAVE), Ui.texto_livre(str(m.texto), 14)], 2))
			d.corpo.add_child(p)
			if achada:
				(func() -> void: d._rola.ensure_control_visible(p)).call_deferred()
	d.ready.connect(carregar)
	return d
