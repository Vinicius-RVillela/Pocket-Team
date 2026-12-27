class_name Temas
extends Node3D
## Os enfeites de cafeteria, biblioteca, laboratório e praia. Ficam na frente da sala, nos mesmos
## cantos dos outros temas; a origem é o meio da beirada da frente.

## O primeiro tema montado aqui; os de antes vêm prontos em pecas.bin.
const PRIMEIRO := 5
var _mat: Material


func _init(tema: int, mat: Material) -> void:
	_mat = mat
	match tema:
		5: _cafeteria()
		6: _biblioteca()
		7: _laboratorio()
		8: _praia()


func _cafeteria() -> void:
	_peca("cafe", Vector3(-6.7, 0, -2.0), PI)
	_peca("mesa_redonda", Vector3(2.2, 0, -1.7), 0.0, 0.8)
	for x: float in [2.0, 2.4]:
		_cil(0.07, 0.11, Color("fdfaf2"), Vector3(x, 0.54, -1.7 + (x - 2.2) * 0.8))
	_peca("banqueta", Vector3(1.3, 0, -1.6), PI / 2)
	_peca("banqueta", Vector3(3.2, 0, -1.6), -PI / 2)
	# Cardápio em pé.
	_bloco(Vector3(0.75, 0.95, 0.06), Color("2f3b34"), Vector3(-5.4, 0.75, -0.9))
	_texto("CAFÉ\nPÃO DE QUEIJO\nSUCO", Vector3(-5.4, 0.75, -0.86), 30)
	for x: float in [-5.68, -5.12]:
		_bloco(Vector3(0.05, 0.3, 0.05), Color("7a4a33"), Vector3(x, 0.14, -0.9))


func _biblioteca() -> void:
	_peca("estante_larga", Vector3(-6.7, 0, -2.0), PI / 2)
	_peca("estante_alta", Vector3(3.9, 0, -1.6), -PI / 2)
	_peca("poltrona", Vector3(1.9, 0, -1.7), PI, 0.85)
	# Globo e pilha de livros.
	_cil(0.2, 0.06, Color("7a4a33"), Vector3(-5.4, 0.03, -0.9))
	_cil(0.035, 0.6, Color("7a4a33"), Vector3(-5.4, 0.35, -0.9))
	_bola(0.28, Color("2f80ed"), Vector3(-5.4, 0.9, -0.9))
	for p: Vector3 in [Vector3(0.14, 0.99, 0.19), Vector3(-0.16, 0.86, 0.18), Vector3(0.04, 0.74, 0.21)]:
		_bola(0.09, Color("2fa36b"), Vector3(-5.4, 0, -0.9) + p)
	for i in 5:
		var livro := _bloco(Vector3(0.5 - i * 0.03, 0.09, 0.36), [Color("c0392b"), Color("2e86de"), Color("f2c94c"), Color("2fa36b"), Color("9b5de5")][i], Vector3(3.0, 0.05 + i * 0.09, -0.8))
		livro.rotation.y = 0.15 * (i % 3 - 1)


func _laboratorio() -> void:
	for x: float in [-6.7, 1.9]:
		_bloco(Vector3(1.5, 0.08, 0.75), Color("eef2f7"), Vector3(x, 0.78, -1.9))
		for l: float in [-0.65, 0.65]:
			_bloco(Vector3(0.09, 0.76, 0.6), Color("8d9bb0"), Vector3(x + l, 0.38, -1.9))
	# Vidros com líquidos coloridos.
	for i in 3:
		var x := -7.15 + i * 0.42
		var cor: Color = [Color("27d17f"), Color("ff5c8a"), Color("4aa8ff")][i]
		_bola(0.14, cor, Vector3(x, 0.96, -1.9))
		_cil(0.045, 0.22, Color(0.8, 0.92, 1.0), Vector3(x, 1.14, -1.9))
	# Microscópio.
	_bloco(Vector3(0.36, 0.07, 0.28), Color("2b2340"), Vector3(1.9, 0.86, -1.9))
	var braco := _bloco(Vector3(0.09, 0.42, 0.09), Color("2b2340"), Vector3(1.99, 1.07, -1.9))
	braco.rotation.z = 0.25
	var tubo := _cil(0.065, 0.34, Color("d5d2e0"), Vector3(1.86, 1.27, -1.9))
	tubo.rotation.z = -0.55
	# Quadro com fórmulas.
	_bloco(Vector3(1.2, 0.8, 0.06), Color("fdfaf2"), Vector3(3.9, 0.95, -1.2))
	_texto("E = mc²\nH₂O  CO₂\n∑ π √", Vector3(3.9, 0.95, -1.16), 34, Color("2b2340"))
	for x: float in [3.45, 4.35]:
		_bloco(Vector3(0.06, 0.6, 0.06), Color("8d9bb0"), Vector3(x, 0.3, -1.2))


