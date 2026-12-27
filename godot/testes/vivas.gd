extends "res://testes/novas.gd"
## Todas as salas ao mesmo tempo, em miniatura e ao vivo.


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4)
	await conferir("com uma sala só, não oferece", achar("Ver todas as salas ao mesmo tempo") == null)
	var primeira: int = e.projeto.id
	var dois := [agente("Programador").id, agente("Revisor").id]
	for x: Array in [["Agência", ["coordenador", "redator", "designer"]], ["Loja de canecas", ["redator", "designer"]], ["Cozinha", ["redator"]], ["Aplicativo", ["programador", "testador"]]]:
		await e.criar_equipe(x[1].map(func(n: String) -> Dictionary: return {"papel": n}), x[0])
	await e.programa.pedir("POST", "/v1/projetos/%d/tempestades" % primeira, {"tema": "PRENDE o cartaz de Natal", "participantes": dois})
	await passar(500)
	await clicar("Ver todas as salas ao mesmo tempo")
	var d: TelaSalas = p.tela.get_child(-1)
	await esperar("as cinco salas montadas", func() -> bool: return d._salas.size() == 5 and d._salas.values().all(func(j: TelaSalas.Janelinha) -> bool: return j.sala != null and not j._abrindo.visible), 10)
	await conferir("a sala grande descansa", not p.sala.visible)
	await conferir("diz onde a pessoa está", d._salas[int(e.projeto.id)]._aqui.visible)
	await esperar("quem trabalha aparece trabalhando", func() -> bool: return d._salas[primeira].sala.pessoas.any(func(x: Personagem) -> bool: return x.humor == Personagem.Humor.TRABALHANDO), 10)
	await conferir("e o que faz está escrito", achar("Programador: ", "Label", true) != null)
	await passar(1500)
	await conferir("cabem todas sem rolar", d._salas.values().all(func(j: TelaSalas.Janelinha) -> bool: return Rect2(Vector2.ZERO, p.tela.size).encloses(j.get_global_rect())))
	await foto("v1-salas")
	var fotos: Array = d._salas.values().map(func(j: TelaSalas.Janelinha) -> Image: return j.olho.get_texture().get_image())
	await passar(900)
	var mexeu := 0
	for i in 5:
		if d._salas.values()[i].olho.get_texture().get_image().get_data() != fotos[i].get_data():
			mexeu += 1
	await conferir("estão vivas (%d de 5 mexeram)" % mexeu, mexeu >= 4)
	await e.programa.pedir("PATCH", "/v1/projetos/%d" % primeira, {"nome": "Agência de fotos"})
	await esperar("o nome novo aparece", func() -> bool: return achar("Agência de fotos", "Label") != null, 4)
	gravar("libera", "")
	await esperar("quem termina fica livre", func() -> bool: return d._salas[primeira].sala.pessoas.all(func(x: Personagem) -> bool: return x.humor == Personagem.Humor.LIVRE), 25)
	await clicar("Ir para Cozinha")
	await esperar("entra na sala escolhida", func() -> bool: return e.projeto.nome == "Cozinha" and dialogos() == 0, 5)
	await passar(300)
	await conferir("e a sala grande volta", p.sala.visible)
	p.abrir_menu()
	await passar(400)
	await foto("v2-menu")
	await clicar("Todas as salas ao mesmo tempo, em miniatura")
	await passar(800)
	await clicar("Entrar na sala Aplicativo")
	await esperar("do menu, também entra", func() -> bool: return e.projeto.nome == "Aplicativo" and p.menu == null and dialogos() == 0, 5)
	get_window().size = Vector2i(980, 620)
	p.ver_salas()
	await passar(1500)
	await foto("v3-pequena")
	await clicar("Fechar (Esc)")
	await passar(100)
	await conferir("fechar volta para a mesma sala", p.sala.visible and e.projeto.nome == "Aplicativo")
