extends "res://testes/dia.gd"
## Plano B, desfazer e conversas antigas do Claude Code.


func gravar(nome: String, texto: String) -> void:
	FileAccess.open(_pasta + "/" + nome, FileAccess.WRITE).store_string(texto)


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4)
	await passar(300)
	await plano_b()
	await desfazer()
	await conversas()


func plano_b() -> void:
	var prog := agente("Programador")
	var rev := agente("Revisor")
	# Desligado, em sala privada: a equipe só espera.
	await clicar("Configurações: sons, avisos, gasto, câmera e cópia de segurança")
	await clicar("Gasto")
	await passar(100)
	await foto("r1-ajuste")
	await clicar("Plano B gratuito")
	await esperar("plano B desligado", func() -> bool: return e.ajustes.plano_b == false, 3)
	await clicar("Concluir")
	gravar("volta", "4102444800")
	e.falar(prog, "LIMITE")
	await esperar("avisa que o limite acabou", func() -> bool: return achar("O limite do Claude acabou.", "Label", true) != null and achar("O plano B está desligado", "Label", true) != null, 5)
	await conferir("diz que espera o Claude", e.fazendo(prog) == "Esperando o Claude voltar")
	await clicar("Ligar o plano B")
	await esperar("sala privada continua esperando", func() -> bool: return achar("Esta sala é privada", "Label", true) != null, 3)
	await conferir("nada saiu para o gratuito", not FileAccess.file_exists(_pasta + "/enviado.log"))
	# Aberta, o gratuito cobre.
	await e.editar_sala({"privado": false})
	await esperar("explica quem cobre", func() -> bool: return achar("Um agente gratuito cobre a equipe.", "Label", true) != null, 3)
	await foto("r2-plano-b")
	await e.abrir(rev)
	await e.falar(rev, "Qual o frete?")
	await esperar("o gratuito respondeu no lugar do Claude", func() -> bool: return rev.execucoes.is_empty() and e.mensagens.any(func(m: Dictionary) -> bool: return str(m.texto).contains("frete grátis")), 8)
	await conferir("fica anotado quem cobriu", rev.feitos.any(func(f: Dictionary) -> bool: return str(f.texto).begins_with("Plano B: quem está cobrindo é")))
	await foto("r3-coberto")
	await e.abrir(null)
	# O limite renova: tudo volta sem ninguém clicar.
	gravar("resolvido", "")
	await clicar("Tentar agora")
	await esperar("com o limite de volta, o aviso some e a fila anda", func() -> bool: return prog.execucoes.is_empty() and e.pausa.is_empty() and achar("O limite do Claude acabou.", "Label", true) == null, 8)
	DirAccess.remove_absolute(_pasta + "/volta")


