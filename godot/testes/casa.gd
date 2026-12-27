extends "res://testes/projeto.gd"
## A sala: decorar, ouvir a equipe, primeiros socorros, geladeira, pebolim, hora e luz.


func no_chao(o: Vector3) -> Vector2:
	return p.sala.camera.unproject_position(o)


## Tira os bonecos de cima do que vai ser clicado.
func afastar() -> void:
	for x in p.sala.pessoas:
		x.onde = Vector2(-6.5 + x.id % 5, p.sala.fundo / 2 - 0.6)
		x.destino = null
		x._rota.clear()
		x._pausa = 4


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4 and p.sala.pessoas.size() == 4)
	await passar(500)
	var d := Mundo.agora()
	await conferir("hora na tela, igual à do notebook", achar("%02d:%02d" % [d.hour, d.minute], "Label") != null and achar(RelogioDaTela.data(), "Label") != null)
	await foto("c1-sala")

	# Decorar.
	await clicar("Decorar a sala: móveis, cores e tamanho")
	await passar(900)
	await conferir("painel ao lado, com a sala à vista", p.decorando != null and p.decorando._moldura.get_global_rect().position.x > 700)
	await conferir("ideias da equipe", achar("Ideias da equipe", "Label") != null)
	await foto("c2-decorar")
	var v: Decoracao.Vaga
	for x in p.sala.vagas:
		if x.id == "g1":
			v = x
	await clicar_em(no_chao(Vector3(v.onde.x, 0.5, v.onde.y)))
	await passar(300)
	await conferir("clicar na sala escolhe o lugar", p.decorando.vaga == "g1")
	await clicar("TV grande")
	await esperar("a peça entra na hora", func() -> bool: return p.sala.postas.get("g1") == "tv_moderna" and p.sala._pecas.has("g1"), 4)
	await amostra("Paredes", 8)
	await esperar("parede", func() -> bool: return p.sala.aparencia.get("parede") == 8, 4)
	var antes := p.sala.fundo
	await clicar("Grande")
	await esperar("a sala cresce", func() -> bool: return p.sala.fundo > antes, 4)
	await passar(700)
	await conferir("e abre lugares novos", p.sala.vagas.size() > 8)
	await foto("c3-decorada")
	await clicar("Desfazer tudo")
	await esperar("desfaz", func() -> bool: return p.sala.fundo == antes and not p.sala.postas.has("g1"), 4)
	await p.decorando.por("g1", "tv_moderna")
	await p.decorando._mudar({"parede": 8})
	await clicar("Pronto")
	await esperar("um agente comenta de verdade", func() -> bool: return e.agentes.any(func(a: Agente) -> bool: return a.vendo_casa), 4)
	await esperar("e outro vai ver e fala", func() -> bool: return e.agentes.any(func(a: Agente) -> bool: return not a.vendo_casa and not a.fala.is_empty()), 18)
	await foto("c4-reacao")
	await conferir("só um pedido foi feito", FileAccess.get_file_as_string(_pasta + "/entradas.log").count("O nosso escritório acabou de mudar") == 1)
	await conferir("a sugestão vira botão", e._achar_sugestao(e.agentes[0], "Adorei! [sugiro: %s]" % Decoracao.nome("urso")) == "Adorei!" and e.sugestao.peca == "urso")
	await conferir("fora do catálogo não vale", e._achar_sugestao(e.agentes[0], "Oi [sugiro: piscina]") == "Oi" and e.sugestao.peca == "urso")
	e.avisar()
	await passar(300)
	await clicar("Pôr na sala")
	await esperar("aplicar a sugestão", func() -> bool: return "urso" in p.sala.postas.values() and e.sugestao.is_empty(), 4)

	# Primeiros socorros, com alguém trabalhando.
	await passar(300)
	var ocupado := e.agentes[1]
	e.falar(ocupado, "ESPERE mais um pouco")
	await esperar("trabalhando", func() -> bool: return ocupado.rodando(), 4)
	afastar()
	await passar(100)
	await clicar_em(no_chao(p.sala.socorros.position + Vector3(0, 0, 0.2)))
	await conferir("vai quem está livre", p.socorrista > 0 and p.socorrista != ocupado.id)
	await esperar("abre a caixa e mostra tudo", func() -> bool: return is_instance_valid(p.balao) and p.balao.medidas.size() >= 5, 25)
	await conferir("com a caixa aberta e alguém na frente", p.sala.socorros.escancarada() and p.sala.pessoa(p.socorrista).onde.distance_to(p.sala.socorros.lugar.onde) < 0.1)
	await esperar("as atualizações chegam depois", func() -> bool: return achar("Tudo em dia", "Label") != null, 6)
	await foto("c5-socorros")
	await conferir("o balão cabe na tela", Rect2(Vector2.ZERO, p.tela.size).encloses(p.balao.get_global_rect()))
	await clicar("Fechar a caixa de primeiros socorros")
	await passar(1500)
	await conferir("fecha e ele volta", p.socorrista == -1 and not p.sala.socorros.escancarada())
	await conferir("o trabalho do outro seguiu", ocupado.rodando())
	gravar("libera", "")
	await esperar("e terminou", func() -> bool: return ocupado.execucoes.is_empty(), 8)
	for a in e.agentes:
		a.fala = ""
	e.avisar()

	# Geladeira e pebolim, pelo clique.
	afastar()
	await passar(100)
	await clicar_em(no_chao(p.sala.geladeira.position + Vector3(0, 1.2, 1.05)))
	await esperar("alguém pega um lanche", func() -> bool: return p.sala.pessoas.any(func(x: Personagem) -> bool: return not x.lanche.is_empty()), 25)
	await passar(1200)
	await foto("c6-lanche")
	for a in e.agentes:
		a.fala = ""
	await clicar_em(no_chao(p.sala.pebolim.position + Vector3(0, 0.95, 0)))
	await esperar("dois jogam pebolim", func() -> bool: return p.sala.pebolim.jogadores[0] != null and p.sala.pebolim.jogadores[1] != null, 25)
	var bola: Vector2 = p.sala.pebolim.bola
	await passar(1500)
	await conferir("a bola anda", p.sala.pebolim.bola != bola)
	await foto("c7-pebolim")
	p.abrir_menu()
	await passar(400)
	await conferir("o menu abre sobre a sala", p.menu != null)
	p.menu.fechar()
	await passar(200)
	await e.mudar_pref({"qualidade": "baixa"})
	await passar(200)
	await conferir("a luz realista desliga", not p.mundo.bonito)
	await foto("c8-sem-luz")
