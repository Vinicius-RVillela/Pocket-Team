extends "res://testes/novas.gd"
## A câmera que gira, o desfoque de quem é seguido e os rostos.


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4 and p.sala.pessoas.size() == 4)
	await passar(1500)
	await girar()
	await seguindo_alguem()
	await rostos()


func _direito(de: Vector2, para: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = de
	ev.global_position = de
	ev.relative = para - de
	ev.button_mask = MOUSE_BUTTON_MASK_RIGHT
	get_viewport().push_input(ev)
	await passar(200)


func girar() -> void:
	var meio := Vector2(680, 560)
	await _direito(meio, meio + Vector2(-448, 0))
	await conferir("arrastar com o botão direito gira", absf(absf(p._angulo) - PI) < 0.2)
	await passar(1200)
	await foto("k1-virada")
	var a: Agente = agente("Revisor")
	var b: Personagem = p.sala.pessoa(a.id)
	await conferir("virada, o clique ainda acha o boneco", p._quem(p.sala.camera.unproject_position(b.meio())) != null)
	var antes: Vector3 = p._desvio
	p._passar(Vector2(120, 0))
	# Virada, arrastar para a direita leva a sala para o mesmo lado na tela.
	await conferir("e o passeio acompanha a volta", (p._desvio - antes).x > 1.0)
	await passar(300)
	await clicar("Câmera de frente")
	await conferir("Câmera de frente desfaz o giro", is_zero_approx(p._angulo))


func seguindo_alguem() -> void:
	var a: Agente = agente("Revisor")
	p.seguir(a.id)
	await passar(2500)
	await conferir("quem é seguido fica em foco, com o resto desfocado", p.sala.camera.attributes != null)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	await passar(1500)
	print("GPU seguindo: %.2f ms, %d quadros/s" % [RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()), Engine.get_frames_per_second()])
	await foto("k2-desfoque")
	p.soltar_camera()
	await passar(1200)
	await conferir("solta, o foco volta ao normal", p.sala.camera.attributes == null)


## De perto, cada expressão, de frente e de lado.
func rostos() -> void:
	var s: Escritorio = p.sala
	for i in 4:
		var b: Personagem = s.pessoas[i]
		b.set_process(false)
		b.expressao = ["cansado", "confuso", "concentrado", ""][i]
		b.humor = Personagem.Humor.LIVRE
		b.rotation = Vector3(0, [0.0, 0.0, 0.0, 0.0][i], 0)
		b.position = Vector3(2.0 + i * 1.2, 0, 3.0)
		if i == 3:
			b.reagir(60.0)
		b._posar(0.016)
	p.set_process(false)
	s.set_process(false)
	for angulo: Array in [["k3-rostos", 0.0], ["k4-rostos-de-lado", 1.0]]:
		for i in 4:
			s.pessoas[i].rotation.y = angulo[1]
		s.camera.fov = 20
		s.camera.look_at_from_position(Vector3(3.8, 1.7, 10.5), Vector3(3.8, 1.15, 3.0))
		s.camera.h_offset = 0
		await passar(500)
		await foto(angulo[0])
