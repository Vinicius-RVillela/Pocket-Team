extends "res://testes/projeto.gd"
## Modo noturno e o jeito de escrever da pessoa.


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("negocios")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4)
	await passar(400)
	await noite()
	await estilo()


## Hora daqui, somando minutos.
func hora(minutos: int) -> String:
	var s := int(Time.get_unix_time_from_system()) + (int(Time.get_time_zone_from_system().bias) + minutos) * 60
	var d := Time.get_datetime_dict_from_unix_time(s)
	return "%02d:%02d" % [d.hour, d.minute]


func horario(de: String, ate: String) -> void:
	for par: Array in [["Começo da noite", de], ["Fim da noite", ate]]:
		for c: LineEdit in p.tela.find_children("*", "LineEdit", true, false):
			if c.placeholder_text == par[0] and c.is_visible_in_tree():
				c.text = par[1]
	await clicar("Salvar horário")


func noite() -> void:
	await abrir("Modo noturno")
	await conferir("diz que não há nada marcado", achar("Nenhuma missão marcada para a noite.", "Label") != null)
	await horario("7h", "08:00")
	await esperar("hora errada é explicada", func() -> bool: return achar("Escreva a hora assim: 23:00.", "Label") != null, 3)
	await horario(hora(120), hora(180))
	await esperar("guarda o horário", func() -> bool: return e.noite.de == hora(120) or e.noite.de == hora(119), 3)
	await clicar("Marcar missões")
	await esperar("abre a fila", func() -> bool: return achar("Deixar para a noite") != null, 3)
	await conferir("mostra o horário na fila", achar("De noite: das %s" % e.noite.de, "Label", true) != null)
	await clicar("Deixar para a noite")
	for t in ["Preparar o cardápio da semana", "QUEBRA o relatório"]:
		await escrever("Anote mais uma missão", t)
		await clicar("Anotar")
		await esperar("marcada: " + t, func() -> bool: return e.fila_missoes.itens.any(func(x: Dictionary) -> bool: return x.pedido == t and x.noite), 3)
	await passar(600)
	await conferir("não começa fora da hora", e.missao.is_empty() and e.fila_missoes.itens.size() == 2)
	await foto("n1-fila")
	await clicar("Não esperar a noite: Preparar o cardápio da semana")
	await esperar("passa para o dia e começa", func() -> bool: return e.missao.get("pedido") == "Preparar o cardápio da semana", 5)
	await esperar("termina", func() -> bool: return e.missao.get("estado") == "concluida", 12)
	await conferir("a da noite continua esperando", e.fila_missoes.itens.size() == 1)
	await escrever("Anote mais uma missão", "Escrever três posts")
	await clicar("Anotar")
	await esperar("duas marcadas", func() -> bool: return e.noite.esperando == 2, 3)
	gravar("energia/ACAD/online", "0")
	await clicar("Horário e o que ficou pronto de noite")
	await esperar("avisa que está na bateria", func() -> bool: return achar("O notebook está na bateria.", "Label", true) != null, 4)
	await horario(hora(-60), hora(60))
	await passar(700)
	await conferir("na bateria não começa", e.noite.agora and e.noite.esperando == 2)
	var tocou: Dictionary = p.sons.tocados.duplicate()
	await foto("n2-bateria")
	gravar("energia/ACAD/online", "1")
	await esperar("na tomada, faz as duas", func() -> bool: return e.noite.novas == 2 and e.noite.esperando == 0, 20)
	await passar(200)
	await foto("n3-feitas")
	await conferir("de noite, nada toca", p.sons.tocados == tocou)
	await conferir("uma pronta e uma com problema", achar("Pronta ", "Label", true) != null and achar("Parou com um problema", "Label", true) != null)
	await clicar("Ver a missão: Escrever três posts")
	await esperar("abre a missão", func() -> bool: return dialogos() == 2, 4)
	await clicar("Fechar")
	await esperar("volta à noite", func() -> bool: return dialogos() == 1, 3)
	await conferir("o cartão da manhã aparece", achar("Ver o que a equipe fez de noite") != null)
	# Parada depois de marcar: a tela não promete o que não vai acontecer.
	await horario(hora(120), hora(180))
	await e.anotar_na_fila("Presa", true)
	await e.programa.pedir("POST", "/v1/fila/parar")
	await esperar("diz o que não vai começar", func() -> bool: return achar("Sala Meu escritório: 1 missão marcada não vai começar. Você parou tudo.", "Label", true) != null and achar("Nenhuma missão vai começar de noite.", "Label") != null, 4)
	await foto("n6-presa")
	await e.programa.pedir("DELETE", "/v1/fila_missoes/%d" % e.fila_missoes.itens[0].id)
	await e.programa.pedir("POST", "/v1/fila/retomar")
	await clicar("Fechar")
	await esperar("depois de ver, o cartão some", func() -> bool: return achar("Ver o que a equipe fez de noite") == null and e.noite.novas == 0, 4)


