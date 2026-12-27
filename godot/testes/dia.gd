extends "res://testes/equipe.gd"
## Voz, avisos do sistema, resumo do dia, rotinas e o quadro vivo.


func ler(nome: String) -> String:
	return FileAccess.get_file_as_string(_pasta + "/" + nome) if FileAccess.file_exists(_pasta + "/" + nome) else ""


## Segura o microfone, espera e solta.
func ditar(b: Button, ms: int) -> void:
	var onde := b.get_global_rect().get_center()
	mexer(onde, onde)
	mouse(onde, true)
	await passar(ms)
	mouse(onde, false)
	await get_tree().process_frame


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4)
	await passar(400)
	var prog := agente("Programador")
	var rev := agente("Revisor")
	await foto("d1-quadro-vazio")

	# Voz: sem preparo, explica; com preparo, o texto cai no campo e não é enviado.
	var mic: Button = p.falar.escrita._microfone
	await ditar(mic, 200)
	await esperar("explica o que falta para a voz", func() -> bool: return achar("Falar em vez de digitar", "Label") != null, 3)
	await conferir("diz o que instalar", achar("voz.sh", "RichTextLabel", true) != null)
	await foto("d2-voz-falta")
	await clicar("Fechar")
	DirAccess.make_dir_recursive_absolute(_pasta + "/dados/voz")
	FileAccess.open(_pasta + "/dados/voz/ggml-x.bin", FileAccess.WRITE).store_string("x")
	await escrever("O que a equipe deve fazer?", "Recado:")
	var onde := mic.get_global_rect().get_center()
	mexer(onde, onde)
	mouse(onde, true)
	await esperar("ouvindo", func() -> bool: return p.falar.escrita._ouvindo and p.falar.escrita._gravacao > 0, 3)
	await passar(300)
	await foto("d3-ouvindo")
	mouse(onde, false)
	await esperar("a fala vira texto depois do que já estava escrito", func() -> bool: return p.falar.escrita.campo.text == "Recado: Bom dia, equipe.", 5)
	await conferir("nada foi enviado sozinho", e.missao.is_empty())
	p.falar.escrita.campo.text = ""
	FileAccess.open(_pasta + "/silencio", FileAccess.WRITE).close()
	await ditar(mic, 500)
	await esperar("silêncio não vira texto", func() -> bool: return e.aviso.contains("Não ouvi nada") and p.falar.escrita.campo.text.is_empty(), 5)
	DirAccess.remove_absolute(_pasta + "/silencio")
	e.aviso = ""
	# O que foi dito para um agente não vai para outro.
	await e.abrir(prog)
	await passar(200)
	mic = p.painel._escrita._microfone
	await ditar(mic, 500)
	e.abrir(rev)
	await passar(900)
	await conferir("fala de um não cai na conversa do outro", p.painel._escrita.campo.text.is_empty() and p.painel._escrita._gravacao == 0)
	await e.abrir(null)
	await passar(200)

	# Quadro vivo: o papel nasce, passa pela conferência e chega às prontas.
	liberar(false)
	await escrever("O que a equipe deve fazer?", "TRAVA DEVOLVA")
	tecla(KEY_ENTER)
	await esperar("papel na coluna Conferindo", func() -> bool: return p.sala.mural.contar() == [1, 0, 1, 0], 10)
	await passar(900)
	await foto("d4-quadro-vivo")
	# De perto.
	p.set_process(false)
	p.etiquetas.visible = false
	var z: float = -p.sala.fundo / 2
	p.sala.camera.h_offset = 0
	p.sala.camera.look_at_from_position(Vector3(-2.4, 2.6, z + 7.2), Vector3(-2.4, 1.7, z))
	await passar(300)
	await foto("d5-quadro-perto")
	p.set_process(true)
	# Trocar as cores refaz a sala; os papéis voltam sem animação.
	await e.editar_sala({"aparencia": {"parede": 1}})
	await passar(200)
	await conferir("quadro continua depois de refazer a sala", p.sala.mural.contar() == [1, 0, 1, 0])

	# Aviso do sistema: a missão termina com a janela atrás, e o clique mostra o quadro.
	e.na_frente = false
	await passar(200)
	liberar(true)
	await esperar("missão pronta", func() -> bool: return e.missao.get("estado") == "concluida")
	await esperar("aviso do sistema", func() -> bool: return ler("avisos.log").contains("Missão pronta"), 5)
	await conferir("todos os papéis em Prontas", p.sala.mural._papeis.size() == 3 and e.missao.tarefas.all(func(t: Dictionary) -> bool: return Mural.coluna(t) == 3))
	FileAccess.open(_pasta + "/clique", FileAccess.WRITE).close()
	await esperar("clicar no aviso abre o quadro", func() -> bool: return achar("Quadro de tarefas", "Label") != null, 5)
	e.na_frente = true
	tecla(KEY_ESCAPE)
	await passar(200)
	var antes := ler("avisos.log")
	await e.falar(prog, "oi")
	await esperar("respondeu", func() -> bool: return prog.execucoes.is_empty())
	await passar(300)
	await conferir("com a janela na frente, não avisa", ler("avisos.log") == antes)

	# Resumo.
	liberar(false)
	await e.pedir_equipe("DEVAGAR")
	await esperar("trabalhando", func() -> bool: return e.missao.get("tarefas", []).size() == 2)
	await e.parar_tudo()
	await esperar("parou", func() -> bool: return e.missao.estado == "parada" and e.agentes.all(func(a: Agente) -> bool: return a.execucoes.is_empty()))
	await clicar("Resumo")
	await esperar("resumo de hoje", func() -> bool: return achar("Entregou: Escrever", "Label", true) != null)
	await conferir("mostra quem devolveu", achar("Conferiu e devolveu: Escrever", "Label", true) != null)
	await conferir("mostra o pendente", achar("Missão parada: DEVAGAR", "Label") != null)
	await conferir("mostra o uso", achar("mensagens do seu plano", "Label", true) != null)
	await foto("d6-resumo")
	await clicar("Dia anterior")
	await esperar("ontem está vazio", func() -> bool: return achar("Ninguém trabalhou nesse dia.", "Label") != null, 5)
	await clicar("Dia seguinte")
	await esperar("volta para hoje", func() -> bool: return achar("Missão parada: DEVAGAR", "Label") != null, 5)
	liberar(true)
	await clicar("Continuar")
	await esperar("missão retomada e pronta", func() -> bool: return e.missao.get("estado") == "concluida")

	# Rotinas.
	await clicar("Rotinas")
	await clicar("Nova rotina")
	await passar(100)
	await clicar("Criar")
	await esperar("sem pedido não cria", func() -> bool: return achar("Escreva o que a equipe deve fazer.", "Label") != null, 3)
	await escrever("O que fazer? Ex.: Pesquise os preços dos concorrentes e deixe um relatório na estante.", "Bom dia da rotina")
	await clicar("Revisor")
	await clicar("qua")
	await foto("d7-nova-rotina")
	await clicar("Criar")
	await esperar("rotina criada", func() -> bool: return achar("Seg, qua às 09:00, para: Revisor", "Label") != null, 5)
	await conferir("mostra a próxima vez", achar("Próxima vez:", "Label", true) != null)
	await clicar("Desligar esta rotina")
	await esperar("desligada", func() -> bool: return e.rotinas[0].ativa == false and achar("Próxima vez:", "Label", true) == null, 3)
	await clicar("Ligar esta rotina")
	await esperar("ligada", func() -> bool: return e.rotinas[0].ativa == true, 3)
	await passar(200)
	# Para quem ainda não tem conversa: ela nasce e a janela acompanha.
	await conferir("o Revisor ainda não tem conversa", e._sessao_de(rev, false).is_empty())
	liberar(false)
	await clicar("Fazer agora")
	await esperar("o Revisor trabalha na rotina", func() -> bool: return not rev.execucoes.is_empty(), 5)
	liberar(true)
	await esperar("e termina", func() -> bool: return rev.execucoes.is_empty())
	await e.abrir(rev)
	await passar(300)
	await foto("d8b-conversa-da-rotina")
	var sessao: int = e.sessao_aberta().get("id", 0)
	await conferir("a conversa mostra o pedido e a resposta", sessao > 0 and e.mensagens.size() == 2)
	await e.falar(rev, "e depois?")
	await esperar("segue na mesma conversa", func() -> bool: return rev.execucoes.is_empty() and e.mensagens.size() == 4 and e.sessao_aberta().get("id") == sessao, 8)
	await e.abrir(null)
	await clicar("Rotinas")
	await passar(200)
	await clicar("Editar a rotina")
	await passar(100)
	await clicar("Equipe")
	await clicar("Salvar")
	await esperar("mudou para a equipe", func() -> bool: return achar("Seg, qua às 09:00, para: Equipe", "Label") != null, 5)
	await foto("d8-rotinas")
	await clicar("Fazer agora")
	await esperar("rotina virou missão", func() -> bool: return e.missao.get("pedido") == "Bom dia da rotina", 5)
	await esperar("e terminou", func() -> bool: return e.missao.get("estado") == "concluida")
	await clicar("Rotinas")
	await passar(200)
	await clicar("Apagar a rotina")
	await passar(100)
	await clicar("Apagar")
	await esperar("rotina apagada", func() -> bool: return e.rotinas.is_empty(), 3)
	await clicar("Fechar")

	# Rotina de quem saiu da sala não vira pedido para a equipe.
	var teste := agente("Testador")
	await e.salvar_rotina({}, {"pedido": "Teste", "tipo": "agente", "agente_id": teste.id, "hora": "10:00", "dias": 4})
	await e.tirar_agente(teste)
	await clicar("Rotinas")
	await esperar("rotina sem dono avisa", func() -> bool: return achar("O agente saiu da sala.", "Label") != null, 5)
	await clicar("Editar a rotina")
	await passar(100)
	await clicar("Salvar")
	await esperar("pede para escolher de novo", func() -> bool: return achar("Escolha para quem é a rotina.", "Label") != null, 3)
	await clicar("Cancelar")
	await conferir("continua sem dono", e.rotinas[0].tipo == "agente" and not e.rotinas[0].ativa)
	await clicar("Fechar")

	# Microfone na mão quando a missão começa: segue gravando, e a fala serve para anotar na fila.
	liberar(false)
	mic = p.falar.escrita._microfone
	onde = mic.get_global_rect().get_center()
	mexer(onde, onde)
	mouse(onde, true)
	await esperar("ouvindo de novo", func() -> bool: return p.falar.escrita._gravacao > 0, 3)
	await passar(600)
	await e.pedir_equipe("DEVAGAR")
	await esperar("a barra passa a anotar na fila", func() -> bool: return achar("Anotar") != null and p.falar.escrita._ouvindo, 4)
	mouse(onde, false)
	await esperar("e a fala chega ao campo", func() -> bool: return p.falar.escrita.campo.text == "Bom dia, equipe.", 5)
	p.falar.escrita.campo.text = ""

	# Aviso de outra sala: o clique troca de sala e mostra o quadro dela.
	var daqui: int = e.projeto.id
	await e.montar_equipe("desenvolvimento", "Outra sala")
	await esperar("outra sala aberta", func() -> bool: return e.projeto.nome == "Outra sala")
	e.na_frente = false
	await passar(200)
	liberar(true)
	FileAccess.open(_pasta + "/clique", FileAccess.WRITE).close()
	await esperar("o clique volta para a sala do aviso", func() -> bool: return e.projeto.id == daqui and achar("Quadro de tarefas", "Label") != null, 12)
	await conferir("com as tarefas dela", e.missao.get("pedido") == "DEVAGAR" and e.missao.tarefas.size() == 1)
	e.na_frente = true
	tecla(KEY_ESCAPE)
	await passar(200)

	# Avisos desligados em Configurações.
	await clicar("Configurações: sons, avisos, gasto, câmera e cópia de segurança")
	await passar(100)
	await clicar("Avisos e voz")
	await passar(100)
	await clicar("Avisos do sistema")
	await esperar("avisos desligados", func() -> bool: return e.ajustes.avisos == false, 3)
	await foto("d9-ajustes")
	await clicar("Concluir")
	await passar(200)
	await conferir("nenhum diálogo sobrou", dialogos() == 0)
