extends "res://testes/novas.gd"
## Os jogos da pausa: as regras e a tela.


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4 and p.sala.pessoas.size() == 4)
	await passar(500)
	await regras()
	await tela()


func regras() -> void:
	await conferir("velha: três em linha ganha", Jogos.velha_vencedor([1, 1, 1, 0, 0, 0, 0, 0, 0]) == 1)
	await conferir("velha: o difícil bloqueia", Jogos.velha_jogada([1, 1, 0, 0, -1, 0, 0, 0, 0], 2) == 2)
	await conferir("velha: e ganha quando pode", Jogos.velha_jogada([1, 1, 0, -1, -1, 0, 1, 0, 0], 2) == 5)
	var q := TelaJogos._zeros(42)
	for c in 3:
		q[5 * 7 + c] = 1
	await conferir("quatro: o computador bloqueia", Jogos.quatro_jogada(q, 1) == 3)
	q[5 * 7 + 3] = 1
	await conferir("quatro: quatro em linha ganha", Jogos.quatro_venceu(q, 5, 3))
	var d := Jogos.damas_inicio()
	await conferir("damas: sete jogadas no começo", Jogos.damas_jogadas(d, 1).size() == 7)
	var t := TelaJogos._zeros(64)
	t[5 * 8 + 0] = 1
	t[4 * 8 + 1] = -1
	t[2 * 8 + 3] = -1
	t[5 * 8 + 4] = 1
	var j := Jogos.damas_jogadas(t, 1)
	await conferir("damas: comer é obrigatório e vale a maior", j.size() >= 1 and j[0].comidas.size() == 2 and j[0].de == 40)
	var depois := Jogos.damas_mover(t, j[0])
	await conferir("damas: as comidas saem", depois[33] == 0 and depois[19] == 0 and depois[j[0].para] == 1)
	var dama := TelaJogos._zeros(64)
	dama[1 * 8 + 2] = 1
	await conferir("damas: chegar ao fim faz dama", Jogos.damas_mover(dama, Jogos.damas_jogadas(dama, 1)[0]).has(2))
	dama = TelaJogos._zeros(64)
	dama[7 * 8 + 0] = 2
	await conferir("damas: a dama anda longe", Jogos.damas_jogadas(dama, 1).size() == 7)
	# Partidas inteiras, computador contra computador, sem jogada ilegal nem laço sem fim.
	var inicio := Time.get_ticks_msec()
	var pior := 0
	var tab := Jogos.damas_inicio()
	for n in 60:
		if Jogos.damas_jogadas(tab, 1).is_empty():
			break
		tab = Jogos.damas_mover(tab, Jogos.damas_jogadas(tab, 1).pick_random())
		var antes := Time.get_ticks_msec()
		var dele := Jogos.damas_jogada(tab, 2)
		pior = maxi(pior, Time.get_ticks_msec() - antes)
		if dele.is_empty():
			break
		tab = Jogos.damas_mover(tab, dele)
	print("damas difícil: pior jogada ", pior, " ms; partida em ", Time.get_ticks_msec() - inicio, " ms")
	await conferir("damas no difícil responde em até 4 s", pior < 4000)
	var antes := Time.get_ticks_msec()
	Jogos.quatro_jogada(TelaJogos._zeros(42), 2)
	print("quatro difícil: ", Time.get_ticks_msec() - antes, " ms")
	await conferir("quatro no difícil responde em até 4 s", Time.get_ticks_msec() - antes < 4000)
	var frota := Jogos.naval_frota()
	var tiros := {}
	for n in 64:
		var onde := Jogos.naval_tiro(frota, tiros, 2)
		if onde < 0 or tiros.has(onde):
			break
		tiros[onde] = true
		if frota.all(func(v: Array) -> bool: return Jogos.naval_afundado(v, tiros)):
			break
	await conferir("naval: o computador afunda a frota", frota.size() == 5 and frota.all(func(v: Array) -> bool: return Jogos.naval_afundado(v, tiros)))


