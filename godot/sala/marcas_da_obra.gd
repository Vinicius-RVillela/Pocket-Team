class_name MarcasDaObra
extends Node3D
## O que aparece sobre a sala enquanto se mexe nas paredes: a grade, as setas, o contorno novo e a cor em teste.

const VERDE := Color("3ddc6b")
const VERMELHO := Color("ff5a3c")
const _ACESA := Color("ffc233")

var planta: Planta
var setas: Array[MeshInstance3D] = []
var _previa := MeshInstance3D.new()
var _texto := Label3D.new()


func _init(p: Planta) -> void:
	planta = p
	add_child(_grade())
	_previa.material_override = _tinta(Color.WHITE, true)
	_previa.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_previa)
	_texto.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_texto.no_depth_test = true
	_texto.fixed_size = true
	_texto.pixel_size = 0.0009
	_texto.font = Ui.letra(800)
	_texto.font_size = 24
	_texto.outline_size = 10
	_texto.outline_modulate = Ui.TINTA
	_texto.render_priority = 10
	_texto.outline_render_priority = 9
	_texto.visible = false
	add_child(_texto)
	for m in p.muros():
		setas.append(_seta(m))


static func _tinta(cor: Color, por_pontos := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = cor
	m.vertex_color_use_as_albedo = por_pontos
	m.vertex_color_is_srgb = por_pontos
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func no_chao(p: Vector2, y := 0.0) -> Vector3:
	var q := planta.no_mundo(p)
	return Vector3(q.x, y, q.y)


## Até onde a sala pode ir, quadrado por quadrado.
func _grade() -> MeshInstance3D:
	var l := PackedVector3Array()
	for u in range(-Planta.MAIS_ESQUERDA, planta.largura() + 1):
		l.append_array([no_chao(Vector2(u, -Planta.MAIS_FRENTE), 0.03), no_chao(Vector2(u, planta.linhas), 0.03)])
	for v in range(-Planta.MAIS_FRENTE, planta.linhas + 1):
		l.append_array([no_chao(Vector2(-Planta.MAIS_ESQUERDA, v), 0.03), no_chao(Vector2(planta.largura(), v), 0.03)])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = l
	var malha := ArrayMesh.new()
	malha.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, a)
	var o := MeshInstance3D.new()
	o.mesh = malha
	var m := _tinta(Color(1, 1, 1, 0.4))
	m.no_depth_test = false
	o.material_override = m
	o.layers = 2
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return o


func _seta(m: Planta.Muro) -> MeshInstance3D:
	# Deitada, apontando para +z.
	var l := PackedVector3Array([Vector3(-0.13, 0, -0.35), Vector3(0.13, 0, -0.35), Vector3(0.13, 0, 0.08), Vector3(-0.13, 0, -0.35), Vector3(0.13, 0, 0.08), Vector3(-0.13, 0, 0.08),
		Vector3(-0.36, 0, 0.08), Vector3(0.36, 0, 0.08), Vector3(0, 0, 0.55)])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = l
	var malha := ArrayMesh.new()
	malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var o := MeshInstance3D.new()
	o.mesh = malha
	o.material_override = _tinta(Color(1, 1, 1, 0.92))
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fora := Casca._saida(m.para)
	# Fora da parede; na alta do fundo, em cima dela, para não ficar escondida.
	var alta := Casca.altura(planta, m) == Casca.ALTA
	o.position = no_chao(m.meio(), 3.35 if alta else 0.12) + Vector3(fora.x, 0, fora.y) * (0.15 if alta else 1.0)
	o.rotation.y = atan2(fora.x, fora.y)
	o.scale = Vector3.ONE * 1.25
	add_child(o)
	return o


func mostrar_setas(sim: bool) -> void:
	for s in setas:
		s.visible = sim


func acender(qual: int) -> void:
	for i in setas.size():
		(setas[i].material_override as StandardMaterial3D).albedo_color = _ACESA if i == qual else Color(1, 1, 1, 0.92)


func limpar() -> void:
	_previa.mesh = null
	_texto.visible = false


func escrever(texto: String, onde: Vector3, cor := Color.WHITE) -> void:
	_texto.text = texto
	_texto.modulate = cor
	_texto.position = onde
	_texto.visible = not texto.is_empty()


## Desenha de uma vez: `formas` são [pontos no espaço, cor] cheios; `linhas` são [de, até, cor].
func desenhar(formas: Array, linhas: Array) -> void:
	var t := SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	for f: Array in formas:
		var l: Array = f[0]
		for i in range(1, l.size() - 1):
			for p: Vector3 in [l[0], l[i], l[i + 1]]:
				t.set_color(f[1])
				t.add_vertex(p)
				n += 1
	for x: Array in linhas:
		var ao_longo: Vector3 = (x[1] - x[0]).normalized() * 0.07
		var lado := ao_longo.cross(Vector3.UP)
		var a: Vector3 = x[0] - ao_longo
		var b: Vector3 = x[1] + ao_longo
		for p: Vector3 in [a - lado, b - lado, b + lado, a - lado, b + lado, a + lado]:
			t.set_color(x[2])
			t.add_vertex(p)
			n += 1
	_previa.mesh = t.commit() if n else null


## O contorno de outra planta, com a frente no mesmo lugar desta.
func contorno(nova: Planta, cor: Color) -> Array:
	var l := []
	var desce := (planta.prof - nova.prof) / 2
	for m in nova.muros():
		var a := nova.no_mundo(m.a)
		var b := nova.no_mundo(m.b)
		l.append([Vector3(a.x, 0.06, a.y + desce), Vector3(b.x, 0.06, b.y + desce), cor])
	return l


## As duas faces e o topo de uma parede, para mostrar a cor antes de pintar.
func parede(m: Planta.Muro, cor: Color) -> Array:
	var alto := Casca.altura(planta, m)
	var fora := Casca._saida(m.para)
	var r := []
	for o: float in [-0.03, Casca.GROSSA + 0.03]:
		var d := Vector3(fora.x, 0, fora.y) * o
		var a := no_chao(m.a) + d
		var b := no_chao(m.b) + d
		r.append([[a, b, b + Vector3(0, alto, 0), a + Vector3(0, alto, 0)], Color(cor, 0.6)])
	return r