func _praia() -> void:
	# Areia, guarda-sol, cadeira, bola e castelinho.
	for p: Array in [[-6.3, -1.5, 2.6], [2.6, -1.4, 3.0]]:
		_cil(p[2] / 2, 0.02, Color("ecd28f"), Vector3(p[0], 0.012, p[1]))
	_cil(0.04, 1.9, Color("fdfaf2"), Vector3(-6.7, 0.95, -2.0))
	for i in 2:
		_cone(0.95 - i * 0.42, 0.42 - i * 0.14, [Color("eb5757"), Color("fdfaf2")][i], Vector3(-6.7, 1.95 + i * 0.16, -2.0))
	var assento := _bloco(Vector3(0.6, 0.07, 0.8), Color("2e86de"), Vector3(1.8, 0.32, -1.7))
	assento.rotation.x = 0.12
	var encosto := _bloco(Vector3(0.6, 0.75, 0.07), Color("2e86de"), Vector3(1.8, 0.66, -2.14))
	encosto.rotation.x = -0.45
	for x: float in [1.54, 2.06]:
		_bloco(Vector3(0.05, 0.3, 0.7), Color("de9650"), Vector3(x, 0.15, -1.75))
	_bola(0.24, Color("f2c94c"), Vector3(-5.4, 0.24, -0.9))
	for t: Vector3 in [Vector3(3.3, 0, -1.3), Vector3(3.8, 0, -1.3), Vector3(3.55, 0, -0.95)]:
		_cil(0.16, 0.34, Color("e3bd6a"), t + Vector3(0, 0.17, 0))
		_cone(0.18, 0.2, Color("c99562"), t + Vector3(0, 0.44, 0))


func _peca(nome: String, onde: Vector3, giro := 0.0, escala := 1.0) -> void:
	var o := Pecas.objeto("m_" + nome, _mat)
	o.position = onde
	o.rotation.y = giro
	o.scale = Vector3.ONE * escala
	add_child(o)


func _bloco(tam: Vector3, cor: Color, onde: Vector3) -> MeshInstance3D:
	var b := QuadroUso.bloco(tam, cor, onde, true)
	add_child(b)
	return b


func _malha(m: Mesh, cor: Color, onde: Vector3) -> MeshInstance3D:
	var o := Mural._peca(m, QuadroUso.liso(cor, 0.45), onde)
	add_child(o)
	return o


func _cil(raio: float, alto: float, cor: Color, onde: Vector3) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = raio
	m.bottom_radius = raio
	m.height = alto
	m.radial_segments = 24
	return _malha(m, cor, onde)


func _cone(raio: float, alto: float, cor: Color, onde: Vector3) -> MeshInstance3D:
	var o := _cil(raio, alto, cor, onde)
	(o.mesh as CylinderMesh).top_radius = 0.0
	return o


func _bola(raio: float, cor: Color, onde: Vector3) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = raio
	m.height = raio * 2
	m.radial_segments = 20
	m.rings = 10
	return _malha(m, cor, onde)


func _texto(texto: String, onde: Vector3, letra: int, cor := Color("fdfaf2")) -> void:
	var l := Label3D.new()
	l.text = texto
	l.font_size = letra
	l.pixel_size = 0.004
	l.modulate = cor
	l.outline_size = 0
	l.position = onde
	add_child(l)
