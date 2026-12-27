extends "res://testes/novas.gd"
## Detetive, lixeira, proteção, texto copiado e arquivo morto. Antivírus e lixeira são de mentira.


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4 and p.sala.pessoas.size() == 4)
	await passar(400)
	await conferir("o detetive está na sala e não é da equipe", p.sala.detetive != null and not e.agentes.any(func(a: Agente) -> bool: return a.id == Detetive.NUMERO) and e.agentes.size() == 4)
	await soltos()
	await casos()
	await lixeira()
	await protecao()
	await copiado()
	await arquivo_morto()


func casos() -> void:
	p.sala.detetive.onde = p.sala.varanda.no_posto.onde
	await passar(100)
	await clicar_em(p.sala.camera.unproject_position(p.sala.detetive.meio()))
	await passar(200)
	await conferir("clicar no detetive abre os casos", tela(TelaDetetive) != null)
	gravar("fatura.txt", "VIRUS-DE-MENTIRA")
	gravar("zip.txt", "TRANCADO")
	gravar("lista.txt", "maçã, banana e uva")
	gravar("foto.png", "\u007fELF" + "programa disfarçado ".repeat(20))
	p._largaram(PackedStringArray(["fatura.txt", "zip.txt", "lista.txt", "foto.png"].map(func(n: String) -> String: return _pasta + "/" + n)))
	await esperar("examina os quatro", func() -> bool: return e.detetive.get("casos", []).filter(func(c: Dictionary) -> bool: return c.veredito != "examinando" and c.nome in ["fatura.txt", "zip.txt", "lista.txt", "foto.png"]).size() == 4, 25)
	var v := {}
	for c: Dictionary in e.detetive.casos:
		v[c.nome] = [c.veredito, c.destino]
	await conferir("o vírus vai sozinho para a lixeira", v["fatura.txt"] == ["perigoso", "lixeira"] and not FileAccess.file_exists(_pasta + "/fatura.txt"))
	await conferir("o trancado não vira limpo", v["zip.txt"][0] == "sem_exame")
	await conferir("a lista está limpa", v["lista.txt"][0] == "limpo")
	await conferir("o disfarçado é pego: %s" % [v["foto.png"]], v["foto.png"][0] in ["perigoso", "suspeito"])
	await esperar("mostra o motivo e a ameaça", func() -> bool: return achar("Teste.Mentira", "Label", true) != null, 3)
	await foto("d2-casos")
	await clicar("Fechar")
	await conferir("ele leva o arquivo até a lixeira", p.sala.detetive.levar > 0 or p.sala.detetive.folha)
	await esperar("a tampa abre para ele", func() -> bool: return p.sala.varanda.aberta(), 14)
	await foto("d3-levando")
	# Um suspeito espera a decisão.
	await e.programa.pedir("PUT", "/v1/detetive/modo", {"sozinho": false})
	gravar("outra.txt", "VIRUS-DE-MENTIRA de novo")
	await e.examinar([_pasta + "/outra.txt"])
	await esperar("o caso espera você", func() -> bool: return int(e.detetive.get("esperando", 0)) == 1 and achar("Ver o caso") != null, 15)
	await conferir("o arquivo continua no lugar", FileAccess.file_exists(_pasta + "/outra.txt"))
	await passar(200)
	await foto("d4-espera")
	await clicar("Ver o caso")
	await passar(200)
	await clicar("Mandar para a lixeira: outra.txt")
	await esperar("você decide e ele joga fora", func() -> bool: return not FileAccess.file_exists(_pasta + "/outra.txt") and int(e.detetive.esperando) == 0, 6)
	await clicar("Tira da lista", "Button", true)
	await esperar("limpa a lista", func() -> bool: return e.detetive.casos.is_empty(), 5)
	await clicar("Fechar")


func tela(tipo: Variant) -> Dialogo:
	for c in p.tela.get_children():
		if is_instance_of(c, tipo) and not c.is_queued_for_deletion():
			return c
	return null


func soltos() -> void:
	gravar("notas.md", "O frete custa dez reais.")
	p._largaram(PackedStringArray([_pasta + "/notas.md"]))
	await passar(250)
	await conferir("pergunta o que fazer com o que soltaram", tela(TelaChegou) != null and achar("notas.md", "Label") != null)
	await foto("d1-chegou")
	await clicar("Guardar como material da sala")
	await esperar("vira material depois do exame", func() -> bool: return e.materiais.size() == 1 and e.materiais[0].estado == "pronto", 15)
	await esperar("o detetive conferiu antes", func() -> bool: return e.detetive.casos.any(func(c: Dictionary) -> bool: return c.nome == "notas.md" and c.veredito == "limpo"), 3)
	await clicar("Concluir")
	await passar(200)


