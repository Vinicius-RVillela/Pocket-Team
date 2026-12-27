class_name Xadrez
extends RefCounted
## As regras do xadrez e a cabeça do computador. A pessoa é o 1 (brancas, sobe) e o computador o -1.
## Peça: 1 peão, 2 cavalo, 3 bispo, 4 torre, 5 dama, 6 rei, com o sinal do dono.

const _RETAS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const _DIAGONAIS := [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
const _SALTOS := [Vector2i(1, 2), Vector2i(2, 1), Vector2i(2, -1), Vector2i(1, -2), Vector2i(-1, -2), Vector2i(-2, -1), Vector2i(-2, 1), Vector2i(-1, 2)]
const _VALOR := [0, 100, 320, 330, 500, 900, 0]
## Que direito de roque se perde quando algo sai de cada canto ou do rei, ou chega lá.
const _ROQUE := {60: 3, 63: 1, 56: 2, 4: 12, 7: 4, 0: 8}

var t: Array[int] = []
var vez := 1
## Bits: 1 e 2, roques curto e longo das brancas; 4 e 8, das pretas.
var roque := 15
## A casa que um peão pulou na jogada anterior, para a captura de passagem.
var passagem := -1
## Jogadas sem peão nem captura.
var paradas := 0
var _vistas := {}
var _limite := 0
var _estourou := false


func _init() -> void:
	ler("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq -")


## Posição escrita como no padrão FEN.
func ler(fen: String) -> void:
	var p := fen.split(" ")
	t = []
	for c in p[0].replace("/", ""):
		if c.is_valid_int():
			for i in int(c):
				t.append(0)
		else:
			var n := "pnbrqk".find(c.to_lower()) + 1
			t.append(n if c == c.to_upper() else -n)
	vez = 1 if p.size() < 2 or p[1] == "w" else -1
	roque = 0
	for i in 4:
		if p.size() > 2 and "KQkq"[i] in p[2]:
			roque |= 1 << i
	passagem = -1
	if p.size() > 3 and p[3] != "-":
		passagem = (8 - int(p[3][1])) * 8 + "abcdefgh".find(p[3][0])
	paradas = 0
	_vistas = {_chave(): 1}


func copia() -> Xadrez:
	var x := Xadrez.new()
	x.t = t.duplicate()
	x.vez = vez
	x.roque = roque
	x.passagem = passagem
	x.paradas = paradas
	return x


func _chave() -> int:
	return hash([t, vez, roque, passagem])


func atacada(casa: int, por: int) -> bool:
	var x := casa % 8
	var y := casa / 8
	# O peão de `por` ataca na direção em que anda.
	var py := y + por
	if py >= 0 and py < 8:
		if (x > 0 and t[py * 8 + x - 1] == por) or (x < 7 and t[py * 8 + x + 1] == por):
			return true
	for d: Vector2i in _SALTOS:
		var a := x + d.x
		var b := y + d.y
		if a >= 0 and a < 8 and b >= 0 and b < 8 and t[b * 8 + a] == 2 * por:
			return true
	for grupo in 2:
		var peca := (4 if grupo == 0 else 3) * por
		for d: Vector2i in (_RETAS if grupo == 0 else _DIAGONAIS):
			var a := x + d.x
			var b := y + d.y
			var passos := 1
			while a >= 0 and a < 8 and b >= 0 and b < 8:
				var v := t[b * 8 + a]
				if v != 0:
					if v == peca or v == 5 * por or (passos == 1 and v == 6 * por):
						return true
					break
				a += d.x
				b += d.y
				passos += 1
	return false


func em_xeque(lado: int) -> bool:
	return atacada(t.find(6 * lado), -lado)


## Jogada: origem | destino << 6. A promoção é sempre para dama.
func _possiveis(so_capturas := false) -> Array[int]:
	var l: Array[int] = []
	for i in 64:
		var peca := t[i] * vez
		if peca <= 0:
			continue
		var x := i % 8
		var y := i / 8
		if peca == 1:
			var b := y - vez
			if b < 0 or b > 7:
				continue
			for dx: int in [-1, 1]:
				var a := x + dx
				if a >= 0 and a < 8 and (t[b * 8 + a] * vez < 0 or b * 8 + a == passagem):
					l.append(i | (b * 8 + a) << 6)
			if not so_capturas and t[b * 8 + x] == 0:
				l.append(i | (b * 8 + x) << 6)
				if y == (6 if vez > 0 else 1) and t[(b - vez) * 8 + x] == 0:
					l.append(i | ((b - vez) * 8 + x) << 6)
			continue
		var direcoes: Array = _SALTOS if peca == 2 else (_DIAGONAIS if peca == 3 else (_RETAS if peca == 4 else _RETAS + _DIAGONAIS))
		var longe := peca >= 3 and peca <= 5
		for d: Vector2i in direcoes:
			var a := x + d.x
			var b := y + d.y
			while a >= 0 and a < 8 and b >= 0 and b < 8:
				var v := t[b * 8 + a] * vez
				if v > 0:
					break
				if v < 0 or not so_capturas:
					l.append(i | (b * 8 + a) << 6)
				if v < 0 or not longe:
					break
				a += d.x
				b += d.y
		# Roque: casas vazias, e o rei não sai, não passa nem chega em xeque.
		if peca == 6 and not so_capturas and i == (60 if vez > 0 else 4) and not atacada(i, -vez):
			var bits := roque >> (0 if vez > 0 else 2)
			if bits & 1 and t[i + 1] == 0 and t[i + 2] == 0 and t[i + 3] == 4 * vez and not atacada(i + 1, -vez):
				l.append(i | (i + 2) << 6)
			if bits & 2 and t[i - 1] == 0 and t[i - 2] == 0 and t[i - 3] == 0 and t[i - 4] == 4 * vez and not atacada(i - 1, -vez):
				l.append(i | (i - 2) << 6)
	return l


## Faz a jogada no tabuleiro e devolve o que é preciso para desfazer.
func _fazer(j: int) -> Array:
	var de := j & 63
	var para := j >> 6
	var peca := t[de]
	var volta := [de, para, peca, t[para], roque, passagem, paradas, -1, 0]
	paradas = 0 if absi(peca) == 1 or t[para] != 0 else paradas + 1
	t[para] = peca
	t[de] = 0
	if absi(peca) == 1:
		if para == passagem:
			volta[7] = para + 8 * vez
			volta[8] = t[volta[7]]
			t[volta[7]] = 0
		if para < 8 or para >= 56:
			t[para] = 5 * vez
	passagem = (de + para) / 2 if absi(peca) == 1 and absi(para - de) == 16 else -1
	if absi(peca) == 6 and absi(para - de) == 2:
		var torre := de + 3 if para > de else de - 4
		var nova := (de + para) / 2
		t[nova] = t[torre]
		t[torre] = 0
	roque &= ~(int(_ROQUE.get(de, 0)) | int(_ROQUE.get(para, 0)))
	vez = -vez
	return volta


func _desfazer(v: Array) -> void:
	vez = -vez
	var de: int = v[0]
	var para: int = v[1]
	t[de] = v[2]
	t[para] = v[3]
	roque = v[4]
	passagem = v[5]
	paradas = v[6]
	if v[7] >= 0:
		t[v[7]] = v[8]
	if absi(v[2]) == 6 and absi(para - de) == 2:
		var torre := de + 3 if para > de else de - 4
		var nova := (de + para) / 2
		t[torre] = t[nova]
		t[nova] = 0


## Só as que não deixam o próprio rei em xeque.
func jogadas() -> Array[int]:
	var l: Array[int] = []
	for j in _possiveis():
		var lado := vez
		var v := _fazer(j)
		if not em_xeque(lado):
			l.append(j)
		_desfazer(v)
	return l


func mover(j: int) -> void:
	_fazer(j)
	var k := _chave()
	_vistas[k] = int(_vistas.get(k, 0)) + 1


## "" se o jogo segue; senão, "mate", "afogado", "repeticao", "cinquenta" ou "material".
func fim() -> String:
	if jogadas().is_empty():
		return "mate" if em_xeque(vez) else "afogado"
	if int(_vistas.get(_chave(), 0)) >= 3:
		return "repeticao"
	if paradas >= 100:
		return "cinquenta"
	var sobra := t.filter(func(p: int) -> bool: return p != 0 and absi(p) != 6)
	if sobra.is_empty() or (sobra.size() == 1 and absi(sobra[0]) in [2, 3]):
		return "material"
	return ""


## Material e posição, do ponto de vista de quem tem a vez.
func _nota() -> int:
	var n := 0
	var pesado := 0
	for i in 64:
		if absi(t[i]) in [2, 3, 4, 5]:
			pesado += _VALOR[absi(t[i])]
	for i in 64:
		var p := t[i]
		if p == 0:
			continue
		var lado := signi(p)
		var tipo := absi(p)
		var x := i % 8
		var avanco := 7 - i / 8 if lado > 0 else i / 8
		var meio := 6 - absi(2 * x - 7) / 2 - absi(2 * (i / 8) - 7) / 2
		var v: int = _VALOR[tipo]
		match tipo:
			1: v += avanco * avanco * 2 + (8 if x in [3, 4] and avanco >= 3 else 0)
			2, 3: v += meio * 6 - (15 if avanco == 0 else 0)
			5: v += meio
			# No começo o rei se guarda; no fim vai para o meio.
			6: v += (-avanco * 25 + (20 if x in [1, 2, 6] else 0)) if pesado > 2600 else meio * 8
		n += v * lado
	return n * vez


func _busca(fundo: int, alfa: int, beta: int, nivel_da_raiz: int) -> int:
	if Time.get_ticks_msec() > _limite:
		_estourou = true
		return 0
	var so_capturas := fundo <= 0
	if so_capturas:
		var parado := _nota()
		if parado >= beta or fundo <= -4:
			return parado
		alfa = maxi(alfa, parado)
	var l := _possiveis(so_capturas)
	# Comer a peça mais valiosa primeiro corta muito mais.
	var ordem := func(a: int, b: int) -> bool: return absi(t[a >> 6]) > absi(t[b >> 6])
	l.sort_custom(ordem)
	var jogou := false
	for j in l:
		var lado := vez
		var v := _fazer(j)
		if em_xeque(lado):
			_desfazer(v)
			continue
		jogou = true
		var nota := -_busca(fundo - 1, -beta, -alfa, nivel_da_raiz + 1)
		_desfazer(v)
		if nota >= beta:
			return nota
		alfa = maxi(alfa, nota)
	if not jogou and not so_capturas:
		return -100_000 + nivel_da_raiz if em_xeque(vez) else 0
	return alfa


## A jogada do computador (0 = fácil, 2 = difícil), pensando no máximo `prazo` ms. -1 se não há.
func escolher(nivel: int, prazo := 2500) -> int:
	var l := jogadas()
	if l.is_empty():
		return -1
	if nivel == 0 and randf() < 0.35:
		return l.pick_random()
	_limite = Time.get_ticks_msec() + prazo
	_estourou = false
	l.shuffle()
	var melhor := l[0]
	for fundo in range(1, [1, 2, 4][nivel] + 1):
		var alfa := -1_000_000
		var desta := melhor
		for j in l:
			var v := _fazer(j)
			var nota := -_busca(fundo - 1, -1_000_000, -alfa, 1)
			# Voltar a uma posição já vista vale um empate.
			if int(_vistas.get(_chave(), 0)) >= 2:
				nota = 0
			_desfazer(v)
			if _estourou:
				break
			if nota > alfa:
				alfa = nota
				desta = j
		# Uma volta pela metade só vale se já achou coisa melhor que a anterior, que vai na frente.
		melhor = desta
		if _estourou:
			break
		l.erase(melhor)
		l.push_front(melhor)
	return melhor
