class_name TelaJogos
extends Dialogo
## Os jogos da pausa: a pessoa contra o computador.

const JOGOS := [["velha", "Jogo da velha"], ["quatro", "Quatro em linha"], ["damas", "Damas"], ["xadrez", "Xadrez"], ["domino", "Dominó"], ["memoria", "Memória"], ["naval", "Batalha naval"]]
const _ELA := Color("2f80ed")
const _ELE := Color("e8503a")
static var nivel := 1

var e: Estado
var jogo := ""
var casas: Array[CasaDeJogo] = []
## O tabuleiro do jogo aberto.
var t: Array = []
var vez := 1
var acabou := false
var _escolhida := -1
var _mesa := CenterContainer.new()
var _recado := Ui.paragrafo("", 16, Ui.TINTA, 750)
var _placar := Ui.paragrafo("", 13, Ui.SUAVE)
var _abas: Array[Button] = []
var _niveis: Array[Button] = []
var _pensando: Thread
var _premio := Ui.rotulo("", 13, 650, Ui.SUAVE)
var xadrez: Xadrez
var domino: Domino
## Muda a cada partida: uma jogada atrasada da anterior é ignorada.
var _partida := 0
# Memória
var _vistas := {}
var _fora: Array = []
var _viradas: Array[int] = []
var _pontos := [0, 0]
# Batalha naval
var frota_dele: Array = []
var frota_minha: Array = []
var tiros_meus := {}
var tiros_dele := {}


func _init(estado: Estado) -> void:
	super("Jogos da pausa", 760)
	e = estado
	var abas := Ui.fluxo([])
	for j: Array in JOGOS:
		var b := Ui.chip(j[1], false, abrir.bind(j[0]))
		_abas.append(b)
		abas.add_child(b)
	corpo.add_child(abas)
	var niveis := Ui.linha([Ui.rotulo("Computador:", 14, 700)], 6)
	for i in Jogos.NIVEIS.size():
		var b := Ui.chip(Jogos.NIVEIS[i], i == nivel, _no_nivel.bind(i))
		_niveis.append(b)
		niveis.add_child(b)
	corpo.add_child(niveis)
	_recado.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	corpo.add_child(_recado)
	_mesa.custom_minimum_size.y = 400
	corpo.add_child(_mesa)
	_placar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	corpo.add_child(_placar)
	_premio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_premio.tooltip_text = "Vencer no Fácil vale 1 ponto, no Normal 2, no Difícil 3."
	_premio.mouse_filter = Control.MOUSE_FILTER_STOP
	corpo.add_child(_premio)
	_mostrar_pontos()
	pe.add_child(Ui.botao("Recomeçar", func() -> void: abrir(jogo), "Verde"))
	pe.add_child(Ui.botao("Fechar", fechar))
	abrir("velha")


func _no_nivel(i: int) -> void:
	nivel = i
	for k in _niveis.size():
		_niveis[k].set_pressed_no_signal(k == i)
	abrir(jogo)


func _exit_tree() -> void:
	_partida += 1
	_esperar_cabeca()


func _esperar_cabeca() -> void:
	if _pensando:
		_pensando.wait_to_finish()
		_pensando = null


## O computador pensa em outra linha, para a sala não engasgar.
func _pensar(conta: Callable) -> Variant:
	var minha := _partida
	_pensando = Thread.new()
	_pensando.start(conta)
	await get_tree().create_timer(0.35).timeout
	while minha == _partida and _pensando and _pensando.is_alive():
		await get_tree().process_frame
	if minha != _partida or not _pensando:
		return null
	var r: Variant = _pensando.wait_to_finish()
	_pensando = null
	return r


