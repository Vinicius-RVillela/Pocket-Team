extends "res://testes/novas.gd"
## A mini câmera: o clique nela, a prévia e o vídeo que um celular (de mentira) recebe.


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4 and p.sala.pessoas.size() == 4)
	await passar(1500)
	var onde: Vector2 = p.sala.camera.unproject_position(p.sala.filmadora.position + Vector3(0, Filmadora.ALTURA, 0))
	var coisa: Array = p._coisa(onde)
	await conferir("a mini câmera está na sala, à vista, e se clica", p.get_viewport().get_visible_rect().grow(-20).has_point(onde) and not coisa.is_empty() and "Mini câmera" in coisa[0])
	await foto("g1-camera-na-sala")
	for nome in ["Programador", "Revisor"]:
		var a := agente(nome)
		if a:
			await e.falar(a, "ESPERE")
	p.abrir_filmagem()
	await passar(2500)
	await conferir("a prévia liga a filmagem", p.filmagem.ativa() and p.filmagem.feitos > 10)
	await foto("g2-previa")
	var pasta_fotos := OS.get_environment("FOTOS")
	p.filmagem.imagem().get_image().save_png(pasta_fotos.path_join("g3-filmagem.png"))
	p.fechar_filmagem()
	await passar(300)
	await conferir("fechada, para de filmar", not p.filmagem.ativa() and Engine.max_fps != 50)

	var r: Programa.Resposta = await e.programa.pedir("POST", "/v1/celular", {"ligado": true, "porta": 0})
	await conferir("liga o acesso do celular", r.certo())
	var porta: int = r.dados.porta
	r = await e.programa.pedir("POST", "/v1/celular/codigo")
	var args := [ProjectSettings.globalize_path("res://testes/espectador.py"), str(porta), str(r.dados.codigo), pasta_fotos, "8"]
	DirAccess.remove_absolute(pasta_fotos.path_join("camera.json"))
	var celular := OS.create_process("python3", args)
	await esperar("o celular começa a assistir", func() -> bool: return p.filmagem.vendo == 1, 10)
	await passar(1000)
	var antes := Engine.get_frames_drawn()
	var t0 := Time.get_ticks_msec()
	await passar(5000)
	print("janela filmando: %.1f quadros por segundo" % [(Engine.get_frames_drawn() - antes) * 1000.0 / (Time.get_ticks_msec() - t0)])
	await esperar("o celular termina", func() -> bool: return not OS.is_process_running(celular), 20)
	var v = JSON.parse_string(FileAccess.get_file_as_string(pasta_fotos.path_join("camera.json")))
	await conferir("o vídeo chegou", v is Dictionary and v.quadros > 100)
	if v is Dictionary:
		print("vídeo: ", JSON.stringify(v))
		await conferir("a 25 quadros por segundo", v.por_segundo > 22.0 and v.por_segundo < 27.0)
		await conferir("com os quatro agentes e o que fazem", v.legenda.agentes.size() == 4 and v.legenda.agentes.any(func(a: Dictionary) -> bool: return a.rodando and a.fazendo != ""))
	await esperar("sem ninguém vendo, para", func() -> bool: return not p.filmagem.ativa(), 10)
	await e.parar_tudo()
	await casos()


func _anda() -> bool:
	var antes: int = p.filmagem.feitos
	await passar(1000)
	return p.filmagem.feitos - antes > 15


## O que não pode parar o vídeo: o modo foco, girar a sala e trocar de sala.
func casos() -> void:
	p.abrir_filmagem()
	await e.mudar_pref({"foco": true})
	await passar(800)
	await conferir("no modo foco continua filmando", p.get_viewport().disable_3d and p.sala.visible and await _anda())
	p.filmagem.imagem().get_image().save_png(OS.get_environment("FOTOS").path_join("g4-foco.png"))
	await e.mudar_pref({"foco": false})
	await passar(500)
	p._angulo = PI
	await passar(800)
	await conferir("de costas, o mural some da tela e fica no vídeo", p.sala.mural.visible and p.sala.mural.find_children("*", "VisualInstance3D", true, false).all(func(v: VisualInstance3D) -> bool: return v.layers == Filmagem.LENTE))
	p.filmagem.imagem().get_image().save_png(OS.get_environment("FOTOS").path_join("g5-girada.png"))
	await foto("g7-girada-tela")
	p._angulo = 0.0
	await passar(800)
	await conferir("de volta, o mural é o de sempre", p.sala.mural.find_children("*", "VisualInstance3D", true, false).all(func(v: VisualInstance3D) -> bool: return v.layers != Filmagem.LENTE))
	var velha: int = p.sala.get_instance_id()
	var r: Programa.Resposta = await e.programa.pedir("POST", "/v1/projetos", {"nome": "Segunda sala"})
	await conferir("cria a segunda sala", r.certo())
	await e.trocar_projeto(r.dados)
	await esperar("a sala é trocada", func() -> bool: return p.sala.get_instance_id() != velha and p.filmagem.sala == p.sala)
	await passar(800)
	await conferir("a câmera está na sala nova e filmando", p.sala.filmadora != null and await _anda())
	p.filmagem.imagem().get_image().save_png(OS.get_environment("FOTOS").path_join("g6-sala-nova.png"))
	var chao := []
	for v in range(-4, 5):
		chao.append_array([-6, v, 6, 15])
	for v in range(-4, 0):
		chao.append_array([0, v, 12, 15])
	for caso: Array in [["enorme", {"tamanho": 2}], ["obra", {"planta": {"chao": chao}}]]:
		velha = p.sala.get_instance_id()
		await e.editar_sala({"aparencia": caso[1]})
		await esperar("sala " + caso[0], func() -> bool: return p.sala.get_instance_id() != velha and p.filmagem.sala == p.sala)
		await passar(1200)
		if caso[0] == "obra":
			await conferir("a obra foi aplicada e a mini câmera fica em cima do chão dela", p.sala.planta != null and p.sala.mapa.dentro(Vector2(p.sala.filmadora.position.x, p.sala.filmadora.position.z)))
		p.filmagem.imagem().get_image().save_png(OS.get_environment("FOTOS").path_join("g8-%s.png" % caso[0]))
		await foto("g9-" + caso[0])
	p.fechar_filmagem()
