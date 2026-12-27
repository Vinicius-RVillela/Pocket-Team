extends SceneTree
## Em toda sala, de qualquer tamanho e tema, dá para chegar a cada lugar sem atravessar móveis.
## Rodar: ./abrir.sh --headless -s testes/mapa.gd

func _init() -> void:
	var ruins := 0
	var vistos := 0
	# Toda vaga com a maior peça que cabe nela: o pior caso para passar.
	var cheia := {}
	for v in Decoracao.vagas(20.2, -6.8):
		cheia[v.id] = ["sofa_canto", "estante_larga", "poltrona_design", "tapete_macio"][v.tipo]
		if v.tipo == Decoracao.Tipo.GRANDE and v.id in ["g2", "g5"]:
			cheia[v.id] = "cama"
	# Salas com obra: puxada para todos os lados, com cômodos somados, e no maior tamanho possível.
	var obras := [
		{"fundo": 1, "direita": 1, "n": 0, "chao": [-4, 3, 1, 3, -3, 3, 3, 15, -4, 4, 4, 15, -4, 5, 4, 15, -4, 6, 4, 15, -4, 7, 1, 6, -3, 7, 3, 15]},
		{"fundo": 2, "direita": 0, "n": 0, "chao": [3, -1, 7, 15, 3, -2, 7, 15, 3, -3, 7, 15, 14, -1, 1, 3, 15, -1, 1, 9]},
		{"fundo": 4, "direita": 6, "n": 0, "chao": [-2, 0, 2, 15, -2, 1, 2, 15, -2, 2, 2, 15]},
		{"fundo": 6, "direita": 6, "n": 0, "chao": []},
	]
	for v in range(-6, 26):
		(obras[3].chao as Array).append_array([-10, v, 10, 15] if v >= 0 else [-10, v, 38, 15])
	# Em partes, para rodar ao mesmo tempo: -- 0 3, -- 1 3, -- 2 3.
	var a := OS.get_cmdline_user_args()
	for caso in 35 + 14 + 56:
		if a.size() > 1 and caso % int(a[1]) != int(a[0]):
			continue
		var n: int = [1, 4, 5, 6, 7, 8, 12][caso % 7]
		var tamanho := 0 if caso < 35 else (1 + (caso - 35) / 7 if caso < 49 else (caso - 49) / 7 % 2)
		@warning_ignore("integer_division")
		var obra: Variant = null if caso < 49 else obras[(caso - 49) / 14]
		@warning_ignore("integer_division")
		var tema := caso / 7 if caso < 35 else n % 5
		if true:
			var l := []
			for i in n:
				l.append([i + 1, Visual.de({"id": i + 1})])
			var s := Escritorio.new(l, {"tema": tema, "jardim": false, "tamanho": tamanho, "planta": obra, "moveis": cheia if caso % 2 or tamanho else Decoracao.DE_FABRICA})
			var destinos: Array = s._lugares.duplicate()
			for p in s.pessoas:
				destinos.append(p.mesa)
				if not s.mapa.livre(p.onde):
					ruins += 1
					print("agentes %d, tema %s: %s nasce em cima de algo" % [n, Escritorio.TEMAS[tema], p.onde])
			destinos.append_array(s.visitas)
			destinos.append(s.cadeiras[2])
			destinos.append(s.socorros.lugar)
			destinos.append_array(s.bancada.lugares)
			destinos.append_array(s.quadro_ideias.lugares)
			destinos.append_array([s.varanda.no_posto, s.varanda.na_lixeira])
			destinos.append_array(s.detetive._ronda)
			if obra:
				vistos += 1
				if not s._lugares.any(func(l: Mapa.Lugar) -> bool: return "nov" in l.fazendo) and not obra.chao.is_empty() and not s.tapado:
					ruins += 1
					print("obra %s: ninguém passeia no espaço novo" % str(obra).left(40))
			for d: Mapa.Lugar in destinos:
				vistos += 1
				var c := s.mapa.caminho(Vector2(0, s.fundo / 2 - 0.6), d.onde)
				var antes := c[-2] if c.size() > 1 else Vector2(0, s.fundo / 2 - 0.6)
				var presos := 0
				for k in c.size() - 1:
					if not s.mapa.livre(c[k]):
						presos += 1
				if c.size() < 2 or presos or antes.distance_to(d.onde) > (1.35 if d.sentado else 0.6):
					ruins += 1
					print("agentes %d, tema %s: \"%s\" em %s (parou em %s)" % [n, Escritorio.TEMAS[tema], d.fazendo, d.onde, antes])
			# Quem comemora no meio do caminho termina de chegar depois.
			var q: Personagem = s.pessoas[0]
			q.posto = s.visitas[-1]
			for k in 600:
				if k == 20:
					q.reagir(1.0)
				q._festa = maxf(q._festa - 0.02, 0)
				q.andar(0.02, s.mapa, func() -> Array: return [])
			vistos += 1
			if q.onde.distance_to(q.posto.onde) > 0.05:
				ruins += 1
				print("agentes %d, tema %s: a festa prendeu o boneco em %s" % [n, Escritorio.TEMAS[tema], q.onde])
			s.free()
	print("%d caminhos, %d ruins" % [vistos, ruins])
	print("%d vagas na maior" % cheia.size())
	quit(1 if ruins else 0)