func abrir(qual: String) -> void:
	_partida += 1
	_esperar_cabeca()
	jogo = qual
	vez = 1
	acabou = false
	_escolhida = -1
	_vistas = {}
	_fora = []
	_viradas = []
	_pontos = [0, 0]
	for i in JOGOS.size():
		_abas[i].set_pressed_no_signal(JOGOS[i][0] == qual)
	Ui.limpar(_mesa)
	casas = []
	_placar.text = ""
	match qual:
		"velha":
			t = _zeros(9)
			_tabuleiro(3, 9, 96, Ui.LILAS)
			_dizer("Sua vez. Você é o X.")
		"quatro":
			t = _zeros(Jogos.COLUNAS * Jogos.LINHAS)
			_tabuleiro(Jogos.COLUNAS, t.size(), 56, Color("cbbcf2"))
			_dizer("Sua vez. Clique numa coluna; você é o azul.")
		"damas":
			t = Jogos.damas_inicio()
			_tabuleiro(8, 64, 48, Color("f3e3c3"))
			for i in 64:
				if (i / 8 + i % 8) % 2:
					casas[i].pintar(Color("8a5a3b"))
			_dizer("Sua vez. Você é o azul e sobe o tabuleiro.")
			_pintar_damas()
		"xadrez":
			xadrez = Xadrez.new()
			_tabuleiro(8, 64, 48, Color("f3e3c3"))
			_dizer("Sua vez. Você é o branco e sobe o tabuleiro.")
			_pintar_xadrez()
		"domino":
			domino = Domino.new()
			_dizer("Sua vez. Clique numa pedra sua para começar.")
			_pintar_domino()
		"memoria":
			t = []
			for i in 8:
				t.append_array([i, i])
			t.shuffle()
			_tabuleiro(4, 16, 86, Color("9b85d9"))
			_dizer("Sua vez. Vire duas cartas.")
		"naval":
			frota_minha = Jogos.naval_frota()
			frota_dele = Jogos.naval_frota()
			tiros_meus = {}
			tiros_dele = {}
			_mares()
			_dizer("Atire no mar da esquerda. Os navios da direita são os seus.")


static func _zeros(n: int) -> Array:
	var l := []
	l.resize(n)
	l.fill(0)
	return l


func _tabuleiro(colunas: int, quantas: int, lado: float, fundo: Color) -> void:
	var g := GridContainer.new()
	g.columns = colunas
	for s in ["h_separation", "v_separation"]:
		g.add_theme_constant_override(s, 4 if jogo not in ["damas", "xadrez"] else 0)
	for i in quantas:
		var c := CasaDeJogo.new(lado, fundo)
		c.pressed.connect(clicar.bind(i))
		casas.append(c)
		g.add_child(c)
	_mesa.add_child(g)


func _dizer(texto: String) -> void:
	_recado.text = texto


func _fim(quem: int) -> void:
	acabou = true
	_dizer("Você ganhou! 🎉" if quem > 0 else ("O computador ganhou." if quem < 0 else "Empate."))
	if quem > 0:
		var antes := int(e.pref("pontos", 0))
		var depois := antes + nivel + 1
		e.mudar_pref({"pontos": depois})
		var novos := Premios.liberados(antes, depois)
		_mostrar_pontos()
		if novos:
			_dizer("Você ganhou! 🎉 Liberado: %s." % ", ".join(novos))


func _mostrar_pontos() -> void:
	var tem := int(e.pref("pontos", 0))
	var p := Premios.proximo(tem)
	_premio.text = "%d pontos. %s" % [tem, "Próximo prêmio: %s (faltam %d)." % [p[2], p[1] - tem] if p else "Todos os prêmios liberados!"]


func clicar(i: int) -> void:
	if acabou or vez != 1:
		return
	match jogo:
		"velha": _velha(i)
		"quatro": _quatro(i % Jogos.COLUNAS)
		"damas": _damas(i)
		"xadrez": _xadrez(i)
		"domino": _domino(i)
		"memoria": _memoria(i)
		"naval": _naval(i)


func _velha(i: int) -> void:
	if t[i] != 0:
		return
	t[i] = 1
	casas[i].por("x", _ELA)
	if Jogos.velha_vencedor(t) or Jogos.velha_livres(t).is_empty():
		_fim(Jogos.velha_vencedor(t))
		return
	vez = -1
	_dizer("O computador está pensando…")
	var j: Variant = await _pensar(Jogos.velha_jogada.bind(t.duplicate(), nivel))
	if j == null:
		return
	t[j] = -1
	casas[j].por("o", _ELE)
	vez = 1
	if Jogos.velha_vencedor(t) or Jogos.velha_livres(t).is_empty():
		_fim(Jogos.velha_vencedor(t))
	else:
		_dizer("Sua vez.")


func _cair(c: int, quem: int) -> int:
	var l := Jogos.quatro_linha(t, c)
	if l >= 0:
		t[l * Jogos.COLUNAS + c] = quem
		casas[l * Jogos.COLUNAS + c].por("ficha", _ELA if quem > 0 else _ELE)
	return l