func tela() -> void:
	var d := TelaJogos.new(e)
	p.abrir(d)
	await passar(500)
	d.clicar(0)
	await esperar("velha: o computador responde", func() -> bool: return d.vez == 1 and d.t.has(-1), 8)
	await foto("j1-velha")
	d.abrir("quatro")
	d.clicar(3)
	await esperar("quatro: o computador responde", func() -> bool: return d.vez == 1 and d.t.has(-1), 8)
	await foto("j2-quatro")
	d.abrir("damas")
	var j: Dictionary = Jogos.damas_jogadas(d.t, 1)[0]
	d.clicar(j.de)
	await foto("j3-damas")
	d.clicar(j.para)
	await esperar("damas: o computador responde", func() -> bool: return d.vez == 1 and d.t[j.para] >= 0 and d.t != Jogos.damas_mover(Jogos.damas_inicio(), j), 10)
	d.abrir("xadrez")
	d.clicar(52)
	await foto("j6-xadrez-escolha")
	d.clicar(36)
	await esperar("xadrez: o computador responde", func() -> bool: return d.vez == 1 and d.xadrez.t.count(-1) >= 1 and d.xadrez.t[36] == 1 and d.xadrez.jogadas().size() > 20, 12)
	await passar(200)
	await foto("j7-xadrez")
	d.abrir("domino")
	d.clicar(0)
	await esperar("dominó: o computador responde", func() -> bool: return d.vez == 1 and d.domino.mesa.size() >= 1, 8)
	await passar(300)
	await foto("j11-domino")
	var sozinho := Domino.new(3)
	for i in 200:
		if sozinho.acabou():
			break
		var jogada := sozinho.escolher(2)
		if jogada:
			sozinho.jogar(sozinho.vez, jogada[0], jogada[1])
		elif not sozinho.comprar(sozinho.vez):
			sozinho.passar(sozinho.vez)
	var seguidas := range(sozinho.mesa.size() - 1).all(func(i: int) -> bool: return sozinho.mesa[i][1] == sozinho.mesa[i + 1][0])
	await conferir("dominó: uma partida inteira fecha com a fila certa e 28 pedras", sozinho.acabou() and seguidas
		and sozinho.mesa.size() + sozinho.monte.size() + sozinho.maos[1].size() + sozinho.maos[-1].size() == 28)
	d.abrir("memoria")
	d.clicar(0)
	d.clicar(d.t.find(d.t[0], 1))
	await esperar("memória: achar o par dá ponto", func() -> bool: return d._pontos[0] == 1, 5)
	await passar(200)
	await foto("j4-memoria")
	d.abrir("naval")
	var alvo: int = d.frota_dele[0][0]
	d.clicar(alvo)
	await conferir("naval: acertar deixa atirar de novo", d.vez == 1 and d.tiros_meus.has(alvo))
	await passar(200)
	await foto("j5-naval")
	d.clicar(0)
	d.abrir("velha")
	d.fechar()
	await passar(1500)
	await conferir("fechar no meio não quebra nada", not is_instance_valid(d))
	p.topo.quer_jogos.emit()
	await esperar("os jogos de novo", func() -> bool: return p.tela.find_children("*", "TelaJogos", true, false).size() + get_tree().root.find_children("*", "TelaJogos", true, false).size() > 0)
	await premios(get_tree().root.find_children("*", "TelaJogos", true, false)[0])


func premios(d: TelaJogos) -> void:
	await e.mudar_pref({"pontos": 2})
	await conferir("abaixo da marca fica trancado", Premios.faltam("chapeu:11", 2) == 1 and Premios.faltam("m_banco", 2) == 4 and Premios.faltam("chapeu:1", 0) == 0)
	d.abrir("velha")
	d._fim(1)
	await esperar("vencer dá pontos e libera", func() -> bool: return int(e.pref("pontos", 0)) == 2 + d.nivel + 1 and "Liberado: Chapéu de palha" in d._recado.text, 6)
	await foto("j8-premio")
	d.fechar()
	await passar(500)
	p.provar(e.agentes[0])
	await esperar("abre o armário", func() -> bool: return p.provador != null)
	await passar(1500)
	await foto("j9-armario")
	p.provador.usar(p.provador.peca("chapeu", 12))
	await conferir("o trancado não veste", p.provador.visual.v.chapeu != 12)
	for i: int in [11, 12, 13, 14]:
		p.provador.pontos = 99
		p.provador.usar(p.provador.peca("chapeu", i))
		if i == 11:
			p.provador.usar(p.provador.peca("rosto", 4))
		await passar(900)
		await foto("j9-chapeu%d" % i)
	await conferir("o liberado veste", p.provador.visual.v.chapeu == 14 and p.provador.visual.v.rosto == 4)
	p.provador.fechar()
	await passar(500)
	for n: String in ["banco", "banqueta", "beliche", "frigobar", "mesa_redonda"]:
		await conferir("o modelo de %s existe" % n, Pecas.objeto("m_" + n, null).get_aabb().size.length() > 0.5)
	p.topo.quer_decorar.emit()
	await esperar("abre o Editar sala", func() -> bool: return p.decorando != null)
	await passar(900)
	await e.editar_sala({"aparencia": {"moveis": {"sofa": "sofa_lounge", "g1": "beliche", "p1": "banco", "p2": "frigobar"}}})
	await passar(2000)
	await foto("j10-moveis")
