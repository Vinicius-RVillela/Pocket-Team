class_name Retrato
extends SubViewportContainer
## O boneco de perto, dentro de um cartão.

var _p: Personagem


func _init(v: Visual) -> void:
	custom_minimum_size = Vector2(170, 190)
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := SubViewport.new()
	s.own_world_3d = true
	s.transparent_bg = true
	s.msaa_3d = Viewport.MSAA_2X
	add_child(s)
	var m := Mundo.new()
	m.ambiente.background_mode = Environment.BG_CLEAR_COLOR
	m.sol.shadow_enabled = false
	s.add_child(m)
	_p = Personagem.new(3, v, Mapa.Lugar.new(Vector2.ZERO, 0), Vector2.ZERO)
	_p.frontal = true
	s.add_child(_p)
	var c := Camera3D.new()
	c.fov = 24
	c.look_at_from_position(Vector3(0, 1.5, 6.6), Vector3(0, 1.17, 0))
	s.add_child(c)


func vestir(v: Visual) -> void:
	_p.vestir(v)


func _process(dt: float) -> void:
	_p.posar(dt, 0.2)