func desfazer() -> void:
	var prog := agente("Programador")
	DirAccess.make_dir_recursive_absolute(_pasta + "/projeto")
	gravar("projeto/velho.txt", "um\ndois\ntres\n")
	await e.editar_sala({"pasta": _pasta + "/projeto"})
	await clicar("Arquivos que os agentes mudaram, com desfazer")
	await esperar("lista começa vazia", func() -> bool: return achar("Nenhum arquivo mudado por aqui.", "Label", true) != null, 3)
	await clicar("Fechar")
	e.falar(prog, "ALTERA")
	await esperar("pede permissão para mudar", func() -> bool: return achar("Sempre editar nestas pastas") != null, 5)
	await clicar("Sempre editar nestas pastas")
	await clicar("Arquivos que os agentes mudaram, com desfazer")
	await esperar("os dois arquivos aparecem com a tela aberta", func() -> bool: return achar("velho.txt", "Label") != null and achar("Desfazer todos") != null, 6)
	await conferir("conta as linhas", achar("Editado, 1 linha a mais e 1 a menos", "Label") != null)
	await clicar("Ver o que mudou em velho.txt")
	await esperar("mostra as diferenças", func() -> bool: return p.tela.find_children("*", "RichTextLabel", true, false).any(func(t: RichTextLabel) -> bool: return t.is_visible_in_tree() and t.get_parsed_text().contains("- dois\n+ DOIS")), 3)
	await foto("r4-mudancas")
	await clicar("Voltar ao que era antes")
	await esperar("o arquivo voltou", func() -> bool: return ler("projeto/velho.txt").contains("dois") and achar("Refazer") != null, 3)
	await clicar("Refazer")
	await esperar("e a mudança foi refeita", func() -> bool: return ler("projeto/velho.txt").contains("DOIS") and achar("Refazer") == null, 3)
	# Alguém mexeu depois: pergunta antes de apagar.
	gravar("projeto/velho.txt", "um\nmeu\ntres\n")
	await clicar("Voltar ao que era antes")
	await esperar("avisa que mudou depois", func() -> bool: return achar("O arquivo mudou depois", "Label") != null, 3)
	await foto("r5-mudou-depois")
	await clicar("Cancelar")
	await passar(200)
	await conferir("cancelar não toca no arquivo", ler("projeto/velho.txt").contains("meu"))
	await clicar("Desfazer todos")
	await esperar("pergunta também para todos", func() -> bool: return achar("Continuar mesmo assim") != null, 3)
	await clicar("Continuar mesmo assim")
	await esperar("os dois voltaram, e o arquivo novo saiu", func() -> bool: return ler("projeto/velho.txt").contains("dois") and not FileAccess.file_exists(_pasta + "/projeto/criado.txt"), 3)
	await clicar("Fechar")


func conversas() -> void:
	var antiga := _pasta + "/antiga"
	DirAccess.make_dir_recursive_absolute(antiga)
	DirAccess.make_dir_recursive_absolute(_pasta + "/claude/projects/-antiga")
	var linhas := []
	for x: Array in [["user", "u1", "Qual o segredo da caneca?"], ["assistant", "u2", "O segredo é abacaxi"]]:
		linhas.append(JSON.stringify({"type": x[0], "uuid": x[1], "cwd": antiga, "timestamp": "2026-12-01T10:00:00.000Z",
			"message": {"role": x[0], "content": [{"type": "text", "text": x[2]}]}}))
	gravar("claude/projects/-antiga/abc.jsonl", "\n".join(linhas))
	var t := agente("Testador")
	await e.abrir(t)
	await passar(200)
	await clicar("Continuar aqui uma conversa que você teve no Claude Code")
	await esperar("lista as conversas do Claude Code", func() -> bool: return achar("Qual o segredo da caneca?", "Label") != null, 3)
	await foto("r6-conversas")
	await escrever("Procure pelo assunto ou pela pasta", "xyz")
	await esperar("busca sem resultado avisa", func() -> bool: return achar("Nenhuma conversa com essas palavras.", "Label") != null, 3)
	await escrever("Procure pelo assunto ou pela pasta", "caneca")
	await esperar("busca acha", func() -> bool: return achar("Qual o segredo da caneca?", "Label") != null, 3)
	await clicar("Continuar: Qual o segredo da caneca?")
	await passar(150)
	await conferir("avisa que a sala é aberta", achar("Esta sala é aberta", "Label", true) != null)
	await clicar("Tudo, com arquivos lidos")
	await conferir("avisa que gasta mais", achar("gasta bem mais do limite", "Label", true) != null)
	await foto("r7-trazer")
	await clicar("Só o texto")
	await clicar("Trazer")
	await esperar("a conversa antiga abre no painel", func() -> bool: return dialogos() == 0 and e.aberto == t and e.mensagens.size() == 2 and achar("O segredo é abacaxi", "RichTextLabel") != null, 4)
	await e.falar(t, "Repita")
	await esperar("e o agente continua dela", func() -> bool: return t.execucoes.is_empty() and e.mensagens.size() == 4 and ler("entradas.log").contains("Você: O segredo é abacaxi"), 6)
	await foto("r8-continuou")
	await e.abrir(null)