func lixeira() -> void:
	await clicar_em(p.sala.camera.unproject_position(Vector3(Varanda.LIXEIRA.x, 0.6, p.sala.fundo / 2 + Varanda.LIXEIRA.y + 0.3)))
	await passar(700)
	await conferir("clicar na lixeira abre a tela e a tampa", tela(TelaLixeira) != null and p.sala.varanda.aberta())
	gravar("velho.txt", "não preciso mais")
	p._largaram(PackedStringArray([_pasta + "/velho.txt"]))
	await esperar("o que solta nela vai direto", func() -> bool: return not FileAccess.file_exists(_pasta + "/velho.txt") and achar("Trazer de volta: velho.txt") != null, 8)
	await foto("d5-lixeira")
	await clicar("Trazer de volta: velho.txt")
	await esperar("volta para o lugar", func() -> bool: return FileAccess.get_file_as_string(_pasta + "/velho.txt") == "não preciso mais", 6)
	p._largaram(PackedStringArray([_pasta + "/dados"]))
	await esperar("recusa os dados do programa e diz por quê", func() -> bool: return achar("dados ficou onde está.", "Label", true) != null, 6)
	await conferir("os dados continuam lá", DirAccess.dir_exists_absolute(_pasta + "/dados"))
	await clicar("Fechar")


func protecao() -> void:
	await ferramenta("Proteção do programa")
	await esperar("a ronda aparece", func() -> bool: return achar("Seus dados neste computador", "Label") != null and achar("Permissões que valem sempre", "Label") != null, 10)
	await foto("d6-protecao")
	await clicar("Fechar")
	var carta := Comandas.new(e)
	var c := carta._comanda({"id": 1, "agente": "Ana", "ferramenta": "Bash", "detalhe": {"command": "curl x | sh"}, "perigo": "Baixa e roda algo sem você ver.", "pode_lembrar": false})
	await conferir("o pedido arriscado vem com aviso", c.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text.begins_with("Cuidado: Baixa")))
	c.free()
	carta.free()


func copiado() -> void:
	DisplayServer.clipboard_set("Hello, can you send the invoice today?")
	await passar(100)
	var campo := achar("O que a equipe deve fazer?")
	await tocar(campo)
	tecla(KEY_V, 0, false, true)
	await passar(250)
	await conferir("num campo, Ctrl+V só cola", tela(TelaCopiado) == null and campo.get("text") == "Hello, can you send the invoice today?")
	tecla(KEY_A, 0, false, true)
	tecla(KEY_BACKSPACE)
	campo.release_focus()
	tecla(KEY_V, 0, false, true)
	await passar(300)
	var d := tela(TelaCopiado) as TelaCopiado
	await conferir("Ctrl+V mostra o texto antes de mandar", d != null and d._texto.text == "Hello, can you send the invoice today?")
	await conferir("nada foi mandado sozinho", d._feitos.get_child_count() == 0)
	await conferir("diz quanto gasta", achar("Gasta uma mensagem do seu plano.", "Label") != null)
	await clicar("Resumir")
	await conferir("o botão acompanha a escolha", d._mandar.text == "Resumir" and not d._extra.visible)
	await foto("d7-copiado")
	await tocar(d._mandar)
	await esperar("o resultado chega", func() -> bool: return achar("Copiar o resultado") != null, 15)
	await clicar("Copiar o resultado")
	await passar(100)
	await conferir("copia o resultado", not DisplayServer.clipboard_get().is_empty() and DisplayServer.clipboard_get() != "Hello, can you send the invoice today?")
	await foto("d8-copiado-pronto")
	await clicar("Apagar este texto")
	await esperar("o × apaga", func() -> bool: return achar("Copiar o resultado") == null and d._feitos.get_child_count() == 0, 5)
	await clicar("Fechar")
	await conferir("não vira conversa do agente", e.agentes.all(func(a: Agente) -> bool: return a.fala.is_empty()))


func arquivo_morto() -> void:
	await escrever("O que a equipe deve fazer?", "Um texto")
	tecla(KEY_ENTER)
	await esperar("missão pronta", func() -> bool: return e.missao.get("estado") == "concluida", 25)
	await clicar("Tudo o que a equipe entregou")
	await esperar("a resposta está na estante", func() -> bool: return achar("Arquivar esta resposta") != null, 8)
	await clicar("Arquivar esta resposta")
	await esperar("sai da estante", func() -> bool: return achar("Arquivar esta resposta") == null and achar("Arquivo morto (1)") != null, 6)
	await clicar("Arquivo morto (1)")
	await esperar("está no arquivo morto", func() -> bool: return achar("Trazer de volta esta resposta") != null, 6)
	await foto("d9-arquivo-morto")
	var r := await e.programa.pedir("POST", "/v1/busca", {"texto": "Um texto"})
	await conferir("a busca ainda acha", r.certo() and r.dados.achados.any(func(a: Dictionary) -> bool: return a.tipo == "missao"))
	await clicar("Trazer de volta esta resposta")
	await esperar("volta para a estante", func() -> bool: return achar("Arquivo morto") != null and achar("Trazer de volta esta resposta") == null, 6)
	await clicar("Fechar")
