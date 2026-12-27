class_name Pebolim
extends Node3D
## Pebolim de verdade: a bola rola, as hastes correm e giram, e quem faz cinco gols ganha.

signal bateu
signal gol
## Só com um de cada lado: treino sozinho não conta.
signal acabou(vencedor: Personagem, perdedor: Personagem, sofridos: int)

const _COMPRIDO := 0.90
const _LARGO := 0.46
const _GOL := 0.165
const _ALTURA := 0.985
const _CHAO := 0.828
const GOLS := 5
## Do gol do time 0 (z negativo) ao gol do time 1: [time, quantos bonecos, distância entre eles, quanto a haste corre]
const _HASTES := [[0, 1, 0.0, 0.2], [0, 2, 0.36, 0.2], [1, 3, 0.27, 0.13], [0, 5, 0.17, 0.08], [1, 5, 0.17, 0.08], [0, 3, 0.27, 0.13], [1, 2, 0.36, 0.2], [1, 1, 0.0, 0.2]]


class Haste:
	var time: int
	var quantos: int
	var passo: float
	var curso: float
	var z: float
	var desvio := 0.0
	var giro := 0.0
	var chute := 0.0
	## Por quanto tempo esta haste deixa a bola passar: ninguém acerta todas.
	var perdeu := 0.0
	var perto_antes := false
	var no: MeshInstance3D

	## O boneco desta haste mais perto de `x`.
	func perto(x: float) -> float:
		var melhor := INF
		for i in quantos:
			var b := (i - (quantos - 1) / 2.0) * passo + desvio
			if absf(b - x) < absf(melhor - x):
				melhor = b
		return melhor


var placar := [0, 0]
var jogadores: Array[Personagem] = [null, null]
var bola := Vector2.ZERO
var veloz := Vector2.ZERO
var _hastes: Array[Haste] = []
var _no_bola: MeshInstance3D
var _letreiro: Label3D
var _acaso := RandomNumberGenerator.new()
var _espera := 0.0
var _parada := 0.0
var _mats: Array[ShaderMaterial] = []


func _init(mat: Material) -> void:
	add_child(Pecas.objeto("pebolim", mat))
	for c in [Color("2e86de"), Color("e8432e")]:
		_mats.append(Pecas.material({"roupa": c}))
	for i in _HASTES.size():
		var h := Haste.new()
		h.time = _HASTES[i][0]
		h.quantos = _HASTES[i][1]
		h.passo = _HASTES[i][2]
		h.curso = _HASTES[i][3]
		h.z = -0.77 + i * 0.22
		h.no = Pecas.objeto("haste_%d" % h.quantos, _mats[h.time])
		h.no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(h.no)
		_hastes.append(h)
	var s := SphereMesh.new()
	s.radius = 0.042
	s.height = 0.084
	s.radial_segments = 16
	s.rings = 8
	_no_bola = Mural._peca(s, QuadroUso.liso(Color("fff27a"), 0.25), Vector3(0, _CHAO, 0))
	add_child(_no_bola)
	_letreiro = Mural._letreiro("0 x 0", 0.3, 1.6, Color.WHITE, Vector3(0, 1.75, -0.5))
	_letreiro.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_letreiro.outline_size = 16
	_letreiro.outline_modulate = Color("2b2340")
	_letreiro.visible = false
	add_child(_letreiro)
	_mostrar()


func jogando() -> bool:
	return jogadores[0] != null and jogadores[1] != null


## Um lado sem ninguém fica parado: dá para treinar sozinho.
func ocupar(lado: int, p: Personagem) -> void:
	if jogadores[lado] == p:
		return
	if jogadores[lado]:
		jogadores[lado].maos.clear()
	jogadores[lado] = p
	placar = [0, 0]
	_saque(_acaso.randi() % 2)


func _saque(para: int) -> void:
	bola = Vector2(_acaso.randf_range(-0.12, 0.12), 0)
	veloz = Vector2(_acaso.randf_range(-0.35, 0.35), -0.6 if para == 0 else 0.6)
	_espera = 0.7


func andar(dt: float) -> void:
	var alguem := jogadores[0] != null or jogadores[1] != null
	_letreiro.visible = alguem
	if not alguem:
		return
	_letreiro.text = "%d x %d" % placar
	# Passos curtos: num quadro lento a bola não atravessa ninguém.
	var falta := dt
	while falta > 0:
		_passo(minf(falta, 0.012))
		falta -= 0.012
	_mostrar()
	for lado in 2:
		if jogadores[lado]:
			_segurar(lado)


