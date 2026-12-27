extends "res://testes/novas.gd"
## Os três gráficos, o "?", a busca, as letras, o modo simples e o menu do botão direito.


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4 and p.sala.pessoas.size() == 4)
	await passar(1500)
	await qualidade()
	await explicacoes()
	await ajustes()
	await botao_direito()
	await passar_adiante()
	await arquivos()
	await televisao()
	await na_mesa()
	await bolas()
	await professor_e_youtube()
	await celular()
	await relatorio()
	await gasto_e_acesso()


func qualidade() -> void:
	await conferir("começa na Média, a 70", Qualidade.nivel == "media" and Engine.max_fps == 70)
	await e.mudar_pref({"qualidade": "baixa"})
	await passar(400)
	await conferir("a Baixa vai a 100 e tira o reflexo", Engine.max_fps == 100 and not p.mundo.bonito)
	await e.mudar_pref({"qualidade": "ultra"})
	await passar(400)
	await conferir("o Ultra para em 60", Engine.max_fps == 60 and p.mundo.bonito)
	await e.mudar_pref({"qualidade": "media"})
	p.abrir_menu()
	await passar(800)
	await foto("f1-menu")
	p.menu.fechar()
	await passar(500)


func explicacoes() -> void:
	var sem: Array[String] = []
	for c: Dictionary in ProjectSettings.get_global_class_list():
		var base := str(c.base)
		while base and base != "Dialogo":
			var cima := ProjectSettings.get_global_class_list().filter(func(x: Dictionary) -> bool: return x["class"] == base)
			base = str(cima[0].base) if cima else ""
		if base == "Dialogo" and not Ajuda.de(c["class"]):
			sem.append(c["class"])
	await conferir("toda tela tem explicação " + str(sem), sem.is_empty())


func ajustes() -> void:
	var d := TelaConfiguracoes.new(e, p.sons)
	p.abrir(d)
	await passar(500)
	d._busca.text = "letras"
	d._procurar()
	await passar(300)
	await conferir("a busca acha as letras", d._paginas[3].visible and not d._paginas[0].visible)
	await foto("f2-busca")
	d._busca.text = "xyzw"
	d._procurar()
	await conferir("e diz quando não há", d._nada.visible)
	d._busca.text = ""
	d._procurar()
	await conferir("sem busca, volta às abas", d._abas.visible and not d._nada.visible)
	d.mostrar(3)
	await e.mudar_pref({"letras": 1.15})
	await passar(500)
	await conferir("as letras aumentam", get_window().content_scale_factor > 1.05)
	await foto("f3-letras")
	d.fechar()
	await e.mudar_pref({"simples": true})
	await passar(500)
	await conferir("no modo simples saem as ferramentas", p.topo._outros().size() == 2)
	await foto("f4-simples")


func botao_direito() -> void:
	var boneco: Personagem = p.sala.pessoas[0]
	var onde: Vector2 = p.sala.camera.unproject_position(boneco.global_position + Vector3(0, 0.6, 0))
	for apertado in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.position = onde * get_window().content_scale_factor
		ev.global_position = ev.position
		ev.button_index = MOUSE_BUTTON_RIGHT
		ev.pressed = apertado
		get_viewport().push_input(ev)
		await passar(150)
	await conferir("o botão direito abre o menu do boneco", p._menu_do_boneco.visible and p._do_menu >= 0)
	await foto("f5-menu-do-boneco")
	p._menu_do_boneco.hide()
	await e.mudar_pref({"letras": 1.0, "simples": false})


func passar_adiante() -> void:
	var a := agente("Programador")
	var outro := agente("Revisor")
	await e.falar(a, "ESPERE")
	await esperar("o primeiro começa", func() -> bool: return a.rodando())
	p.abrir_menu_do_boneco(a.id, Vector2(500, 400))
	await passar(300)
	await conferir("o menu oferece passar o trabalho", p._menu_do_boneco.get_node_or_null("Passar") != null)
	p._menu_do_boneco.hide()
	await conferir("o tempo ainda é desconhecido, e diz", "Ainda não sei" in e.costuma_levar(a.id))
	await p._passar_trabalho(outro.id, a.id)
	await esperar("o colega continua", func() -> bool: return a.execucoes.is_empty() and not outro.execucoes.is_empty(), 20)
	await e.parar_tudo()


