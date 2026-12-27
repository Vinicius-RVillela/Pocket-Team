extends Node3D
## Uma sala sozinha, sem motor, com gente à toa. Uso: -- foto.png pessoas segundos '{"tamanho":1}' [zoom] [x] [z]

var _t := 0.0
var _a := OS.get_cmdline_user_args()
var _m := Mundo.new()
var _s: Escritorio


func _ready() -> void:
	add_child(_m)
	var l := []
	for i in int(_a[1]):
		l.append([i + 1, Visual.de({"id": i + 1, "modelo": "muse:padrao" if OS.get_environment("FANTASMA") else ""})])
	_s = Escritorio.new(l, JSON.parse_string(_a[3]))
	add_child(_s)
	_s.camera.make_current()
	_m.enfeitar(OS.get_environment("SEM_LUZ").is_empty(), _s)
	if OS.get_environment("TEMPO"):
		_m.tempo = JSON.parse_string(OS.get_environment("TEMPO"))
	_m.acertar(_s)
	if OS.get_environment("JOGAR"):
		_s.chamar_para_jogar(2)
	if OS.get_environment("VARANDA"):
		for i in mini(4, _s.pessoas.size()):
			_s.pessoas[i].onde = Vector2(14.6, _s.fundo / 2 - 4.2)
			_s.pessoas[i].convidar(_s.varanda.lugares[i], _s.mapa)
	_s.detetive.levar = int(OS.get_environment("LEVAR"))


func _process(dt: float) -> void:
	_t += dt
	_s.andar(minf(dt, 0.05))
	_m.andar(dt, _s)
	var d := Vector3(float(_a[5]), 0, float(_a[6])) - Vector3(_s.alvo.x, 0, _s.alvo.z) if _a.size() > 6 else Vector3.ZERO
	_s.enquadrar(1.6, float(_a[4]) if _a.size() > 4 else 1.0, d)
	if _t > float(_a[2]):
		get_viewport().get_texture().get_image().save_png(_a[0])
		get_tree().quit()
