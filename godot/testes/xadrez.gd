extends SceneTree
## Regras do xadrez contra contagens conhecidas. Rodar: godot --headless --path . -s testes/xadrez.gd

var _ruins := 0


func ver(oque: String, ok: bool) -> void:
	print(("  ok     " if ok else "  FALHOU ") + oque)
	if not ok:
		_ruins += 1


func contar(x: Xadrez, fundo: int) -> int:
	if fundo == 0:
		return 1
	var n := 0
	for j in x.jogadas():
		var v := x._fazer(j)
		n += contar(x, fundo - 1)
		x._desfazer(v)
	return n


func _init() -> void:
	var x := Xadrez.new()
	ver("começo: 20 jogadas", x.jogadas().size() == 20)
	ver("começo, duas jogadas: 400", contar(x, 2) == 400)
	ver("começo, três jogadas: 8902", contar(x, 3) == 8902)
	# Posição com roques, passagem e cravadas.
	x.ler("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq -")
	ver("roques e cravadas: 48", x.jogadas().size() == 48)
	ver("roques e cravadas, duas jogadas: 2039", contar(x, 2) == 2039)
	x.ler("8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - -")
	ver("passagem e xeque, três jogadas: 2812", contar(x, 3) == 2812)
	x.ler("7k/6Q1/6K1/8/8/8/8/8 b - -")
	ver("reconhece o mate", x.fim() == "mate")
	x.ler("7k/5Q2/6K1/8/8/8/8/8 b - -")
	ver("reconhece o rei afogado", x.fim() == "afogado")
	x.ler("6k1/8/6K1/8/8/8/8/R7 b - -")
	ver("só rei e torre: o jogo segue", x.fim() == "")
	x.ler("R6k/8/6K1/8/8/8/8/8 w - -")
	x.ler("6k1/8/6K1/8/8/8/8/R7 w - -")
	x.mover(x.escolher(2))
	ver("acha o mate em um", x.fim() == "mate")
	x = Xadrez.new()
	var pior := 0
	var certo := true
	var inicio := Time.get_ticks_msec()
	for i in 30:
		if x.fim():
			break
		var antes := Time.get_ticks_msec()
		var j: int = x.escolher(2, 1500) if x.vez < 0 else x.jogadas().pick_random()
		pior = maxi(pior, Time.get_ticks_msec() - antes)
		certo = certo and x.jogadas().has(j)
		x.mover(j)
	print("difícil: pior jogada ", pior, " ms, ", Time.get_ticks_msec() - inicio, " ms no total")
	ver("joga uma partida só com jogadas válidas", certo)
	ver("e respeita o prazo", pior < 3000)
	print("RESULTADO: " + ("passou" if _ruins == 0 else "FALHOU"))
	quit(1 if _ruins else 0)
