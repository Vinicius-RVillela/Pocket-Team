extends "res://testes/janela.gd"
## Memória, revisão entre colegas, reunião e estante, vistas na sala.

var _pasta := OS.get_environment("EQUIPE_CLAUDIO_RUNTIME_DIR")


func liberar(sim: bool) -> void:
	var f := OS.get_environment("LIBERA")
	if sim:
		FileAccess.open(f, FileAccess.WRITE).close()
	elif FileAccess.file_exists(f):
		DirAccess.remove_absolute(f)


func boneco(a: Agente) -> Personagem:
	for x in p.sala.pessoas:
		if x.id == a.id:
			return x
	return null


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4)
	await passar(400)
	var prog := agente("Programador")
	var rev := agente("Revisor")

	# Memória: o usuário anota e corrige; o agente também anota.
	await clicar("Personalizar")
	await clicar("Memória")
	await clicar("Anotar")
	await passar(100)
	await escrever("Ex.: O cliente prefere tom divertido", "Tom divertido")
	await clicar("Anotar")
	await esperar("anotação guardada", func() -> bool: return achar("Tom divertido", "Label") != null)
	await clicar("Corrigir")
	await passar(100)
	await escrever("Escreva como deve ficar", "Tom divertido e curto")
	await clicar("Salvar")
	await esperar("anotação corrigida", func() -> bool: return e.memorias.size() == 1 and e.memorias[0].texto == "Tom divertido e curto")
	FileAccess.open(_pasta + "/roteiro", FileAccess.WRITE).store_string('lembrar {"texto":"O logo novo é azul"}\n')
	e.falar(prog, "ROTEIRO")
	await esperar("anotação do agente aparece na hora", func() -> bool: return achar("O logo novo é azul", "Label") != null)
	await foto("e1-memoria")
	await clicar("Apagar da memória")
	await esperar("anotação apagada", func() -> bool: return e.memorias.size() == 1)
	await clicar("Memória da equipe")
	await esperar("memória desligada", func() -> bool: return e.projeto.memoria == false)
	await clicar("Ajustes")
	await passar(100)
	await foto("e2-ajustes")
	await conferir("revisão começa ligada", e.projeto.revisao == true)
	await clicar("Ajuda gratuita")
	await esperar("ajuda gratuita ligada", func() -> bool: return e.projeto.ajuda_gratuita == true)
	await clicar("Ajuda gratuita")
	await esperar("ajuda gratuita desligada", func() -> bool: return e.projeto.ajuda_gratuita == false)
	await clicar("Concluir")
	await passar(200)

	# Revisão: confere na própria mesa, leva a folha até o colega, e ele corrige.
	await escrever("O que a equipe deve fazer?", "TRAVA DEVOLVA")
	tecla(KEY_ENTER)
	await esperar("colega confere", func() -> bool: return not e.conferindo(rev).is_empty() and rev.rodando())
	await passar(300)
	await conferir("balão diz quem ele confere", e.fazendo(rev) == "Conferindo o trabalho de Programador")
	await clicar("Quadro:", "Button", true)
	await passar(200)
	await conferir("quadro mostra a conferência", achar("Sendo conferida por Revisor", "Label", true) != null)
	tecla(KEY_ESCAPE)
	liberar(true)
	await esperar("leva o parecer", func() -> bool: return rev.visita == prog.id)
	await esperar("chega à mesa do colega", func() -> bool: return boneco(rev).folha and not boneco(rev).andando() and boneco(rev).onde.distance_to(boneco(prog).mesa.onde) < 1.2, 8)
	await passar(400)
	await foto("e3-parecer")
	await esperar("missão pronta", func() -> bool: return e.missao.get("estado") == "concluida")
	await clicar("Quadro:", "Button", true)
	await passar(200)
	await conferir("quadro mostra a aprovação", achar("Pronta, aprovada por Revisor", "Label", true) != null)
	await tocar(p.tela.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "Ver")[0])
	await passar(150)
	await conferir("motivo da devolução no quadro", achar("Revisor devolveu: Falta o preço", "RichTextLabel", true) != null)
	await foto("e4-quadro")
	tecla(KEY_ESCAPE)
	await passar(200)

	# Reunião.
	liberar(false)
	await clicar_em(p.sala.camera.unproject_position(Vector3(-2.4, 0.8, p.sala.fundo / 2 - 2.15)))
	await esperar("clicar na mesa redonda abre a reunião", func() -> bool: return achar("Começar") != null, 3)
	await conferir("sem assunto não começa", (achar("Começar") as Button).disabled)
	for n in ["Programador", "Testador", "Coordenador"]:
		await clicar(n)
	await conferir("no máximo três", (achar("Revisor") as Button).disabled)
	await escrever("Ex.: Vale a pena vender kits com três canecas?", "PRENDE Vendemos kits?")
	await conferir("mostra o gasto", achar("Gasta 7 mensagens", "Label", true) != null)
	await foto("e5-marcar")
	await clicar("Começar")
	await esperar("reunião começa", func() -> bool: return e.em_reuniao() and achar("Parar reunião") != null)
	await clicar("Fechar")
	var tres := [prog, agente("Testador"), agente("Coordenador")]
	await esperar("os três sentam à mesa", func() -> bool: return tres.all(func(a: Agente) -> bool:
		var b := boneco(a)
		return b.posto in p.sala.cadeiras and not b.andando() and b.onde.distance_to(b.posto.onde) < 0.01), 12)
	await conferir("quem espera a vez ouve", p._texto(tres[1], boneco(tres[1])) == "Ouvindo" and e.fazendo(prog) == "Falando na reunião")
	await conferir("quem fala não repete recado velho", p._texto(prog, boneco(prog)) == "Falando na reunião")
	await conferir("a barra avisa", p.falar.escrita.campo.placeholder_text.contains("Em reunião"))
	await passar(500)
	await foto("e6-mesa")
	liberar(true)
	await clicar("Reunião em andamento")
	await esperar("decisão com prós e contras", func() -> bool: return e.reuniao.estado == "concluida" and achar("Decisão: vamos de azul", "RichTextLabel", true) != null)
	await conferir("seis falas antes da decisão", e.reuniao.tarefas.size() == 7)
	await passar(200)
	await foto("e7-decisao")
	await clicar("Nova reunião")
	await passar(100)
	await conferir("dá para marcar outra", achar("Começar") != null)
	await clicar("Cancelar")
	await passar(200)

	# Estante.
	e.falar(prog, "PERMISSAO GRAVA")
	await esperar("pedido de escrita", func() -> bool: return not e.aprovacoes.is_empty() and achar("Permitir") != null)
	await passar(150)
	await clicar("Permitir")
	await esperar("arquivo escrito", func() -> bool: return e.aprovacoes.is_empty() and prog.execucoes.is_empty())
	await passar(200)
	await clicar_em(p.sala.camera.unproject_position(Vector3(-8.0, 1.0, 0.3)))
	await esperar("clicar na estante mostra o arquivo", func() -> bool: return achar("novo.txt", "Label") != null, 5)
	await conferir("respostas na estante", achar("PRENDE Vendemos kits?", "Label") != null and achar("TRAVA DEVOLVA", "Label") != null)
	await foto("e8-estante")
	await clicar("Abrir novo.txt")
	await esperar("abre com um clique", func() -> bool: return FileAccess.file_exists(_pasta + "/abertos.log") and FileAccess.get_file_as_string(_pasta + "/abertos.log").contains("novo.txt"), 5)
	await clicar("Tirar da estante. O arquivo não é apagado.")
	await esperar("sai da estante, e o arquivo fica", func() -> bool: return e.estante.arquivos.is_empty() and FileAccess.file_exists(_pasta + "/projeto/novo.txt"))
	await clicar("Fechar")
	await passar(200)
	await conferir("nenhum diálogo sobrou", dialogos() == 0)
