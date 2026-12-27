class_name Varanda
extends Node3D
## A área externa: churrasqueira, rede, mesinha e o posto do detetive com a lixeira. A origem é a borda da frente da sala.

const COMECO := 13.8
const FIM := 18.3
const COMPRIDA := 9.2
## O meio da passagem e metade da largura dela, contando da borda da frente.
const PORTA := -4.15
const MEIA_PORTA := 0.8
const REDE := Vector2(17.15, -6.3)
const GANCHO := 1.42
const CHURRASQUEIRA := Vector2(15.75, -8.55)
const LIXEIRA := Vector2(17.2, -1.15)
const MESA := Vector2(15.3, -1.35)
const MESINHA := Vector2(15.2, -6.05)

var lugares: Array[Mapa.Lugar] = []
var na_rede: Mapa.Lugar
var na_churrasqueira: Mapa.Lugar
var na_lixeira: Mapa.Lugar
var no_posto: Mapa.Lugar
## Chove ou neva: ninguém descansa aqui fora.
var molhada := false
## A tampa fica aberta enquanto a tela da lixeira está aberta.
var escancarar := false
var _rede: MeshInstance3D
var _tampa: MeshInstance3D
var _papel: MeshInstance3D
var _brasa: Node3D
var _tempo := 0.0
var _balanco := 0.0
var _abertura := 0.0
var _abrir_ate := 0.0
var _voo := -1.0
var _de := Vector3.ZERO
var _assando := 0.0


## `recuo` é quanto a parede da direita andou: a varanda vai junto.
func _init(mat: Material, fr: float, recuo := 0.0, com_escada := false) -> void:
	position = Vector3(recuo, 0, fr)
	var base := Pecas.objeto("varanda", mat)
	add_child(base)
	if com_escada:
		_abrir_grade(base)
	_rede = _por("rede", mat, Vector3(REDE.x, GANCHO, REDE.y))
	_por("churrasqueira", mat, Vector3(CHURRASQUEIRA.x, 0, CHURRASQUEIRA.y))
	_por("mesa_detetive", mat, Vector3(MESA.x, 0, MESA.y))
	_por("lixeira", mat, Vector3(LIXEIRA.x, 0, LIXEIRA.y))
	_tampa = _por("lixeira_tampa", mat, Vector3(LIXEIRA.x, 0.95, LIXEIRA.y - 0.45))
	_papel = _por("bolinha_de_papel", mat, Vector3.ZERO)
	_papel.visible = false
	var placa := Node3D.new()
	placa.position = Vector3(LIXEIRA.x, 0.3, LIXEIRA.y + 0.46)
	placa.rotation.x = -0.1
	add_child(placa)
	placa.add_child(Mural._letreiro("Lixeira", 0.13, 0.7, Color.WHITE, Vector3.ZERO))
	_brasa = Efeitos.fogo(Vector3(CHURRASQUEIRA.x + 0.1, 1.0, CHURRASQUEIRA.y))
	_brasa.visible = false
	add_child(_brasa)
	na_rede = _lugar(REDE, 0, "balançando na rede", true, "rede", fr)
	na_churrasqueira = _lugar(CHURRASQUEIRA + Vector2(0, 1.2), PI, "cuidando do churrasco", false, "churrasco", fr)
	_lugar(MESINHA + Vector2(-0.78, 0), PI / 2, "batendo papo na varanda", true, "", fr)
	_lugar(MESINHA + Vector2(0.78, 0), -PI / 2, "tomando um ar na varanda", true, "celular", fr)
	na_lixeira = Mapa.Lugar.new(LIXEIRA + Vector2(0, fr - 1.42), 0, "jogando fora")
	no_posto = Mapa.Lugar.new(MESA + Vector2(0, fr - 0.85), 0, "de olho no que chega")
	no_posto.acao = "lupa"
	for l: Mapa.Lugar in lugares + [na_lixeira, no_posto]:
		l.onde.x += recuo


## Com o segundo andar, a grade da direita abre um vão para a escada não passar por dentro dela:
## sai a grade inteira do modelo e voltam os dois trechos.
func _abrir_grade(base: MeshInstance3D) -> void:
	var a := base.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var i: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var fica := PackedInt32Array()
	for t in range(0, i.size(), 3):
		var da_grade := true
		for k in 3:
			var p := v[i[t + k]]
			da_grade = da_grade and p.x > FIM - 0.2 and p.y > -0.001
		if not da_grade:
			fica.append_array([i[t], i[t + 1], i[t + 2]])
	a[Mesh.ARRAY_INDEX] = fica
	var malha := ArrayMesh.new()
	malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Pecas._FORMATO)
	base.mesh = malha
	var x := FIM - 0.07
	var claro := Color("fdfaf2")
	var vao := AndarDeCima.ESCADA.y
	for trecho: Array in [[-COMPRIDA - 0.03, vao - 0.75], [vao + 0.75, 0.0]]:
		var meio: float = (trecho[0] + trecho[1]) / 2
		var longo: float = trecho[1] - trecho[0]
		for alto: Array in [[0.92, 0.2, 0.09], [0.58, 0.05, 0.07], [0.3, 0.05, 0.07]]:
			add_child(QuadroUso.bloco(Vector3(alto[1], alto[2], longo), claro, Vector3(x, alto[0], meio), true))
	for z: float in [-0.1, -2.4, vao + 0.8, vao - 0.8, -4.7, -7.0, -9.1]:
		add_child(QuadroUso.bloco(Vector3(0.13, 0.94, 0.13), claro, Vector3(x, 0.42, z), true))


