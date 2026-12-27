extends SceneTree
## As coisas da sala funcionam de verdade, sem motor nem janela: tamanho dos móveis, geladeira, pebolim e socorros.
## Rodar: ./abrir.sh --headless -s testes/cenario.gd

var _bons := 0
var _ruins := 0


func _conferir(certo: bool, o_que: String) -> void:
	if certo:
		_bons += 1
	else:
		_ruins += 1
		print("RUIM: ", o_que)


func _sala(n: int, aparencia := {}) -> Escritorio:
	var l := []
	for i in n:
		l.append([i + 1, Visual.de({"id": i + 1})])
	aparencia.jardim = false
	var s := Escritorio.new(l, aparencia)
	get_root().add_child(s)
	return s


func _init() -> void:
	_rodar.call_deferred()


func _rodar() -> void:
	_conferir(Decoracao.PECAS.size() == 30, "são trinta peças")
	for p: String in Decoracao.PECAS:
		var d: Array = Decoracao.PECAS[p]
		_conferir(Pecas.existe("m_" + p), "existe m_" + p)
		var c := Pecas.malha("m_" + p).get_aabb()
		_conferir(absf(c.size.x - d[3]) < 0.22 and absf(c.size.z - d[4]) < 0.25, "%s mede %.2f x %.2f e a planta diz %.2f x %.2f" % [p, c.size.x, c.size.z, d[3], d[4]])
		_conferir(absf(c.position.y) < 0.03, "%s encosta no chão (%.2f)" % [p, c.position.y])

	# Pebolim: dois livres vão até lá, seguram as hastes e fazem gol.
	var s := _sala(4)
	_conferir(s.chamar_para_jogar(2) == 2, "dois agentes aceitam jogar")
	var jogou := 0
	var longe := 0
	var gols := [0]
	var maior := 0
	s.pebolim.gol.connect(func() -> void: gols[0] += 1)
	var fora := 0
	for k in 7500:
		s.andar(0.02)
		if s.pebolim.jogando():
			jogou += 1
			maior = maxi(maior, maxi(s.pebolim.placar[0], s.pebolim.placar[1]))
			if absf(s.pebolim.bola.x) > 0.5 or absf(s.pebolim.bola.y) > 0.95 or not s.pebolim.bola.is_finite():
				fora += 1
			if jogou > 100:
				for j: Personagem in s.pebolim.jogadores:
					if j.maos.size() == 2 and not j.em_festa():
						for m in 2:
							if (j.global_transform * j._alvos[m]).distance_to(j.maos[m]) > 0.16:
								longe += 1
	_conferir(jogou > 1000, "a partida dura (%d quadros)" % jogou)
	_conferir(gols[0] >= 2, "saem gols (%d)" % gols[0])
	_conferir(fora == 0, "a bola fica na mesa (%d fora)" % fora)
	_conferir(longe < jogou * 2 * 0.2, "as mãos ficam nas hastes (%d longe em %d)" % [longe, jogou * 2])
	print("pebolim: %d gols, maior placar %d, %d quadros" % [gols[0], maior, jogou])
	s.free()

	# Geladeira: abre, a pessoa sai com o lanche, e ele acaba.
	s = _sala(1)
	var p: Personagem = s.pessoas[0]
	p.convidar(s._na_geladeira, s.mapa)
	var abriu := false
	var pegou := ""
	var boca := 0
	var menor := 1.0
	for k in 3000:
		s.andar(0.02)
		abriu = abriu or s.geladeira.aberta()
		if not p.lanche.is_empty():
			pegou = p.lanche
			menor = minf(menor, p.resta)
			if p._alvos[1].distance_to(Vector3(0.06, 1.0, 0.41)) < 0.08:
				boca += 1
		elif pegou:
			break
	_conferir(abriu, "a geladeira abre")
	_conferir(Geladeira.LANCHES.has(pegou), "sai com um lanche")
	_conferir(boca > 20, "leva à boca (%d)" % boca)
	_conferir(menor < 0.25, "o lanche acaba (%.2f)" % menor)
	_conferir(p.lanche.is_empty(), "termina de comer")
	for k in 200:
		s.andar(0.02)
	_conferir(not s.geladeira.aberta(), "a geladeira fecha")
	# Se o trabalho chama, ele larga tudo.
	p.convidar(s._na_geladeira, s.mapa)
	for k in 500:
		s.andar(0.02)
		if p.lanche:
			break
	p.humor = Personagem.Humor.TRABALHANDO
	for k in 600:
		s.andar(0.02)
	_conferir(p.lanche.is_empty() and p.onde.distance_to(p.mesa.onde) < 0.1, "chamado para trabalhar, vai para a mesa")
	s.free()

	# Varanda: o churrasco vira espeto, a rede balança, e o detetive leva tudo o que tem de levar à lixeira.
	s = _sala(2)
	s.pessoas[0].convidar(s.varanda.na_churrasqueira, s.mapa)
	s.pessoas[1].convidar(s.varanda.na_rede, s.mapa)
	s.detetive.levar = 2
	var espeto := false
	var balancou := 0.0
	var tampa := 0
	var estava := false
	for k in 3000:
		s.andar(0.02)
		espeto = espeto or s.pessoas[0].lanche == "mao_espeto"
		balancou = maxf(balancou, absf(s.varanda._rede.rotation.z))
		tampa += int(s.varanda.aberta() and not estava)
		estava = s.varanda.aberta()
	_conferir(espeto, "o churrasco vira espeto")
	_conferir(balancou > 0.1, "a rede balança (%.2f)" % balancou)
	_conferir(tampa >= 1 and s.detetive.levar == 0 and not s.detetive.folha, "o detetive leva as duas coisas (%d vezes a tampa)" % tampa)
	_conferir(not s.varanda.aberta(), "a tampa fecha depois")
	s.free()

	# Socorros: alguém vai até a caixa e ela abre.
	s = _sala(2)
	p = s.pessoas[1]
	p.posto = s.socorros.lugar
	s.socorros.aberta = true
	for k in 800:
		s.andar(0.02)
	_conferir(s.socorros.escancarada() and p.onde.distance_to(s.socorros.lugar.onde) < 0.05, "a caixa de socorros abre com alguém nela")
	# Debate: três na mesa de vidro.
	s.free()
	s = _sala(3)
	for i in 3:
		s.postar(s.pessoas[i], i, -1, true)
	for k in 900:
		s.andar(0.02)
	for i in 3:
		_conferir(s.pessoas[i].onde.distance_to(s.bancada.lugares[i].onde) < 0.05, "a pessoa %d chega à mesa de vidro" % i)
	s.free()
	print("%d certas, %d ruins" % [_bons, _ruins])
	quit(1 if _ruins else 0)
