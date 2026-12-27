extends "res://testes/casa.gd"
## Paredes e piso: puxar cada lado, desenhar em diagonal, tirar, pintar, desfazer e reabrir.


func obra() -> Obra:
	return p.decorando.obra


## O ponto da tela em cima deste ponto da planta.
func na_tela(u: float, v: float) -> Vector2:
	var pl := obra().planta()
	var q := pl.no_mundo(Vector2(u, v))
	return no_chao(Vector3(q.x, 0, q.y))


func area() -> float:
	return p.sala.planta.area() if p.sala.planta else 22 * p.sala.fundo


## A seta da parede deste lado mais perto do ponto.
func seta(para: Vector2i, perto: Vector2) -> int:
	var l := obra()._marcas.planta.muros()
	var r := -1
	for i in l.size():
		if l[i].para == para and (r < 0 or l[i].meio().distance_to(perto) < l[r].meio().distance_to(perto)):
			r = i
	return r


func quieto() -> void:
	await esperar("guardou", func() -> bool: return not obra().ocupada and is_instance_valid(obra()._marcas) and obra()._da_sala == p.sala, 6)
	await passar(120)


func puxar(para: Vector2i, perto: Vector2, metros: int, soltar := true) -> void:
	var m := obra()._marcas
	var i := seta(para, perto)
	var de := p.sala.camera.unproject_position(m.setas[i].position)
	var fora := Casca._saida(para)
	# Anda no chão o mesmo que o ponteiro andaria.
	var chao := obra()._ponto(de)
	var q := m.planta.no_mundo(chao) + fora * metros
	await arrastar(de, no_chao(Vector3(q.x, 0, q.y)), soltar)


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4 and p.sala.pessoas.size() == 4)
	await passar(400)
	await clicar("Decorar a sala: móveis, cores e tamanho")
	await passar(700)
	await clicar("Paredes e piso")
	await passar(900)
	await conferir("a aba abre com uma seta em cada lado", obra().visible and obra()._marcas.setas.size() == 4)
	await foto("o1-setas")
	await conferir("todas as setas ficam à vista", obra()._marcas.setas.all(func(s: MeshInstance3D) -> bool:
		var o := p.sala.camera.unproject_position(s.position)
		return o.x > 10 and o.y > 10 and o.y < p.tela.size.y - 10 and o.x < p.decorando._moldura.get_global_rect().position.x))
	await puxar_lados()
	await desenhar()
	await pintar()
	await tirar()
	await reabrir()
	await so_olhar()
	await varanda_longe()


func puxar_lados() -> void:
	var antes := area()
	var fundo := p.sala.fundo
	for c: Array in [["esquerda", Vector2i(-1, 0), 2], ["frente", Vector2i(0, -1), 2], ["fundo", Vector2i(0, 1), 2], ["direita", Vector2i(1, 0), 2]]:
		var era := area()
		await puxar(c[1], Vector2(11, 5), c[2], false)
		await conferir("a prévia mostra quanto (%s)" % c[0], obra()._marcas._texto.visible and obra()._marcas._texto.text == "+2 m")
		if c[0] == "frente":
			await foto("o2-puxando")
		mouse(_ultimo, false)
		await quieto()
		await conferir("puxar para %s aumenta a sala" % c[0], area() > era + 15)
	await conferir("o fundo andou inteiro", is_equal_approx(p.sala.fundo, fundo + 2) and p.sala.recuo == 2)
	await foto("o3-puxada")
	for i in 4:
		tecla(KEY_Z, 0, false, true)
		await quieto()
	await conferir("Ctrl+Z quatro vezes volta ao começo", is_equal_approx(area(), antes) and not p.sala.aparencia.has("planta") and p.sala.planta == null)
	tecla(KEY_Z, 0, true, true)
	await quieto()
	await conferir("Ctrl+Shift+Z refaz", area() > antes + 15)
	await clicar("Voltar um passo")
	await quieto()
	var agora: Dictionary = p.sala.aparencia
	await puxar(Vector2i(-1, 0), Vector2(0, 5), -2)
	await conferir("para dentro da sala original não vai, e diz por quê", achar("não encolhe", "Label", true) != null and p.sala.aparencia == agora)