func _por(nome: String, mat: Material, onde: Vector3) -> MeshInstance3D:
	var o := Pecas.objeto(nome, mat)
	o.position = onde
	add_child(o)
	return o


func _lugar(o: Vector2, direcao: float, fazendo: String, sentado: bool, acao: String, fr: float) -> Mapa.Lugar:
	var l := Mapa.Lugar.new(o + Vector2(0, fr), direcao, fazendo, sentado)
	l.acao = acao
	lugares.append(l)
	return l


## A parede com a passagem, o que há fora da varanda e os móveis dela.
static func ocupar(mapa: Mapa, fundo: float, x := 0.0) -> void:
	var fr := fundo / 2
	var a := fr + PORTA - MEIA_PORTA
	var b := fr + PORTA + MEIA_PORTA
	mapa.ocupar(x + 13.65, (a - fr) / 2, 0.3, a + fr)
	mapa.ocupar(x + 13.65, (b + fr) / 2, 0.3, fr - b)
	if fundo > COMPRIDA:
		mapa.ocupar(x + (COMECO + FIM) / 2, (-fr + fr - COMPRIDA) / 2, FIM - COMECO, fundo - COMPRIDA)
	mapa.ocupar(x + REDE.x, fr + REDE.y, 0.9, 3.9)
	mapa.ocupar(x + CHURRASQUEIRA.x, fr + CHURRASQUEIRA.y, 1.7, 0.95)
	mapa.ocupar(x + LIXEIRA.x, fr + LIXEIRA.y, 0.9, 0.9)
	mapa.ocupar(x + MESA.x, fr + MESA.y, 1.8, 0.86)
	mapa.ocupar(x + MESINHA.x, fr + MESINHA.y, 0.6, 0.6)
	mapa.ocupar(x + 14.05, fr - 8.8, 0.1, 0.1)


## Abre a tampa por um instante e, com `de`, uma bolinha de papel voa de lá para dentro.
func jogar(de := Vector3.INF) -> void:
	_abrir_ate = _tempo + 1.5
	if de.is_finite():
		_de = de - position
		_voo = 0.0


func aberta() -> bool:
	return _abertura > 0.5


## Poças no deque: aparecem com a chuva e secam devagar quando ela passa.
var _pocas: Array[MeshInstance3D] = []
var _molhado := 0.0


func _empocar(dt: float) -> void:
	_molhado = move_toward(_molhado, 1.0 if molhada else 0.0, dt * (0.6 if molhada else 0.05))
	if _pocas.is_empty():
		if _molhado <= 0.0:
			return
		var mat := Efeitos.material("poca")
		for v: Array in [[Vector3(14.7, 0.02, -7.6), 1.5, 0.9], [Vector3(17.3, 0.02, -5.4), 1.1, 0.8], [Vector3(15.4, 0.02, -2.6), 1.9, 1.2], [Vector3(17.0, 0.02, -0.9), 1.0, 0.7]]:
			var o := MeshInstance3D.new()
			var q := PlaneMesh.new()
			q.size = Vector2(v[1], v[2])
			o.mesh = q
			o.material_override = mat
			o.position = v[0]
			o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(o)
			_pocas.append(o)
	for o in _pocas:
		o.visible = _molhado > 0.0
	var m := _pocas[0].material_override as ShaderMaterial
	m.set_shader_parameter("molhado", _molhado)
	m.set_shader_parameter("pingando", 1.0 if molhada else 0.0)


func andar(dt: float, na_rede_agora: Personagem, no_fogo: Personagem) -> void:
	_tempo += dt
	_empocar(dt)
	_balanco = lerpf(_balanco, 0.17 if na_rede_agora else 0.02, 1 - exp(-dt * 1.5))
	var giro := sin(_tempo * 1.7) * _balanco
	_rede.rotation.z = giro
	if na_rede_agora:
		na_rede_agora.balanco = giro
	_brasa.visible = no_fogo != null
	_assando = _assando + dt if no_fogo else 0.0
	if _assando > 7 and no_fogo.lanche.is_empty():
		# Pronto: leva o seu espeto.
		no_fogo.pegar_lanche("mao_espeto")
		no_fogo.sair()
	var alvo := 1.0 if escancarar or _tempo < _abrir_ate else 0.0
	if absf(alvo - _abertura) > 0.001:
		_abertura = lerpf(_abertura, alvo, 1 - exp(-dt * 10))
		_tampa.rotation.x = -1.75 * _abertura
	if _voo >= 0:
		_voo += dt * 1.6
		var boca := Vector3(LIXEIRA.x, 0.75, LIXEIRA.y)
		var t := clampf(_voo, 0, 1)
		_papel.visible = _voo < 1
		_papel.position = _de.lerp(boca, t) + Vector3(0, sin(t * PI) * 0.6, 0)
		_papel.rotation = Vector3(t * 7, t * 4, 0)
		if _voo >= 1:
			_voo = -1
