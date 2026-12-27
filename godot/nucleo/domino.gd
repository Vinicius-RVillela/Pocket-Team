class_name Domino
extends RefCounted
## Dominó de dois: sete pedras para cada um, o resto no monte. Quem bate primeiro ganha;
## se ninguém mais pode jogar, ganha quem ficou com menos pontos na mão. 1 é a pessoa, -1 o computador.

## As pedras na mão de cada um: [a, b].
var maos := {1: [], -1: []}
var monte: Array = []
## A fila na mesa, já virada: o segundo número de cada uma encosta no primeiro da seguinte.
var mesa: Array = []
var vez := 1


func _init(semente := -1) -> void:
	var g := RandomNumberGenerator.new()
	if semente >= 0:
		g.seed = semente
	else:
		g.randomize()
	for a in 7:
		for b in range(a, 7):
			monte.append([a, b])
	for i in range(monte.size() - 1, 0, -1):
		var j := g.randi() % (i + 1)
		var t: Array = monte[i]
		monte[i] = monte[j]
		monte[j] = t
	for i in 7:
		maos[1].append(monte.pop_back())
		maos[-1].append(monte.pop_back())


## Em que pontas a pedra entra: 0 a esquerda, 1 a direita.
func pontas(p: Array) -> Array:
	if mesa.is_empty():
		return [1]
	var r := []
	if mesa[0][0] in p:
		r.append(0)
	if mesa[-1][1] in p:
		r.append(1)
	return r


func pode(quem: int) -> bool:
	return maos[quem].any(func(p: Array) -> bool: return not pontas(p).is_empty())


func jogar(quem: int, i: int, ponta: int) -> bool:
	if quem != vez or i < 0 or i >= maos[quem].size() or ponta not in pontas(maos[quem][i]):
		return false
	var p: Array = maos[quem].pop_at(i)
	if mesa.is_empty():
		mesa.append(p)
	elif ponta == 0:
		mesa.push_front(p if p[1] == mesa[0][0] else [p[1], p[0]])
	else:
		mesa.append(p if p[0] == mesa[-1][1] else [p[1], p[0]])
	vez = -quem
	return true


## Sem pedra que sirva, compra uma. Falso se pode jogar ou o monte acabou.
func comprar(quem: int) -> bool:
	if quem != vez or pode(quem) or monte.is_empty():
		return false
	maos[quem].append(monte.pop_back())
	return true


## Só passa quem não pode jogar nem comprar.
func passar(quem: int) -> bool:
	if quem != vez or pode(quem) or not monte.is_empty():
		return false
	vez = -quem
	return true


func soma(quem: int) -> int:
	return maos[quem].reduce(func(s: int, p: Array) -> int: return s + p[0] + p[1], 0)


func acabou() -> bool:
	return maos[1].is_empty() or maos[-1].is_empty() or (monte.is_empty() and not pode(1) and not pode(-1))


## 1, -1 ou 0 (empate). Só vale depois de `acabou`.
func vencedor() -> int:
	if maos[1].is_empty():
		return 1
	if maos[-1].is_empty():
		return -1
	return signi(soma(-1) - soma(1))


## [índice, ponta] da jogada do computador, ou vazio se não pode.
func escolher(nivel: int) -> Array:
	var opcoes := []
	for i in maos[vez].size():
		for ponta: int in pontas(maos[vez][i]):
			opcoes.append([i, ponta])
	if opcoes.is_empty():
		return []
	if nivel == 0:
		return opcoes[randi() % opcoes.size()]
	var valor := func(o: Array) -> float:
		var p: Array = maos[vez][o[0]]
		var v := float(p[0] + p[1])
		# No difícil, solta as duplas cedo e guarda pontas que ainda consiga responder.
		if nivel == 2 and not mesa.is_empty():
			var nova: int = p[0] if p[1] == (mesa[0][0] if o[1] == 0 else mesa[-1][1]) else p[1]
			for j in maos[vez].size():
				if j != o[0] and nova in maos[vez][j]:
					v += 4.0
			if p[0] == p[1]:
				v += 5.0
		return v
	var melhor: Array = opcoes[0]
	for o: Array in opcoes:
		if valor.call(o) > valor.call(melhor):
			melhor = o
	return melhor
