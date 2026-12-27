class_name Jogos
## As regras dos jogos da pausa e a cabeça do computador. Tudo roda aqui, sem IA e sem internet.
## A pessoa é o 1; o computador é o -1; casa vazia é 0.

const NIVEIS := ["Fácil", "Normal", "Difícil"]


# Jogo da velha: nove casas.

const _TRIOS := [[0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 3, 6], [1, 4, 7], [2, 5, 8], [0, 4, 8], [2, 4, 6]]


static func velha_vencedor(t: Array) -> int:
	for l: Array in _TRIOS:
		if t[l[0]] != 0 and t[l[0]] == t[l[1]] and t[l[1]] == t[l[2]]:
			return t[l[0]]
	return 0


static func velha_livres(t: Array) -> Array:
	return range(9).filter(func(i: int) -> bool: return t[i] == 0)


static func _velha_valor(t: Array, vez: int) -> int:
	var v := velha_vencedor(t)
	if v:
		return v * vez * (1 + velha_livres(t).size())
	var livres := velha_livres(t)
	if livres.is_empty():
		return 0
	var melhor := -100
	for i: int in livres:
		t[i] = vez
		melhor = maxi(melhor, -_velha_valor(t, -vez))
		t[i] = 0
	return melhor


## Onde o computador joga. No Difícil não perde; nos outros, às vezes joga à toa.
static func velha_jogada(t: Array, nivel: int) -> int:
	var livres := velha_livres(t)
	if livres.is_empty():
		return -1
	if randf() < [0.65, 0.25, 0.0][nivel]:
		return livres.pick_random()
	var melhor := -100
	var boas := []
	var copia := t.duplicate()
	for i: int in livres:
		copia[i] = -1
		var v := -_velha_valor(copia, 1)
		copia[i] = 0
		if v > melhor:
			melhor = v
			boas = [i]
		elif v == melhor:
			boas.append(i)
	return boas.pick_random()


# Quatro em linha: 7 colunas e 6 linhas, a linha 0 é a de cima.

const COLUNAS := 7
const LINHAS := 6


static func quatro_linha(t: Array, c: int) -> int:
	for l in range(LINHAS - 1, -1, -1):
		if t[l * COLUNAS + c] == 0:
			return l
	return -1


static func quatro_venceu(t: Array, l: int, c: int) -> bool:
	var quem: int = t[l * COLUNAS + c]
	for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
		var n := 1
		for s: int in [1, -1]:
			var p := Vector2i(c, l) + d * s
			while p.x >= 0 and p.x < COLUNAS and p.y >= 0 and p.y < LINHAS and t[p.y * COLUNAS + p.x] == quem:
				n += 1
				p += d * s
		if n >= 4:
			return true
	return false


## Quanto vale o tabuleiro para quem tem a vez: janelas de quatro ainda abertas.
static func _quatro_nota(t: Array, vez: int) -> int:
	var nota := 0
	for l in LINHAS:
		nota += 3 * vez * t[l * COLUNAS + 3]
	for l in LINHAS:
		for c in COLUNAS:
			for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
				var fim := Vector2i(c, l) + d * 3
				if fim.x >= COLUNAS or fim.y >= LINHAS or fim.y < 0:
					continue
				var meu := 0
				var dele := 0
				for k in 4:
					var v: int = t[(l + d.y * k) * COLUNAS + c + d.x * k] * vez
					meu += 1 if v == 1 else 0
					dele += 1 if v == -1 else 0
				if dele == 0 and meu > 1:
					nota += 40 if meu == 3 else 5
				elif meu == 0 and dele > 1:
					nota -= 50 if dele == 3 else 5
	return nota


static func _quatro_busca(t: Array, vez: int, fundo: int, alfa: int, beta: int) -> int:
	if fundo == 0:
		return _quatro_nota(t, vez)
	var jogou := false
	for c: int in [3, 2, 4, 1, 5, 0, 6]:
		var l := quatro_linha(t, c)
		if l < 0:
			continue
		jogou = true
		t[l * COLUNAS + c] = vez
		var v := 100_000 + fundo if quatro_venceu(t, l, c) else -_quatro_busca(t, -vez, fundo - 1, -beta, -alfa)
		t[l * COLUNAS + c] = 0
		alfa = maxi(alfa, v)
		if alfa >= beta:
			break
	return alfa if jogou else 0


