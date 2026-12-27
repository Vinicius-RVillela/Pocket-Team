extends "res://testes/novas.gd"
## Passar com resumo, estrelas e gosto, decisões com o motivo.

var prog: Agente


## Clica na estrela `n` da última resposta à vista.
func estrela(n: int, dentro: Node = p.painel) -> void:
	var r: Estrelas
	for s: Estrelas in dentro.find_children("*", "Estrelas", true, false):
		if s.is_visible_in_tree():
			r = s
	var pai: Node = r.get_parent()
	while pai:
		if pai is ScrollContainer:
			pai.ensure_control_visible(r)
		pai = pai.get_parent()
	await passar(80)
	await clicar_em(r.get_global_rect().position + r.meio(n))


func alvo(nome: String) -> Agente:
	return e.agentes.filter(func(a: Agente) -> bool: return a.nome == nome)[0]


func responder(quantas: int) -> void:
	await esperar("respondeu", func() -> bool: return e.aberto.execucoes.is_empty() and e.mensagens.size() == quantas, 8)
	await passar(250)


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4 and p.sala.pessoas.size() == 4)
	prog = alvo("Programador")
	await e.abrir(prog)
	await passar(300)
	await e.falar(prog, "Escreva a capa")
	await responder(2)
	await e.falar(prog, "Agora o rodapé")
	await responder(4)
	await notas_da_resposta()
	await com_resumo()
	await gosto_dele()
	await decisoes()
	await da_missao()
	await parar_na_fila()
	await conversa_longa()


func notas_da_resposta() -> void:
	await conferir("cada resposta tem as suas estrelas", p.painel.find_children("*", "PeDaFala", true, false).size() == 2)
	await estrela(2)
	await esperar("duas estrelas", func() -> bool: return e.estrelas.size() == 1 and e.estrelas.values()[0][0] == 2, 5)
	await passar(200)
	await clicar("Dizer por quê")
	await passar(200)
	await escrever("Ex.: Gostei do tom direto, mas ficou longo.", "Longo demais")
	await clicar("Guardar")
	await esperar("o porquê ficou, com a mesma nota", func() -> bool: return e.estrelas.values()[0] == [2, "Longo demais"], 5)
	await passar(300)
	await conferir("dá para mudar o porquê", achar("Mudar o porquê") != null)
	await foto("p1-estrelas")
	await estrela(2)
	await esperar("clicar na mesma tira a nota", func() -> bool: return e.estrelas.is_empty(), 5)
	await passar(200)
	await estrela(4)
	await esperar("e dá para dar outra", func() -> bool: return e.estrelas.size() == 1, 5)
	var ultima: Estrelas = p.painel.find_children("*", "Estrelas", true, false)[-1]
	ultima.grab_focus()
	tecla(KEY_RIGHT)
	await passar(60)
	tecla(KEY_ENTER)
	await esperar("também pelo teclado", func() -> bool: return e.estrelas.values()[0][0] == 5, 5)
	await passar(200)
	await conferir("cada estrela tem a sua dica", ultima._get_tooltip(ultima.meio(1)) == "1 de 5: Não gostei" and ultima._get_tooltip(ultima.meio(5)) == "Tirar a nota")
	await passar(200)


