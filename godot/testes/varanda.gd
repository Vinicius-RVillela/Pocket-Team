extends "res://testes/novas.gd"
## O tutorial aparece na primeira vez e se joga até o fim; depois, a varanda.


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await conferir("sem sala, o tutorial espera", p.tutorial == null or not e.projeto.is_empty())
	if p.tutorial:
		p.tutorial.sair_dele()
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4 and p.sala.pessoas.size() == 4)
	await passar(300)
	if not p.tutorial:
		p.ensinar()
	await tutorial()
	await varanda()


func tutorial() -> void:
	await passar(300)
	var t: Tutorial = p.tutorial
	await conferir("o guia é um agente", t != null and t.guia == e._agente(p._guia).nome)
	await conferir("lembra que já mostrou", e.pref("tutorial_visto", false) == true)
	await foto("t1-comeco")
	var usos: int = e.sessoes.size()
	await clicar("Vamos lá")
	var andou := false
	var vistos := {}
	for volta in 60:
		if not is_instance_valid(t) or t.is_queued_for_deletion():
			break
		var q := t.qual
		await passar(250)
		if not is_instance_valid(t):
			break
		var passo := t.passo()
		if not vistos.has(q):
			vistos[q] = true
			var alvo_na_tela := not passo.has("alvo") or (t._alvo.has_area() and Rect2(Vector2.ZERO, t.size).encloses(t._alvo))
			await conferir("passo %d, %s: o alvo está à vista e o cartão não o cobre" % [q + 1, passo.titulo], alvo_na_tela and Rect2(Vector2.ZERO, t.size).encloses(t._cartao.get_global_rect()) and (not passo.has("alvo") or not t._cartao.get_global_rect().intersects(t._alvo)))
			await foto("t2-passo-%02d" % (q + 1))
		andou = andou or p.sala.pessoa(p._guia).andando()
		if passo.get("clicar", false):
			await clicar_em(t._alvo.get_center())
			for k in 20:
				await passar(200)
				var abertas := p.tela.get_children().filter(func(c: Node) -> bool: return c is Dialogo and not c.is_queued_for_deletion())
				if abertas:
					await conferir("passo %d: o tutorial sai da frente" % (q + 1), not t.visible)
					abertas[-1].fechar()
				if not is_instance_valid(t) or t.qual != q:
					break
			await conferir("passo %d: o clique faz avançar" % (q + 1), not is_instance_valid(t) or t.qual == q + 1)
		else:
			t._ir.pressed.emit()
			await passar(100)
	await conferir("chega ao fim (%d passos)" % vistos.size(), p.tutorial == null and vistos.size() == 14)
	await conferir("o guia andou pela sala", andou)
	await conferir("não gastou nada", e.sessoes.size() == usos and e.agentes.all(func(a: Agente) -> bool: return a.execucoes.is_empty()))
	p.ensinar()
	await passar(200)
	tecla(KEY_ESCAPE)
	await passar(200)
	await conferir("Esc sai do tutorial", p.tutorial == null and p.menu == null)


func varanda() -> void:
	var v := p.sala.varanda
	var fr := p.sala.fundo / 2
	for x in p.sala.pessoas:
		x.lanche = ""
		x.sair_depois(-1)
	await clicar_em(p.sala.camera.unproject_position(Vector3(Varanda.REDE.x, 0.7, fr + Varanda.REDE.y + 0.8)))
	await esperar("alguém deita na rede", func() -> bool: return p.sala._em(v.na_rede) != null, 25)
	await clicar_em(p.sala.camera.unproject_position(Vector3(Varanda.CHURRASQUEIRA.x + 0.6, 0.5, fr + Varanda.CHURRASQUEIRA.y + 0.4)))
	await esperar("alguém assa o churrasco", func() -> bool: return p.sala._em(v.na_churrasqueira) != null, 25)
	await foto("t3-varanda")
	await esperar("e sai com um espeto", func() -> bool: return p.sala.pessoas.any(func(x: Personagem) -> bool: return x.lanche == "mao_espeto"), 12)
	v.molhada = true
	await passar(300)
	await conferir("na chuva, ninguém fica na varanda", p.sala.pessoas.all(func(x: Personagem) -> bool: return x.destino not in v.lugares))
	await clicar_em(p.sala.camera.unproject_position(Vector3(Varanda.REDE.x, 0.7, fr + Varanda.REDE.y + 0.8)))
	await passar(200)
	await conferir("e o programa explica", e.aviso.begins_with("Está chovendo"))
