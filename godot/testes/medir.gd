extends Node3D
## Sala cheia, para medir. Uso: -- <segundos> [foto.png] [agentes] [tema] [tamanho]. QUALIDADE=baixa|media|ultra.

var _q: Array[float] = []
var _sala: Escritorio
var _sons: Sons
var _t := 0.0
var _a: PackedStringArray
var _mundo := Mundo.new()


func _ready() -> void:
	_a = OS.get_cmdline_user_args()
	add_child(_mundo)
	var l := []
	for i in (int(_a[2]) if _a.size() > 2 else 12):
		# Os ímpares são do Muse: metade fantasma, metade menina.
		var v := Visual.de({"id": i + 1, "modelo": "muse:x" if i % 2 else "", "aparencia": {"fantasma": 1 if i % 4 == 1 else 0, "roupa": i % 8}})
		if i >= 6:
			v.v.peca = 6 + (i - 6) % 5
			v.v.chapeu = [7, 8, 0, 0, 9, 6][i - 6]
			v.v.costas = [0, 0, 3, 0, 0, 2][i - 6]
		l.append([i + 1, v])
	var t0 := Time.get_ticks_msec()
	_sala = Escritorio.new(l, {"estacao": Estacao.de(), "bicho": int(OS.get_environment("BICHO")), "bicho_nome": "Pipoca", "tema": int(_a[3]) if _a.size() > 3 else 0, "tamanho": int(_a[4]) if _a.size() > 4 else 0,
		# PLANTA: a obra da sala, em JSON.
		"planta": JSON.parse_string(OS.get_environment("PLANTA")) if OS.get_environment("PLANTA") else null,
		"moveis": {"sofa": "sofa_classico", "g1": "tv_moderna", "p1": "abajur_redondo", "p2": "cafe", "p3": "planta_grande", "p4": "radio", "t1": "tapete_redondo", "t2": "tapete_macio", "g2": "cama", "g3": "estante_larga", "g4": "tv_antiga", "p5": "urso", "p7": "abajur_quadrado", "t3": "tapete_quadrado"}})
	add_child(_sala)
	_sala.camera.make_current()
	var nivel := OS.get_environment("QUALIDADE") if OS.get_environment("QUALIDADE") else "media"
	Qualidade.aplicar(get_viewport(), nivel)
	_mundo.enfeitar(nivel != "baixa", _sala)
	if OS.get_environment("TEMPO"):
		_mundo.tempo = JSON.parse_string(OS.get_environment("TEMPO"))
	_mundo.acertar(_sala)
	print("montou em ", Time.get_ticks_msec() - t0, " ms")
	for i in _sala.pessoas.size():
		_sala.pessoas[i].humor = [0, 2, 0, 3][i % 4] as Personagem.Humor
		_sala.pessoas[i].expressao = ["cansado", "concentrado", "confuso", ""][i % 4]
	# Com gente bastante, também uma reunião e um parecer sendo entregue.
	if _sala.pessoas.size() >= 6:
		_sala.reuniao = true
		for i in 3:
			_sala.postar(_sala.pessoas[i], i, -1)
		_sala.pessoas[0].discursa = true
		_sala.postar(_sala.pessoas[4], -1, _sala.pessoas[5].id)
	# E o quadro cheio.
	var tarefas := []
	var cores := {}
	for i in 12:
		tarefas.append({"id": i, "titulo": "Tarefa número %d" % i, "agente_id": i % maxi(_sala.pessoas.size(), 1) + 1, "estado": ["pendente", "fazendo", "fazendo", "entregue"][i % 4], "fase": "revisao" if i % 4 == 2 else "trabalho"})
	for p in _sala.pessoas:
		cores[p.id] = p.visual.cor()
	_sala.mural.mostrar({"id": 1, "tarefas": tarefas}, cores)
	# Os sons de verdade, bem baixinho.
	var e := Estado.new()
	e.pronto = true
	e.ajustes = {"janela": {"volume": 0.08, "volumes": {"teclado": 1.0, "passos": 1.0, "ambiente": 1.0}}}
	_sons = Sons.new(e)
	add_child(_sons)
	_sons._ajustar()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	if OS.get_environment("SKILLS"):
		_skills(e)


## A tela das skills por cima da sala, com dez fotos e muitas skills.
func _skills(e: Estado) -> void:
	for x: Personagem in _sala.pessoas:
		e.agentes.append(Agente.new({"id": x.id, "nome": "Pessoa %d" % x.id, "modelo": "sonnet", "papel": "", "aparencia": x.visual.v}))
	var c := CanvasLayer.new()
	add_child(c)
	var tela := Control.new()
	tela.set_anchors_preset(Control.PRESET_FULL_RECT)
	tela.theme = Ui.tema()
	c.add_child(tela)
	var d := TelaSkills.new(e)
	tela.add_child(d)
	for i in 60:
		d._todas.append({"id": "s%d" % i, "nome": "Skill %d" % i, "descricao": "Ensina um assunto com calma, em passos curtos, para qualquer pessoa.", "daqui": i % 2 == 0, "ativa": i % 5 > 0,
			"agentes": [] if i % 3 else [{"id": i % 10 + 1, "nome": "x", "sala": "", "usa": true}, {"id": (i + 3) % 10 + 1, "nome": "y", "sala": "", "usa": true}]})
	d._mostrar()


func _process(dt: float) -> void:
	var s := get_viewport().get_visible_rect().size
	# GIRO em graus, para fotografar a sala virada.
	_sala.enquadrar(s.x / s.y, 1.0, Vector3.ZERO, deg_to_rad(float(OS.get_environment("GIRO"))))
	_sala.andar(dt)
	_mundo.andar(dt, _sala)
	_sons.andar(dt, _sala.pessoas, 1)
	if _t < 4 and _t + dt >= 4:
		Efeitos.confete(_sala, _sala.fundo)
	_t += dt
	if _t > 3:
		_q.append(dt * 1000)
	if _t > float(_a[0]):
		_q.sort()
		var v := get_viewport().get_viewport_rid()
		print("quadros/s %.1f  mediana %.1f ms  p99 %.1f ms  pior %.1f ms | cpu render %.2f ms gpu %.2f ms | desenhos %d  triangulos %d  memoria video %d MB" % [
			_q.size() * 1000.0 / _q.reduce(func(a, b): return a + b, 0.0), _q[_q.size() / 2], _q[int(_q.size() * 0.99)], _q[-1],
			RenderingServer.viewport_get_measured_render_time_cpu(v), RenderingServer.viewport_get_measured_render_time_gpu(v),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576])
		print("sons tocados ", _sons.tocados)
		if _a.size() > 1 and _a[1] != "-":
			get_viewport().get_texture().get_image().save_png(_a[1])
		get_tree().quit()
