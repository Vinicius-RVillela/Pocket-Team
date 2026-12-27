class_name Fisica
extends Node3D
## Só no Ultra: bolas de praia que bonecos e bicho chutam, e plantas e luminárias que balançam
## quando alguém passa. Conta própria, sem o motor de física: são poucas coisas.

const _RAIO := 0.2
const _CORES: Array[Color] = [Color("eb5757"), Color("2f80ed"), Color("f2c94c")]

class Bola:
	var no: Node3D
	var onde: Vector2
	var veloz := Vector2.ZERO
	var alto := 0.0
	var sobe := 0.0

var bolas: Array[Bola] = []
## O que balança: {no, tortura: Vector2 (inclinação em x e z), giro: Vector2 (velocidade)}.
var molas: Array[Dictionary] = []
var _mapa: Mapa


func _init(mapa: Mapa, onde_nascem: Array, que_balancam: Array) -> void:
	_mapa = mapa
	for i in onde_nascem.size():
		var b := Bola.new()
		b.onde = mapa.mais_perto(onde_nascem[i])
		b.no = _bola(_CORES[i % _CORES.size()])
		b.no.position = Vector3(b.onde.x, _RAIO, b.onde.y)
		add_child(b.no)
		bolas.append(b)
	for n: Node3D in que_balancam:
		molas.append({"no": n, "tortura": Vector2.ZERO, "giro": Vector2.ZERO})


static func _bola(cor: Color) -> Node3D:
	var no := Node3D.new()
	var malha := SphereMesh.new()
	malha.radius = _RAIO
	malha.height = _RAIO * 2
	malha.radial_segments = 20
	malha.rings = 10
	no.add_child(Mural._peca(malha, QuadroUso.liso(cor, 0.35), Vector3.ZERO))
	# Uma faixa branca, para se ver que ela rola.
	var faixa := TorusMesh.new()
	faixa.inner_radius = _RAIO * 0.86
	faixa.outer_radius = _RAIO * 1.03
	faixa.rings = 24
	faixa.ring_segments = 8
	no.add_child(Mural._peca(faixa, QuadroUso.liso(Color("fdfaf2"), 0.35), Vector3.ZERO))
	return no


## `quem`: onde está cada um que anda, no chão.
func andar(dt: float, quem: Array[Vector2]) -> void:
	for b in bolas:
		for p in quem:
			var d := b.onde - p
			var falta := _RAIO + 0.3 - d.length()
			if falta > 0 and b.alto < 0.5:
				var para := d.normalized() if d.length() > 0.01 else Vector2.RIGHT
				b.veloz = para * clampf(1.2 + falta * 6, 1.2, 3.2)
				if b.alto <= 0.001:
					b.sobe = 1.6
		b.sobe -= 9.8 * dt
		b.alto += b.sobe * dt
		if b.alto <= 0:
			b.alto = 0.0
			# Quica cada vez menos, até parar.
			b.sobe = -b.sobe * 0.55 if b.sobe < -0.6 else 0.0
		var antes := b.onde
		var novo := b.onde + b.veloz * dt
		# Bateu num móvel ou na parede: volta, um eixo de cada vez.
		if not _cabe(Vector2(novo.x, b.onde.y)):
			b.veloz.x *= -0.7
			novo.x = b.onde.x
		if not _cabe(Vector2(novo.x, novo.y)):
			b.veloz.y *= -0.7
			novo.y = b.onde.y
		b.onde = novo
		b.veloz *= exp(-dt * (1.3 if b.alto <= 0.001 else 0.3))
		if b.veloz.length() < 0.04:
			b.veloz = Vector2.ZERO
		b.no.position = Vector3(b.onde.x, _RAIO + b.alto, b.onde.y)
		var andou := b.onde - antes
		if andou.length() > 0.0001:
			b.no.rotate(Vector3(andou.y, 0, -andou.x).normalized(), andou.length() / _RAIO)
	for m in molas:
		var no: Node3D = m.no
		if not is_instance_valid(no):
			continue
		var aqui := Vector2(no.position.x, no.position.z)
		for p in quem:
			var d := aqui - p
			if d.length() < 0.85:
				m.giro += d.normalized() * (0.85 - d.length()) * 5.0 * dt
		# Uma mola que se acalma sozinha.
		m.giro += (-m.tortura * 55.0 - m.giro * 3.0) * dt
		m.tortura = (m.tortura + m.giro * dt).limit_length(0.16)
		no.rotation.x = m.tortura.y
		no.rotation.z = -m.tortura.x


## A bola precisa só do próprio raio, menos que a folga de uma pessoa.
func _cabe(p: Vector2) -> bool:
	if not _mapa.dentro(p):
		return false
	for r: Rect2 in _mapa.moveis():
		if r.grow(_RAIO).has_point(p):
			return false
	return true
