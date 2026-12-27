extends "res://testes/novas.gd"
## Sala com 4, 8 e 12: cadeiras e visitas alcançáveis, nada em cima das mesas; e a terceira página da TV.


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4 and p.sala.pessoas.size() == 4)
	for quantos: int in [4, 8, 10]:
		while e.agentes.size() < quantos:
			if not await e.salvar_agente(null, {"nome": "Extra %d" % e.agentes.size(), "papel": "x", "modelo": "sonnet"}):
				break
		await esperar("%d na sala" % quantos, func() -> bool: return p.sala.pessoas.size() == quantos)
		await passar(1500)
		var s: Escritorio = p.sala
		var alcance := s.mapa.alcance(Vector2(5.2, s.fundo / 2 - 2.4))
		var fora: Array[String] = []
		for i in quantos:
			var cadeira: Vector2 = s.pessoas[i].mesa.onde
			if not s.mapa.chega(alcance, s.mapa.mais_perto(cadeira)) or s.mapa.mais_perto(cadeira).distance_to(cadeira) > 0.9:
				fora.append("cadeira %d %s" % [i, cadeira])
			var v: Vector2 = s.visitas[i].onde
			if s.mapa.mais_perto(v).distance_to(v) > 0.9:
				fora.append("visita %d %s" % [i, v])
			var negro := Vector2(s.quadro_negro.position.x, s.quadro_negro.position.z)
			if Rect2(negro - Vector2(QuadroNegro.LARGO / 2, 0.35), Vector2(QuadroNegro.LARGO, 0.7)).intersects(Rect2(cadeira + Vector2(-0.8, 0), Vector2(1.6, 1.3))):
				fora.append("quadro negro na mesa %d" % i)
		print(fora)
		await conferir("com %d: todas as mesas livres e alcançáveis" % quantos, fora.is_empty())
		await foto("g%d" % quantos)
	await terceira_pagina()
	await arrastar_movel()


func terceira_pagina() -> void:
	var antes := e.missao
	p.abrir_tv()
	var t: TelaTv = p.tela.get_children().filter(func(c: Node) -> bool: return c is TelaTv)[0]
	await passar(500)
	e.missao = {"id": 1, "estado": "ativa", "pedido": "x", "tarefas": [
		{"id": 1, "agente": "Programador", "titulo": "Arrumar a rota", "descricao": "Mude src/api.rs", "estado": "fazendo", "fase": "correcao", "revisoes": [{"aprovado": false, "motivo": "Faltou atualizar o README.md"}]},
		{"id": 2, "agente": null, "sala": null, "titulo": "Conferir", "descricao": "Olhe tudo", "estado": "pendente", "revisoes": []},
		{"id": 3, "agente": "Revisor", "titulo": "Já feita", "descricao": "", "estado": "entregue", "revisoes": []}]}
	t.virar(-1)
	await passar(300)
	var textos := " ".join(t._tudo.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))
	await conferir("o que falta: duas tarefas abertas, não a entregue", "Arrumar a rota" in textos and "Sem dono: Conferir" in textos and not "Já feita" in textos)
	await conferir("com o motivo do revisor e os arquivos citados", "Revisor: Faltou" in textos and "Vai mexer em: src/api.rs, README.md" in textos and "não cita arquivos" in textos)
	await foto("g-tv-falta")
	e.missao = antes
	t.fechar()


func na_tela(onde: Vector3) -> Vector2:
	return p.sala.camera.unproject_position(onde)


