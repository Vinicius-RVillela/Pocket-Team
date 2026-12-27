class_name Planta
## O chão da sala numa grade de 1 metro, com diagonais. A sala de sempre é o miolo, que só cresce:
## os móveis fixos moram nele. Em volta, à esquerda e à frente, a pessoa soma chão no formato que quiser.
##
## Um ponto da planta é (u, v): u anda para a direita desde a parede da esquerda do miolo, e v anda
## para o fundo desde a borda da frente. Cada quadrado tem quatro triângulos: fundo, direita, frente e esquerda.

const COLUNAS := 22
const MAIS_FUNDO := 6
const MAIS_DIREITA := 6
const MAIS_ESQUERDA := 10
const MAIS_FRENTE := 6
const CHEIO := 15
const _VIZINHO: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]
const _CENTROS: Array[Vector2] = [Vector2(0.5, 0.8333), Vector2(0.8333, 0.5), Vector2(0.5, 0.1667), Vector2(0.1667, 0.5)]
## Os cantos de cada lado, com o chão à esquerda de quem anda do primeiro ao segundo.
const _CANTOS := [[Vector2(1, 1), Vector2(0, 1)], [Vector2(1, 0), Vector2(1, 1)], [Vector2(0, 0), Vector2(1, 0)], [Vector2(0, 1), Vector2(0, 0)]]
const _NAO_ENCOLHE := "A sala original não encolhe: os móveis fixos moram nela."

## Quanto o miolo cresceu para o fundo e para a direita, em metros.
var fundo := 0
var direita := 0
## Quadrados do miolo, da frente ao fundo, e quantos metros eles medem.
var linhas: int
var prof: float
var chao := {}
## Cores escolhidas aqui e ali: quadrado -> cor do piso; pedaço de parede -> cor da parede.
var pisos := {}
var paredes := {}
var _base: float
var _muros: Array[Muro] = []
## Quadrados somados com chão inteiro em volta: ali cabe qualquer um.
var _no_meio := {}


## Um pedaço reto do contorno. O chão fica do lado contrário de `para`.
class Muro:
	var a: Vector2
	var b: Vector2
	## Para fora: (0, 1), (1, 1)… sem ser unitário.
	var para: Vector2i
	var antes: Vector2i
	var depois: Vector2i
	## As chaves dos pedaços, para as cores.
	var partes: Array[Vector3i] = []

	func meio() -> Vector2:
		return (a + b) / 2


## `base` é a profundidade da sala sem obra nenhuma. O que estiver estragado é ignorado.
func _init(dados: Variant, base: float) -> void:
	_base = base
	var d: Dictionary = dados if dados is Dictionary else {}
	fundo = clampi(_int(d.get("fundo")), 0, MAIS_FUNDO)
	direita = clampi(_int(d.get("direita")), 0, MAIS_DIREITA)
	_medir()
	for i: Array in _grupos(d.get("chao")):
		for k in clampi(i[2], 0, 64):
			chao[Vector2i(i[0] + k, i[1])] = i[3] & CHEIO
	for i: Array in _grupos(d.get("pisos")):
		for k in clampi(i[2], 0, 64):
			pisos[Vector2i(i[0] + k, i[1])] = i[3]
	for i: Array in _grupos(d.get("paredes")):
		paredes[Vector3i(i[0], i[1], i[2])] = i[3]
	var n := _int(d.get("n"))
	if n > 0 and n != linhas:
		_mudar_linhas(n, linhas)
	for c: Vector2i in chao.keys():
		if not pode(c) or chao[c] == 0:
			chao.erase(c)
	_so_o_ligado()


func _mudou() -> void:
	_muros.clear()
	_no_meio.clear()


static func _int(v: Variant) -> int:
	return int(v) if v is int or v is float else 0


static func _grupos(v: Variant) -> Array:
	var r := []
	if v is Array:
		for i in range(0, mini(v.size(), 16000) - 3, 4):
			r.append([_int(v[i]), _int(v[i + 1]), _int(v[i + 2]), _int(v[i + 3])])
	return r


func _medir() -> void:
	linhas = roundi(_base) + fundo
	prof = _base + fundo


func copia() -> Planta:
	return Planta.new(guardar(), _base)


func vazia() -> bool:
	return fundo == 0 and direita == 0 and chao.is_empty() and pisos.is_empty() and paredes.is_empty()