func _quatro(c: int) -> void:
	var l := _cair(c, 1)
	if l < 0:
		return
	if Jogos.quatro_venceu(t, l, c) or not t.has(0):
		_fim(1 if Jogos.quatro_venceu(t, l, c) else 0)
		return
	vez = -1
	_dizer("O computador está pensando…")
	var j: Variant = await _pensar(Jogos.quatro_jogada.bind(t.duplicate(), nivel))
	if j == null:
		return
	var k := _cair(j, -1)
	vez = 1
	if Jogos.quatro_venceu(t, k, j) or not t.has(0):
		_fim(-1 if Jogos.quatro_venceu(t, k, j) else 0)
	else:
		_dizer("Sua vez.")


func _pintar_damas(destinos: Array = []) -> void:
	for i in 64:
		if (i / 8 + i % 8) % 2:
			casas[i].pintar(Color("ffd23f") if i == _escolhida else (Color("6aa84f") if destinos.has(i) else Color("8a5a3b")))
		var p: int = t[i]
		casas[i].por("" if p == 0 else ("dama" if absi(p) == 2 else "ficha"), _ELA if p > 0 else _ELE)


func _damas(i: int) -> void:
	var jogadas := Jogos.damas_jogadas(t, 1)
	if _escolhida >= 0:
		for j: Dictionary in jogadas:
			if j.de == _escolhida and j.para == i:
				_escolhida = -1
				t = Jogos.damas_mover(t, j)
				_pintar_damas()
				_damas_computador()
				return
	var destinos := jogadas.filter(func(j: Dictionary) -> bool: return j.de == i).map(func(j: Dictionary) -> int: return j.para)
	_escolhida = i if destinos else -1
	_pintar_damas(destinos)
	if destinos.is_empty() and t[i] > 0:
		_dizer("Essa peça não pode andar agora." + (" É obrigatório comer com outra." if jogadas and not jogadas[0].comidas.is_empty() else ""))
	elif destinos:
		_dizer("Clique na casa verde.")


func _damas_computador() -> void:
	vez = -1
	if Jogos.damas_jogadas(t, -1).is_empty():
		_fim(1)
		return
	_dizer("O computador está pensando…")
	var j: Variant = await _pensar(Jogos.damas_jogada.bind(t.duplicate(), nivel))
	if j == null:
		return
	t = Jogos.damas_mover(t, j)
	vez = 1
	_pintar_damas()
	if Jogos.damas_jogadas(t, 1).is_empty():
		_fim(-1)
	else:
		_dizer("Sua vez." + (" O computador comeu %d." % j.comidas.size() if j.comidas else ""))


func _pintar_xadrez(destinos: Array = []) -> void:
	var rei := xadrez.t.find(6 * xadrez.vez) if xadrez.em_xeque(xadrez.vez) else -1
	for i in 64:
		var escura := (i / 8 + i % 8) % 2 == 1
		var fundo := Color("8a5a3b") if escura else Color("f3e3c3")
		if i == _escolhida:
			fundo = Color("ffd23f")
		elif destinos.has(i):
			fundo = Color("6aa84f")
		elif i == rei:
			fundo = Color("e06a5a")
		casas[i].pintar(fundo)
		var p := xadrez.t[i]
		casas[i].por("p%d" % absi(p) if p else "", Color("fdfaf2") if p > 0 else Color("2b2340"))


func _xadrez_fim() -> bool:
	var como := xadrez.fim()
	if como.is_empty():
		return false
	acabou = true
	if como == "mate":
		_fim(-xadrez.vez)
		_dizer("Xeque-mate. " + _recado.text)
	else:
		_fim(0)
		_dizer({"afogado": "Empate: rei afogado.", "repeticao": "Empate por repetição.", "cinquenta": "Empate: 50 jogadas sem peão nem captura.", "material": "Empate: falta peça para dar mate."}[como])
	return true


func _xadrez(i: int) -> void:
	var minhas := xadrez.jogadas()
	if _escolhida >= 0:
		var j := _escolhida | i << 6
		if j in minhas:
			_escolhida = -1
			xadrez.mover(j)
			_xadrez_computador()
			return
	var destinos := minhas.filter(func(j: int) -> bool: return j & 63 == i).map(func(j: int) -> int: return j >> 6)
	_escolhida = i if destinos else -1
	_pintar_xadrez(destinos)
	if destinos:
		_dizer("Clique numa casa verde.")
	elif xadrez.t[i] > 0:
		_dizer("Essa peça não pode andar agora." + (" Você está em xeque." if xadrez.em_xeque(1) else ""))