func desenhar() -> void:
	await clicar("Desenhar cômodo")
	await arrastar(na_tela(-2.5, 5.5), na_tela(0.5, 2.5), false)
	await foto("o4-quadrado")
	mouse(_ultimo, false)
	await quieto()
	await conferir("arrastar faz um cômodo quadrado", p.sala.planta != null and p.sala.planta.tem(Vector2(-2.5, 3.5)))
	var antes := area()
	for q: Array in [[5, 0], [5, -2], [7, -4], [11, -4], [13, -2]]:
		await clicar_em(na_tela(q[0], q[1]))
	await conferir("os pontos vão ficando", obra().pontos.size() == 5)
	mexer(na_tela(13, -2), na_tela(13, 0))
	await passar(100)
	await foto("o5-pontos")
	await clicar_em(na_tela(13, 0))
	await clicar_em(na_tela(5, 0))
	await quieto()
	await conferir("fechar no primeiro ponto faz o cômodo", is_equal_approx(area(), antes + 28) and p.sala.planta.muros().filter(func(m: Planta.Muro) -> bool: return m.para.x and m.para.y).size() == 2)
	await foto("o6-comodo")
	await clicar_em(na_tela(-4, 0))
	await clicar_em(na_tela(-5, 0))
	await conferir("dois pontos soltos", obra().pontos.size() == 2)
	tecla(KEY_ESCAPE)
	await passar(80)
	await conferir("Esc larga o desenho, e não fecha a tela", obra().pontos.is_empty() and p.decorando != null and is_instance_valid(p.decorando))
	antes = area()
	await arrastar(na_tela(-5.5, 7.5), na_tela(-3.5, 9.5))
	await passar(150)
	await foto("oa-recusa")
	await conferir("cômodo solto é recusado", achar("Encoste", "Label", true) != null and area() == antes)


func pintar() -> void:
	await clicar("Pintar parede")
	await amostra("Cor", 5)
	var m := p.sala.planta.muros()[seta(Vector2i(0, 1), Vector2(11, 11))]
	var q := p.sala.planta.no_mundo(m.meio())
	await clicar_em(no_chao(Vector3(q.x - 0.5, 2.85, q.y)))
	await quieto()
	await conferir("clicar pinta só aquela parede", p.sala.planta.paredes.size() == m.partes.size() and p.sala.planta.paredes.values().all(func(c: int) -> bool: return c == 5))
	await clicar("Pintar piso")
	await amostra("Cor", 6)
	await arrastar(na_tela(6.5, -0.5), na_tela(10.5, -2.5))
	await quieto()
	await conferir("arrastar pinta o piso", p.sala.planta.pisos.size() == 15)
	await foto("o7-pintada")
	await clicar("Pintar todo o piso")
	await quieto()
	await conferir("tudo de uma vez", p.sala.aparencia.get("piso") == 6 and p.sala.planta.pisos.is_empty())
	await clicar("Voltar um passo")
	await quieto()
	await conferir("e volta", p.sala.planta.pisos.size() == 15)


func tirar() -> void:
	# Alguém está no cômodo que vai sair.
	var quem := p.sala.pessoas[0]
	quem.onde = p.sala.planta.no_mundo(Vector2(-1.5, 3.5))
	quem.destino = null
	quem._rota.clear()
	quem._pausa = 5
	await clicar("Tirar piso")
	mexer(na_tela(-1.5, 3.5), na_tela(-1.6, 3.5))
	await passar(80)
	await foto("o8-tirando")
	await clicar_em(na_tela(-1.5, 3.5))
	await quieto()
	await conferir("um clique tira o cômodo", not p.sala.planta.tem(Vector2(-1.5, 3.5)) and p.sala.planta.tem(Vector2(9, -2)))
	await conferir("quem estava nele volta para a sala", p.sala.pessoas.all(func(x: Personagem) -> bool: return p.sala.mapa.dentro(x.onde)))
	var antes := area()
	await arrastar(na_tela(5.5, -3.5), na_tela(12.5, -2.5))
	await quieto()
	await conferir("arrastar tira um pedaço", area() < antes - 5 and p.sala.planta.tem(Vector2(9, -1)))


