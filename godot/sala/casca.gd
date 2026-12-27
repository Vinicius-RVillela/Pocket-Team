class_name Casca
extends Node3D
## Paredes, piso e base de uma sala com obra, montados na hora a partir da planta.
## Sala sem obra continua com as peças prontas do Blender.

const ALTA := 3.05
const BAIXA := 0.95
const MURETA := 0.36
const GROSSA := 0.3
## Pontos por metro no mapa de sombras do piso.
const _FINO := 4
const _CREME := Color("fff6e9")
const _MADEIRA := Color("de9650")
const _BASE := Color("6c4a8c")

var planta: Planta
var piso := ShaderMaterial.new()
var _parede: Color
var _cores: Array[Color]
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _uv := PackedVector2Array()
var _c := PackedByteArray()
var _i := PackedInt32Array()


func _init(p: Planta, mat: Material, parede: Color, chao: Color) -> void:
	planta = p
	_parede = parede
	for m in p.muros():
		_erguer(m)
	_base()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_TEX_UV] = _uv
	a[Mesh.ARRAY_CUSTOM0] = _c
	a[Mesh.ARRAY_INDEX] = _i
	var malha := ArrayMesh.new()
	malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Pecas._FORMATO)
	var o := MeshInstance3D.new()
	o.mesh = malha
	o.material_override = mat
	add_child(o)
	_assoalho(chao)


## Alta só no fundo, e só se não tapar outro pedaço da sala; as outras deixam ver lá dentro.
static func altura(p: Planta, m: Planta.Muro) -> float:
	if m.para.y < 0:
		return MURETA
	if m.para.y == 0:
		return BAIXA
	if p.do_fundo(m):
		return ALTA
	for k in range(1, 7):
		for t: float in [0.15, 0.5, 0.85]:
			if p.tem(m.a.lerp(m.b, t) + Vector2(0, k - 0.45)):
				return BAIXA
	return ALTA


static func _saida(d: Vector2i) -> Vector2:
	# No mundo, o z cresce para a frente: o contrário do v.
	return Vector2(d.x, -d.y).normalized()


## A quina por onde duas paredes se encontram, para cada metro de grossura.
static func _quina(a: Vector2, b: Vector2) -> Vector2:
	return (a + b) / maxf(1 + a.dot(b), 0.3)


func _erguer(m: Planta.Muro) -> void:
	var alt := altura(planta, m)
	var fora := _saida(m.para)
	var ini := _quina(fora, _saida(m.antes))
	var fim := _quina(fora, _saida(m.depois))
	# Um trecho para cada cor, e a passagem para a varanda cortada na parede da direita.
	var trechos := []
	var passo := (m.b - m.a) / m.partes.size()
	for i in m.partes.size():
		var cor: Color = Escritorio.PAREDES[planta.paredes[m.partes[i]] % Escritorio.PAREDES.size()] if planta.paredes.has(m.partes[i]) else _parede
		var b := planta.no_mundo(m.a + passo * (i + 1))
		if trechos and trechos[-1][2] == cor:
			trechos[-1][1] = b
		else:
			trechos.append([planta.no_mundo(m.a + passo * i), b, cor])
	var pontas := [planta.no_mundo(m.a), planta.no_mundo(m.b)]
	var porta := []
	if planta.da_direita(m):
		var meio := planta.prof / 2 + Varanda.PORTA
		porta = [meio + Varanda.MEIA_PORTA, meio - Varanda.MEIA_PORTA]
		var cortados := []
		for t: Array in trechos:
			if t[0].y > porta[0]:
				cortados.append([t[0], Vector2(t[1].x, maxf(t[1].y, porta[0])), t[2]])
			if t[1].y < porta[1]:
				cortados.append([Vector2(t[0].x, minf(t[0].y, porta[1])), t[1], t[2]])
		trechos = cortados
	for t: Array in trechos:
		var i: Vector2 = ini if t[0].is_equal_approx(pontas[0]) else fora
		var f: Vector2 = fim if t[1].is_equal_approx(pontas[1]) else fora
		_perfil(t[0], t[1], i, f, fora, [Vector2(0, -0.05), Vector2(GROSSA, -0.05), Vector2(GROSSA, alt - 0.05), Vector2(0, alt - 0.05)], t[2], [0.0, 0.4, 1.0])
	var faixas := [[pontas[0], pontas[1], ini, fim]]
	if porta:
		faixas = [[pontas[0], Vector2(pontas[0].x, porta[0]), ini, fora], [Vector2(pontas[0].x, porta[1]), pontas[1], fora, fim]]
		for z: float in porta:
			var x: float = pontas[0].x
			_perfil(Vector2(x, z + 0.07), Vector2(x, z - 0.07), fora, fora, fora, _redondo(-0.04, GROSSA + 0.04, 0, 1.05), _CREME, [0.0, 1.0])
		_perfil(Vector2(pontas[0].x, porta[0]), Vector2(pontas[0].x, porta[1]), fora, fora, fora, _redondo(-0.15, 0.47, -0.075, 0.005), _MADEIRA, [0.0, 1.0])
	for x: Array in faixas:
		var g := 0.09 if alt == ALTA else 0.08
		_perfil(x[0], x[1], x[2], x[3], fora, _redondo(-0.07, GROSSA + 0.07, alt - g, alt + g), _CREME, [0.0, 1.0])
		if alt == ALTA:
			_perfil(x[0], x[1], x[2], x[3], fora, _redondo(-0.085, 0.01, 0, 0.22), _CREME, [0.0, 1.0])


