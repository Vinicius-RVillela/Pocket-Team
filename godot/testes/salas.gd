extends "res://testes/projeto.gd"
## Criar uma sala escolhendo quantas pessoas ela tem e a profissão de cada uma.


func linhas() -> int:
	return p.tela.find_children("*", "OptionButton", true, false).filter(func(o: OptionButton) -> bool: return o.is_visible_in_tree()).size()


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and achar("Equipe de negócios") != null)
	await conferir("29 profissões", e.profissoes.size() == 29 and e.equipes.size() == 4)

	# Sala nova, com dez.
	await clicar("Nova sala")
	await passar(150)
	await conferir("começa com quatro pessoas", linhas() == 4)
	await foto("s1-quatro")
	await clicar("Criar")
	await conferir("cobra o nome", achar("Dê um nome para a sala.", "Label") != null and dialogos() == 1)
	await escrever("Marketing, App de celular…", "Agência")
	await clicar("Marketing")
	await clicar("10")
	await conferir("dez profissões para escolher", linhas() == 10)
	await profissao("Profissão da pessoa 10", "Criador de skills")
	await profissao("Profissão da pessoa 9", "Designer")
	await conferir("mostra o que ela faz", achar("Transforma um jeito de trabalhar em skill para o Claude.", "Label") != null)
	await foto("s2-dez")
	await clicar("3")
	await conferir("diminuir esconde", linhas() == 3)
	await clicar("10")
	await profissao("Profissão da pessoa 1", "Ilustrador")
	await conferir("sem coordenador, avisa", achar("Sem um Coordenador", "Label", true) != null)
	await profissao("Profissão da pessoa 1", "Coordenador")
	await conferir("a escolha não se perde ao mudar o tamanho", achar("Transforma um jeito de trabalhar em skill para o Claude.", "Label") != null)
	var o: OptionButton = p.tela.find_children("*", "OptionButton", true, false).filter(func(x: OptionButton) -> bool: return x.tooltip_text == "Profissão da pessoa 1")[0]
	o.show_popup()
	await passar(300)
	await foto("s3-lista")
	await conferir("a lista cabe na tela", o.get_popup().position.y >= 0 and o.get_popup().position.y + o.get_popup().size.y <= get_window().size.y)
	o.get_popup().hide()
	await clicar("Criar")
	await esperar("sala com dez pessoas", func() -> bool: return dialogos() == 0 and e.projeto.nome == "Agência" and e.agentes.size() == 10 and p.sala != null and p.sala.pessoas.size() == 10, 6)
	await conferir("profissões certas", e.agentes[9].dados.papel == "criador de skills" and e.agentes[8].nome == "Designer 2" and e.agentes[0].coordena)
	await conferir("IA indicada", e.agentes[0].modelo == "opus" and e.agentes[1].modelo == "sonnet")
	await passar(2500)
	await foto("s4-sala")

	# A equipe grande trabalha.
	await escrever("O que a equipe deve fazer?", "Um cartaz")
	tecla(KEY_ENTER)
	await esperar("missão com dez", func() -> bool: return e.missao.get("estado") == "concluida", 20)
	await clicar("Personalizar")
	await clicar("Equipe")
	await conferir("não passa de dez", (achar("Novo agente") as Button).disabled)
	await clicar("Editar Criador de skills")
	await passar(200)
	await foto("s5-editar")
	await conferir("a profissão aparece ao editar", achar("Transforma um jeito de trabalhar em skill para o Claude.", "Label") != null)
	await clicar("Tirar da sala")
	await clicar("Tirar")
	await esperar("saiu", func() -> bool: return e.agentes.size() == 9 and dialogos() == 1, 4)
	await conferir("e abre a vaga", not (achar("Novo agente") as Button).disabled)
	await clicar("Concluir")

	# IA econômica para todos.
	await clicar("Nova sala")
	await escrever("Marketing, App de celular…", "Ateliê")
	await clicar("Arte e design")
	await clicar("2")
	await clicar("Econômica")
	await clicar("Criar")
	await esperar("duas pessoas no Haiku", func() -> bool: return e.projeto.nome == "Ateliê" and e.agentes.size() == 2 and e.agentes.all(func(a: Agente) -> bool: return a.modelo == "haiku"), 5)

	# Se a equipe não entra, a sala não fica para trás.
	var antes := e.projetos.size()
	await conferir("profissão errada é recusada", not await e.criar_equipe([{"papel": "astronauta"}], "Fantasma"))
	e.aviso = ""
	var r := await e.programa.pedir("GET", "/v1/projetos")
	await conferir("e não sobra sala vazia", r.dados.size() == antes)

	# Sala vazia: a mesma escolha, no cartão do meio.
	await clicar("Nova sala")
	await escrever("Marketing, App de celular…", "Oca")
	await clicar("Vazia")
	await clicar("Criar")
	await esperar("sala vazia", func() -> bool: return e.projeto.nome == "Oca" and achar("Montar a minha equipe") != null, 5)
	await clicar("Montar a minha equipe")
	await clicar("Negócios")
	await clicar("5")
	await clicar("Criar")
	await esperar("cinco na mesma sala", func() -> bool: return e.projeto.nome == "Oca" and e.agentes.size() == 5, 5)
