extends "res://testes/projeto.gd"
## A janela no menor tamanho: tudo novo cabe.


func cabe(c: Control) -> bool:
	return Rect2(Vector2.ZERO, p.tela.size).grow(1).encloses(c.get_global_rect())


func roteiro() -> void:
	get_window().size = Vector2i(980, 620)
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4 and p.sala.pessoas.size() == 4)
	for i in 4:
		await e.criar_equipe([{"papel": "redator"}], "Sala com um nome bem comprido %d" % i)
	await passar(600)
	await conferir("o topo cabe com cinco salas", p.topo.get_children().all(func(c: Control) -> bool: return not c.visible or cabe(c)))
	await foto("q1-sala")
	await e.abrir(e.agentes[0])
	await passar(700)
	await conferir("e com a conversa aberta", p.topo.get_children().all(func(c: Control) -> bool: return not c.visible or cabe(c)))
	await foto("q2-painel")
	await e.abrir(null)
	p.abrir_menu()
	await passar(700)
	await conferir("os botões do menu cabem", p.menu._botoes.get_children().all(cabe) and cabe(p.menu._direita))
	await foto("q3-menu")
	p.menu.fechar()
	p.decorar()
	await passar(900)
	await conferir("a decoração cabe", cabe(p.decorando._moldura))
	await foto("q4-decorar")
	p.decorando.fechar()
	p.ver_saude()
	await esperar("saúde", func() -> bool: return is_instance_valid(p.balao) and p.balao.medidas.size() > 5, 20)
	await passar(300)
	await conferir("o balão da saúde cabe", cabe(p.balao))
	await foto("q5-saude")
	p.balao.fechar()
	p.abrir(TelaDebate.new(e))
	await passar(300)
	await conferir("poucas pessoas: explica", achar("O debate precisa de três pessoas", "Label", true) != null)
	await foto("q6-debate")