## Um retângulo de quinas tiradas: [para fora, altura].
static func _redondo(a: float, b: float, baixo: float, alto: float) -> Array:
	var r := minf(0.05, minf(b - a, alto - baixo) * 0.4)
	return [Vector2(a + r, baixo), Vector2(b - r, baixo), Vector2(b, baixo + r), Vector2(b, alto - r), Vector2(b - r, alto), Vector2(a + r, alto), Vector2(a, alto - r), Vector2(a, baixo + r)]


## Estica um corte de parede de `a` até `b`. `ini` e `fim` dizem como cada ponta se junta à vizinha.
func _perfil(a: Vector2, b: Vector2, ini: Vector2, fim: Vector2, fora: Vector2, corte: Array, cor: Color, alturas: Array) -> void:
	var ponto := func(p: Vector2, q: Vector2, o: Vector2) -> Vector3: return Vector3(p.x + q.x * o.x, o.y, p.y + q.y * o.x)
	for k in corte.size():
		var de: Vector2 = corte[k]
		var ate: Vector2 = corte[(k + 1) % corte.size()]
		var n2 := Vector2(ate.y - de.y, de.x - ate.x).normalized()
		var n := Vector3(fora.x * n2.x, n2.y, fora.y * n2.x)
		for j in alturas.size() - 1:
			var p := de.lerp(ate, alturas[j])
			var q := de.lerp(ate, alturas[j + 1])
			_face([ponto.call(a, ini, p), ponto.call(b, fim, p), ponto.call(b, fim, q), ponto.call(a, ini, q)], n, cor)
	# As tampas aparecem onde a vizinha é mais baixa.
	var ao_longo := (b - a).normalized()
	for ponta: Array in [[a, ini, -1.0], [b, fim, 1.0]]:
		var l := []
		for o: Vector2 in corte:
			l.append(ponto.call(ponta[0], ponta[1], o))
		_face(l, Vector3(ao_longo.x, 0, ao_longo.y) * ponta[2], cor)


## Uma face convexa. O sentido dos pontos é acertado pela normal.
func _face(l: Array, n: Vector3, cor: Color, luz := true) -> void:
	var k := _v.size()
	for p: Vector3 in l:
		_v.append(p)
		_n.append(n)
		_uv.append(Vector2(0, 0.85))
		_c.append_array([cor.r8, cor.g8, cor.b8, roundi(lerpf(0.5, 1.0, clampf(p.y / 0.7, 0, 1)) * 255) if luz else 255])
	# O Godot vê a frente do triângulo no sentido dos ponteiros do relógio.
	var direto: bool = (l[1] - l[0]).cross(l[2] - l[0]).dot(n) < 0
	for j in range(1, l.size() - 1):
		_i.append_array([k, k + j, k + j + 1] if direto else [k, k + j + 1, k + j])


## A laje roxa que aparece em volta e embaixo do piso.
func _base() -> void:
	var volta := PackedVector2Array()
	for m in planta.muros():
		volta.append(planta.no_mundo(m.a))
	for forma in Geometry2D.offset_polygon(volta, 0.45, Geometry2D.JOIN_MITER):
		var t := Geometry2D.triangulate_polygon(forma)
		for i in range(0, t.size(), 3):
			_face([_alto(forma[t[i]]), _alto(forma[t[i + 1]]), _alto(forma[t[i + 2]])], Vector3.UP, _BASE, false)
		var sentido := -1.0 if Geometry2D.is_polygon_clockwise(forma) else 1.0
		for i in forma.size():
			var a := forma[i]
			var b := forma[(i + 1) % forma.size()]
			var n := (b - a).orthogonal().normalized() * sentido
			# Orthogonal, com o y para baixo, pode apontar para dentro: confere.
			if Geometry2D.is_point_in_polygon((a + b) / 2 + n * 0.02, forma):
				n = -n
			_face([_alto(a), _alto(b), _alto(b) + Vector3(0, -0.62, 0), _alto(a) + Vector3(0, -0.62, 0)], Vector3(n.x, 0, n.y), _BASE, false)