func com_resumo() -> void:
	await clicar("Outro agente continua a partir desta resposta")
	await passar(200)
	await conferir("diz que gasta duas", achar("Gasta duas mensagens", "Label", true) != null)
	await clicar("Revisor")
	await escrever("Recado, se quiser. Ex.: Transforme isso num post curto.", "RESUMOPRESO")
	await foto("p2-passar")
	await clicar("Passar")
	await esperar("mostra que está resumindo", func() -> bool: return achar("Escrevendo o resumo para Revisor…", "Label") != null, 6)
	await conferir("e continua na mesma conversa", e.aberto == prog)
	await foto("p3-resumindo")
	gravar("solta", "")
	await esperar("a conversa do colega abre sozinha", func() -> bool: return e.aberto and e.aberto.nome == "Revisor", 8)
	await esperar("com o resumo no pedido", func() -> bool: return e.mensagens.size() == 2 and "Falta revisar" in str(e.mensagens[0].texto), 8)
	await foto("p4-recebeu")
	await e.abrir(prog)
	await passar(400)
	await conferir("a atividade fala simples", prog.feitos.any(func(f: Dictionary) -> bool: return f.texto == "Terminou: o resumo para o colega"))
	await conferir("a resposta conta para onde foi", achar("Passado para Revisor com resumo.", "Label") != null)
	# Quem já saiu dali não é levado junto.
	DirAccess.remove_absolute(_pasta + "/solta")
	await e.passar_bastao(e.mensagens[-1].id, alvo("Testador"), "RESUMOPRESO", true)
	await e.abrir(alvo("Coordenador"))
	gravar("solta", "")
	await esperar("chegou ao outro", func() -> bool: return e.passagens[0].estado == "passada", 8)
	await passar(400)
	await conferir("quem mudou de conversa fica onde está", e.aberto.nome == "Coordenador")
	await e.abrir(prog)
	await passar(300)


func gosto_dele() -> void:
	for i in 4:
		await e.falar(prog, "Mais %d" % i)
		await responder(6 + i * 2)
		await estrela(1 + i)
		await passar(200)
	await esperar("com cinco notas, oferece aprender", func() -> bool: return achar("5 notas suas ainda não viraram regra.", "Label") != null, 5)
	await foto("p5-ensinar")
	await clicar("Ver o gosto")
	await esperar("a tela abre", func() -> bool: return achar("Aprender com as notas") != null and not achar("Aprender com as notas").disabled, 5)
	await conferir("mostra a média", achar("estrelas em 5 respostas", "Label", true) != null)
	await clicar("Escrever uma regra")
	await passar(200)
	await escrever("Ex.: Textos de no máximo cinco linhas", "Sem gírias")
	await clicar("Adicionar")
	await esperar("regra minha", func() -> bool: return achar("Sem gírias", "Label") != null, 5)
	await clicar("Aprender com as notas")
	await esperar("aprendeu", func() -> bool: return achar("Seja curto", "Label") != null and achar("Use exemplos", "Label") != null, 8)
	await conferir("a minha continua", achar("Sem gírias", "Label") != null)
	await passar(300)
	await foto("p6-gosto")
	await clicar("Fechar")
	await esperar("não oferece de novo", func() -> bool: return achar("ainda não viraram regra", "Label", true) == null, 5)
	await e.abrir(null)
	await passar(200)