func guardar() -> Dictionary:
	var p := []
	for k: Vector3i in paredes:
		p.append_array([k.x, k.y, k.z, paredes[k]])
	return {"fundo": fundo, "direita": direita, "n": linhas, "chao": _em_linhas(chao), "pisos": _em_linhas(pisos), "paredes": p}


## Quadrados vizinhos iguais viram um grupo só: [u, v, quantos, valor].
static func _em_linhas(d: Dictionary) -> Array:
	var l := d.keys()
	l.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var r := []
	for c: Vector2i in l:
		var n := r.size()
		if n and r[n - 3] == c.y and r[n - 4] + r[n - 2] == c.x and r[n - 1] == d[c]:
			r[n - 2] += 1
		else:
			r.append_array([c.x, c.y, 1, d[c]])
	return r


# Medidas

func largura() -> int:
	return COLUNAS + direita


func miolo(c: Vector2i) -> bool:
	return c.x >= 0 and c.x < largura() and c.y >= 0 and c.y < linhas


## Onde dá para somar chão: à esquerda e à frente. No fundo e à direita, a parede anda inteira.
func pode(c: Vector2i) -> bool:
	return c.y < linhas and c.y >= -MAIS_FRENTE and c.x >= -MAIS_ESQUERDA and c.x < largura() and not miolo(c)


func de(c: Vector2i) -> int:
	return CHEIO if miolo(c) else chao.get(c, 0)


func tem(p: Vector2) -> bool:
	var c := Vector2i(floori(p.x), floori(p.y))
	var m := de(c)
	if m == CHEIO or m == 0:
		return m == CHEIO
	var d := p - Vector2(c) - Vector2(0.5, 0.5)
	return m & (1 << ((0 if d.y > 0 else 2) if absf(d.y) > absf(d.x) else (1 if d.x > 0 else 3))) != 0


## Da planta para o chão da sala (x e z).
func no_mundo(p: Vector2) -> Vector2:
	return Vector2(Escritorio.ESQUERDA + p.x, prof / 2 - (p.y * prof / linhas if p.y >= 0 and p.y <= linhas else (p.y if p.y < 0 else p.y - linhas + prof)))


func na_planta(p: Vector2) -> Vector2:
	var v := prof / 2 - p.y
	return Vector2(p.x - Escritorio.ESQUERDA, v * linhas / prof if v >= 0 and v <= prof else (v if v < 0 else v - prof + linhas))


## Verdadeiro se `p`, no chão da sala, tem piso até `folga` em volta. A varanda conta.
func cabe(p: Vector2, folga: float) -> bool:
	var fim := Varanda.FIM + direita
	if p.x > Escritorio.ESQUERDA + folga and p.x < fim - folga and absf(p.y) < prof / 2 - folga:
		return true
	if folga > 0 and folga < 1:
		var q := na_planta(p)
		var c := Vector2i(floori(q.x), floori(q.y))
		if not _no_meio.has(c):
			_no_meio[c] = de(c) == CHEIO and range(9).all(func(i: int) -> bool: return de(c + Vector2i(i % 3 - 1, i / 3 - 1)) == CHEIO)
		if _no_meio[c]:
			return true
	for d: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(0.7, 0.7), Vector2(-0.7, 0.7), Vector2(0.7, -0.7), Vector2(-0.7, -0.7)]:
		var q := p + d * folga
		if not (q.x >= Escritorio.ESQUERDA and q.x <= fim and absf(q.y) <= prof / 2) and not tem(na_planta(q)):
			return false
	return true


## O retângulo do chão somado e do miolo, em quadrados.
func limites() -> Rect2i:
	var r := Rect2i(0, 0, largura(), linhas)
	for c: Vector2i in chao:
		r = r.merge(Rect2i(c, Vector2i.ONE))
	return r


func area() -> float:
	var n := 0
	for m: int in chao.values():
		for i in 4:
			n += m >> i & 1
	return n / 4.0 + largura() * prof


# Contorno

