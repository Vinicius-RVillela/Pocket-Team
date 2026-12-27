class_name TelaCampeonato
extends Dialogo
## O campeonato de pebolim da sala: quem está com o troféu, a tabela e as últimas partidas.

signal quer_jogo
var e: Estado
var _sempre := false
var _antes := 0
var _dentro := Ui.coluna([], 14)


func _init(estado: Estado) -> void:
	super("Campeonato de pebolim", 620)
	e = estado
	corpo.add_child(_dentro)
	pe.add_child(Ui.botao("Recomeçar do zero", _zerar, "Perigo", "Apagar todas as partidas desta sala"))
	pe.add_child(Ui.esticar(Control.new()))
	pe.add_child(Ui.botao("Fechar", fechar, "Leve"))
	pe.add_child(Ui.botao("Chamar dois para jogar", func() -> void:
		fechar()
		quer_jogo.emit(), "Verde", "Quem estiver livre vai até a mesa. Não gasta nada."))
	e.mudou.connect(_atualizar)
	_atualizar()


func _cor(nome: String) -> Color:
	for a in e.agentes:
		if a.nome == nome:
			return Visual.de(a.dados).cor()
	return Color("b9b2c9")


func _atualizar() -> void:
	var c := e.campeonato
	var agora := hash([c, _sempre])
	if agora == _antes:
		return
	_antes = agora
	Ui.limpar(_dentro)
	var tabela: Array = c.get("sempre" if _sempre else "mes", [])
	(pe.get_child(0) as Button).visible = not c.get("sempre", []).is_empty()
	if c.get("sempre", []).is_empty():
		_dentro.add_child(Ui.paragrafo("Ninguém jogou ainda. Quando dois agentes livres se encontram na mesa, a partida vai até 5 gols e conta aqui. O primeiro do mês fica com o troféu, em cima da estante.", 15))
		return
	if not c.mes.is_empty():
		var lider: Dictionary = c.mes[0]
		var taca := TextureRect.new()
		taca.texture = Ui.icone("trofeu", Color("c78a00"), 44)
		taca.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		_dentro.add_child(TelaDaSala.quadradinho(Ui.linha([taca, Ui.esticar(Ui.coluna([Ui.paragrafo(lider.nome, 19, Ui.TINTA, 850),
			Ui.paragrafo("Está com o troféu deste mês, com %s." % _vitorias(lider.vitorias), 14)], 0))], 12), Color("fff1c9")))
	_dentro.add_child(Ui.linha([Ui.chip("Este mês", not _sempre, _ver.bind(false)), Ui.chip("Desde o começo", _sempre, _ver.bind(true))]))
	if tabela.is_empty():
		_dentro.add_child(Ui.paragrafo("Nenhuma partida neste mês.", 14, Ui.SUAVE))
	else:
		var g := GridContainer.new()
		g.columns = 5
		g.add_theme_constant_override("h_separation", 18)
		g.add_theme_constant_override("v_separation", 9)
		for t: String in ["", "", "Vitórias", "Jogos", "Saldo de gols"]:
			g.add_child(_numero(t, 13, Ui.SUAVE, 600))
		for i in tabela.size():
			var l: Dictionary = tabela[i]
			g.add_child(_numero("%d" % (i + 1), 15, Ui.SUAVE, 700))
			var nome := Ui.rotulo(l.nome, 16, 750 if i == 0 else 600)
			nome.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			g.add_child(Ui.esticar(Ui.linha([Ui.bolinha(_cor(l.nome), 7), nome], 9)))
			g.add_child(_numero(str(int(l.vitorias)), 16, Ui.TINTA, 800))
			g.add_child(_numero(str(int(l.jogos)), 15))
			g.add_child(_numero("%+d" % int(l.saldo) if l.saldo else "0", 15))
		_dentro.add_child(g)
	_dentro.add_child(Ui.rotulo("Últimas partidas", 16, 800))
	var ultimas := Ui.coluna([], 5)
	for u: Dictionary in c.ultimas.slice(0, 5):
		ultimas.add_child(Ui.linha([Ui.esticar(Ui.paragrafo("%s %d x %d %s" % [u.vencedor, u.gols, u.sofridos, u.perdedor], 14)), Ui.rotulo(Ui.quando(u.jogada_em), 13, 400, Ui.SUAVE)]))
	_dentro.add_child(ultimas)


static func _vitorias(n: int) -> String:
	return "1 vitória" if n == 1 else "%d vitórias" % n


static func _numero(t: String, tam: int, cor := Ui.TINTA, peso := 500) -> Label:
	var r := Ui.rotulo(t, tam, peso, cor)
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return r


func _ver(sempre: bool) -> void:
	_sempre = sempre
	_atualizar()


func _zerar() -> void:
	if await Dialogo.confirmar(get_parent(), "Recomeçar o campeonato?", "Todas as partidas desta sala são apagadas, e o troféu fica sem dono. Isso não tem volta.", "Apagar as partidas"):
		if not await e.zerar_campeonato():
			falhar(e.aviso)
			e.aviso = ""
