extends "res://testes/novas.gd"
## A primeira vez de verdade: menu, sala, tutorial sozinho. E na segunda, nada de tutorial.


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await esperar("abre no menu", func() -> bool: return p.menu != null, 4)
	await e.criar_equipe([{"papel": "coordenador"}, {"papel": "redator"}], "Um")
	await passar(900)
	await conferir("com o menu aberto, o tutorial espera", p.tutorial == null and e.pref("tutorial_visto", false) == false)
	await clicar("Continuar")
	await esperar("aparece sozinho ao fechar o menu", func() -> bool: return p.tutorial != null and p.tutorial.is_visible_in_tree(), 4)
	await passar(300)
	await conferir("o cartão está à vista", achar("Bem-vindo ao escritório!", "Label") != null)
	await foto("u1-primeira")
	await clicar("Dá para rever em Configurações")
	await passar(200)
	await conferir("sair fecha", p.tutorial == null)
	# Abre a janela de novo, com os mesmos dados.
	await esperar("ficou guardado", func() -> bool: return e.pref("tutorial_visto", false) == true, 3)
	var velha := p
	await velha.e.fechar()
	p = load("res://principal.tscn").instantiate()
	remove_child(velha)
	velha.queue_free()
	add_child(p)
	e = p.e
	await esperar("conectar de novo", func() -> bool: return e.pronto and p.sala != null and p.menu != null)
	await clicar("Continuar")
	await passar(1500)
	await conferir("na segunda vez, não aparece", p.menu == null and p.tutorial == null and e.pref("tutorial_visto", false) == true)
	await clicar("Configurações: sons", "Button", true)
	await passar(200)
	await clicar("Ver o tutorial")
	await esperar("mas dá para rever", func() -> bool: return p.tutorial != null and p.tutorial.is_visible_in_tree(), 4)
	p.tutorial.sair_dele()
	# Sala vazia: quem mostra é o detetive.
	for a in e.agentes.duplicate():
		await e.tirar_agente(a)
	await esperar("sala vazia", func() -> bool: return e.agentes.is_empty(), 5)
	await passar(300)
	p.ensinar()
	await passar(300)
	var t := p.tutorial
	await conferir("o detetive é o guia", t != null and t.guia == "Detetive" and p.sala.detetive.guiar != null)
	await foto("u2-detetive")
	var ruins := 0
	while is_instance_valid(t) and p.tutorial == t:
		await passar(200)
		if t.passo().has("alvo") and not t._alvo.has_area():
			ruins += 1
			print("sem alvo: ", t.passo().titulo)
		if t.qual == t.passos.size() - 1:
			await conferir("chega ao fim com o detetive", ruins == 0 and t.passos.size() == 13)
		t.ir_para(t.qual + 1)
	await conferir("e ele volta ao trabalho", p.sala.detetive.guiar == null)