## Os pedaços do contorno, na ordem de quem anda com o chão à esquerda.
func muros() -> Array[Muro]:
	if not _muros.is_empty():
		return _muros
	var de_onde := {}
	var pontas: Array[Dictionary] = []
	var por := func(a: Vector2, b: Vector2, para: Vector2i) -> void:
		var e := {"a": a, "b": b, "para": para}
		pontas.append(e)
		var k := Vector2i(a * 2)
		if not de_onde.has(k):
			de_onde[k] = []
		de_onde[k].append(e)
	var ver: Array = chao.keys()
	for u in largura():
		ver.append_array([Vector2i(u, 0), Vector2i(u, linhas - 1)])
	for v in range(1, linhas - 1):
		ver.append_array([Vector2i(0, v), Vector2i(largura() - 1, v)])
	for c: Vector2i in ver:
		var m := de(c)
		var o := Vector2(c)
		for i in 4:
			if m >> i & 1 == 0:
				continue
			if de(c + _VIZINHO[i]) >> ((i + 2) % 4) & 1 == 0:
				por.call(o + _CANTOS[i][0], o + _CANTOS[i][1], _VIZINHO[i])
			# Entre dois triângulos do mesmo quadrado corre meia diagonal.
			var meio := o + Vector2(0.5, 0.5)
			if m >> ((i + 3) % 4) & 1 == 0:
				por.call(o + _CANTOS[i][1], meio, _VIZINHO[(i + 3) % 4] - _VIZINHO[i])
			if m >> ((i + 1) % 4) & 1 == 0:
				por.call(meio, o + _CANTOS[i][0], _VIZINHO[(i + 1) % 4] - _VIZINHO[i])
	var usados := {}
	for e in pontas:
		if usados.has(e):
			continue
		var volta: Array[Dictionary] = []
		var x := e
		while x and not usados.has(x):
			usados[x] = true
			volta.append(x)
			var prox: Dictionary = {}
			for y: Dictionary in de_onde.get(Vector2i(x.b * 2), []):
				if not usados.has(y) and (prox.is_empty() or y.para == x.para):
					prox = y
			x = prox
		_juntar(volta)
	return _muros


func _juntar(volta: Array[Dictionary]) -> void:
	# Começa numa quina, para nenhum muro sair cortado ao meio.
	var k := 0
	while k < volta.size() and volta[k].para == volta[k - 1].para:
		k += 1
	var l: Array[Muro] = []
	for i in volta.size():
		var e: Dictionary = volta[(i + k) % volta.size()]
		if l.is_empty() or l[-1].para != e.para:
			var m := Muro.new()
			m.a = e.a
			m.para = e.para
			l.append(m)
		l[-1].b = e.b
		l[-1].partes.append(chave((e.a + e.b) / 2, e.para))
	for i in l.size():
		l[i].antes = l[i - 1].para
		l[i].depois = l[(i + 1) % l.size()].para
	_muros.append_array(l)


static func chave(meio: Vector2, para: Vector2i) -> Vector3i:
	return Vector3i(roundi(meio.x * 4), roundi(meio.y * 4), (para.x + 1) * 3 + para.y + 1)


## A parede do fundo e a da direita andam inteiras, com o que está encostado nelas.
func do_fundo(m: Muro) -> bool:
	return m.para == Vector2i(0, 1) and is_equal_approx(m.a.y, linhas) and m.a.x > 0


func da_direita(m: Muro) -> bool:
	return m.para == Vector2i(1, 0) and is_equal_approx(m.a.x, largura()) and m.b.y > 0


## Quantas voltas tem o contorno: mais de uma quer dizer buraco no meio.
func _buraco() -> bool:
	var l := limites().grow(1)
	var visto := {Vector3i(l.position.x, l.position.y, 0): true}
	var fila: Array[Vector3i] = [Vector3i(l.position.x, l.position.y, 0)]
	while not fila.is_empty():
		var t: Vector3i = fila.pop_back()
		var c := Vector2i(t.x, t.y)
		var v := c + _VIZINHO[t.z]
		for n: Vector3i in [Vector3i(t.x, t.y, (t.z + 1) % 4), Vector3i(t.x, t.y, (t.z + 3) % 4), Vector3i(v.x, v.y, (t.z + 2) % 4)]:
			if not visto.has(n) and l.has_point(Vector2i(n.x, n.y)) and de(Vector2i(n.x, n.y)) >> n.z & 1 == 0:
				visto[n] = true
				fila.append(n)
	var vazios := 0
	for x in range(l.position.x, l.end.x):
		for y in range(l.position.y, l.end.y):
			for i in 4:
				vazios += 1 - (de(Vector2i(x, y)) >> i & 1)
	return vazios != visto.size()