func estilo() -> void:
	await abrir("Meu estilo")
	await esperar("começo", func() -> bool: return achar("Começar") != null, 3)
	await clicar("Começar")
	await esperar("campo para colar", func() -> bool: return achar("Usar este texto") != null, 3)
	var dica := "Cole aqui um texto que você escreveu: e-mail, post, mensagem…"
	await clicar("Usar este texto")
	await conferir("cobra o texto", achar("Cole um texto primeiro.", "Label") != null)
	await escrever(dica, "Oi, tudo certo? Passando pra avisar que a caneca azul saiu hoje. Qualquer coisa vc me chama aqui, tá? A senha é ab12cd99.")
	await clicar("Usar este texto")
	await esperar("guardou", func() -> bool: return achar("Tirar este texto: ", "Button", true) != null, 3)
	gravar("post.md", "Chegou novidade na loja pra vc. Qualquer coisa vc me chama que eu separo, sem pressa nenhuma, combinado? Um abraço.")
	var t: TelaEstilo = p.tela.find_children("*", "TelaEstilo", true, false)[0] if not p.tela.find_children("*", "TelaEstilo", true, false).is_empty() else _tela()
	await escrever(dica, "rascunho")
	await t.guardar(_pasta + "/post.md")
	await passar(200)
	await conferir("mostra o que percebeu", achar("Trata a pessoa por “vc”", "RichTextLabel", true) != null)
	await conferir("o rascunho não se perdeu", t._novo.text == "rascunho")
	await conferir("a senha foi coberta", not str(t._todos).contains("ab12cd99"))
	var a := e.agentes[1]
	await clicar("Escrever no meu estilo: " + a.nome)
	await esperar("marcou o agente", func() -> bool: return a.dados.get("estilo_id") == t._id, 3)
	await passar(200)
	await foto("n4-estilo")
	await clicar("Fechar")
	await e.abrir(a)
	e.falar(a, "Oi")
	await esperar("respondeu", func() -> bool: return a.execucoes.is_empty() and e.mensagens.size() >= 2, 6)
	await conferir("o pedido levou o jeito", ler("args.log").contains("Jeito de escrever do usuário"))
	var d := EditarAgente.new(e, a)
	p.abrir(d)
	await esperar("aparece no agente", func() -> bool: return d._quadro_estilo.is_visible_in_tree(), 4)
	await conferir("com o estilo escolhido", d._estilos.text == "No meu estilo: Meu jeito")
	await passar(200)
	await foto("n5-agente")
	d._estilos.select(0)
	d._estilos.item_selected.emit(0)
	await clicar("Salvar")
	await esperar("dá para tirar por ali", func() -> bool: return e._agente(a.id).dados.get("estilo_id") == null, 4)


func _tela() -> TelaEstilo:
	for f in p.tela.get_children():
		if f is TelaEstilo:
			return f
	return null