static func quatro_jogada(tabuleiro: Array, nivel: int) -> int:
	var t := tabuleiro.duplicate()
	var fundo: int = [1, 3, 5][nivel]
	var melhor := -1_000_000
	var boas := []
	for c in COLUNAS:
		var l := quatro_linha(t, c)
		if l < 0:
			continue
		t[l * COLUNAS + c] = -1
		var v := 200_000 if quatro_venceu(t, l, c) else -_quatro_busca(t, 1, fundo, -1_000_000, 1_000_000)
		t[l * COLUNAS + c] = 0
		if v > melhor:
			melhor = v
			boas = [c]
		elif v == melhor:
			boas.append(c)
	return boas.pick_random() if boas else -1


# Damas, na regra brasileira: a captura é obrigatória e vale a que come mais, a peça come para
# trás e a dama anda quantas casas quiser. Pedra 1 ou -1; dama 2 ou -2. A pessoa sobe.

const _DIAGONAIS := [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]


static func damas_inicio() -> Array:
	var t := []
	t.resize(64)
	for i in 64:
		var l := i / 8
		var escura := (l + i % 8) % 2 == 1
		t[i] = (-1 if l < 3 else (1 if l > 4 else 0)) if escura else 0
	return t


static func _dentro(p: Vector2i) -> bool:
	return p.x >= 0 and p.x < 8 and p.y >= 0 and p.y < 8


## Sequências de captura a partir de `p`. As peças comidas só saem no fim.
static func _comer(t: Array, p: Vector2i, peca: int, comidas: Array, caminho: Array, saida: Array) -> void:
	var dama := absi(peca) == 2
	var achou := false
	for d: Vector2i in _DIAGONAIS:
		var q := p + d
		while dama and _dentro(q) and t[q.y * 8 + q.x] == 0:
			q += d
		if not _dentro(q) or t[q.y * 8 + q.x] * peca >= 0 or comidas.has(q.y * 8 + q.x):
			continue
		var alem := q + d
		while _dentro(alem) and t[alem.y * 8 + alem.x] == 0:
			achou = true
			_comer(t, alem, peca, comidas + [q.y * 8 + q.x], caminho + [alem.y * 8 + alem.x], saida)
			if not dama:
				break
			alem += d
	if not achou and not comidas.is_empty():
		saida.append({"de": caminho[0], "para": caminho[-1], "caminho": caminho, "comidas": comidas})


static func damas_jogadas(t: Array, vez: int) -> Array:
	var comer := []
	var andar := []
	for i in 64:
		var peca: int = t[i]
		if peca * vez <= 0:
			continue
		var p := Vector2i(i % 8, i / 8)
		# A casa de partida fica livre durante a própria sequência.
		t[i] = 0
		_comer(t, p, peca, [], [i], comer)
		t[i] = peca
		for d: Vector2i in _DIAGONAIS:
			if absi(peca) == 1 and d.y != -vez:
				continue
			var q := p + d
			while _dentro(q) and t[q.y * 8 + q.x] == 0:
				andar.append({"de": i, "para": q.y * 8 + q.x, "caminho": [i, q.y * 8 + q.x], "comidas": []})
				if absi(peca) == 1:
					break
				q += d
	if comer.is_empty():
		return andar
	var maior := 0
	for j: Dictionary in comer:
		maior = maxi(maior, j.comidas.size())
	return comer.filter(func(j: Dictionary) -> bool: return j.comidas.size() == maior)


static func damas_mover(t: Array, j: Dictionary) -> Array:
	var n := t.duplicate()
	var peca: int = n[j.de]
	n[j.de] = 0
	for c: int in j.comidas:
		n[c] = 0
	# Vira dama só se terminar a jogada na última linha.
	if absi(peca) == 1 and j.para / 8 == (0 if peca > 0 else 7):
		peca *= 2
	n[j.para] = peca
	return n


static func _damas_nota(t: Array, vez: int) -> int:
	var nota := 0
	for i in 64:
		var p: int = t[i]
		if p == 0:
			continue
		var lado := signi(p)
		var v := 300 if absi(p) == 2 else 100 + 4 * ((7 - i / 8) if lado > 0 else i / 8)
		if i % 8 == 0 or i % 8 == 7:
			v += 5
		nota += v * lado * vez
	return nota


