extends "res://testes/dia.gd"
## Quadro de uso, teto, permissões, bastão, fila, notas, busca, confete, câmera, sons e Configurações.


func na_tela(onde: Vector3) -> Vector2:
	return p.sala.camera.unproject_position(onde)


func dois_cliques(onde: Vector2) -> void:
	await clicar_em(onde)
	var ev := InputEventMouseButton.new()
	ev.position = onde
	ev.global_position = onde
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.double_click = true
	get_viewport().push_input(ev)
	await get_tree().process_frame
	mouse(onde, false)
	await get_tree().process_frame


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4)
	await e.editar_sala({"privado": false})
	await passar(400)
	var prog := agente("Programador")
	var rev := agente("Revisor")
	var sala: int = e.projeto.id

	# Quadro de uso: clicar abre, e o gráfico muda sozinho.
	await conferir("quadro começa vazio", p.sala.quadro_uso.barras() == 0)
	await clicar_em(na_tela(p.sala.quadro_uso.position + Vector3(0, 0.85, 0.05)))
	await esperar("clicar no quadro branco abre o uso", func() -> bool: return achar("Uso da equipe", "Label") != null, 3)
	await conferir("ninguém trabalhou", achar("Ninguém trabalhou nesses dias.", "Label") != null)
	liberar(false)
	FileAccess.open(_pasta + "/uso", FileAccess.WRITE).store_string("0.42 4102444800")
	e.falar(prog, "ESPERE")
	await esperar("mostra quem trabalha agora", func() -> bool: return achar("Programador está trabalhando", "Label", true) != null, 5)
	liberar(true)
	await esperar("o gráfico cresce com a tela aberta", func() -> bool: return achar("US$ 0,01 em 7 dias", "Label") != null, 6)
	await esperar("mostra o limite de 5 horas", func() -> bool: return achar("Limite de 5 horas: 42% usado", "Label", true) != null, 3)
	await e.falar(rev, "oi")
	await e.falar(prog, "oi de novo")
	await esperar("três pedidos somados", func() -> bool: return achar("US$ 0,03 em 7 dias", "Label") != null, 6)
	await clicar("30 dias")
	await esperar("trinta dias", func() -> bool: return achar("US$ 0,03 em 30 dias", "Label") != null, 3)
	await clicar("7 dias")
	await esperar("sete dias de novo", func() -> bool: return e.uso.dias.size() == 7, 3)
	await foto("g1-uso")
	await conferir("a barra também cresceu na parede", p.sala.quadro_uso.barras() == 2)

	# Teto: a sala para, avisa e volta quando o teto sobe.
	await clicar("Mudar o teto de Meu escritório")
	await passar(100)
	await clicar("Por dia")
	await passar(100)
	await clicar("Salvar")
	await esperar("teto vazio não passa", func() -> bool: return achar("Escreva um valor maior que zero", "Label", true) != null, 2)
	await escrever("Ex.: 2,50", "0,02")
	await foto("g2-teto")
	await clicar("Salvar")
	await esperar("teto guardado", func() -> bool: return is_equal_approx(e.projeto.teto_usd, 0.02), 3)
	await esperar("gráfico mostra que parou", func() -> bool: return achar("Chegou ao limite", "Label", true) != null, 3)
	await foto("g2b-uso-com-teto")
	await clicar("Fechar")
	await e.falar(prog, "depois do teto")
	await esperar("a sala no limite avisa", func() -> bool: return achar("Sala no limite de gasto", "Label") != null and e.fazendo(prog) == "Sala no limite de gasto", 5)
	await passar(300)
	await foto("g3-no-limite")
	await clicar("Mudar o teto")
	await passar(100)
	await clicar("Sem teto")
	await clicar("Salvar")
	await esperar("sem teto, o pedido anda", func() -> bool: return prog.execucoes.is_empty() and achar("Sala no limite de gasto", "Label") == null, 6)

	# Permissões: o que foi marcado como "Sempre" aparece e pode ser desfeito.
	DirAccess.make_dir_recursive_absolute(_pasta + "/projeto")
	await e.editar_sala({"pasta": _pasta + "/projeto"})
	e.falar(prog, "PERMISSAO")
	await esperar("pede permissão", func() -> bool: return achar("Sempre editar nestas pastas") != null, 5)
	await conferir("o chamado toca", p.sons.tocados.get("chamado", 0) == 1)
	await clicar("Sempre editar nestas pastas")
	await esperar("liberou", func() -> bool: return prog.execucoes.is_empty(), 5)
	await clicar("Permissões: ver e desfazer o que você liberou")
	await esperar("lista o que foi liberado", func() -> bool: return achar("Arquivos das pastas desta sala", "RichTextLabel") != null, 3)
	await foto("g4-permissoes")
	await clicar("Desfazer")
	await esperar("lista vazia", func() -> bool: return achar("Nada liberado.", "Label", true) != null, 3)
	await clicar("Fechar")
	e.falar(prog, "PERMISSAO")
	await esperar("volta a perguntar", func() -> bool: return achar("Permitir") != null, 5)
	await clicar("Negar")
	await esperar("negado", func() -> bool: return prog.execucoes.is_empty(), 5)

	# Bastão.
	await e.abrir(prog)
	await passar(300)
	await clicar("Outro agente continua a partir desta resposta")
	await passar(100)
	await conferir("sem escolher ninguém, não passa", (achar("Passar") as Button).disabled)
	await clicar("Testador")
	await escrever("Recado, se quiser. Ex.: Transforme isso num post curto.", "Faça um resumo")
	await clicar("Com um resumo da conversa")
	await conferir("sem o resumo, gasta uma só", achar("Gasta uma mensagem.", "Label", true) != null)
	await foto("g5-bastao")
	await clicar("Passar")
	await esperar("abre a conversa de quem recebeu", func() -> bool: return e.aberto == agente("Testador") and dialogos() == 0, 5)
	await esperar("e quem recebeu responde", func() -> bool: return e.aberto.execucoes.is_empty() and e.mensagens.size() == 2 and str(e.mensagens[0].texto).contains("Faça um resumo"), 6)
	await passar(200)
	await conferir("o pedido vem antes da resposta", p.painel._mostradas.values()[0].get_index() < p.painel._mostradas.values()[1].get_index() and p.painel._mostradas.keys()[0] == e.mensagens[0].id)
	await foto("g6-recebeu")
	await e.abrir(null)
	await passar(300)

	# Fila de missões: anota durante a missão e a seguinte começa sozinha.
	liberar(false)
	await escrever("O que a equipe deve fazer?", "DEVAGAR")
	tecla(KEY_ENTER)
	await esperar("missão andando", func() -> bool: return e.em_missao() and achar("Anotar") != null, 5)
	for t in ["Segunda missão", "Terceira missão"]:
		await escrever("Em missão. Anote a próxima", t)
		tecla(KEY_ENTER)
		await esperar("anotada: " + t, func() -> bool: return e.fila_missoes.itens.any(func(x: Dictionary) -> bool: return x.pedido == t), 4)
	await esperar("o botão conta as anotadas", func() -> bool: return achar("Fila: 2") != null, 2)
	await clicar("Fila: 2")
	await passar(100)
	await clicar("Fazer antes")
	await esperar("ordem trocada", func() -> bool: return e.fila_missoes.itens[0].pedido == "Terceira missão", 3)
	await foto("g7-fila")
	await clicar("Fechar")
	liberar(true)
	await esperar("a próxima começa sozinha", func() -> bool: return e.missao.get("pedido") == "Terceira missão", 12)
	await esperar("e a última também", func() -> bool: return e.missao.get("pedido") == "Segunda missão" and e.missao.estado == "concluida", 20)
	await esperar("fila vazia", func() -> bool: return e.na_fila() == 0, 3)

	# Comemoração e nota.
	await conferir("tem confete", not get_tree().get_nodes_in_group("confete").is_empty())
	await conferir("todos comemoram", p.sala.pessoas.all(func(x: Personagem) -> bool: return x.em_festa()))
	await conferir("a musiquinha toca", p.sons.tocados.get("pronta", 0) >= 1)
	await passar(900)
	await foto("g8-confete")
	await conferir("pergunta o que achou", achar("Missão pronta!", "Label") != null)
	var antes: int = p.sons.tocados.pronta
	await e._abrir_projeto(e.projeto)
	e.avisar()
	await passar(200)
	await conferir("recarregar não comemora de novo", p.sons.tocados.pronta == antes)
	await clicar("A equipe guarda o seu gosto")
	await esperar("gostou", func() -> bool: return e.missao.get("nota") is Dictionary and e.missao.nota.gostou and achar("Missão pronta!", "Label") == null, 4)
	await clicar("Quadro:", "Button", true)
	await passar(200)
	await conferir("quadro mostra a nota", achar("Você gostou desta entrega.", "Label", true) != null)
	await foto("g9-nota")
	await clicar("Desfazer")
	await esperar("nota desfeita", func() -> bool: return achar("Refaça") != null, 3)
	liberar(false)
	await clicar("Refaça")
	await passar(100)
	await escrever("Ex.: O texto ficou longo. Quero só três frases.", "Mais curto, DEVAGAR")
	await clicar("Refazer")
	await esperar("vira missão nova", func() -> bool: return e.em_missao() and str(e.missao.pedido).contains("Mais curto"), 5)
	liberar(true)
	await esperar("refeita", func() -> bool: return e.missao.get("estado") == "concluida", 12)
	await clicar("Personalizar")
	await clicar("Memória")
	await esperar("o gosto fica na memória", func() -> bool: return achar("Pediu para refazer: Mais curto", "Label", true) != null, 3)
	await clicar("Concluir")
	await passar(200)

	# Busca geral pelo botão vermelho.
	await e.novo_material({"texto": "Frete grátis em Minas"})
	await e.salvar_memoria({}, "O frete da caneca sai na sexta")
	await e.montar_equipe("", "Secreta")
	await e.salvar_memoria({}, "O frete SECRETO é caro")
	for x: Dictionary in e.projetos:
		if x.id == sala:
			await e.trocar_projeto(x)
	await passar(300)
	await clicar_em(na_tela(p.sala.botao_busca.position + Vector3(0, 0.85, 0)))
	await foto("g10-botao")
	await esperar("botão vermelho abre a busca", func() -> bool: return achar("Buscar") != null, 3)
	await escrever("O que você procura? Ex.: onde falamos do preço do frete?", "frete")
	tecla(KEY_ENTER)
	await esperar("o agente gratuito responde", func() -> bool: return achar("O frete grátis vale para Minas, como diz [1].", "RichTextLabel") != null, 8)
	await conferir("acha nas duas salas", achar("sala Secreta", "Label", true) != null and achar("só neste computador", "Label", true) != null)
	var enviado := ler("enviado.log")
	await conferir("a sala privada não foi enviada", enviado.contains("Frete grátis em Minas") and not enviado.contains("SECRETO"))
	await passar(200)
	await foto("g10-busca")
	await escrever("O que você procura? Ex.: onde falamos do preço do frete?", "Terceira")
	await clicar("Buscar")
	await esperar("acha a missão antiga", func() -> bool: return achar("Missão, sala Meu escritório", "Label", true) != null, 5)
	await passar(1500)
	await clicar("Abrir o resultado 1")
	await esperar("abre a missão antiga", func() -> bool: return achar("Quadro de tarefas", "Label") != null and e.detalhe.pedido == "Terceira missão", 4)
	tecla(KEY_ESCAPE)
	await passar(150)
	await escrever("O que você procura? Ex.: onde falamos do preço do frete?", "oi de novo")
	await clicar("Buscar")
	await esperar("acha a conversa", func() -> bool: return achar("Conversa, sala", "Label", true) != null and achar("O agente gratuito está procurando…", "Label") == null, 5)
	await passar(1500)
	await clicar("Abrir o resultado 1")
	await esperar("lê a conversa em volta", func() -> bool: return achar("oi de novo", "RichTextLabel") != null and dialogos() == 2, 4)
	await passar(200)
	await foto("g11-leitor")
	tecla(KEY_ESCAPE)
	await esperar("volta à busca", func() -> bool: return dialogos() == 1, 3)
	tecla(KEY_ESCAPE)
	await esperar("tudo fechado", func() -> bool: return dialogos() == 0, 3)

	# Câmera que acompanha.
	await passar(200)
	var perto := p._aproximar
	# Quem está na frente é quem recebe o clique.
	var onde := p.onde_esta(prog.id)
	for x in p.sala.pessoas:
		var q := p.onde_esta(x.id)
		if Rect2(150, 180, 950, 420).has_point(q):
			onde = q
	prog = e._agente(p._quem(onde).id)
	await dois_cliques(onde)
	await esperar("dois cliques acompanham", func() -> bool: return p.seguindo == prog.id, 2)
	await passar(1500)
	var b := boneco(prog)
	await conferir("o boneco fica no meio", absf(na_tela(b.meio()).x - (p.tela.size.x - p._desloca) / 2) < 90 and p._aproximar < perto * 0.6)
	await foto("g12-camera")
	tecla(KEY_ESCAPE)
	await esperar("Esc solta", func() -> bool: return p.seguindo == -1 and is_equal_approx(p._aproximar, perto), 3)
	await e.abrir(null)
	await passar(500)

	# Configurações: sons por tipo, econômico, câmera.
	await clicar("Configurações: sons, avisos, gasto, câmera e cópia de segurança")
	await passar(150)
	await clicar("Sons")
	await passar(100)
	await foto("g13-sons")
	var vezes: int = p.sons.tocados.get("papel", 0)
	await clicar("Ouvir: Papel no quadro")
	await conferir("dá para ouvir cada som", p.sons.tocados.get("papel", 0) == vezes + 1)
	await clicar("Marimba")
	await esperar("toque guardado", func() -> bool: return e.ajustes.janela.get("toque") == "marimba", 3)
	(achar("Volume: Teclado", "HSlider") as HSlider).value = 0
	await esperar("volume guardado", func() -> bool: return Estado._dic(e.ajustes.janela.get("volumes")).get("teclado") == 0, 3)
	await clicar("Sons do escritório")
	await esperar("sons desligados", func() -> bool: return e.ajustes.janela.get("som") == false, 3)
	var todos := p.sons.tocados.duplicate()
	e.tocou.emit("chamado")
	await conferir("desligado não toca", p.sons.tocados == todos)
	await clicar("Voltar aos sons de fábrica")
	await esperar("sons de fábrica", func() -> bool: return e.ajustes.janela.get("som") == true and p.sons.volume("teclado") > 0.3, 3)
	p.sons.calar(true)
	todos = p.sons.tocados.duplicate()
	e.tocou.emit("chamado")
	await conferir("com o microfone gravando, não toca", p.sons.tocados == todos)
	p.sons.calar(false)
	# Mexer e fechar na mesma hora também guarda. Antes, a página termina de se refazer.
	await passar(400)
	(achar("Volume: Passos", "HSlider") as HSlider).value = 77
	await clicar("Concluir")
	await esperar("fechar logo guarda o volume", func() -> bool: return dialogos() == 0 and is_equal_approx(p.sons.volume("passos"), 0.77), 3)
	await e._carregar()
	await conferir("e ele ficou no banco", is_equal_approx(p.sons.volume("passos"), 0.77))
	await clicar("Configurações: sons, avisos, gasto, câmera e cópia de segurança")
	await passar(150)
	await clicar("Gasto")
	await passar(100)
	(achar("Começo do modo econômico", "HSlider") as HSlider).value = 70
	await esperar("começo do econômico guardado", func() -> bool: return e.ajustes.economico_em == 70, 3)
	await foto("g14-gasto")
	await clicar("Sala e câmera")
	await passar(100)
	await clicar("Comemoração")
	await esperar("confete desligado", func() -> bool: return e.ajustes.janela.get("confete") == false, 3)
	await foto("g15-camera")
	await clicar("Concluir")
	await passar(200)
	await clicar("Configurações: sons, avisos, gasto, câmera e cópia de segurança")
	await passar(100)
	await clicar("Avisos e voz")
	await foto("g16-avisos")
	await clicar("Concluir")

	# O gráfico e o quadro da parede cheios, com números inventados: ontem foi o maior dia.
	var real := e.uso
	for n: int in [7, 14, 30]:
		var falso := real.duplicate(true)
		falso.dias = range(n).map(func(i: int) -> String: return Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) - (n - 1 - i) * 86400))
		falso.por_dia = range(n).map(func(i: int) -> Dictionary: return {"dia": falso.dias[i], "projeto_id": sala, "pedidos": i, "custo_usd": 9.4 if i == n - 2 else (8.1 if i == n - 1 else 1.0 + (i * 7 % 5))})
		falso.agentes = e.agentes.map(func(a: Agente) -> Dictionary: return {"projeto_id": sala, "agente_id": a.id, "nome": a.nome, "modelo": "opus", "pedidos": 12, "gratuitos": 3, "economizados": 2, "tokens": 48200, "tokens_cache": 0, "custo_usd": 9.0 / a.id})
		falso.agentes.append({"projeto_id": sala, "agente_id": 99, "nome": "Pessoa Redatora", "modelo": "opus", "pedidos": 12, "gratuitos": 0, "economizados": 0, "tokens": 200, "tokens_cache": 0, "custo_usd": 6.0})
		falso.salas[0].teto_usd = 40.0
		falso.salas[0].gasto_usd = 27.5
		var d := TelaUso.new(e)
		p.abrir(d)
		await passar(300)
		e.uso = falso
		e.avisar()
		await passar(300)
		await foto("g19-uso-%d" % n)
		if n == 30:
			d._rola.scroll_vertical = 9999
			await passar(100)
			await foto("g20-uso-fim")
		d.fechar()
		await passar(100)
	p.set_process(false)
	p.etiquetas.visible = false
	for q in p.sala.pessoas:
		q.visible = false
	var qz := p.sala.quadro_uso.position
	p.sala.camera.h_offset = 0
	p.sala.camera.look_at_from_position(qz + Vector3(0, 2.3, 4.2), qz + Vector3(0, 0.8, 0))
	await passar(800)
	await foto("g21-parede")
	p.set_process(true)
	for q in p.sala.pessoas:
		q.visible = true
	e.uso = real
	e.avisar()

	# Janela pequena.
	get_window().size = Vector2i(980, 620)
	await passar(700)
	await conferir("botões de baixo cabem", p.tela.get_global_rect().encloses(p.botoes.get_global_rect()) and not p.botoes.get_global_rect().intersects(p.falar.get_global_rect()))
	await clicar("Configurações: sons, avisos, gasto, câmera e cópia de segurança")
	await passar(200)
	await foto("g17-pequena")
	await clicar("Concluir")
	await passar(200)
	await foto("g18-pequena")
	await conferir("nenhum diálogo sobrou", dialogos() == 0)
