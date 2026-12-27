extends "res://testes/janela.gd"
## Casos de borda: textos enormes, janela estreita, arquivos, queda durante a carga.

func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4)
	await passar(400)
	var a := agente("Programador")

	# Arquivos de verdade.
	var pasta := OS.get_environment("EQUIPE_CLAUDIO_RUNTIME_DIR")
	FileAccess.open(pasta + "/preços.md", FileAccess.WRITE).store_string("# Tabela\nCaneca: 39 reais\n")
	await clicar("Personalizar")
	var d: Personalizar = p.tela.get_child(-1)
	await d.guardar(PackedStringArray([pasta + "/preços.md"]))
	await esperar("arquivo lido", func() -> bool: return e.materiais.size() == 1 and e.materiais[0].estado == "pronto")
	await d.guardar(PackedStringArray([pasta + "/nao-existe.md"]))
	await passar(200)
	await conferir("arquivo errado avisa", d.erro.visible or e.materiais.any(func(m: Dictionary) -> bool: return m.estado == "erro"))
	await clicar("Arquivos")
	await passar(900)
	var f: Array[Node] = d.find_children("*", "FileDialog", true, false)
	await conferir("janela de arquivos continua viva", f.size() == 1 and not f[0].is_queued_for_deletion())
	if f.size() == 1:
		f[0].canceled.emit()

	# Cor lisa no lugar do jardim.
	await clicar("Aparência")
	await conferir("cor do fundo escondida com jardim", achar("Fundo, cor 2") == null)
	await clicar("Cor lisa")
	await esperar("cor lisa guardada", func() -> bool: return e.projeto.aparencia.get("jardim") == false)
	await amostra("Fundo", 1)
	await esperar("fundo guardado", func() -> bool: return e.projeto.aparencia.get("fundo") == 1)
	await clicar("Concluir")
	await passar(200)
	await foto("l1-lisa")
	await e.editar_sala({"aparencia": {"jardim": true}})

	# Conversa comprida abre no fim, e subir para ler não é interrompido.
	await e.falar(a, "Oi")
	await esperar("resposta", func() -> bool: return a.execucoes.is_empty() and not a.feitos.is_empty())
	await e.abrir(a)
	for i in 80:
		e.mensagens.append({"id": 9000 + i, "autor": "agente" if i % 2 else "usuario", "texto": "Mensagem %d. " % i + "Um texto comprido para ocupar várias linhas. ".repeat(6)})
	e.avisar()
	await passar(700)
	var b := p.painel._rola.get_v_scroll_bar()
	await conferir("conversa abre no fim", b.max_value > 4000 and b.max_value - b.page - b.value < 5)
	p.painel._rola.scroll_vertical = 500
	await passar(100)
	e.mensagens.append({"id": 9999, "autor": "agente", "texto": "Mais uma"})
	e.avisar()
	await passar(400)
	await conferir("quem subiu para ler fica onde está", absf(b.value - 500) < 160)

	# Comando enorme: dá para ver até a última linha.
	var linhas := []
	for i in 60:
		linhas.append("echo linha %d com [color=white]marcação[/color]" % i)
	linhas.append("rm -rf ./ultima-linha")
	e.aprovacoes = [{"id": 77, "agente": "Programador", "ferramenta": "Bash", "detalhe": {"command": "\n".join(linhas)}, "pode_lembrar": true, "execucao_id": 0, "estado": "pendente"}]
	e.avisar()
	await passar(300)
	var t: RichTextLabel = p.comandas.find_children("*", "RichTextLabel", true, false)[0]
	var r: ScrollContainer = t.get_parent()
	r.scroll_vertical = 99999
	await passar(200)
	await conferir("última linha do comando alcançável", t.get_parsed_text().ends_with("ultima-linha") and t.get_parsed_text().contains("[color=white]")
		and absf(t.get_global_rect().end.y - r.get_global_rect().end.y) < 3 and t.get_content_height() <= t.size.y + 1)
	await conferir("opção de sempre permitir", achar("Sempre este comando") != null)

	# Cartões do topo na mesma ordem, venha quem vier primeiro.
	e.missao = {"estado": "ativa", "pedido": "x", "tarefas": []}
	a.execucoes[1] = {"id": 1, "estado": "rodando"}
	e.avisar()
	await passar(200)
	await conferir("quadro antes de parar", achar("Quadro:", "Button", true).global_position.x < achar("Parar tudo").global_position.x)

	# Janela estreita e larga, com o painel aberto.
	var w := get_window()
	for tam: Vector2i in [Vector2i(980, 620), Vector2i(1920, 1080)]:
		w.size = tam
		await passar(900)
		await conferir("barra não fica sob o painel em %s" % w.size, p.falar.get_global_rect().end.x <= p.painel.global_position.x)
		await conferir("barra inteira dentro da janela em %s" % w.size, p.falar.get_global_rect().end.y <= p.tela.size.y)
		await foto("l2-%d" % tam.x)
		if tam.x < 1000:
			await clicar("Mais  ▾")
			await passar(200)
			await conferir("menu com os outros botões", p.topo._mais.visible and p.topo._mais.item_count == 6)
			await foto("l2-mais")
			p.topo._mais.id_pressed.emit(0)
			p.topo._mais.hide()
			await passar(200)
			await conferir("o menu abre a tela", achar("Mudanças nos arquivos", "Label") != null)
			await clicar("Fechar")
			await passar(200)
		p.falar.escrita.campo.text = "Uma linha.\nOutra.\nMais uma.\nE outra.\nE a última."
		p.falar.escrita._altura()
		await passar(200)
		await conferir("texto comprido não empurra a barra em %s" % w.size, p.falar.get_global_rect().end.y <= p.tela.size.y)
		p.falar.escrita.campo.text = ""
		p.falar.escrita._altura()
	e.aprovacoes = []
	e.missao = {}
	a.execucoes.clear()
	e.avisar()
	await clicar("Trocar o modelo")
	await esperar("menu de modelos", func() -> bool: return p.painel._menu.visible)
	await passar(200)
	await foto("l3-menu")
	p.painel._menu.hide()
	await e.abrir(null)

	# Fogo e noite de perto.
	p.set_process(false)
	p.sala._fogo.visible = true
	for q in p.sala.pessoas:
		q.visible = false
	(p.sala._janelas[0].material_override as ShaderMaterial).set_shader_parameter("dia", -1.0)
	p.sala.camera.h_offset = 0
	p.sala.camera.look_at_from_position(Vector3(4.2, 4.2, 2.5), Vector3(3.6, 1.4, -p.sala.fundo / 2))
	p.etiquetas.visible = false
	await passar(400)
	await foto("l4-fogo")
	p.set_process(true)
	for q in p.sala.pessoas:
		q.visible = true

	# Provador em tela cheia: ritmo. Vale o limite de quando a janela tem o foco.
	p.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	p.provar(a)
	await passar(1500)
	var q: Array[float] = []
	for i in 150:
		var antes := Time.get_ticks_usec()
		await get_tree().process_frame
		q.append((Time.get_ticks_usec() - antes) / 1000.0)
	q.sort()
	print("  provador 1920x1080: mediana %.1f ms, p99 %.1f ms" % [q[75], q[148]])
	await conferir("provador perto de 50 quadros", q[75] < 21)
	tecla(KEY_ESCAPE)
	await esperar("Esc cancela o provador", func() -> bool: return p.provador == null, 3)

	# A conexão cai bem no meio da carga.
	e.programa._ws.close()
	await esperar("queda", func() -> bool: return e._carregando, 5)
	await esperar("religou", func() -> bool: return e.programa.ouvindo(), 6)
	e.programa._ws = null
	await esperar("percebe a queda durante a carga e tenta de novo", func() -> bool: return not e._carregando and e.programa.ouvindo() and e.aviso.is_empty(), 10)
