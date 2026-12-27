extends SceneTree
## A planta da sala: puxar paredes, somar e tirar cômodos, pintar, guardar, e mudar a equipe depois.
## Rodar: ./abrir.sh --headless -s testes/planta.gd

var _certas := 0
var _ruins := 0


func ver(oque: String, ok: bool) -> void:
	if ok:
		_certas += 1
	else:
		_ruins += 1
		print("RUIM: " + oque)


func muro(p: Planta, para: Vector2i, perto: Vector2) -> Planta.Muro:
	var r: Planta.Muro
	for m in p.muros():
		if m.para == para and (not r or m.meio().distance_to(perto) < r.meio().distance_to(perto)):
			r = m
	return r


static func forma(l: Array) -> PackedVector2Array:
	var r := PackedVector2Array()
	for i in range(0, l.size(), 2):
		r.append(Vector2(l[i], l[i + 1]))
	return r


## O contorno fecha uma volta só, e cada ponta começa onde a outra acabou.
func inteira(oque: String, p: Planta) -> void:
	var l := p.muros()
	var volta := true
	for i in l.size():
		volta = volta and l[i - 1].b.is_equal_approx(l[i].a) and l[i].antes == l[i - 1].para and l[i].para != l[i - 1].para
		var fora := l[i].meio() + Vector2(l[i].para).normalized() * 0.1
		var dentro := l[i].meio() - Vector2(l[i].para).normalized() * 0.1
		volta = volta and p.tem(dentro) and not p.tem(fora)
	ver(oque + ": contorno fechado", volta and l.size() >= 4)
	var c := p.copia()
	ver(oque + ": guarda e volta igual", c.guardar() == p.guardar() and str(JSON.parse_string(JSON.stringify(p.guardar()))) == str(JSON.parse_string(JSON.stringify(c.guardar()))))
	var j := Planta.new(JSON.parse_string(JSON.stringify(p.guardar())), p._base)
	ver(oque + ": igual depois de passar pelo motor", j.guardar() == p.guardar())