func decisoes() -> void:
	await ferramenta("Decisões da sala")
	await conferir("começa vazia", achar("Nenhuma decisão guardada ainda.", "Label") != null)
	await clicar("Nova decisão")
	await passar(200)
	await escrever("Ex.: O site vai ser azul", "Site azul")
	await clicar("Guardar")
	await esperar("pede o motivo", func() -> bool: return achar("Escreva o motivo", "Label", true) != null, 5)
	await escrever("Ex.: É a cor da marca e combina com o uniforme", "Combina com a fachada")
	await escrever("Ex.: Verde, porque parecia site de banco", "Verde")
	await escrever("Ex.: Cores", "Cores")
	await foto("p7-nova-decisao")
	await clicar("Guardar")
	await esperar("guardou", func() -> bool: return achar("Por quê: Combina com a fachada", "Label") != null, 5)
	await clicar("Trocar")
	await passar(200)
	await escrever("Ex.: O site vai ser azul", "Site roxo")
	await escrever("Ex.: É a cor da marca e combina com o uniforme", "A marca não é mais azul")
	await clicar("Guardar")
	await esperar("a nova vale", func() -> bool: return achar("Site roxo", "Label") != null and achar("Site azul", "Label") == null, 5)
	# Um agente anota outra enquanto a tela está aberta.
	gravar("roteiro", "registrar_decisao {\"decisao\":\"Entregar na sexta\",\"motivo\":\"O cliente viaja\"}\n")
	await e.falar(prog, "ROTEIRO")
	await esperar("a do agente aparece sozinha", func() -> bool: return achar("Entregar na sexta", "Label") != null, 8)
	await foto("p8-decisoes")
	await escrever("Procurar por palavra, motivo ou assunto", "NAO marca")
	await passar(150)
	await conferir("procura sem ligar para acento", achar("Site roxo", "Label") != null and achar("Entregar na sexta", "Label") == null)
	await escrever("Procurar por palavra, motivo ou assunto", "")
	await clicar("Antigas (1)")
	await passar(150)
	await conferir("a antiga diz quem ficou no lugar", achar("Trocada por: Site roxo", "Label") != null)
	await foto("p9-antigas")
	await clicar("Apagar esta decisão")
	await passar(200)
	await clicar("Apagar")
	await esperar("apagou só a antiga", func() -> bool: return achar("Antigas (0)") != null and achar("Valendo (2)") != null, 5)
	await clicar("Fechar")
	await passar(200)


func da_missao() -> void:
	await e.pedir_equipe("Site da loja")
	await esperar("missão pronta", func() -> bool: return e.missao.get("estado") == "concluida", 20)
	await passar(400)
	p.abrir(Cartoes.quadro(e))
	await passar(300)
	await estrela(1, p.tela)
	await esperar("uma estrela na missão", func() -> bool: return _dela().get("estrelas") == 1, 5)
	await passar(300)
	await conferir("não refaz nada sozinha", not e.em_missao() and e.na_fila() == 0 and achar("Refaça") != null)
	await foto("p10-missao")
	await clicar("Fechar (Esc)", "Button")
	await passar(200)


## O aviso não pode ficar preso quando o resumo é tirado da fila.
func parar_na_fila() -> void:
	await e.programa.pedir("PATCH", "/v1/ajustes", {"paralelos": 1})
	DirAccess.remove_absolute(_pasta + "/libera")
	await e.falar(alvo("Revisor"), "ESPERE")
	await esperar("um só trabalhando", func() -> bool: return alvo("Revisor").rodando(), 5)
	await e.abrir(prog)
	await passar(300)
	await e.passar_bastao(e.mensagens[-1].id, alvo("Testador"), "", true)
	await esperar("resumo na fila", func() -> bool: return achar("Escrevendo o resumo para Testador…", "Label") != null, 5)
	await clicar("Parar")
	await esperar("parado, o aviso muda", func() -> bool: return achar("A passagem para Testador foi parada.", "Label") != null, 5)
	gravar("libera", "")
	await esperar("o outro termina", func() -> bool: return alvo("Revisor").execucoes.is_empty(), 5)


## Oitenta falas, todas com estrelas: abrir e atualizar não podem engasgar.
func conversa_longa() -> void:
	var l := []
	for i in 80:
		l.append({"id": 100000 + i, "autor": "agente", "texto": "Resposta %d. " % i + "Um texto de tamanho normal. ".repeat(12), "automatica": false})
	e.mensagens = l
	var t0 := Time.get_ticks_usec()
	p.painel.atualizar()
	var abrir := (Time.get_ticks_usec() - t0) / 1000.0
	await passar(500)
	t0 = Time.get_ticks_usec()
	for i in 50:
		p.painel.atualizar()
	var cada := (Time.get_ticks_usec() - t0) / 50000.0
	print("  oitenta falas: abrir %.1f ms, atualizar %.2f ms" % [abrir, cada])
	await conferir("oitenta falas cabem com folga no quadro de 20 ms", cada < 4.0)


func _dela() -> Dictionary:
	return e.missao.nota if e.missao.get("nota") is Dictionary else {}
