class_name Pecas
## Lê os modelos feitos no Blender (`modelos/pecas.py`) e monta as malhas.

const TINTAS := ["#", "pele", "sombra", "rubor", "cabelo", "roupa", "barra", "punho", "manga", "calca", "tenis", "alca", "luz",
	"parede", "piso1", "piso2", "piso3", "fresta", "sofa", "sofa_escuro", "tapete", "tapete_borda", "tapete2", "tapete2_borda", "base", "iris", "fantasma"]
const _FORMATO := Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
const _MASSINHA := preload("res://sala/massinha.gdshader")

## A última cor da paleta: as mechas claras do cabelo. Sem elas, é a cor do próprio cabelo.
const _LUZES := 27
const _IRIS := Color("6b3e22")

static var _dados: PackedByteArray
static var _onde := {}
static var _prontas := {}


static func _abrir() -> void:
	_dados = FileAccess.get_file_as_bytes("res://arte/pecas.bin")
	var n := _dados.decode_u32(0)
	var p := 4 + n
	for item: Array in JSON.parse_string(_dados.slice(4, p).get_string_from_utf8()):
		_onde[item[0]] = [p, int(item[1]), int(item[2])]
		p += int(item[1]) * 36 + int(item[2]) * 4


static func existe(nome: String) -> bool:
	if _onde.is_empty():
		_abrir()
	return _onde.has(nome)


static func _listas(nome: String) -> Array:
	assert(existe(nome), "peça desconhecida: " + nome)
	var p: int = _onde[nome][0]
	var v: int = _onde[nome][1]
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _dados.slice(p, p + v * 12).to_vector3_array()
	a[Mesh.ARRAY_NORMAL] = _dados.slice(p + v * 12, p + v * 24).to_vector3_array()
	a[Mesh.ARRAY_TEX_UV] = _dados.slice(p + v * 24, p + v * 32).to_vector2_array()
	a[Mesh.ARRAY_CUSTOM0] = _dados.slice(p + v * 32, p + v * 36)
	var i := _dados.slice(p + v * 36, p + v * 36 + int(_onde[nome][2]) * 4).to_int32_array()
	# O Godot vê a frente do triângulo no sentido contrário ao do Blender.
	i.reverse()
	a[Mesh.ARRAY_INDEX] = i
	return a


static func malha(nome: String) -> ArrayMesh:
	if not _prontas.has(nome):
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _listas(nome), [], {}, _FORMATO)
		_prontas[nome] = m
	return _prontas[nome]


## Junta peças numa malha só, cada uma presa a um osso: um boneco inteiro sai num desenho.
static func juntas(partes: Array) -> ArrayMesh:
	var tudo := []
	tudo.resize(Mesh.ARRAY_MAX)
	var ossos := PackedInt32Array()
	for parte: Array in partes:
		var a := _listas(parte[1])
		var v: int = a[Mesh.ARRAY_VERTEX].size()
		var o := PackedInt32Array()
		o.resize(v * 4)
		o.fill(parte[0])
		ossos.append_array(o)
		if tudo[Mesh.ARRAY_VERTEX] == null:
			tudo = a
			continue
		var base: int = tudo[Mesh.ARRAY_VERTEX].size()
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for k in idx.size():
			idx[k] += base
		a[Mesh.ARRAY_INDEX] = idx
		for c in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_INDEX]:
			tudo[c].append_array(a[c])
	var pesos := PackedFloat32Array()
	pesos.resize(ossos.size())
	pesos.fill(0.25)
	tudo[Mesh.ARRAY_BONES] = ossos
	tudo[Mesh.ARRAY_WEIGHTS] = pesos
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tudo, [], {}, _FORMATO)
	return m


## `cores` diz a cor de cada tinta; alfa zero esconde a parte.
static func material(cores: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _MASSINHA
	var p := PackedColorArray()
	p.resize(_LUZES + 1)
	p.fill(Color.WHITE)
	p[TINTAS.find("iris")] = _IRIS
	for nome: String in cores:
		if nome != "luzes":
			p[TINTAS.find(nome)] = cores[nome]
	p[_LUZES] = cores.get("luzes", p[TINTAS.find("cabelo")])
	m.set_shader_parameter("paleta", p)
	return m


static func objeto(nome: String, mat: Material) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = malha(nome)
	o.material_override = mat
	return o