func arrastar_movel() -> void:
	p.topo.quer_decorar.emit()
	await esperar("abre o Editar sala", func() -> bool: return p.decorando != null)
	await passar(900)
	var item: Dictionary = p.sala.arrastaveis.filter(func(x: Dictionary) -> bool: return x.id == "negro")[0]
	var era: Vector3 = item.nos[0].position
	var de := na_tela(era + Vector3(0, 0.9, 0))
	await conferir("o quadro negro se pega", p._movel(de).get("id") == "negro")
	# Com o mouse de verdade.
	await arrastar(de, na_tela(era + Vector3(-2.0, 0.9, 1.0)))
	await esperar("o lugar novo fica guardado", func() -> bool: return e.projeto.aparencia.get("posicoes", {}).has("negro"), 6)
	await esperar("e a sala é refeita com ele lá", func() -> bool: return p.sala.quadro_negro.position.x < era.x - 1.0, 6)
	await passar(500)
	await foto("g-arrastado")
	p.decorando._mudar({"posicoes": {}})
	await esperar("voltar aos lugares funciona", func() -> bool: return absf(p.sala.quadro_negro.position.x - era.x) < 0.1, 6)
	# Em cima de uma mesa não pode: volta ao lugar de fábrica.
	var mesa: Dictionary = p.sala.arrastaveis.filter(func(x: Dictionary) -> bool: return x.id == "mesa0")[0]
	var da_mesa: Vector3 = mesa.nos[0].position
	p.decorando._mudar({"posicoes": {"negro": [da_mesa.x, da_mesa.z]}})
	await esperar("o quadro em cima da mesa não fica", func() -> bool: return e.projeto.aparencia.get("posicoes", {}).has("negro") and absf(p.sala.quadro_negro.position.x - era.x) < 0.1, 6)
	p.decorando._mudar({"posicoes": {}})
	await passar(600)
	var tv: Vector3 = p.sala.tv.position
	await arrastar(na_tela(tv + Vector3(0, 1.0, 0)), na_tela(tv + Vector3(1.0, 1.0, 5.0)))
	await esperar("a TV se arrasta", func() -> bool: return p.sala.tv.position.z > tv.z + 2.0, 6)
	await e.editar_sala({"aparencia": {"moveis": {"sofa": "sofa_classico"}}})
	await passar(1500)
	var sofa: Node3D = p.sala._pecas["sofa"]
	var antes := sofa.rotation.y
	p.decorando.girar("sofa")
	await esperar("o sofá gira um quarto de volta", func() -> bool: return is_equal_approx(angle_difference(antes, p.sala._pecas["sofa"].rotation.y), PI / 2), 6)
	p.decorando.fechar()
	await passar(1200)
	# Parado, para não sair de baixo do ponteiro entre mirar e clicar.
	p.sala.bicho._rota.clear()
	p.sala.bicho._pausa = 30
	await passar(200)
	p.sala.bicho.onde = Vector2(2.0, 1.2)
	await passar(200)
	var pet := p.sala.bicho.onde
	print("BICHO em ", pet, " quem=", p._quem(na_tela(Vector3(pet.x, 0.3, pet.y))), " coisa=", p._coisa(na_tela(Vector3(pet.x, 0.3, pet.y))))
	var aqui := na_tela(Vector3(pet.x, 0.3, pet.y))
	await clicar_em(aqui)
	await esperar("clicar no bicho faz carinho", func() -> bool: return p.sala.bicho._carinho > 0, 3)
	await passar(600)
	await foto("g-carinho")
	await clicar_em(na_tela(p.sala.tv.position + Vector3(0, 1.0, 0)))
	await esperar("e o clique abre a TV no lugar novo", func() -> bool: return p.tela.get_children().any(func(n: Node) -> bool: return n is TelaTv) or get_tree().root.find_children("*", "TelaTv", true, false).size() > 0, 5)
	tecla(KEY_ESCAPE)
	await passar(600)
	await escada()
	for tema in range(Temas.PRIMEIRO, Escritorio.TEMAS.size()):
		await e.editar_sala({"aparencia": {"tema": tema}})
		await esperar("tema %s" % Escritorio.TEMAS[tema], func() -> bool: return int(p.sala.aparencia.get("tema", 0)) == tema and p.sala.find_children("*", "Temas", true, false).size() == 1, 6)
		await passar(900)
		await foto("g-tema%d" % tema)


