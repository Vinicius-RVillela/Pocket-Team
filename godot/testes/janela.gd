extends Node
## O escritório do começo ao fim, com mouse e teclado. Rodar com ./testar.sh:
## usa o back-end de verdade e um Claude simulado, em pastas temporárias.

var p: Principal
var e: Estado
var _fotos := OS.get_environment("FOTOS")
var _falhou := false
## Cliques dados com outra janela na frente: o sistema pode cancelá-los.
var _sem_foco := 0


func _ready() -> void:
	p = load("res://principal.tscn").instantiate()
	add_child(p)
	e = p.e
	await roteiro()
	print("RESULTADO: ", "FALHOU" if _falhou else "passou")
	if _sem_foco:
		print("AVISO: %d cliques com outra janela na frente. Se falhou, repita sem mexer no computador." % _sem_foco)
	if _falhou:
		await e.fechar()
		get_tree().quit(1)
		return
	# Fecha pelo X da janela; testar.sh confere se o back-end saiu junto.
	p.notification(NOTIFICATION_WM_CLOSE_REQUEST)


# Ajudantes

func passar(ms: int) -> void:
	await get_tree().create_timer(ms / 1000.0).timeout


func foto(nome: String) -> void:
	if _fotos:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_fotos, nome])


func conferir(oque: String, ok: bool) -> void:
	print(("  ok     " if ok else "  FALHOU ") + oque)
	if not ok:
		_falhou = true
		await foto("falha")


func esperar(oque: String, ok: Callable, segundos := 20.0) -> void:
	var fim := Time.get_ticks_msec() + segundos * 1000
	while not ok.call():
		if Time.get_ticks_msec() > fim:
			await conferir("%s (demorou demais; aviso: %s)" % [oque, e.aviso], false)
			return
		await get_tree().process_frame
	await conferir(oque, true)


## O último controle visível com este texto: o que está por cima.
func achar(texto: String, tipo := "Control", parte := false) -> Control:
	var r: Control
	for c: Control in p.tela.find_children("*", tipo, true, false):
		if not c.is_visible_in_tree():
			continue
		for campo in ["text", "placeholder_text", "tooltip_text"]:
			var t = c.get(campo)
			if t is String and (t == texto or (parte and t.contains(texto))):
				r = c
	return r