## Tira o que ficou solto do miolo. Devolve quantos triângulos saíram.
func _so_o_ligado() -> int:
	var visto := {}
	var fila: Array[Vector3i] = []
	for c: Vector2i in chao:
		for i in 4:
			if chao[c] >> i & 1 and miolo(c + _VIZINHO[i]):
				visto[Vector3i(c.x, c.y, i)] = true
				fila.append(Vector3i(c.x, c.y, i))
	while not fila.is_empty():
		var t: Vector3i = fila.pop_back()
		var v := Vector2i(t.x, t.y) + _VIZINHO[t.z]
		for n: Vector3i in [Vector3i(t.x, t.y, (t.z + 1) % 4), Vector3i(t.x, t.y, (t.z + 3) % 4), Vector3i(v.x, v.y, (t.z + 2) % 4)]:
			if not visto.has(n) and chao.get(Vector2i(n.x, n.y), 0) >> n.z & 1:
				visto[n] = true
				fila.append(n)
	var sairam := 0
	for c: Vector2i in chao.keys():
		for i in 4:
			if chao[c] >> i & 1 and not visto.has(Vector3i(c.x, c.y, i)):
				chao[c] &= ~(1 << i)
				sairam += 1
		if chao[c] == 0:
			chao.erase(c)
	_mudou()
	return sairam


# Obras: cada uma devolve por que não deu, ou vazio.

## A sala ganhou ou perdeu fileiras: o que está à esquerda acompanha.
func _mudar_linhas(antes: int, agora: int) -> void:
	var d := agora - antes
	var novas := {}
	for k: Vector3i in paredes:
		if k.y >= antes * 4:
			novas[Vector3i(k.x, k.y + d * 4, k.z)] = paredes[k]
		elif k.y < agora * 4:
			novas[k] = paredes[k]
			if k.y > (antes - 1) * 4:
				for i in range(1, d + 1):
					novas[Vector3i(k.x, k.y + i * 4, k.z)] = paredes[k]
	paredes = novas
	for t: Dictionary in [chao, pisos]:
		for c: Vector2i in t.keys():
			if c.y >= agora:
				t.erase(c)
			elif c.y == antes - 1 and (t == pisos or t[c] == CHEIO):
				for i in range(1, d + 1):
					t[Vector2i(c.x, c.y + i)] = t[c]
	_mudou()


func _mudar_direita(antes: int, agora: int) -> void:
	var d := agora - antes
	var borda := COLUNAS + antes
	var novas := {}
	for k: Vector3i in paredes:
		if k.x >= borda * 4:
			novas[Vector3i(k.x + d * 4, k.y, k.z)] = paredes[k]
		elif k.x < (borda + d) * 4:
			novas[k] = paredes[k]
			if k.x > (borda - 1) * 4:
				for i in range(1, d + 1):
					novas[Vector3i(k.x + i * 4, k.y, k.z)] = paredes[k]
	paredes = novas
	for t: Dictionary in [chao, pisos]:
		for c: Vector2i in t.keys():
			if c.x >= borda + d:
				t.erase(c)
			elif c.x == borda - 1 and (t == pisos or t[c] == CHEIO):
				for i in range(1, d + 1):
					t[Vector2i(c.x + i, c.y)] = t[c]
	_mudou()


## Leva uma parede `quanto` metros para fora; negativo, para dentro.
func puxar(m: Muro, quanto: int) -> String:
	if quanto == 0:
		return ""
	if do_fundo(m) or da_direita(m):
		var agora := (fundo if do_fundo(m) else direita) + quanto
		if agora < 0:
			return _NAO_ENCOLHE
		if agora > (MAIS_FUNDO if do_fundo(m) else MAIS_DIREITA):
			return "Este lado já está no maior tamanho."
		if do_fundo(m):
			fundo = agora
			_medir()
			_mudar_linhas(linhas - quanto, linhas)
		else:
			direita = agora
			_mudar_direita(agora - quanto, agora)
		return ""
	var vai := Vector2(m.para) * quanto
	var cores := {}
	for k in m.partes:
		if paredes.has(k):
			cores[Vector3i(k.x + roundi(vai.x * 4), k.y + roundi(vai.y * 4), k.z)] = paredes[k]
			paredes.erase(k)
	var faixa := PackedVector2Array([m.a, m.b, m.b + vai, m.a + vai])
	var r := somar(faixa) if quanto > 0 else tirar(faixa, false)
	paredes.merge(cores, true)
	return r