func escada() -> void:
	await e.editar_sala({"aparencia": {}})
	await passar(1500)
	var porta := func() -> Vector2: return na_tela(p.sala.andar_de_cima.position + Vector3(AndarDeCima.X0, AndarDeCima.ALTO + 0.7, AndarDeCima.ESCADA.y))
	var degraus := func() -> Vector2: return na_tela(p.sala.andar_de_cima.position + Vector3(AndarDeCima.ESCADA.x - 0.3, 0.7, AndarDeCima.ESCADA.y))
	await conferir("há um segundo andar, com porta aberta e dois computadores", p.sala.andar_de_cima != null and p.sala.andar_de_cima.aberta and p.sala.andar_de_cima.computadores.size() == 2)
	await foto("g-andar")
	await clicar_em(degraus.call())
	var quem := func() -> Personagem:
		for x: Personagem in p.sala.pessoas:
			if x.nivel == 1 or not x.trilha.is_empty() or x.quer != null:
				return x
		return null
	await esperar("alguém vai para cima", func() -> bool: return quem.call() != null, 10)
	var alguem: Personagem = quem.call()
	await esperar("no meio da escada", func() -> bool: return alguem.chao > 0.7, 30)
	await foto("g-subindo")
	await esperar("chega lá em cima", func() -> bool: return alguem.nivel == 1 and alguem.trilha.is_empty(), 15)
	var id := alguem.id
	await clicar_em(porta.call())
	await passar(700)
	await conferir("o clique na porta fecha", not p.sala.andar_de_cima.aberta)
	alguem.humor = Personagem.Humor.TRABALHANDO
	await esperar("trancado, trabalha no computador de cima", func() -> bool:
		return alguem.nivel == 1 and alguem.outra_mesa != null and alguem.destino == alguem.outra_mesa and not alguem.andando(), 20)
	await passar(600)
	await foto("g-emcima")
	alguem.posto = p.sala.cadeiras[0]
	await passar(3000)
	await conferir("chamado para reunião, não desce com a porta fechada", alguem.nivel == 1 and alguem.trilha.is_empty())
	alguem.posto = null
	await e.editar_sala({"aparencia": {"cima": {"tamanho": 3, "computadores": 8, "cor": 2, "piso": 1, "paredes": {"tras": true, "direita": true, "frente": true}},
		"moveis_cima": {"c_g2": "mesa_redonda", "c_s1": "sofa_classico", "c_p3": "frigobar"}}})
	await passar(2000)
	alguem = p.sala.pessoa(id)
	await conferir("maior, com oito computadores, e quem estava em cima continua em cima, de porta fechada", alguem.nivel == 1 and p.sala.andar_de_cima.computadores.size() == 8 and not p.sala.andar_de_cima.aberta)
	await conferir("os móveis de cima entraram", p.sala.vagas.any(func(v: Decoracao.Vaga) -> bool: return v.id == "c_s1") and p.sala.postas.get("c_s1") == "sofa_classico")
	await foto("g-grande")
	var antes: int = p.sala.pessoas.filter(func(x: Personagem) -> bool: return x.nivel == 1 or x.quer != null).size()
	await clicar_em(degraus.call())
	await passar(800)
	await conferir("com a porta fechada ninguém sobe pelo clique", p.sala.pessoas.filter(func(x: Personagem) -> bool: return x.nivel == 1 or x.quer != null).size() == antes)
	await clicar_em(porta.call())
	await passar(500)
	await conferir("o clique na porta abre", p.sala.andar_de_cima.aberta)
	alguem.humor = Personagem.Humor.TRABALHANDO
	await esperar("porta aberta: desce para a própria mesa", func() -> bool: return alguem.nivel == 0 and alguem.trilha.is_empty(), 30)
	# Com o mouse: um boneco vai parar lá em cima, e uma mesa de lá muda de lugar.
	await e.editar_sala({"aparencia": {}})
	await passar(1500)
	var la := p.sala.andar_de_cima.no_mundo().get_center()
	var boneco: Personagem = p.sala.pessoas.filter(func(x: Personagem) -> bool: return x.nivel == 0 and x.trilha.is_empty())[0]
	var qual := boneco.id
	await arrastar(na_tela(boneco.meio()), na_tela(Vector3(la.x, AndarDeCima.ALTO + 1.0, la.y)), true)
	await passar(400)
	await conferir("arrastado para o terraço, fica lá em cima", p.sala.pessoa(qual).nivel == 1)
	p.decorar()
	await passar(1200)
	var mesa: Dictionary = p.sala.arrastaveis.filter(func(x: Dictionary) -> bool: return x.id == "c_mesa0")[0]
	var era: Vector3 = mesa.nos[0].position
	await arrastar(na_tela(era + Vector3(0, 0.6, 0)), na_tela(era + Vector3(0.4, 0.6, 1.0)), true)
	await passar(1500)
	await conferir("a mesa de cima muda de lugar e continua em cima", p.decorando.atual().get("posicoes", {}).has("c_mesa0"))
	p.decorando.fechar()
	await passar(800)
	await e.editar_sala({"aparencia": {"andar": false}})
	await passar(1500)
	await conferir("sem segundo andar, todos no térreo", p.sala.andar_de_cima == null and p.sala.pessoas.all(func(x: Personagem) -> bool: return x.nivel == 0))
	await e.editar_sala({"aparencia": {}})
	await passar(1500)
	p.decorar()
	await passar(600)
	p.decorando._aba_de_cima()
	await passar(600)
	await foto("g-editar-cima")
	await p.decorando._mudar_cima("tamanho", 1)
	await passar(800)
	await conferir("a aba muda o tamanho", p.sala.andar_de_cima.tamanho == 1)
