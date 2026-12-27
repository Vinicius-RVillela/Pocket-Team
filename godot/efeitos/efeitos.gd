class_name Efeitos
## Enfeites leves: jardim, céu da janela, fogo e estrelinhas.

const CHAO := -0.68
static var _ruido: NoiseTexture2D
static var _tufos := {}
static var _densidade := 1.0


## Quanto da grama aparece, de 0 a 1.
static func rarear_grama(q: float) -> void:
	_densidade = q
	for m: MultiMesh in _tufos.values():
		m.visible_instance_count = int(m.instance_count * q)


static func ruido() -> Texture2D:
	if not _ruido:
		var f := FastNoiseLite.new()
		f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		f.frequency = 0.022
		f.fractal_octaves = 3
		_ruido = NoiseTexture2D.new()
		_ruido.width = 256
		_ruido.height = 256
		_ruido.seamless = true
		_ruido.noise = f
	return _ruido


static func material(nome: String, valores := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://efeitos/%s.gdshader" % nome)
	for v: String in valores:
		m.set_shader_parameter(v, valores[v])
	return m


static func _placa(tam: Vector2, mat: Material, onde: Vector3) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = tam
	o.mesh = q
	o.material_override = mat
	o.position = onde
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return o


static func janela(x: float, zf: float) -> MeshInstance3D:
	return _placa(Vector2(1.62, 1.22), material("ceu", {"nuvens": ruido(), "dia": Mundo.dia()}), Vector3(x, 1.98, zf + 0.178))


## Duas cortinas ao lado da janela, que o vento mexe de leve.
static func cortinas(x: float, zf: float) -> Array[MeshInstance3D]:
	var l: Array[MeshInstance3D] = []
	for lado: float in [-1.0, 1.0]:
		var o := MeshInstance3D.new()
		var q := PlaneMesh.new()
		q.size = Vector2(0.38, 1.5)
		q.orientation = PlaneMesh.FACE_Z
		q.subdivide_width = 14
		q.subdivide_depth = 8
		o.mesh = q
		o.material_override = material("cortina", {"lado": lado})
		o.position = Vector3(x + lado * 0.86, 1.92, zf + 0.25)
		o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		l.append(o)
	return l


## O sol que entra por uma janela e deita no piso.
static func facho(x: float, zf: float) -> MeshInstance3D:
	var m := SurfaceTool.new()
	m.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Da janela até o chão, com o fim apagado: UV.y é o quanto falta para apagar.
	for l in [-0.81, 0.0, 0.81]:
		var a := Vector3(x + l, 2.55, zf + 0.2)
		var b := Vector3(x + l, 1.4, zf + 0.2)
		var fim := Vector3(-0.9 + l * 0.35, 0, 3.6)
		var p := [a, b, a + fim + Vector3(0, -2.5, 0), b + fim * 0.8 + Vector3(0, -1.35, 0)]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(0, 0), Vector2(1, 0)]
		for i in [0, 1, 2, 2, 1, 3]:
			m.set_uv(uv[i])
			m.add_vertex(p[i])
	var o := MeshInstance3D.new()
	o.mesh = m.commit()
	o.material_override = material("facho")
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.layers = 2
	return o


static func fogo(onde: Vector3) -> Node3D:
	var n := Node3D.new()
	var mat := material("fogo", {"ruido": ruido()})
	for x in [-0.17, 0.0, 0.17]:
		n.add_child(_placa(Vector2(0.24, 0.34 if x == 0.0 else 0.27), mat, Vector3(x, 0, absf(x) * -0.3)))
	n.position = onde
	n.visible = false
	return n


## Estouro de estrelinhas, uma vez só.
static func estrelas(pai: Node3D, onde: Vector3, cor: Color, raio := 0.7) -> void:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.42
	p.mesh = q
	p.material_override = material("estrela")
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.amount = 18
	p.lifetime = 0.9
	p.one_shot = true
	p.explosiveness = 0.85
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = raio
	p.direction = Vector3.UP
	p.spread = 70
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.2
	p.gravity = Vector3(0, -1.6, 0)
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.1
	var c := Curve.new()
	c.add_point(Vector2(0, 0.1))
	c.add_point(Vector2(0.2, 1))
	c.add_point(Vector2(1, 0))
	p.scale_amount_curve = c
	var g := Gradient.new()
	g.colors = PackedColorArray([Color("ffe27a"), cor.lightened(0.35)])
	p.color_initial_ramp = g
	p.position = onde
	p.finished.connect(p.queue_free)
	pai.add_child(p)
	p.emitting = true