func _alto(p: Vector2) -> Vector3:
	return Vector3(p.x, -0.07, p.y)


func _assoalho(cor: Color) -> void:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var por := func(l: Array) -> void:
		# Do teto, a volta contrária à da planta é a que o Godot desenha.
		for j in range(1, l.size() - 1):
			for p: Vector2 in [l[0], l[j + 1], l[j]]:
				var q := planta.no_mundo(p)
				v.append(Vector3(q.x, 0, q.y))
				uv.append(p)
				uv2.append(Vector2(q.x + 60, q.y + 60))
	por.call([Vector2(0, 0), Vector2(planta.largura(), 0), Vector2(planta.largura(), planta.linhas), Vector2(0, planta.linhas)])
	for g: Array in Planta._grupos(Planta._em_linhas(planta.chao)):
		var o := Vector2(g[0], g[1])
		if g[3] == Planta.CHEIO:
			por.call([o, o + Vector2(g[2], 0), o + Vector2(g[2], 1), o + Vector2(0, 1)])
			continue
		for k in g[2]:
			for i in 4:
				if g[3] >> i & 1:
					por.call([o + Vector2(k + 0.5, 0.5), o + Vector2(k, 0) + Planta._CANTOS[i][0], o + Vector2(k, 0) + Planta._CANTOS[i][1]])
	var n := PackedVector3Array()
	n.resize(v.size())
	n.fill(Vector3.UP)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	var malha := ArrayMesh.new()
	malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var r := planta.limites()
	var img := Image.create_empty(r.size.x, r.size.y, false, Image.FORMAT_RGB8)
	img.fill(cor)
	for c: Vector2i in planta.pisos:
		if r.has_point(c):
			img.set_pixelv(c - r.position, Escritorio.PISOS[planta.pisos[c] % Escritorio.PISOS.size()])
	piso.shader = preload("res://sala/piso.gdshader")
	piso.set_shader_parameter("cores", ImageTexture.create_from_image(img))
	piso.set_shader_parameter("comeco", Vector2(r.position))
	piso.set_shader_parameter("tamanho", Vector2(r.size))
	var o := MeshInstance3D.new()
	o.mesh = malha
	o.material_override = piso
	# A camada 2 não entra no reflexo do piso.
	o.layers = 2
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(o)


## O escurinho do piso ao pé das paredes e dos móveis: `moveis` são retângulos no chão da sala.
func sombrear(moveis: Array[Rect2]) -> void:
	var r := planta.limites()
	var w := r.size.x * _FINO
	var h := r.size.y * _FINO
	var luz := PackedByteArray()
	luz.resize(w * h)
	luz.fill(255)
	var marcar := func(caixa: Rect2, alcance: float, escuro: float, longe: Callable) -> void:
		var a := Vector2i(((caixa.position - Vector2.ONE * alcance - Vector2(r.position)) * _FINO).floor()).clamp(Vector2i.ZERO, Vector2i(w, h))
		var b := Vector2i(((caixa.end + Vector2.ONE * alcance - Vector2(r.position)) * _FINO).ceil()).clamp(Vector2i.ZERO, Vector2i(w, h))
		for y in range(a.y, b.y):
			for x in range(a.x, b.x):
				var d: float = longe.call(Vector2(x + 0.5, y + 0.5) / _FINO + Vector2(r.position))
				if d < alcance:
					var k := d / alcance
					luz[y * w + x] = mini(luz[y * w + x], roundi(lerpf(escuro, 1.0, k * (2 - k)) * 255))
	for m in planta.muros():
		var alt := altura(planta, m)
		marcar.call(Rect2(m.a, Vector2.ZERO).expand(m.b), 0.4 + alt * 0.25, 0.62 if alt < 1 else 0.5, func(p: Vector2) -> float:
			return Geometry2D.get_closest_point_to_segment(p, m.a, m.b).distance_to(p))
	for q in moveis:
		var a := planta.na_planta(q.position)
		var caixa := Rect2(a, Vector2.ZERO).expand(planta.na_planta(q.end))
		marcar.call(caixa, 0.45, 0.6, func(p: Vector2) -> float: return p.distance_to(p.clamp(caixa.position, caixa.end)))
	piso.set_shader_parameter("sombra", ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_L8, luz)))