func arquivos() -> void:
	var pasta := OS.get_environment("HOME") if OS.get_environment("FOTOS").is_empty() else OS.get_environment("FOTOS")
	pasta = pasta.path_join("editar-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(pasta)
	var csv := pasta.path_join("contas.csv")
	FileAccess.open(csv, FileAccess.WRITE).store_string("nome;valor\nluz;10\n")
	var pdf := pasta.path_join("folha.pdf")
	OS.execute("gs", ["-q", "-dNOPAUSE", "-dBATCH", "-sDEVICE=pdfwrite", "-o", pdf, "-c",
		"/Helvetica 40 selectfont 72 700 moveto (primeira) show showpage 72 700 moveto (segunda) show showpage"])
	await e.programa.pedir("POST", "/v1/projetos/%d/materiais" % e.projeto.id, {"caminho": csv})
	await e.carregar_materiais()
	await e.esperar_materiais([csv])
	var m: Dictionary = e.materiais.filter(TelaCelulas.serve)[0]
	var t := TelaCelulas.new(e, m)
	p.abrir(t)
	await esperar("a grade aparece", func() -> bool: return t._grade.get_child_count() > 4)
	t.escrever("25", 1, 1)
	await foto("f6-celulas")
	await t.salvar(false)
	var novo := pasta.path_join("contas (editado).csv")
	await conferir("salva uma cópia com o valor novo", FileAccess.get_file_as_string(novo).contains("luz;25") and FileAccess.get_file_as_string(csv).contains("luz;10"))
	t.fechar()
	var d := TelaPdf.new(e)
	p.abrir(d)
	await d.trazer(pdf)
	await conferir("o PDF mostra as duas páginas", d.paginas.size() == 2 and d.paginas[0].foto != null)
	d.mover(1, 0)
	d.girar(1)
	await passar(400)
	await foto("f7-pdf")
	await d.salvar(false)
	await conferir("e monta um PDF novo", FileAccess.file_exists(pasta.path_join("folha (editado).pdf")))
	d.fechar()


func televisao() -> void:
	var a := agente("Programador")
	await e.falar(a, "ESPERE")
	await esperar("alguém trabalhando", func() -> bool: return a.rodando())
	var na_tv: Vector2 = p.sala.camera.unproject_position(p.sala.tv.global_position + Vector3(0, 1.02, 0))
	await conferir("a TV está na sala e se clica", p._coisa(na_tv).size() > 0 and "TV" in p._coisa(na_tv)[0])
	await passar(500)
	await foto("f8-tv-na-sala")
	p.abrir_tv()
	var t: TelaTv = p.tela.get_children().filter(func(c: Node) -> bool: return c is TelaTv)[0]
	await passar(800)
	await foto("f9-tv-mexeram")
	t.virar(1)
	await passar(500)
	await conferir("a segunda página mostra quem trabalha agora", t.pagina == 1 and t._tudo.get_child_count() > 0)
	await foto("f10-tv-ao-vivo")
	t.virar(1)
	await conferir("a terceira existe", t.pagina == 2 and t._tudo.get_child_count() > 0)
	await conferir("acha os arquivos citados", TelaTv.arquivos_citados("mude src/api.rs e o index.html, veja https://x.y/z") == PackedStringArray(["src/api.rs", "index.html"]))
	t.virar(1)
	await conferir("e volta à primeira", t.pagina == 0)
	t.fechar()
	await e.parar_tudo()


func relatorio() -> void:
	var t := TelaResumo.new(e)
	p.abrir(t)
	await passar(500)
	t._modo(true)
	await esperar("o relatório da semana chega", func() -> bool: return not t._semana.is_empty())
	await conferir("esta semana, com os sete dias", t._semana.atual and t._semana.dias.size() == 7 and "Gasto estimado" in t._em_texto())
	await passar(300)
	await foto("f11-semana")
	t._andar(-1)
	await esperar("volta uma semana", func() -> bool: return not t._semana.atual)
	await conferir("semana vazia se explica", t._semana.agentes.is_empty())
	t.fechar()


func gasto_e_acesso() -> void:
	await conferir("missão leve não pergunta", not FalarComTodos.pesa(3.0, 0.2) and not FalarComTodos.pesa(null, null))
	await conferir("missão pesada ou limite no fim perguntam", FalarComTodos.pesa(12.0, 0.1) and FalarComTodos.pesa(null, 0.9))
	await conferir("sabe o que é pedido simples", FalarComTodos.pedido_simples("que horas são?") and not FalarComTodos.pedido_simples("revise o código do site"))
	var a := agente("Programador")
	await e.salvar_agente(a, {"modelo": "opus"})
	p.falar._mexeu("Programador, diga um nome para a loja")
	p.falar.atualizar()
	await passar(200)
	await conferir("oferece o modelo mais leve", p.falar._leve.visible)
	p.falar._leve.pressed.emit()
	await esperar("e troca quando a pessoa aceita", func() -> bool: return agente("Programador").modelo == "sonnet" and not p.falar._leve.visible)
	p.falar._mexeu("")
	var t := TelaPermissoes.new(e)
	p.abrir(t)
	await passar(600)
	await conferir("diz o que os agentes podem acessar", t._agora.get_child_count() >= 4)
	await foto("f12-acesso")
	t.fechar()


func na_mesa() -> void:
	await conferir("sabe o que pôr na mesa", ObjetoDaMesa.de("Editando vendas.xlsx", "/a/vendas.xlsx") == "planilha" and ObjetoDaMesa.de("Criando main.rs", "main.rs") == "codigo"
		and ObjetoDaMesa.de("Pesquisando na internet: x", "") == "internet" and ObjetoDaMesa.de("Lendo notas.txt", "notas.txt") == "leitura" and ObjetoDaMesa.de("Rodando: ls", "ls") == "comando")
	# A sala se atualiza sozinha e tira o que ninguém está fazendo: olha logo em seguida.
	var i := 0
	for tipo: String in ["planilha", "codigo", "desenho", "internet"]:
		p.sala.objetos[i].mostrar(tipo)
		i += 1
	await passar(60)
	await foto("f13-mesas")
	p.sala.objetos[0].mostrar("planilha")
	await conferir("os objetos aparecem nas mesas", p.sala.objetos[0].visible and p.sala.objetos[0].get_child_count() > 3)
	for o in p.sala.objetos:
		o.mostrar("")


func bolas() -> void:
	var mapa := Mapa.new(12, 12, 0.0)
	var planta := Node3D.new()
	var f := Fisica.new(mapa, [Vector2(0, 0)], [planta])
	for i in 20:
		var perto: Array[Vector2] = []
		if i == 0:
			perto.append(Vector2(-0.2, 0))
		f.andar(0.05, perto)
	var rolou: float = f.bolas[0].onde.x
	for i in 200:
		f.andar(0.05, [])
	await conferir("Ultra: a bola chutada rola, fica na sala e para", rolou > 0.3 and mapa.dentro(f.bolas[0].onde) and f.bolas[0].veloz == Vector2.ZERO)
	f.andar(0.05, [Vector2(-0.5, 0)])
	f.andar(0.05, [Vector2(-0.5, 0)])
	await conferir("Ultra: a planta balança quando alguém passa", absf(planta.rotation.z) > 0.0005)
	f.free()
	planta.free()


func professor_e_youtube() -> void:
	var tela := TelaLegendas.new(e)
	p.abrir(tela)
	await passar(600)
	tela._link.text = "https://youtu.be/abc"
	await foto("f20-youtube")
	await tela._do_youtube()
	await esperar("YouTube: a legenda vai para o primeiro agente", func() -> bool: return e.aberto != null and e.aberto == e.agentes[0], 10)
	await passar(1500)
	var foi: bool = await e.pedir_ao_professor("Resumo de teste: nada de mais.")
	await conferir("professor: a mensagem foi enviada", foi and e.agentes.any(func(a: Agente) -> bool: return a.nome == "Professor") and e.aberto.nome == "Professor")
	await passar(1500)
	await foto("f21-professor")


func celular() -> void:
	var tela := TelaCelular.new(e)
	p.abrir(tela)
	await passar(700)
	await tela._pedir("POST", "/v1/celular", {"ligado": true, "porta": 0})
	await tela._parear()
	await passar(500)
	await foto("f22-celular")
	await conferir("celular: a tela mostra o QR code e o código", tela.find_children("*", "TextureRect", true, false).size() > 0)
	await tela._pedir("POST", "/v1/celular", {"ligado": false})
	tela.fechar()
	await passar(500)
