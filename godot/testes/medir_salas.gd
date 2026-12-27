extends Control
## Mede o painel com salas cheias. Uso: -- <segundos> foto.png [salas] [pessoas em cada]

var _q: Array[float] = []
var _t := 0.0
var _abrindo := 0.0
var _a := OS.get_cmdline_user_args()
var _d: TelaSalas


func _ready() -> void:
	theme = Ui.tema()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var e := Estado.new()
	e.projeto = {"id": 1}
	_d = TelaSalas.new(e)
	_d._lendo = true
	add_child(_d)
	var vivas := []
	for i in int(_a[2]) if _a.size() > 2 else 5:
		var agentes := []
		for k in int(_a[3]) if _a.size() > 3 else 10:
			agentes.append({"id": i * 10 + k + 1, "nome": "Pessoa %d" % k, "estado": ["livre", "trabalhando", "livre", "chamando"][k % 4], "fazendo": "Um cartaz"})
		vivas.append({"projeto": {"id": i + 1, "nome": "Sala %d" % (i + 1), "aparencia": {"tema": i % 5, "parede": i, "tamanho": i % 3}}, "agentes": agentes})
	_d._mostrar(vivas)


func _process(dt: float) -> void:
	_d._lendo = true
	_t += dt
	if _t < 3:
		_abrindo = maxf(_abrindo, dt * 1000)
	if _t > 3:
		_q.append(dt * 1000)
	if _t > float(_a[0]):
		get_viewport().get_texture().get_image().save_png(_a[1])
		_q.sort()
		print("quadros/s %.1f  mediana %.1f ms  p99 %.1f ms  pior %.1f ms | memoria video %d MB" % [_q.size() * 1000.0 / _q.reduce(func(a: float, b: float) -> float: return a + b, 0.0), _q[_q.size() / 2], _q[int(_q.size() * 0.99)], _q[-1], Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576])
		print("pior quadro ao abrir %.0f ms" % _abrindo)
		get_tree().quit()
