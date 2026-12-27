class_name BotaoBusca
extends Node3D
## Botão grande num pedestal, com placa: o vermelho da busca, o verde do debate e o roxo das skills.

var _botao: MeshInstance3D


func _init(texto := "Busca geral", cor := Color("e02a1b")) -> void:
	add_child(QuadroUso.bloco(Vector3(0.86, 0.62, 0.74), Color("f3eefb"), Vector3(0, 0.31, 0), true))
	add_child(QuadroUso.bloco(Vector3(0.96, 0.09, 0.84), Color("3a3354"), Vector3(0, 0.66, 0), true))
	add_child(_redondo(0.33, 0.07, Color("f9c22e"), 0.72))
	_botao = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.28
	s.height = 0.36
	s.is_hemisphere = false
	s.radial_segments = 28
	s.rings = 12
	_botao.mesh = s
	var m := QuadroUso.liso(cor, 0.3)
	m.emission_enabled = true
	m.emission = cor
	m.emission_energy_multiplier = 0.25
	_botao.material_override = m
	_botao.position.y = 0.8
	add_child(_botao)
	var placa := Node3D.new()
	placa.position = Vector3(0, 1.32, -0.3)
	placa.rotation.x = -0.6
	placa.add_child(QuadroUso.bloco(Vector3(1.62, 0.44, 0.05), Color("ffffff"), Vector3(0, 0, -0.012), true))
	placa.add_child(QuadroUso.bloco(Vector3(1.54, 0.36, 0.05), cor.darkened(0.12), Vector3.ZERO))
	placa.add_child(Mural._letreiro(texto, 0.23, 1.5, Color.WHITE, Vector3(0, 0, 0.03)))
	add_child(placa)
	for l in [-1.0, 1.0]:
		add_child(QuadroUso.bloco(Vector3(0.05, 0.66, 0.05), Color("3a3354"), Vector3(l * 0.36, 0.98, -0.34)))


static func _redondo(raio: float, alto: float, cor: Color, y: float) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = raio
	c.bottom_radius = raio + 0.03
	c.height = alto
	c.radial_segments = 28
	c.rings = 1
	return Mural._peca(c, QuadroUso.liso(cor, 0.5), Vector3(0, y, 0))


func apertar() -> void:
	var t := create_tween()
	t.tween_property(_botao, "position:y", 0.7, 0.07)
	t.tween_property(_botao, "position:y", 0.8, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