static func _damas_busca(t: Array, vez: int, fundo: int, alfa: int, beta: int) -> int:
	var jogadas := damas_jogadas(t, vez)
	if jogadas.is_empty():
		return -100_000 - fundo
	# No meio de uma troca não se julga o tabuleiro.
	if fundo <= 0 and (jogadas[0].comidas.is_empty() or fundo < -4):
		return _damas_nota(t, vez)
	for j: Dictionary in jogadas:
		alfa = maxi(alfa, -_damas_busca(damas_mover(t, j), -vez, fundo - 1, -beta, -alfa))
		if alfa >= beta:
			break
	return alfa


static func damas_jogada(t: Array, nivel: int) -> Dictionary:
	var jogadas := damas_jogadas(t, -1)
	if jogadas.is_empty():
		return {}
	if nivel == 0 and randf() < 0.4:
		return jogadas.pick_random()
	var fundo: int = [0, 2, 4][nivel]
	var melhor := -1_000_000
	var boas := []
	for j: Dictionary in jogadas:
		var v := -_damas_busca(damas_mover(t, j), 1, fundo, -1_000_000, 1_000_000)
		if v > melhor:
			melhor = v
			boas = [j]
		elif v == melhor:
			boas.append(j)
	return boas.pick_random()


# Memória: oito pares.

## Que cartas o computador vira: usa o que já viu, mais ou menos conforme o nível.
## `vistas` é casa → figura; `fora` são as casas já achadas.
static func memoria_escolher(vistas: Dictionary, fora: Array, primeira: int, figura: int, nivel: int) -> int:
	var livres := range(16).filter(func(i: int) -> bool: return not fora.has(i) and i != primeira)
	var lembra: bool = randf() < float([0.3, 0.65, 1.0][nivel])
	if lembra and primeira >= 0:
		for i: int in livres:
			if vistas.get(i) == figura:
				return i
	elif lembra:
		for i: int in livres:
			for k: int in livres:
				if i != k and vistas.has(i) and vistas.get(i) == vistas.get(k):
					return i
	var novas := livres.filter(func(i: int) -> bool: return not vistas.has(i))
	return (novas if lembra and novas else livres).pick_random()


# Batalha naval: mar de 8 por 8.

const NAVIOS := [4, 3, 3, 2, 2]


## Cada navio é a lista das casas dele. Eles não se encostam de lado.
static func naval_frota() -> Array:
	while true:
		var frota := []
		var ocupado := {}
		for tamanho: int in NAVIOS:
			for tentativa in 200:
				var deitado := randi() % 2 == 0
				var x := randi() % (8 - (tamanho - 1 if deitado else 0))
				var y := randi() % (8 - (0 if deitado else tamanho - 1))
				var casas := range(tamanho).map(func(k: int) -> int: return (y + (0 if deitado else k)) * 8 + x + (k if deitado else 0))
				if casas.any(func(i: int) -> bool: return ocupado.has(i) or naval_vizinhas(i).any(func(v: int) -> bool: return ocupado.has(v))):
					continue
				frota.append(casas)
				for i: int in casas:
					ocupado[i] = true
				break
		if frota.size() == NAVIOS.size():
			return frota
	return []


static func naval_vizinhas(i: int) -> Array:
	var r := []
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var p := Vector2i(i % 8, i / 8) + d
		if _dentro(p):
			r.append(p.y * 8 + p.x)
	return r


static func naval_afundado(navio: Array, tiros: Dictionary) -> bool:
	return navio.all(func(i: int) -> bool: return tiros.has(i))


## Onde o computador atira: em volta do que acertou e ainda não afundou; senão, à procura.
static func naval_tiro(frota: Array, tiros: Dictionary, nivel: int) -> int:
	var livres := range(64).filter(func(i: int) -> bool: return not tiros.has(i))
	var abertos := []
	for navio: Array in frota:
		if not naval_afundado(navio, tiros):
			abertos.append_array(navio.filter(func(i: int) -> bool: return tiros.has(i)))
	if abertos and randf() < [0.35, 0.85, 1.0][nivel]:
		var perto := []
		for i: int in abertos:
			for v: int in naval_vizinhas(i):
				if not tiros.has(v):
					# Em linha com outro acerto vale mais.
					var em_linha := abertos.has(i * 2 - v) and nivel == 2
					for k in (5 if em_linha else 1):
						perto.append(v)
		if perto:
			return perto.pick_random()
	if nivel == 2:
		# Todo navio ocupa casas das duas cores: basta procurar em uma.
		var metade := livres.filter(func(i: int) -> bool: return (i / 8 + i % 8) % 2 == 0)
		if metade:
			return metade.pick_random()
	return livres.pick_random() if livres else -1
