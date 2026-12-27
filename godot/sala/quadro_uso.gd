class_name QuadroUso
extends Node3D
## Quadro branco de rodinhas: uma barra por agente da sala, com o gasto da semana.

const LARGO := 2.3
const ALTO := 1.12
const _MAXIMO := 5
const _BASE := -0.3
const _CHEIA := 0.52
var _antes := 0
var _face := Node3D.new()
var _barras := {}
var _titulo: Label3D
var _vazio: Label3D
var _medidor: MeshInstance3D
var _nomes: Array[Label3D] = []


static func liso(cor: Color, aspero := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	m.roughness = aspero
	return m


static func bloco(tam: Vector3, cor: Color, onde: Vector3, sombra := false) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = tam
	var m := Mural._peca(b, liso(cor), onde)
	if sombra:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return m


func _init() -> void:
	for l in [-1.0, 1.0]:
		add_child(bloco(Vector3(0.07, 1.1, 0.07), Color("e9e4f2"), Vector3(l * 0.95, 0.55, -0.08), true))
		add_child(bloco(Vector3(0.09, 0.07, 0.62), Color("e9e4f2"), Vector3(l * 0.95, 0.12, 0)))
		for z in [-0.26, 0.26]:
			var r := CylinderMesh.new()
			r.top_radius = 0.07
			r.bottom_radius = 0.07
			r.height = 0.05
			r.radial_segments = 14
			r.rings = 1
			var roda := Mural._peca(r, liso(Color("3a3354")), Vector3(l * 0.95, 0.07, z))
			roda.rotation.z = PI / 2
			add_child(roda)
	_face.position = Vector3(0, 0.84, 0.05)
	_face.rotation.x = -0.3
	add_child(_face)
	_face.add_child(bloco(Vector3(LARGO, ALTO, 0.05), Color("8d86a3"), Vector3(0, 0, -0.03), true))
	_face.add_child(bloco(Vector3(LARGO - 0.09, ALTO - 0.09, 0.02), Color("fbfaff"), Vector3.ZERO))
	_face.add_child(bloco(Vector3(0.7, 0.04, 0.09), Color("8d86a3"), Vector3(0, -ALTO / 2, 0.04)))
	_titulo = Mural._letreiro("Uso da equipe", 0.15, 2.1, Color("4b4166"), Vector3(0, 0.43, 0.014))
	_vazio = Mural._letreiro("Sem gasto nesta semana", 0.12, 2.1, Color("6b6183"), Vector3(0, 0.04, 0.014))
	_face.add_child(_titulo)
	_face.add_child(_vazio)
	_face.add_child(bloco(Vector3(LARGO - 0.3, 0.012, 0.004), Color("cfc6e2"), Vector3(0, _BASE, 0.012)))
	var q := QuadMesh.new()
	_medidor = Mural._peca(q, liso(Color("1e8553")), Vector3.ZERO)
	_face.add_child(_medidor)


## `agentes`: [{nome, valor, cor}], do que mais gastou para o que menos gastou.
func mostrar(agentes: Array, limite: Variant, trabalhando: int) -> void:
	var agora := hash([agentes, limite, trabalhando])
	if agora == _antes:
		return
	_antes = agora
	_titulo.text = "Uso: %d trabalhando" % trabalhando if trabalhando else "Uso da equipe"
	var lista := agentes.filter(func(a: Dictionary) -> bool: return a.valor > 0).slice(0, _MAXIMO)
	_vazio.visible = lista.is_empty()
	for n in _nomes:
		n.queue_free()
	_nomes.clear()
	var velhas := _barras
	_barras = {}
	var maior: float = lista.reduce(func(m: float, a: Dictionary) -> float: return maxf(m, a.valor), 0.0)
	var passo := (LARGO - 0.3) / maxf(lista.size(), 1)
	var letra := 1.0
	for i in lista.size():
		var a: Dictionary = lista[i]
		var alto := maxf(_CHEIA * a.valor / maior, 0.02)
		var x := (i - (lista.size() - 1) / 2.0) * passo
		var b: MeshInstance3D = velhas.get(a.id)
		if b:
			velhas.erase(a.id)
		else:
			b = bloco(Vector3(0.24, 1, 0.03), a.cor, Vector3(x, _BASE, 0.02))
			b.scale.y = 0.001
			_face.add_child(b)
		(b.material_override as StandardMaterial3D).albedo_color = a.cor
		_barras[a.id] = b
		if is_inside_tree():
			var t := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			t.tween_property(b, "scale:y", alto, 0.6)
			t.tween_property(b, "position", Vector3(x, _BASE + alto / 2, 0.02), 0.6)
		else:
			b.scale.y = alto
			b.position = Vector3(x, _BASE + alto / 2, 0.02)
		var n := Mural._letreiro(Estado.curto(a.nome, 12), 0.085, passo * 0.98, Color("4b4166"), Vector3(x, _BASE - 0.065, 0.014))
		# Letra menor se for preciso, para um nome não encostar no outro. Todos do mesmo tamanho.
		letra = minf(letra, minf(n.pixel_size, passo * 0.92 / n.font.get_string_size(n.text, 0, -1, 48).x))
		_nomes.append(n)
		for m in _nomes:
			m.pixel_size = letra
		_face.add_child(n)
	for v: MeshInstance3D in velhas.values():
		v.queue_free()
	# A faixa de baixo é o limite de 5 horas.
	_medidor.visible = limite != null
	if limite != null:
		var k := clampf(limite, 0.01, 1)
		var largo := LARGO - 0.3
		(_medidor.mesh as QuadMesh).size = Vector2(largo * k, 0.07)
		_medidor.position = Vector3(-largo * (1 - k) / 2, -0.445, 0.014)
		(_medidor.material_override as StandardMaterial3D).albedo_color = Color("d93f1a") if k >= 0.9 else (Color("f9a51e") if k >= 0.7 else Color("1e8553"))


func barras() -> int:
	return _barras.size()