func _xadrez_computador() -> void:
	vez = -1
	_pintar_xadrez()
	if _xadrez_fim():
		return
	_dizer("O computador está pensando…")
	var outro := xadrez.copia()
	outro._vistas = xadrez._vistas.duplicate()
	var j: Variant = await _pensar(outro.escolher.bind(nivel))
	if j == null:
		return
	xadrez.mover(j)
	vez = 1
	_pintar_xadrez()
	if not _xadrez_fim():
		_dizer("Sua vez." + (" Xeque!" if xadrez.em_xeque(1) else ""))


func _pintar_domino() -> void:
	Ui.limpar(_mesa)
	casas = []
	var coluna := Ui.coluna([], 10)
	coluna.custom_minimum_size.x = 660
	coluna.add_child(Ui.rotulo("Computador: %d pedras · Monte: %d" % [domino.maos[-1].size(), domino.monte.size()], 14, 650, Ui.SUAVE))
	var fila := HFlowContainer.new()
	fila.custom_minimum_size.y = 190
	for s in ["h_separation", "v_separation"]:
		fila.add_theme_constant_override(s, 3)
	for p: Array in domino.mesa:
		var c := PedraDeDomino.new(p, 60)
		c.disabled = true
		fila.add_child(c)
	coluna.add_child(fila)
	var mao := HFlowContainer.new()
	for i in domino.maos[1].size():
		var c := PedraDeDomino.new(domino.maos[1][i])
		c.pressed.connect(clicar.bind(i))
		# As que não entram ficam apagadas.
		if domino.pontas(domino.maos[1][i]).is_empty():
			c.modulate.a = 0.45
		casas.append(c)
		mao.add_child(c)
	coluna.add_child(Ui.rotulo("Suas pedras", 14, 700))
	coluna.add_child(mao)
	if not acabou and vez == 1 and _escolhida >= 0:
		coluna.add_child(Ui.linha([Ui.botao("Pôr na esquerda", _domino_por.bind(_escolhida, 0), "Leve"), Ui.botao("Pôr na direita", _domino_por.bind(_escolhida, 1), "Leve")]))
	if not acabou and vez == 1 and not domino.pode(1):
		coluna.add_child(Ui.linha([Ui.botao("Comprar" if domino.monte else "Passar", _domino_comprar, "Verde")]))
	_mesa.add_child(coluna)


func _domino(i: int) -> void:
	var onde := domino.pontas(domino.maos[1][i])
	if onde.is_empty():
		_dizer("Essa pedra não entra em nenhuma ponta.")
	elif onde.size() == 2 and domino.mesa[0][0] != domino.mesa[-1][1]:
		_escolhida = i
		_dizer("Ela entra dos dois lados: escolha.")
		_pintar_domino()
	else:
		_domino_por(i, onde[-1])


func _domino_por(i: int, ponta: int) -> void:
	if domino.jogar(1, i, ponta):
		_escolhida = -1
		_domino_computador()


func _domino_comprar() -> void:
	if domino.comprar(1):
		_dizer("Você comprou uma pedra.")
		_pintar_domino()
	elif domino.passar(1):
		_domino_computador()


func _domino_fim() -> bool:
	if not domino.acabou():
		return false
	_fim(domino.vencedor())
	_placar.text = "Pontos na mão: você %d, computador %d" % [domino.soma(1), domino.soma(-1)]
	_pintar_domino()
	return true


func _domino_computador() -> void:
	vez = -1
	_pintar_domino()
	if _domino_fim():
		return
	_dizer("O computador está pensando…")
	var partida := _partida
	await get_tree().create_timer(0.7).timeout
	if partida != _partida or not is_inside_tree():
		return
	while domino.comprar(-1):
		pass
	var j := domino.escolher(nivel)
	if j:
		domino.jogar(-1, j[0], j[1])
	else:
		domino.passar(-1)
	vez = 1
	if _domino_fim():
		return
	_dizer("Sua vez." + ("" if domino.pode(1) else (" Compre uma pedra." if domino.monte else " Passe a vez.")))
	_pintar_domino()