func mouse(onde: Vector2, apertado: bool, botao := MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = onde
	ev.global_position = onde
	ev.button_index = botao
	ev.pressed = apertado
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if apertado else 0 as MouseButtonMask
	get_viewport().push_input(ev)


func mexer(de: Vector2, para: Vector2, apertado := false) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = para
	ev.global_position = para
	ev.relative = para - de
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if apertado else 0 as MouseButtonMask
	get_viewport().push_input(ev)


func clicar_em(onde: Vector2) -> void:
	mexer(onde, onde)
	mouse(onde, true)
	await get_tree().process_frame
	mouse(onde, false)
	await get_tree().process_frame


func clicar(texto: String, tipo := "Button", parte := false) -> void:
	var c := achar(texto, tipo, parte)
	if not c:
		await conferir("achar \"%s\"" % texto, false)
		return
	await tocar(c)


func tocar(c: Control) -> void:
	var n: Node = c.get_parent()
	while n:
		if n is ScrollContainer:
			n.ensure_control_visible(c)
		n = n.get_parent()
	await passar(80)
	# O cartão pode ter sido refeito nesse meio tempo.
	if not is_instance_valid(c):
		return
	if not get_window().has_focus():
		_sem_foco += 1
	await clicar_em(c.get_global_rect().get_center())


## Como uma pessoa: arrasta aos poucos.
## Onde o último arrasto parou.
var _ultimo := Vector2.ZERO
func arrastar(de: Vector2, para: Vector2, soltar := true) -> void:
	mexer(de, de)
	mouse(de, true)
	var antes := de
	for i in range(1, 16):
		var agora := de.lerp(para, i / 15.0)
		mexer(antes, agora, true)
		antes = agora
		await get_tree().process_frame
	_ultimo = para
	await passar(250)
	if soltar:
		mouse(para, false)
		await get_tree().process_frame


func tecla(codigo: Key, letra := 0, shift := false, ctrl := false) -> void:
	for apertada in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = codigo
		ev.unicode = letra if apertada else 0
		ev.pressed = apertada
		ev.shift_pressed = shift
		ev.ctrl_pressed = ctrl
		get_viewport().push_input(ev)


func escrever(dica: String, texto: String) -> void:
	var c := achar(dica)
	if not c:
		await conferir("achar o campo \"%s\"" % dica, false)
		return
	await tocar(c)
	tecla(KEY_A, 0, false, true)
	tecla(KEY_BACKSPACE)
	for i in texto.length():
		tecla(KEY_NONE, texto.unicode_at(i))
	await get_tree().process_frame
	if c.get("text") != texto:
		await conferir("digitar \"%s\" (ficou \"%s\")" % [texto, c.get("text")], false)


func agente(nome: String) -> Agente:
	for a in e.agentes:
		if a.nome == nome:
			return a
	return null


func amostra(nome: String, i: int) -> void:
	await clicar("%s, cor %d" % [nome, i + 1])


## Escolhe numa lista de profissões, achada pela dica dela.
func profissao(dica: String, nome: String) -> void:
	for o: OptionButton in p.tela.find_children("*", "OptionButton", true, false):
		if o.tooltip_text == dica and o.is_visible_in_tree():
			for i in o.item_count:
				if o.get_item_text(i) == nome:
					o.select(i)
					o.item_selected.emit(i)
					await passar(60)
					return
	await conferir("achar %s em %s" % [nome, dica], false)


func dialogos() -> int:
	return p.tela.get_children().filter(func(c: Node) -> bool: return c is Dialogo and not c.is_queued_for_deletion()).size()


# O roteiro

func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await passar(700)
	await foto("1-vazia")
	await clicar("Equipe de desenvolvimento")
	await esperar("equipe de quatro", func() -> bool: return e.agentes.size() == 4)
	await passar(2500)
	await foto("2-equipe")

	# Personalizar: contexto, material, cores, privacidade e pasta inválida.
	await clicar("Personalizar")
	await escrever("Ex.: Vendemos canecas personalizadas para mães. O tom é divertido e simples.", "Vendemos canecas")
	await clicar("Texto")
	await passar(100)
	await escrever("Escreva ou cole aqui", "Frete grátis em Minas")
	await clicar("Adicionar")
	await esperar("material guardado", func() -> bool: return achar("Frete grátis em Minas", "Label") != null)
	await foto("3-contexto")
	await clicar("Aparência")
	await amostra("Paredes", 4)
	await esperar("parede nova", func() -> bool: return e.projeto.aparencia.get("parede") == 4)
	await amostra("Paredes", 0)
	await esperar("parede de volta", func() -> bool: return e.projeto.aparencia.get("parede") == 0)
	await clicar("Marketing")
	await esperar("móveis de marketing", func() -> bool: return e.projeto.aparencia.get("tema") == 1)
	await foto("4-aparencia")
	await clicar("Ajustes")
	await clicar("Sala privada")
	await esperar("sala não privada", func() -> bool: return e.projeto.privado == false)
	await clicar("Sala privada")
	await esperar("sala privada de novo", func() -> bool: return e.projeto.privado == true)
	await escrever("/home/voce/projetos/meu-site", "/nao/existe")
	await clicar("Concluir")
	await esperar("erro da pasta aparece", func() -> bool: return achar("não existe", "Label", true) != null)
	await escrever("/home/voce/projetos/meu-site", "")
	await clicar("Concluir")
	await esperar("personalizar fecha", func() -> bool: return dialogos() == 0)
	await conferir("contexto guardado", e.projeto.objetivo == "Vendemos canecas")

	# Novo boneco, com função pronta; depois ele sai.
	await clicar("Personalizar")
	await clicar("Equipe")
	await clicar("Novo agente")
	await profissao("Escolher a profissão", "Designer")
	await amostra("Roupa", 5)
	await passar(300)
	await clicar("Baixo")
	await foto("5-boneco")
	await clicar("Salvar")
	await esperar("quinto agente", func() -> bool: return e.agentes.size() == 5)
	await conferir("nível guardado e à vista", e.agentes[-1].dados.esforco == "low" and achar("Sonnet, nível baixo", "Label") != null)
	await conferir("roupa escolhida guardada", e.agentes[-1].dados.aparencia.roupa == 5 and e.agentes[-1].nome == "Designer")
	await passar(200)
	await clicar("Editar Designer")
	await clicar("Tirar da sala")
	await clicar("Tirar")
	await esperar("agente saiu", func() -> bool: return e.agentes.size() == 4 and dialogos() == 1)
	await clicar("Concluir")
	await passar(300)

	# Clicar no próprio boneco abre a conversa.
	await clicar_em(p.onde_esta(e.agentes[2].id))
	await esperar("clicar no boneco abre a conversa", func() -> bool: return e.aberto == e.agentes[2])
	await clicar("Fechar")
	await esperar("painel fecha", func() -> bool: return e.aberto == null)
	var prog := agente("Programador")
	await clicar_em(p.etiquetas.caixas[prog.id].get_center() + Vector2(0, p.etiquetas.caixas[prog.id].size.y / 2 - 12))
	await esperar("clicar no nome também", func() -> bool: return e.aberto == prog)
	await passar(400)
	await escrever("Fale com Programador", "Oi, [b]tudo[/b] bem?")
	tecla(KEY_ENTER)
	await esperar("resposta", func() -> bool: return e.mensagens.any(func(m: Dictionary) -> bool: return m.autor == "agente"))
	await passar(300)
	await conferir("marcação aparece como texto", p.painel.find_children("*", "RichTextLabel", true, false).any(func(r: RichTextLabel) -> bool: return r.get_parsed_text() == "Oi, [b]tudo[/b] bem?"))
	await conferir("campo limpo depois de enviar", p.painel._escrita.campo.text == "")
	await foto("6-conversa")

	# Modelo pelo menu: gratuitos travados na sala privada.
	await clicar("Trocar o modelo")
	await esperar("menu de modelos", func() -> bool: return p.painel._menu.visible)
	var menu := p.painel._menu
	var livres := true
	for i in menu.item_count:
		if str(menu.get_item_metadata(i)).begins_with("openrouter:") and not menu.is_item_disabled(i):
			livres = false
	await conferir("gratuitos travados na sala privada", livres)
	tecla(KEY_ESCAPE)
	menu.hide()
	for i in menu.item_count:
		if menu.get_item_metadata(i) == "haiku":
			menu.id_pressed.emit(i)
	await esperar("modelo trocado", func() -> bool: return prog.modelo == "haiku")

	# Permissões.
	e.falar(prog, "PERMISSAO")
	await esperar("comanda aparece", func() -> bool: return achar("Permitir") != null)
	await conferir("agente chama", e.chamando(prog))
	await passar(2500)
	await foto("7-permissao")
	await clicar("Negar")
	await esperar("negado", func() -> bool: return e.aprovacoes.is_empty() and prog.execucoes.is_empty())
	e.falar(prog, "PERMISSAO")
	await esperar("segunda comanda", func() -> bool: return not e.aprovacoes.is_empty() and achar("Permitir") != null)
	await passar(150)
	await clicar("Permitir")
	await esperar("permitido", func() -> bool: return e.aprovacoes.is_empty() and prog.execucoes.is_empty())
	await conferir("terminou", str(prog.feitos[0].texto).begins_with("Terminou"))

	await armario()

	# Recado: cada um responde na própria conversa.
	await clicar("Recado para cada um")
	await escrever("Escreva para todos", "Bom dia")
	tecla(KEY_ENTER)
	await esperar("todos responderam", func() -> bool: return e.agentes.all(func(a: Agente) -> bool: return a.feitos.any(func(f: Dictionary) -> bool: return f.texto.contains("Bom dia"))))
	await esperar("envio terminou", func() -> bool: return achar("Enviando") == null)

	# Missão parada não tranca a barra; a fila pausada continua por um botão.
	await clicar("Missão em equipe")
	await escrever("O que a equipe deve fazer?", "DEVAGAR")
	tecla(KEY_ENTER)
	await esperar("primeira missão", func() -> bool: return e.missao.get("estado") == "ativa" and achar("Parar tudo") != null)
	await clicar("Parar tudo")
	if e.missao.get("estado") != "parada" and achar("Parar tudo"):
		await clicar("Parar tudo")
	await esperar("missão parada", func() -> bool: return e.missao.get("estado") == "parada")
	await passar(200)
	await escrever("O que a equipe deve fazer?", "DEVAGAR")
	tecla(KEY_ENTER)
	await esperar("dois trabalhando ao mesmo tempo", func() -> bool: return e.missao.get("tarefas", []).filter(func(t: Dictionary) -> bool: return t.estado == "fazendo").size() == 2)
	await passar(2200)
	await foto("9-missao")
	FileAccess.open(OS.get_environment("LIBERA"), FileAccess.WRITE).close()
	await esperar("missão pronta", func() -> bool: return e.missao.get("estado") == "concluida")
	await passar(150)
	await clicar("Quadro:", "Button", true)
	await passar(200)
	await clicar("Ver")
	await conferir("resultado no quadro", achar("Resposta final", "RichTextLabel") != null)
	await foto("10-quadro")
	tecla(KEY_ESCAPE)
	await esperar("Esc fecha o quadro", func() -> bool: return dialogos() == 0)

	# Cartões de limite e de pausa.
	# O último a sair ainda manda o uso dele, que trocaria o valor daqui.
	await esperar("todos terminaram", func() -> bool: return e.agentes.all(func(a: Agente) -> bool: return a.execucoes.is_empty()))
	e.limites = {"unifiedWindows": {"five_hour": {"utilization": 0.42}}}
	e.pausa = {"mensagem": "Limite atingido. Volta às 15:00."}
	e.avisar()
	await passar(200)
	await conferir("limite e pausa aparecem", achar("Limite de 5 horas: 42% usado", "Button") != null and achar("Continuar") != null)
	await clicar("Continuar")
	e.pausa = {}
	e.avisar()

	# Texto volta para o campo quando o envio falha.
	var base := e.programa._base
	e.programa._base = "http://127.0.0.1:1"
	await escrever("O que a equipe deve fazer?", "não me perca")
	tecla(KEY_ENTER)
	await esperar("texto volta se o envio falha", func() -> bool: return p.falar.escrita.campo.text == "não me perca" and not e.aviso.is_empty())
	e.programa._base = base
	p.falar.escrita.campo.text = ""

	# Outra sala, vazia, a volta e a exclusão.
	await clicar("Nova sala")
	await escrever("Marketing, App de celular…", "Lanchonete da comida boa")
	await clicar("Vazia")
	await clicar("Criar")
	await esperar("segunda sala", func() -> bool: return e.projeto.nome == "Lanchonete da comida boa" and e.agentes.is_empty())
	await passar(300)
	await foto("11-nova")
	await clicar("Personalizar")
	await clicar("Ajustes")
	await clicar("Excluir esta sala")
	await clicar("Excluir sala")
	await esperar("sala excluída, volta para a primeira", func() -> bool: return e.projetos.size() == 1 and e.agentes.size() == 4)
	await conferir("roupa continua guardada", agente("Programador").dados.aparencia.chapeu == 8)

	# Queda da conexão.
	e.programa._ws.close()
	await esperar("percebe a queda", func() -> bool: return e._carregando, 5)
	await esperar("reconecta sozinho", func() -> bool: return not e._carregando and e.aviso.is_empty(), 10)


## Arrastar o boneco até o armário, vestir arrastando, confirmar e ver a reação.
func armario() -> void:
	var a := agente("Programador")
	await e.abrir(null)
	await passar(900)
	await arrastar(p.onde_esta(a.id), p.onde_fica_o_armario(), false)
	await conferir("dica ao arrastar", p._dica.visible and p.sala.abrir_armario)
	await foto("8a-arrastando")
	mouse(p.onde_fica_o_armario(), false)
	await esperar("provador abre", func() -> bool: return p.provador != null, 3)
	if not p.provador:
		return
	await passar(500)
	var v := p.provador
	await foto("8b-provador")
	for item: Array in [["peca", 7], ["chapeu", 8]]:
		await arrastar(v.onde_fica(v.peca(item[0], item[1])), v.onde_fica_o_boneco(), false)
		if item[0] == "chapeu":
			await foto("8c-vestindo")
		mouse(v.onde_fica_o_boneco(), false)
		await passar(100)
		await conferir("arrastar veste " + v.peca(item[0], item[1]).titulo(), v.visual.v[item[0]] == item[1])
	await clicar_em(v.onde_fica(v.peca("costas", 1)))
	await conferir("clicar também veste", v.visual.v.costas == 1)
	await clicar_em(v.onde_fica(v.peca("costas", 1)))
	await conferir("clicar de novo tira", v.visual.v.costas == 0)
	await passar(900)
	await foto("8d-pronto")
	await clicar("Confirmar")
	await esperar("salva e volta para a sala", func() -> bool: return p.provador == null and a.dados.aparencia.get("chapeu") == 8, 5)
	await passar(250)
	await conferir("boneco comemora", p.sala.pessoas.any(func(x: Personagem) -> bool: return x.id == a.id and x.em_festa()))
	await esperar("agente comenta no balão", func() -> bool: return a.fala == "Olá, tudo bem?", 10)
	await passar(300)
	await foto("8e-reacao")