## Chuva de confete sobre a sala, uma vez só.
static func confete(pai: Node3D, fundo: float) -> void:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.17, 0.1)
	p.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	p.material_override = m
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.amount = 320
	p.lifetime = 3.4
	p.one_shot = true
	p.explosiveness = 0.55
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(10, 0.6, fundo / 2 - 1)
	p.direction = Vector3.UP
	p.spread = 60
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 2.6
	p.gravity = Vector3(0, -2.6, 0)
	p.damping_min = 0.4
	p.damping_max = 1.0
	p.particle_flag_rotate_y = true
	p.angle_max = 360
	p.angular_velocity_min = -260
	p.angular_velocity_max = 260
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	g.offsets = PackedFloat32Array([0, 0.2, 0.4, 0.6, 0.8])
	g.colors = PackedColorArray([Color("f9c22e"), Color("e5484d"), Color("2f7fe0"), Color("2fb574"), Color("9b5de5")])
	p.color_initial_ramp = g
	p.position = Vector3(Escritorio.CENTRO, 4.2, 0)
	p.finished.connect(p.queue_free)
	p.add_to_group("confete")
	pai.add_child(p)
	p.emitting = true


static func _tufo() -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	for k in 5:
		var a := k * 2.4
		var lado := Vector3(cos(a), 0, sin(a)) * 0.045
		var pe := Vector3(sin(a * 1.7), 0, cos(a * 1.3)) * 0.12
		v.append_array([pe - lado, pe + lado, pe * 1.9 + Vector3(0, 0.26 + 0.05 * (k % 3), 0)])
		uv.append_array([Vector2.ZERO, Vector2.ZERO, Vector2(0, 1)])
	var l := []
	l.resize(Mesh.ARRAY_MAX)
	l[Mesh.ARRAY_VERTEX] = v
	l[Mesh.ARRAY_TEX_UV] = uv
	var n := PackedVector3Array()
	n.resize(v.size())
	n.fill(Vector3.UP)
	l[Mesh.ARRAY_NORMAL] = n
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, l)
	return m


## Grama em volta da sala, só onde a câmera alcança.
## Onde fica cada árvore, moita e pedra de `modelos/pecas.py`, e quanto espaço pede.
const _PLANTAS := [[-12.2, -5.5, 1.9], [21.6, -4.4, 1.5], [-12.6, 3.4, 1.6], [21.8, 5.0, 1.7],
	[-10.6, -1.0, 0.8], [20.2, 0.8, 0.8], [-10.4, 6.4, 0.8], [19.6, -7.2, 0.8], [8.2, 11.4, 0.8], [-6.4, 11.6, 0.8],
	[-9.4, -0.2, 0.5], [21.4, 1.6, 0.5], [-9.2, 7.2, 0.5], [20.8, -6.4, 0.5], [9.4, 12.2, 0.5], [-5.2, 12.4, 0.5]]


static var _jardins := {}
## O jardim sem o que nasceria no meio do piso novo.
static func _fora_da_sala(malha: ArrayMesh, planta: Planta, terraco := Rect2()) -> ArrayMesh:
	var a := malha.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var fica := _PLANTAS.map(func(p: Array) -> bool:
		for k: int in 9:
			var q: Vector2 = Vector2(p[0], p[1]) + (Vector2.from_angle(k * TAU / 8) * p[2] if k else Vector2.ZERO)
			if (planta and planta.cabe(q, 0.0)) or terraco.has_point(q):
				return false
		return true)
	if false not in fica:
		return malha
	if _jardins.has(fica):
		return _jardins[fica]
	var i: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var novo := PackedInt32Array()
	for t in range(0, i.size(), 3):
		var c := (v[i[t]] + v[i[t + 1]] + v[i[t + 2]]) / 3
		var qual := 0
		var menor := INF
		for k in _PLANTAS.size():
			var d: float = Vector2(c.x, c.z).distance_to(Vector2(_PLANTAS[k][0], _PLANTAS[k][1])) / _PLANTAS[k][2]
			if d < menor:
				menor = d
				qual = k
		if fica[qual]:
			novo.append_array([i[t], i[t + 1], i[t + 2]])
	if novo.is_empty():
		return ArrayMesh.new()
	a[Mesh.ARRAY_INDEX] = novo
	var r := ArrayMesh.new()
	r.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Pecas._FORMATO)
	_jardins[fica] = r
	return r


## Sobre o piso de uma sala com obra, ou rente às paredes dela.
static func _na_obra(p: Vector2, planta: Planta) -> bool:
	for d: Vector2 in [Vector2.ZERO, Vector2(0.55, 0), Vector2(-0.55, 0), Vector2(0, 0.55), Vector2(0, -0.55)]:
		if planta.cabe(p + d, 0.0):
			return true
	return false