func _virar(i: int) -> void:
	_viradas.append(i)
	_vistas[i] = t[i]
	casas[i].pintar(Ui.PAPEL.darkened(0.06))
	casas[i].por(str(t[i]))


func _memoria(i: int) -> void:
	if _fora.has(i) or _viradas.has(i) or _viradas.size() >= 2:
		return
	_virar(i)
	if _viradas.size() == 2:
		_conferir_par()


func _conferir_par() -> void:
	var minha := _partida
	var quem := vez
	vez = 0
	await get_tree().create_timer(0.9).timeout
	if minha != _partida:
		return
	var a := _viradas[0]
	var b := _viradas[1]
	_viradas = []
	if t[a] == t[b]:
		_fora.append_array([a, b])
		_pontos[0 if quem > 0 else 1] += 1
		for i: int in [a, b]:
			casas[i].pintar(Color("c9ecd2") if quem > 0 else Color("f6cbc2"))
	else:
		for i: int in [a, b]:
			casas[i].pintar(Color("9b85d9"))
			casas[i].por("")
		quem = -quem
	_placar.text = "Seus pares: %d   ·   Do computador: %d" % _pontos
	vez = quem
	if _fora.size() == 16:
		_fim(signi(_pontos[0] - _pontos[1]))
	elif quem < 0:
		_dizer("Vez do computador.")
		_memoria_computador()
	else:
		_dizer("Sua vez.")


func _memoria_computador() -> void:
	var minha := _partida
	for k in 2:
		await get_tree().create_timer(0.6).timeout
		if minha != _partida:
			return
		var primeira := _viradas[0] if _viradas else -1
		_virar(Jogos.memoria_escolher(_vistas, _fora, primeira, t[primeira] if primeira >= 0 else -1, nivel))
	_conferir_par()


func _mares() -> void:
	var lado := Ui.linha([], 24)
	for qual in 2:
		var g := GridContainer.new()
		g.columns = 8
		for s in ["h_separation", "v_separation"]:
			g.add_theme_constant_override(s, 2)
		for i in 64:
			var c := CasaDeJogo.new(36 if qual == 0 else 28, Color("a9d4f5"))
			if qual == 0:
				c.pressed.connect(clicar.bind(i))
				casas.append(c)
			else:
				c.disabled = true
				casas.append(c)
				if frota_minha.any(func(n: Array) -> bool: return n.has(i)):
					c.por("navio", Color("4a4a5a"))
			g.add_child(c)
		var caixa := Ui.coluna([Ui.rotulo("Mar do computador" if qual == 0 else "Seu mar", 13, 700), g], 4)
		caixa.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lado.add_child(caixa)
	_mesa.add_child(lado)


## Marca um tiro e diz o que aconteceu.
func _tiro(frota: Array, tiros: Dictionary, i: int, casa: CasaDeJogo) -> String:
	tiros[i] = true
	for n: Array in frota:
		if n.has(i):
			casa.por("fogo", _ELE)
			return "afundou um navio" if Jogos.naval_afundado(n, tiros) else "acertou"
	casa.por("agua", Color("2f6fb0"))
	return "água"


func _naval(i: int) -> void:
	if tiros_meus.has(i):
		return
	var meu := _tiro(frota_dele, tiros_meus, i, casas[i])
	_placar.text = "Navios dele de pé: %d" % frota_dele.filter(func(n: Array) -> bool: return not Jogos.naval_afundado(n, tiros_meus)).size()
	if frota_dele.all(func(n: Array) -> bool: return Jogos.naval_afundado(n, tiros_meus)):
		_fim(1)
		return
	# Quem acerta atira de novo, dos dois lados.
	if meu != "água":
		_dizer("Você %s! Atire de novo." % meu)
		return
	vez = -1
	_dizer("Água. Vez do computador.")
	var minha := _partida
	while true:
		await get_tree().create_timer(0.6).timeout
		if minha != _partida:
			return
		var j := Jogos.naval_tiro(frota_minha, tiros_dele, nivel)
		var dele := _tiro(frota_minha, tiros_dele, j, casas[64 + j])
		if frota_minha.all(func(n: Array) -> bool: return Jogos.naval_afundado(n, tiros_dele)):
			_fim(-1)
			return
		if dele == "água":
			break
		_dizer("O computador %s." % dele)
	vez = 1
	_dizer("Sua vez.")
