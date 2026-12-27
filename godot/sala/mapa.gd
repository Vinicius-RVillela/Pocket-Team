class_name Mapa
## Planta da sala, para os personagens desviarem dos móveis. O chão é x e z (aqui, y).

const PASSO := 0.25
const FOLGA := 0.32
var largura: float
var fundo: float
## O meio da sala no x.
var meio: float
## O meio no z: zero, fora do segundo andar.
var meio_z := 0.0
var _colunas: int
var _linhas: int
var _moveis: Array[Rect2] = []
## O chão de uma sala com obra; nada, a sala é um retângulo.
var planta: Planta
var _canto: Vector2
## Os pontos da grade em que dá para pisar, feito na primeira vez que alguém anda.
var _livres := PackedByteArray()


## Um lugar onde alguém pode ficar, olhando para `direcao`.
class Lugar:
	var onde: Vector2
	var direcao: float
	var sentado: bool
	var fazendo: String
	## O que o corpo faz ali: "ler", "regar", "geladeira"…
	var acao := ""
	## 0 é o térreo; 1, o segundo andar.
	var nivel := 0

	func _init(o: Vector2, d: float, f := "", s := false) -> void:
		onde = o
		direcao = d
		fazendo = f
		sentado = s


func _init(l: float, f: float, m := 0.0, p: Planta = null, mz := 0.0) -> void:
	meio_z = mz
	largura = l
	meio = m
	fundo = f
	planta = p
	_canto = Vector2(m - l / 2, mz - f / 2)
	var area := Vector2(l, f)
	if p:
		# A mesma grade, com mais colunas à esquerda e linhas à frente.
		var r := p.limites()
		_canto.x += r.position.x
		area += Vector2(-r.position)
	_colunas = int(area.x / PASSO) + 1
	_linhas = int(area.y / PASSO) + 1


func ocupar(x: float, z: float, larg: float, prof: float) -> void:
	_moveis.append(Rect2(x - larg / 2, z - prof / 2, larg, prof).grow(FOLGA))
	_livres.clear()


## Os móveis como são, sem a folga em volta.
func moveis() -> Array[Rect2]:
	var l: Array[Rect2] = []
	for m in _moveis:
		l.append(m.grow(-FOLGA))
	return l


## Verdadeiro se `p` está sobre o piso, mesmo que em cima de um móvel.
func dentro(p: Vector2) -> bool:
	return planta.cabe(p, 0.05) if planta else absf(p.x - meio) < largura / 2 and absf(p.y - meio_z) < fundo / 2


func livre(p: Vector2) -> bool:
	if planta:
		if not planta.cabe(p, FOLGA):
			return false
	elif absf(p.x - meio) > largura / 2 - FOLGA or absf(p.y - meio_z) > fundo / 2 - FOLGA:
		return false
	for m in _moveis:
		if m.has_point(p):
			return false
	return true


func _centro(i: int) -> Vector2:
	@warning_ignore("integer_division")
	return Vector2((i % _colunas) * PASSO + _canto.x, (i / _colunas) * PASSO + _canto.y)


func _pisa(i: int) -> bool:
	if _livres.is_empty():
		_livres.resize(_colunas * _linhas)
		for k in _livres.size():
			_livres[k] = 1 if livre(_centro(k)) else 0
	return _livres[i] == 1


## Todos os pontos da grade a que se chega saindo de `de`.
func alcance(de: Vector2) -> Dictionary:
	var fila: Array[int] = [_perto(de)]
	var visto := {fila[0]: true}
	while not fila.is_empty():
		var i: int = fila.pop_back()
		var c := i % _colunas
		for passo: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, _colunas), Vector2i(0, -_colunas)]:
			var j := i + passo.x + passo.y
			if j >= 0 and j < _livres.size() and c + passo.x >= 0 and c + passo.x < _colunas and not visto.has(j) and _pisa(j):
				visto[j] = true
				fila.append(j)
	return visto


func chega(alcancados: Dictionary, p: Vector2) -> bool:
	var i := _perto(p)
	return alcancados.has(i) and _centro(i).distance_to(p) < PASSO

## O ponto livre da grade mais perto de `p`, procurando em volta dele, anel por anel.
func _perto(p: Vector2) -> int:
	var c := Vector2i(((p - _canto) / PASSO).round()).clamp(Vector2i.ZERO, Vector2i(_colunas - 1, _linhas - 1))
	var melhor := 0
	var menor := INF
	for r in maxi(_colunas, _linhas):
		if (r - 1) * PASSO > sqrt(menor):
			break
		for y in range(maxi(c.y - r, 0), mini(c.y + r, _linhas - 1) + 1):
			var borda := absi(y - c.y) == r
			for x in (range(maxi(c.x - r, 0), mini(c.x + r, _colunas - 1) + 1) if borda else [c.x - r, c.x + r]):
				if x < 0 or x >= _colunas:
					continue
				var i: int = y * _colunas + x
				var d := _centro(i).distance_squared_to(p)
				if (d < menor or (d == menor and i < melhor)) and _pisa(i):
					menor = d
					melhor = i
	return melhor


func mais_perto(p: Vector2) -> Vector2:
	return p if livre(p) else _centro(_perto(p))


func _reta(a: Vector2, b: Vector2) -> bool:
	var n := ceili(a.distance_to(b) / 0.1)
	for i in range(1, n):
		if not livre(a.lerp(b, float(i) / n)):
			return false
	return true


## Caminho até `para`, sem atravessar móveis. O último trecho pode entrar num
## móvel, como uma cadeira ou o sofá.
func caminho(de: Vector2, para: Vector2) -> PackedVector2Array:
	var inicio := _perto(de)
	var fim := _perto(para)
	# Uma onda que se espalha do começo. `veio` diz de onde ela chegou a cada ponto.
	var veio := PackedInt32Array()
	veio.resize(_livres.size())
	veio.fill(-1)
	veio[inicio] = inicio
	var fila := PackedInt32Array([inicio])
	var k := 0
	var passos := PackedInt32Array([1, -1, _colunas, -_colunas])
	while k < fila.size() and veio[fim] < 0:
		var i := fila[k]
		k += 1
		var c := i % _colunas
		for passo in passos:
			var j := i + passo
			if j < 0 or j >= _livres.size() or _livres[j] == 0 or veio[j] >= 0:
				continue
			if (passo == 1 and c == _colunas - 1) or (passo == -1 and c == 0):
				continue
			veio[j] = i
			fila.append(j)
	if veio[fim] < 0:
		return PackedVector2Array([para])
	var ida := PackedVector2Array([_centro(fim)])
	var i := fim
	while i != inicio:
		i = veio[i]
		ida.append(_centro(i))
	ida.reverse()
	# Estica o caminho: anda em linha reta sempre que dá.
	var reto := PackedVector2Array()
	k = 0
	while k < ida.size() - 1:
		var n := ida.size() - 1
		while n > k + 1 and not _reta(ida[k], ida[n]):
			n -= 1
		reto.append(ida[n])
		k = n
	reto.append(para)
	return reto