static func _triangulos(forma: PackedVector2Array) -> Array[Vector3i]:
	var r: Array[Vector3i] = []
	var caixa := Rect2(forma[0], Vector2.ZERO)
	for p in forma:
		caixa = caixa.expand(p)
	for u in range(floori(caixa.position.x), ceili(caixa.end.x)):
		for v in range(floori(caixa.position.y), ceili(caixa.end.y)):
			for i in 4:
				if Geometry2D.is_point_in_polygon(Vector2(u, v) + _CENTROS[i], forma):
					r.append(Vector3i(u, v, i))
	return r


func somar(forma: PackedVector2Array) -> String:
	var novos := 0
	for t in _triangulos(forma):
		var c := Vector2i(t.x, t.y)
		if miolo(c):
			continue
		if not pode(c):
			if c.y >= linhas:
				return "Para o fundo, puxe a parede inteira: a cozinha e o quadro vão junto."
			if c.x >= largura():
				return "Deste lado fica a varanda. Puxe a parede da direita, e ela anda junto."
			return "Passou do maior tamanho que a sala pode ter."
		if chao.get(c, 0) >> t.z & 1 == 0:
			chao[c] = chao.get(c, 0) | 1 << t.z
			novos += 1
	_mudou()
	if novos == 0:
		return "Aí já tem piso."
	if _so_o_ligado():
		return "Encoste o cômodo novo na sala, para dar para entrar nele."
	if _buraco():
		return "Ficaria um buraco no meio. Feche o espaço todo."
	return ""


## Com `soltos`, o que ficar separado da sala sai junto; sem, a obra é recusada.
func tirar(forma: PackedVector2Array, soltos := true) -> String:
	var sairam := 0
	var no_miolo := false
	for t in _triangulos(forma):
		var c := Vector2i(t.x, t.y)
		no_miolo = no_miolo or miolo(c)
		if chao.get(c, 0) >> t.z & 1:
			chao[c] &= ~(1 << t.z)
			sairam += 1
			if chao[c] == 0:
				chao.erase(c)
	_mudou()
	if sairam == 0 or (no_miolo and not soltos):
		return _NAO_ENCOLHE if no_miolo else "Aí não há nada para tirar."
	if _so_o_ligado() and not soltos:
		return "Isso separaria um pedaço da sala."
	if _buraco():
		return "Ficaria um buraco no meio."
	for c: Vector2i in pisos.keys():
		if de(c) == 0:
			pisos.erase(c)
	return ""


## Tira de uma vez o cômodo somado que passa por este quadrado.
func tirar_parte(c: Vector2i) -> String:
	if not chao.has(c):
		return _NAO_ENCOLHE if miolo(c) else "Aí não há nada para tirar."
	var fila: Array[Vector2i] = [c]
	while not fila.is_empty():
		var x: Vector2i = fila.pop_back()
		if chao.erase(x):
			pisos.erase(x)
			for v in _VIZINHO:
				if chao.has(x + v):
					fila.append(x + v)
	_mudou()
	return ""


func pintar_muro(m: Muro, cor: int) -> void:
	for k in m.partes:
		paredes[k] = cor


func pintar_piso(r: Rect2i, cor: int) -> void:
	for u in range(r.position.x, r.end.x):
		for v in range(r.position.y, r.end.y):
			if de(Vector2i(u, v)):
				pisos[Vector2i(u, v)] = cor


## Esquece cores de paredes que não existem mais.
func limpar() -> void:
	var ha := {}
	for m in muros():
		for k in m.partes:
			ha[k] = true
	for k: Vector3i in paredes.keys():
		if not ha.has(k):
			paredes.erase(k)


## Endireita `para` numa das oito direções que saem de `de_onde`, num ponto da grade.
static func endireitar(de_onde: Vector2, para: Vector2) -> Vector2:
	var d := para - de_onde
	var a := absf(d.x)
	var b := absf(d.y)
	if minf(a, b) > maxf(a, b) * 0.414:
		var n := roundf((a + b) / 2)
		return de_onde + Vector2(signf(d.x), signf(d.y)) * n
	return de_onde + (Vector2(roundf(d.x), 0) if a > b else Vector2(0, roundf(d.y)))


## Fecha a forma: se a volta ao começo não é reta nem diagonal, ganha uma quina.
static func fechar_forma(pontos: PackedVector2Array) -> PackedVector2Array:
	var r := pontos.duplicate()
	var d := pontos[0] - pontos[-1]
	var n := minf(absf(d.x), absf(d.y))
	if n > 0 and not is_equal_approx(absf(d.x), absf(d.y)):
		r.append(pontos[-1] + Vector2(signf(d.x), signf(d.y)) * n)
	return r