func _init() -> void:
	var p := Planta.new(null, 11.2)
	ver("sem obra é vazia", p.vazia() and p.muros().size() == 4)
	inteira("sem obra", p)
	for d: Array in [[Vector2i(0, 1), Vector2i(0, 0)], [Vector2i(1, 0), Vector2i(0, 0)], [Vector2i(-1, 0), Vector2i(-2, 0)], [Vector2i(0, -1), Vector2i(0, -2)]]:
		p = Planta.new(null, 11.2)
		var antes := p.area()
		ver("puxar %s" % d[0], p.puxar(muro(p, d[0], Vector2(11, 5)), 2) == "")
		ver("%s cresceu dois metros" % d[0], absf(p.area() - antes - 2 * (22 if d[0].x == 0 else 11)) < 0.6)
		inteira("puxada %s" % d[0], p)
		ver("%s volta" % d[0], p.puxar(muro(p, d[0], Vector2(11, 5)), -2) == "" and is_equal_approx(p.area(), antes) and p.vazia())
		ver("%s não encolhe" % d[0], "não encolhe" in p.copia().puxar(muro(p, d[0], Vector2(11, 5)), -1))
		ver("%s tem limite" % d[0], p.copia().puxar(muro(p, d[0], Vector2(11, 5)), 20) != "")
	p = Planta.new(null, 11.2)
	# Uma baia com quinas em diagonal, como na foto.
	ver("baia", p.somar(forma([0, 3, -3, 3, -5, 5, -5, 7, -3, 9, 0, 9])) == "")
	inteira("baia", p)
	ver("tem paredes em diagonal", p.muros().filter(func(m: Planta.Muro) -> bool: return m.para.x and m.para.y).size() == 2)
	ver("puxar a diagonal", p.puxar(muro(p, Vector2i(-1, -1), Vector2(-4, 4)), 1) == "")
	inteira("diagonal puxada", p)
	# Um coração de verdade não cabe, mas uma forma com bicos sim.
	ver("bico", p.somar(forma([8, 0, 11, -3, 14, 0])) == "")
	inteira("bico", p)
	ver("não repete", p.copia().somar(forma([8, 0, 11, -3, 14, 0])) != "")
	ver("solto é recusado", "Encoste" in p.copia().somar(forma([-9, 0, -8, 0, -8, 1, -9, 1])))
	ver("no fundo não", "fundo" in p.copia().somar(forma([3, 11, 6, 11, 6, 14, 3, 14])))
	ver("na varanda não", "varanda" in p.copia().somar(forma([21, 2, 25, 2, 25, 5, 21, 5])))
	ver("longe demais não", p.copia().somar(forma([0, 0, -14, 0, -14, 4, 0, 4])) != "")
	var q := p.copia()
	ver("buraco é recusado", q.somar(forma([16, 0, 21, 0, 21, -4, 16, -4, 16, -3, 20, -3, 20, -1, 16, -1])) == "" and "buraco" in q.somar(forma([16, -1, 17, -1, 17, -3, 16, -3])))
	# Pintar e guardar.
	p.pintar_muro(muro(p, Vector2i(-1, 0), Vector2(-5, 6)), 4)
	p.pintar_muro(muro(p, Vector2i(0, 1), Vector2(11, 11)), 2)
	p.pintar_piso(Rect2i(-5, 5, 3, 2), 6)
	p.pintar_piso(Rect2i(2, 2, 3, 2), 1)
	inteira("pintada", p)
	var n := p.pisos.size()
	p.puxar(muro(p, Vector2i(-1, 0), Vector2(-5, 6)), 1)
	p.limpar()
	ver("a cor anda com a parede", muro(p, Vector2i(-1, 0), Vector2(-6, 6)).partes.all(func(k: Vector3i) -> bool: return p.paredes.get(k) == 4))
	p.puxar(muro(p, Vector2i(0, 1), Vector2(11, 11)), 2)
	p.limpar()
	ver("a do fundo também", muro(p, Vector2i(0, 1), Vector2(11, 13)).partes.all(func(k: Vector3i) -> bool: return p.paredes.get(k) == 2))
	p.puxar(muro(p, Vector2i(1, 0), Vector2(22, 5)), 3)
	ver("e continua nas tiras novas", muro(p, Vector2i(0, 1), Vector2(11, 13)).partes.size() == 25 and muro(p, Vector2i(0, 1), Vector2(11, 13)).partes.all(func(k: Vector3i) -> bool: return p.paredes.get(k) == 2))
	ver("o piso pintado ficou", p.pisos.size() == n)
	inteira("tudo junto", p)
	# A equipe cresce e a sala ganha fileiras: nada se solta, nada se perde.
	for base: float in [14.2, 17.2, 20.2, 11.2]:
		q = Planta.new(p.guardar(), base)
		inteira("com base %s" % base, q)
		ver("base %s guarda os cômodos" % base, q.chao.size() >= p.chao.size() and q.pisos.size() == p.pisos.size())
	p = Planta.new(null, 11.2)
	p.puxar(muro(p, Vector2i(-1, 0), Vector2.ZERO), 3)
	q = Planta.new(p.guardar(), 17.2)
	ver("o lado inteiro acompanha a sala maior", q.chao.size() == 3 * 17 and q.muros().size() == 4)
	ver("e volta quando ela diminui", Planta.new(q.guardar(), 11.2).guardar() == p.guardar())
	# Tirar.
	p = Planta.new(null, 11.2)
	p.somar(forma([0, 2, -4, 2, -4, 5, 0, 5]))
	p.somar(forma([-4, 3, -7, 3, -7, 4, -4, 4]))
	q = p.copia()
	ver("tirar o meio leva o que ficou solto", q.tirar(forma([-4, 2, -2, 2, -2, 5, -4, 5])) == "" and q.chao.size() == 6)
	ver("empurrar não pode soltar um pedaço", p.copia().puxar(muro(p, Vector2i(-1, 0), Vector2(-4, 2)), 0) == "")
	ver("tirar a sala original não pode", "não encolhe" in p.copia().tirar(forma([5, 5, 7, 5, 7, 7, 5, 7])))
	ver("tirar o cômodo inteiro", p.tirar_parte(Vector2i(-6, 3)) == "" and p.vazia())
	# Dados estragados não derrubam a sala.
	for ruim: Variant in ["x", [1, 2], {"chao": "a"}, {"chao": [1, "b", {}, null]}, {"fundo": 1e9, "direita": -4, "n": -3, "chao": [900, 900, 1e9, 15], "paredes": [1, 2, 3]}, {"n": 9000, "chao": [-1, 0, 1, 15]}]:
		q = Planta.new(ruim, 11.2)
		ver("estragada %s" % str(ruim).left(30), q.muros().size() >= 4 and q.fundo <= 6 and q.direita == 0)
	ver("endireita", Planta.endireitar(Vector2.ZERO, Vector2(4.2, 3.6)) == Vector2(4, 4) and Planta.endireitar(Vector2.ZERO, Vector2(5.1, 0.8)) == Vector2(5, 0))
	ver("fecha com uma quina", Planta.fechar_forma(forma([0, 0, -4, 0, -4, 6]))[-1] == Vector2(0, 2))
	# Formas ao acaso: seja o que for que a pessoa desenhe, o contorno fecha ou a obra é recusada.
	var g := RandomNumberGenerator.new()
	g.seed = 7
	var feitas := 0
	for caso in 60:
		p = Planta.new(null, 11.2)
		for k in 4:
			q = p.copia()
			var o := Vector2(g.randi_range(-6, 16), g.randi_range(-5, 9))
			var l := PackedVector2Array([o])
			for x in g.randi_range(3, 6):
				o = Planta.endireitar(o, o + Vector2(g.randf_range(-5, 5), g.randf_range(-4, 4)))
				l.append(o)
			if q.somar(Planta.fechar_forma(l)) == "":
				p = q
				feitas += 1
			elif g.randf() < 0.4 and q.tirar(Planta.fechar_forma(l)) == "":
				p = q
		inteira("ao acaso %d" % caso, p)
	ver("desenhos ao acaso aceitos: %d" % feitas, feitas > 40)
	print("%d certas, %d ruins" % [_certas, _ruins])
	quit(1 if _ruins else 0)