func _passo(dt: float) -> void:
	for h in _hastes:
		h.chute = maxf(h.chute - dt * 4.5, 0)
		h.perdeu = maxf(h.perdeu - dt, 0)
		var chega := absf(bola.y - h.z) < 0.12
		if chega and not h.perto_antes and _acaso.randf() < (0.35 if h.quantos == 1 else 0.55):
			h.perdeu = 0.3
		h.perto_antes = chega
		if not jogadores[h.time]:
			continue
		var frente := 1.0 if h.time == 0 else -1.0
		# Cada um vai atrás da bola, com um pouco de atraso e de erro.
		var erro := sin(Time.get_ticks_msec() * 0.0021 + h.z * 9) * 0.035
		var alvo := clampf(h.desvio + bola.x + erro - h.perto(bola.x), -h.curso, h.curso)
		h.desvio = move_toward(h.desvio, alvo, dt * 0.75)
		# Com a bola atrás, levanta os bonecos para ela passar.
		var atras := (bola.y - h.z) * frente < -0.05 and (bola.y - h.z) * frente > -0.3 and veloz.y * frente > 0
		var giro := 1.1 * frente if atras else 0.0
		h.giro = lerpf(h.giro, giro, 1 - exp(-dt * 14))
	if _espera > 0:
		_espera -= dt
		return
	bola += veloz * dt
	veloz *= 1 - dt * 0.35
	if absf(bola.x) > _LARGO - 0.034:
		bola.x = signf(bola.x) * (_LARGO - 0.034)
		veloz.x *= -0.85
		bateu.emit()
	if absf(bola.y) > _COMPRIDO - 0.03:
		if absf(bola.x) < _GOL:
			_marcar(1 if bola.y < 0 else 0)
			return
		bola.y = signf(bola.y) * (_COMPRIDO - 0.034)
		veloz.y *= -0.85
		bateu.emit()
	for h in _hastes:
		if h.perdeu > 0 or absf(bola.y - h.z) > 0.055 or h.chute > 0.35 or absf(h.giro) > 0.7:
			continue
		if absf(h.perto(bola.x) - bola.x) > 0.07:
			continue
		var frente := 1.0 if h.time == 0 else -1.0
		if jogadores[h.time]:
			h.chute = 1.0
			veloz = Vector2(_acaso.randf_range(-0.6, 0.6), frente * _acaso.randf_range(0.9, 1.9))
			bola.y = h.z + frente * 0.06
		elif veloz.y * (h.z - bola.y) > 0:
			# Sem ninguém na haste, a bola só bate e volta.
			veloz.y *= -0.6
		bateu.emit()
	# Bola parada entre duas hastes: alguém dá um empurrão na mesa.
	_parada = _parada + dt if veloz.length() < 0.16 else 0.0
	if _parada > 0.8:
		_parada = 0
		veloz = Vector2(_acaso.randf_range(-0.5, 0.5), 0.8 if _acaso.randi() % 2 else -0.8)


func _marcar(time: int) -> void:
	placar[time] += 1
	gol.emit()
	var p := jogadores[time]
	if p:
		p.reagir(0.9)
	if placar[time] >= GOLS:
		if p:
			p.reagir(2.2)
		var outro := jogadores[1 - time]
		_letreiro.text = "%d x %d" % placar
		for q in [p, outro]:
			if q:
				q.sair_depois(2.4)
		if p and outro:
			acabou.emit(p, outro, placar[1 - time])
		placar = [0, 0]
	_saque(1 - time)
	_espera = 1.3


func _mostrar() -> void:
	_no_bola.position = Vector3(bola.x, _CHAO, bola.y)
	for h in _hastes:
		var frente := 1.0 if h.time == 0 else -1.0
		# O chute balança a haste para trás e para a frente.
		var g := h.giro - sin(h.chute * TAU) * 1.0 * frente
		# O punho do time 0 fica à esquerda; o do outro, à direita.
		var b := Basis(Vector3.RIGHT, -g) if h.time == 0 else Basis(Vector3.RIGHT, -g) * Basis(Vector3.UP, PI)
		h.no.transform = Transform3D(b, Vector3(h.desvio, _ALTURA, h.z))


## As mãos ficam nas duas hastes mais perto da bola.
func _segurar(lado: int) -> void:
	var p := jogadores[lado]
	if p.em_festa():
		p.maos.clear()
		return
	var minhas := _hastes.filter(func(h: Haste) -> bool: return h.time == lado)
	minhas.sort_custom(func(a: Haste, b: Haste) -> bool: return absf(a.z - bola.y) < absf(b.z - bola.y))
	var l := -1.0 if lado == 0 else 1.0
	var maos: Array[Vector3] = []
	for h: Haste in minhas.slice(0, 2):
		maos.append(to_global(Vector3(l * 0.97 + h.desvio, _ALTURA, h.z)))
	maos.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z < b.z)
	# Quem olha para +x tem a mão esquerda para o fundo da sala.
	if lado == 1:
		maos.reverse()
	p.maos = maos
	p.passo_lado = lerpf(p.passo_lado, (maos[0].z + maos[1].z) / 2 - global_position.z, 0.08)