## `terraco` é o chão do segundo andar: ali não nasce árvore.
static func jardim(fundo: float, mat: Material, planta: Planta = null, estacao := "verao", terraco := Rect2()) -> Node3D:
	var n := Node3D.new()
	var jeito: Dictionary = Estacao.JEITOS[estacao]
	var chao := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(200, 170)
	chao.mesh = plano
	var m := StandardMaterial3D.new()
	m.albedo_color = jeito.chao
	m.roughness = 1
	m.metallic_specular = 0
	chao.material_override = m
	chao.position.y = CHAO
	n.add_child(chao)
	# Um material só das plantas de fora, para a estação e o vento não pegarem nos móveis.
	var das_plantas: ShaderMaterial = mat.duplicate()
	das_plantas.set_shader_parameter("folhagem", jeito.folhas)
	das_plantas.set_shader_parameter("quanto_tingir", jeito.tingir)
	das_plantas.set_shader_parameter("vento", 0.045)
	das_plantas.set_shader_parameter("sem_corte", true)
	das_plantas.set_shader_parameter("sem_corte", true)
	var plantas := Pecas.objeto("jardim", das_plantas)
	n.add_child(plantas)
	if planta or terraco.has_area():
		plantas.mesh = _fora_da_sala(plantas.mesh, planta, terraco)
	var qual: Variant = [fundo, planta.guardar()] if planta else fundo
	if _tufos.size() > 24:
		_tufos.clear()
	if not _tufos.has(qual):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _tufo()
		var g := RandomNumberGenerator.new()
		g.seed = 11
		var l: Array[Transform3D] = []
		var livre := Rect2(-9.1, -fundo / 2 - 0.6, 23.2, fundo + 1.2)
		var fora := Rect2(13, fundo / 2 - Varanda.COMPRIDA - 0.6, 6.0, Varanda.COMPRIDA + 1.2)
		var perto := Rect2(planta.no_mundo(Vector2(planta.limites().position)), Vector2.ZERO).expand(Vector2(Varanda.FIM + planta.direita, -fundo / 2)).grow(0.7) if planta else livre
		while l.size() < 4900:
			var p := Vector2(g.randf_range(-18, 29), g.randf_range(-16, 14))
			# Em manchas, para não virar um tapete igual.
			if not (perto.has_point(p) and _na_obra(p, planta) if planta else livre.has_point(p) or fora.has_point(p)) and sin(p.x * 0.9) + cos(p.y * 1.1 + p.x * 0.4) > g.randf_range(-1.6, 1.0):
				l.append(Transform3D(Basis(Vector3.UP, g.randf() * TAU) * g.randf_range(0.8, 1.5), Vector3(p.x, CHAO, p.y)))
		mm.instance_count = l.size()
		for i in l.size():
			mm.set_instance_transform(i, l[i])
		mm.visible_instance_count = int(mm.instance_count * _densidade)
		_tufos[qual] = mm
	var grama := MultiMeshInstance3D.new()
	grama.multimesh = _tufos[qual]
	grama.material_override = material("grama", {"raiz": jeito.raiz, "ponta": jeito.ponta})
	grama.layers = 2
	chao.layers = 2
	grama.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(grama)
	if jeito.quantos:
		n.add_child(_caindo(jeito.cai, jeito.quantos, fundo))
	return n


## Folhas no outono, pétalas na primavera e neve no inverno, em volta da sala.
static func _caindo(cor: Color, quantos: int, fundo: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.17, 0.12)
	p.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1
	p.material_override = m
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.layers = 2
	p.amount = quantos
	# Só nasce do lado de fora: folha e neve não caem dentro do escritório.
	var dentro := Rect2(-10.4, -fundo / 2 - 1.6, 31.0, fundo + 3.2)
	var g := RandomNumberGenerator.new()
	g.seed = 7
	var pontos := PackedVector3Array()
	while pontos.size() < 600:
		var ponto := Vector2(g.randf_range(-20, 30), g.randf_range(-17, 15))
		if not dentro.has_point(ponto):
			pontos.append(Vector3(ponto.x, g.randf_range(2.4, 3.6), ponto.y))
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	p.emission_points = pontos
	p.lifetime = 5.0
	p.preprocess = 5.0
	p.direction = Vector3.DOWN
	p.spread = 60
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.3
	p.gravity = Vector3(0.05, -0.3, 0)
	p.particle_flag_rotate_y = true
	p.angle_max = 360
	p.angular_velocity_min = -90
	p.angular_velocity_max = 90
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	p.add_to_group("estacao")
	return p
