extends "res://testes/dia.gd"
## A troca de versão pela janela. Só roda na caixa, pelo versao.sh: FASE=1 na 1.0.1, FASE=2 na 1.6.0.


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	if OS.get_environment("FASE") == "2":
		await depois()
	else:
		await antes()


func antes() -> void:
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4)
	var prog := agente("Programador")
	await e.abrir(prog)
	await e.falar(prog, "Guarde esta conversa")
	await esperar("conversa de antes", func() -> bool: return prog.execucoes.is_empty() and e.mensagens.size() == 2)
	await e.abrir(null)
	# A versão antiga não tinha limite de salas abertas.
	for i in range(2, 8):
		await e.programa.pedir("POST", "/v1/projetos", {"nome": "Sala %d" % i})
	var r := await e.programa.pedir("GET", "/v1/projetos")
	await conferir("sete salas na versão antiga", r.dados.size() == 7)
	await conferir("sem versão nova, sem aviso", achar("Versão 1.6.0 disponível", "Label") == null)
	await clicar("Configurações: sons, avisos, gasto, câmera e cópia de segurança")
	await clicar("Ver se há uma versão nova nas pastas do programa")
	await esperar("diz que está em dia", func() -> bool: return achar("É a mais nova que encontrei.", "Label") != null, 4)
	await foto("v1-em-dia")
	# O pacote chega com a tela aberta.
	OS.execute("cp", ["-r", "/programa/guardadas/1.6.0", "/programa/versoes do MY EQUIP IA/"])
	await clicar("Procurar de novo")
	await esperar("acha a nova", func() -> bool: return achar("Versão 1.6.0", "Label") != null and achar("• Agora o programa se chama Pocket Team", "RichTextLabel", true) != null, 4)
	await foto("v2-nova")
	await clicar("Agora não")
	await esperar("aviso no topo", func() -> bool: return achar("Versão 1.6.0 disponível", "Label") != null, 4)
	await foto("v3-aviso")
	await clicar("Lembrar na próxima vez que abrir")
	await esperar("Depois some com o aviso", func() -> bool: return achar("Versão 1.6.0 disponível", "Label") == null, 4)
	await clicar("Configurações: sons, avisos, gasto, câmera e cópia de segurança")
	await clicar("Ver se há uma versão nova nas pastas do programa")
	await esperar("tela de novo", func() -> bool: return achar("Copiar tudo e atualizar") != null, 4)
	await clicar("Copiar tudo e atualizar")
	await esperar("mostra o andamento", func() -> bool: return e.trocando().has("passo") and achar("Pode levar alguns minutos.", "Label", true) != null, 4)
	await foto("v4-andando")
	print("RESULTADO: ", "FALHOU" if _falhou else "passou")
	# Daqui a janela fecha sozinha.
	await esperar("troca", func() -> bool: return false, 90)


func depois() -> void:
	await esperar("pede para entrar", func() -> bool: return achar("Entrar no Claude", "Button") != null, 4)
	await passar(300)
	await foto("v5-entrar")
	await conferir("está na 1.6.0", e.atualizacoes.atual == "1.6.0")
	# O menu nasce junto com a tela de entrar, que fica por cima.
	await conferir("o menu está atrás", p.menu != null and dialogos() == 1)
	var foco := get_viewport().gui_get_focus_owner()
	await conferir("e não rouba o teclado", foco == null or not p.menu.is_ancestor_of(foco))
	tecla(KEY_ESCAPE)
	await passar(400)
	await conferir("Esc fecha só a tela de entrar", p.menu != null and dialogos() == 0)
	await conferir("as sete salas vieram, com o aviso do limite", e.panorama.size() == 7 and achar("7 salas abertas. O limite agora é 5", "Label", true) != null)
	await foto("v5b-menu")
	await clicar("Entrar na sala Sala 7")
	await esperar("entra numa sala vazia", func() -> bool: return p.menu == null and e.projeto.nome == "Sala 7", 5)
	await passar(300)
	await clicar("Menu")
	await passar(300)
	await clicar("Entrar na sala Meu escritório")
	await esperar("e na de antes", func() -> bool: return p.menu == null and e.projeto.nome == "Meu escritório" and e.agentes.size() == 4, 5)
	await passar(300)
	await e.abrir(agente("Programador"))
	await esperar("a conversa antiga está aqui", func() -> bool: return e.mensagens.size() == 2 and str(e.mensagens[0].texto).contains("Guarde esta conversa"), 5)
	await esperar("e aparece na tela", func() -> bool: return achar("Guarde esta conversa", "RichTextLabel", true) != null or achar("Guarde esta conversa", "Label", true) != null, 3)
	await passar(200)
	await conferir("o cartão Continuar não aparece", achar("Continuar", "Button") == null)
	await foto("v6-conversa")
	await e.abrir(null)
	await clicar("A equipe espera você entrar")
	gravar_vazio("recusa")
	await clicar("Entrar no Claude")
	await esperar("login cancelado explica", func() -> bool: return achar("A entrada no Claude não terminou.", "Label", true) != null, 6)
	await foto("v7-cancelado")
	DirAccess.remove_absolute(_pasta + "/recusa")
	await clicar("Entrar no Claude")
	await esperar("entrou e a tela fecha", func() -> bool: return dialogos() == 0 and not e.falta_entrar() and achar("Entre de novo no Claude", "Label") == null, 8)
	var prog := agente("Programador")
	await e.abrir(prog)
	await e.falar(prog, "Continue")
	await esperar("a equipe volta a trabalhar", func() -> bool: return prog.execucoes.is_empty() and e.mensagens.size() == 4, 8)
	await e.abrir(null)
	await passar(400)
	await conferir("com sete, não dá para criar outra", not await e.criar_equipe([{"papel": "redator"}], "Oitava"))
	e.aviso = ""
	await clicar("Menu")
	await passar(400)
	await clicar("Guardar a sala Sala 2: ela para, com tudo salvo, e libera um lugar")
	await esperar("guarda uma", func() -> bool: return e.abertas().size() == 6, 5)
	await passar(500)
	for n in ["Sala 3", "Sala 4"]:
		await clicar("Excluir a sala " + n)
		await passar(200)
		await clicar("Excluir sala")
		await passar(900)
	await esperar("exclui duas", func() -> bool: return e.abertas().size() == 4 and e.projetos.size() == 5, 5)
	await conferir("e volta a caber uma sala nova", await e.criar_equipe([{"papel": "redator"}], "Oitava"))


func gravar_vazio(nome: String) -> void:
	FileAccess.open(_pasta + "/" + nome, FileAccess.WRITE).store_string("")