func reabrir() -> void:
	var feita: Dictionary = p.sala.planta.guardar()
	await clicar("Móveis e cores")
	await passar(200)
	await conferir("as setas somem na outra aba", obra()._marcas == null or not is_instance_valid(obra()._marcas))
	await clicar("Grande")
	await esperar("mudar o tamanho mantém a obra", func() -> bool: return p.sala.planta != null and p.sala.fundo > 12 and p.sala.planta.tem(Vector2(9, -1)), 5)
	await clicar("Normal")
	await esperar("e volta igual", func() -> bool: return p.sala.planta != null and str(p.sala.planta.guardar()) == str(feita), 5)
	await clicar("Pronto")
	await passar(600)
	await foto("o9-pronta")
	await conferir("a sala fica com a obra depois de fechar", p.decorando == null and p.sala.planta.tem(Vector2(9, -1)))
	await esperar("ninguém fica fora do piso", func() -> bool: return p.sala.pessoas.all(func(x: Personagem) -> bool: return p.sala.mapa.dentro(x.onde) or x.onde.x > Escritorio.DIREITA), 5)
	await clicar("Decorar a sala: móveis, cores e tamanho")
	await passar(400)
	await clicar("Paredes e piso")
	await clicar("Formato original")
	await quieto()
	await conferir("o formato original volta", p.sala.planta == null)
	await clicar("Desfazer tudo")
	await esperar("e Desfazer tudo traz a obra de volta", func() -> bool: return p.sala.planta != null and str(p.sala.planta.guardar()) == str(feita), 5)
	await clicar("Pronto")
	await passar(900)


func no_lugar() -> bool:
	return absf(p._aproximar - 1) < 0.01 and p._desvio.length() < 0.01


func so_olhar() -> void:
	await conferir("a câmera volta ao lugar", no_lugar())
	await clicar("Decorar a sala: móveis, cores e tamanho")
	await passar(300)
	await clicar("Paredes e piso")
	await passar(900)
	await conferir("de longe para fazer a obra", p._aproximar > 1.4)
	await clicar("Móveis e cores")
	await passar(900)
	await conferir("e de perto para os móveis", no_lugar())
	await clicar("Paredes e piso")
	await passar(900)
	await clicar("Pronto")
	await passar(900)
	await conferir("sem mudar nada, a câmera também volta", p.decorando == null and no_lugar())


func varanda_longe() -> void:
	await clicar("Decorar a sala: móveis, cores e tamanho")
	await passar(300)
	await clicar("Paredes e piso")
	await passar(900)
	await puxar(Vector2i(1, 0), Vector2(22, 5), 2)
	await quieto()
	await p.decorando.por("g1", "tv_moderna")
	await passar(200)
	await clicar("Voltar um passo")
	await quieto()
	await conferir("voltar um passo não leva os móveis", p.sala.postas.get("g1") == "tv_moderna" and p.sala.recuo == 0)
	await clicar("Refazer")
	await quieto()
	await conferir("nem refazer", p.sala.postas.get("g1") == "tv_moderna" and p.sala.recuo == 2)
	await clicar("Pronto")
	await passar(900)
	for x in p.sala.pessoas:
		x.onde = Vector2(-6.5 + x.id % 5, p.sala.fundo / 2 - 0.6)
		x.destino = null
		x._rota.clear()
		x._pausa = 9
	await passar(100)
	var fr := p.sala.fundo / 2
	await foto("ob-varanda")
	await clicar_em(no_chao(Vector3(p.sala.recuo + Varanda.REDE.x, 0.7, fr + Varanda.REDE.y)))
	await esperar("alguém anda até a rede na varanda que andou", func() -> bool: return p.sala.pessoas.any(func(x: Personagem) -> bool: return x.onde.x > Escritorio.DIREITA + 2.1), 25)
	await clicar_em(no_chao(Vector3(p.sala.recuo + Varanda.LIXEIRA.x, 0.5, fr + Varanda.LIXEIRA.y)))
	await esperar("a lixeira abre no lugar novo", func() -> bool: return p.tela.get_children().any(func(c: Node) -> bool: return c is TelaLixeira), 5)
	tecla(KEY_ESCAPE)
	await passar(400)
	var d := p.sala.detetive
	await conferir("o detetive está na varanda dele", d.onde.x > Escritorio.DIREITA + p.sala.recuo - 6 and p.sala.mapa.dentro(d.onde))
	await clicar_em(p.sala.camera.unproject_position(d.topo() - Vector3(0, 0.6, 0)))
	await passar(400)
	await conferir("e o clique nele abre os casos", p.tela.get_children().any(func(c: Node) -> bool: return c is Dialogo and not c.is_queued_for_deletion()))
	await foto("oc-detetive")
	tecla(KEY_ESCAPE)
	await passar(300)
	p.ver_salas()
	await passar(1200)
	await foto("od-salas")
