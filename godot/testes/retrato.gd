extends Node3D
## Fila de bonecos de perto. Uso: -- foto.png [primeiro número] [visuais em JSON]

var _p: Array[Personagem] = []
var _t := 0.0


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	add_child(Mundo.new())
	var jeitos: Array = JSON.parse_string(a[1]) if a.size() > 1 else []
	for i in jeitos.size():
		var j: Dictionary = jeitos[i]
		var p := Personagem.new(int(j.get("id", i + 1)), Visual.de({"id": j.get("id", i + 1), "modelo": j.get("modelo", ""), "aparencia": j if j.size() > 1 else null}), Mapa.Lugar.new(Vector2.ZERO, 0), Vector2((i % 6 - 2.5) * 1.45, floorf(i / 6.0) * -2.0))
		p.onde.y = 0
		p.frontal = true
		p.humor = int(j.get("humor", 0)) as Personagem.Humor
		_p.append(p)
		add_child(p)
		if j.has("acao") or j.has("sentado"):
			p.destino = Mapa.Lugar.new(p.onde, 0)
			p.destino.acao = j.get("acao", "")
			p.destino.sentado = j.has("sentado")
		p.lanche = j.get("lanche", "")
		p._mordida = 1.0
		p.folha = j.has("folha")
		if j.has("festa"):
			p.reagir(1.0)
	var c := Camera3D.new()
	c.fov = 26
	add_child(c)
	c.look_at_from_position(Vector3(0, 1.9, 11.5), Vector3(0, 1.1, 0))


func _process(dt: float) -> void:
	_t += dt
	for i in _p.size():
		var g: float = JSON.parse_string(OS.get_cmdline_user_args()[1])[i].get("giro", 0.25)
		_p[i].posar(dt, g)
		_p[i].position.y += 0.0
	if _t > 0.6:
		get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
		get_tree().quit()
