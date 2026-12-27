extends "res://testes/novas.gd"
## O mapa da memória e o cofre geral, que todas as salas leem.

var _mapa: TelaMapa


func na_tela(id: String) -> Vector2:
	return _mapa.desenho.get_global_rect().position + _mapa.desenho.na_tela(_mapa.desenho.qual(id))


func _cabe(c: Control) -> bool:
	return Rect2(Vector2.ZERO, p.tela.size).grow(1).encloses(c.get_global_rect())


func no(titulo: String) -> String:
	for id: String in _mapa._nos:
		if str(_mapa._nos[id].titulo) == titulo:
			return id
	return ""


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4)
	await passar(400)
	await vazio()
	await cheio()
	await geral()
	await enorme()


func vazio() -> void:
	await ferramenta("Mapa da memória")
	_mapa = p.tela.get_child(-1)
	await esperar("abre vazio, só com a sala", func() -> bool: return _mapa._nos.size() == 1 and achar("Ainda não há nada aqui.", "Label", true) != null, 5)
	await conferir("quase na tela cheia", _mapa._moldura.size.x > p.tela.size.x * 0.9 and _mapa._moldura.size.y > p.tela.size.y * 0.8)
	await clicar("Anotar na memória desta sala")
	await passar(100)
	await clicar("Anotar")
	await conferir("sem texto, avisa", achar("Escreva a anotação.", "Label") != null)
	await escrever("Ex.: O cliente prefere tom divertido", "O logo é azul")
	await escrever("Ex.: Cliente", "Marca")
	await foto("o1-anotar")
	await clicar("Anotar")
	await esperar("a anotação entra no mapa, com o assunto", func() -> bool: return no("O logo é azul") != "" and no("Marca") != "", 5)


func cheio() -> void:
	for x: Array in [["A letra dos títulos é grossa", "Marca"], ["O frete é grátis acima de 150 reais", "Loja"], ["A entrega demora cinco dias", "Loja"], ["Ana cuida das trocas", "Pessoas"], ["Tom divertido", ""]]:
		await e.salvar_memoria({}, x[0], x[1])
	await e.programa.pedir("POST", "/v1/projetos/%d/missoes" % e.projeto.id, {"pedido": "Banner da Marca"})
	await esperar("a missão termina e vira entrega", func() -> bool: return _mapa._nos.values().any(func(n: Dictionary) -> bool: return n.tipo == "entrega"), 25)
	await esperar("o desenho assenta e para", func() -> bool: return _mapa.desenho.assentado() and not _mapa.desenho.is_processing(), 8)
	await foto("o2-mapa")
	await clicar_em(na_tela(no("Loja")))
	await conferir("clicar no assunto mostra o que se liga a ele", achar("Anotar neste assunto") != null and achar("Ir para: O frete é grátis acima de 150 reais") != null)
	await clicar("Ir para: O frete é grátis acima de 150 reais")
	await conferir("e vai até a anotação", _mapa._escolhido == no("O frete é grátis acima de 150 reais") and achar("Corrigir") != null)
	await clicar("Mudar o texto ou o assunto")
	await passar(100)
	await conferir("corrigir já traz o assunto", achar("Ex.: Cliente").text == "Loja")
	await escrever("Escreva como deve ficar", "O frete é grátis acima de 200 reais")
	await clicar("Salvar")
	await esperar("corrige sem perder o assunto", func() -> bool: return e.memorias.any(func(m: Dictionary) -> bool: return m.texto.contains("200") and m.assunto == "Loja"), 4)
	await esperar("e o mapa muda", func() -> bool: return no("O frete é grátis acima de 200 reais") != "", 4)
	await clicar("Enquadrar o mapa inteiro")
	var id := no("Ana cuida das trocas")
	var antes: Vector2 = _mapa.desenho.bolas[_mapa.desenho.qual(id)].onde
	await arrastar(na_tela(id), na_tela(id) + Vector2(40, 40))
	await conferir("arrastar move a bolinha", _mapa.desenho.bolas[_mapa.desenho.qual(id)].onde.distance_to(antes) > 20)
	await clicar("Mostrar ou esconder: Entregas")
	await conferir("a legenda esconde um tipo", _mapa.desenho.escondidos.has("entrega"))
	await clicar("Mostrar ou esconder: Entregas")
	await clicar("Enquadrar o mapa inteiro")
	await escrever("Procurar no mapa", "titulos")
	await conferir("a busca acende só o que acha", _mapa.desenho._acesas.size() == 1)
	tecla(KEY_ENTER)
	await passar(150)
	await conferir("Enter leva até lá", _mapa._escolhido == no("A letra dos títulos é grossa"))
	await foto("o3-busca")
	await escrever("Procurar no mapa", "")
	await clicar("Apagar da memória")
	await passar(100)
	await clicar("Apagar", "Button")
	await esperar("apagar tira do mapa", func() -> bool: return no("A letra dos títulos é grossa") == "", 4)


func geral() -> void:
	await clicar("Nota para todas as salas")
	await passar(150)
	await conferir("sem cofre geral, oferece criar", achar("As notas daqui valem para todas as salas.", "Label", true) != null)
	# É a senha que a carteira de mentira devolve.
	await escrever("Senha", "sk-or-teste")
	await escrever("A mesma senha de novo", "sk-or-teste")
	await conferir("abrir sozinho só com a senha guardada", achar("Abrir junto com o programa") == null)
	await clicar("Lembrar a senha neste computador", "CheckButton")
	await clicar("Abrir junto com o programa", "CheckButton")
	await foto("o4-cofre-geral")
	await clicar("Criar cofre")
	await esperar("cria e abre o cofre geral", func() -> bool: return e.cofre_geral().get("aberto", false) and e.cofre_geral().abre_sozinho and dialogos() == 1, 10)
	await clicar("Nota para todas as salas")
	await passar(100)
	await escrever("Título. Ex.: Cores da marca", "Cores")
	await escrever("O que todas as equipes precisam saber", "Azul e branco. Veja [[Marca]].")
	await foto("o5-nota")
	await clicar("Salvar")
	await esperar("a nota entra no mapa, ligada ao assunto", func() -> bool: return no("Cores") != "" and _mapa.desenho.bolas[_mapa.desenho.qual(no("Cores"))].vizinhas.any(func(v: int) -> bool: return _mapa.desenho.bolas[v].titulo == "Marca"), 5)
	await conferir("e já aberta ao lado", achar("Vale para todas as salas", "Label") != null)
	await clicar("Mudar")
	await passar(200)
	await escrever("O que todas as equipes precisam saber", "Verde e branco. Veja [[Marca]].")
	await clicar("Salvar")
	await esperar("muda a nota", func() -> bool: return str(_mapa._nos.get(no("Cores"), {}).get("texto", "")).begins_with("Verde"), 5)
	await passar(300)
	await foto("o6-geral")
	await clicar("Fechar (Esc)")
	p.abrir(TelaCofre.new(e))
	await passar(200)
	await foto("o7-cofres")
	await clicar("Abrir junto com o programa", "CheckButton")
	await esperar("dá para desligar", func() -> bool: return not e.cofre_geral().abre_sozinho, 4)
	await clicar("Fechar")
	await e.criar_equipe([{"papel": "redator"}], "Outra sala")
	await passar(500)
	p.abrir(TelaMapa.new(e))
	_mapa = p.tela.get_child(-1)
	await esperar("a nota geral aparece na outra sala", func() -> bool: return no("Cores") != "" and no("Loja") == "", 5)
	await clicar("Fechar (Esc)")
	# Direto no mapa, sem ter passado pela aba Memória.
	await e.trocar_projeto(e.projetos.filter(func(x: Dictionary) -> bool: return x.id != e.projeto.id)[0])
	await passar(400)
	await conferir("a sala abre sem as anotações na mão", e.memorias.is_empty())
	await ferramenta("Mapa da memória")
	_mapa = p.tela.get_child(-1)
	await esperar("o mapa busca as anotações", func() -> bool: return no("O logo é azul") != "" and not e.memorias.is_empty() and _mapa.desenho.assentado(), 8)
	await passar(200)
	await clicar_em(na_tela(no("O logo é azul")))
	await conferir("e dá para corrigir e apagar", achar("Corrigir") != null and achar("Apagar da memória") != null)
	await clicar("Corrigir")
	await passar(100)
	await conferir("com os assuntos já usados", achar("Usar o assunto Loja") != null)
	await clicar("Cancelar")
	# Na menor janela, com uma nota comprida.
	await e.programa.pedir("POST", "/v1/cofres/geral/notas", {"titulo": "Manual da marca", "texto": "Use sempre o azul. ".repeat(120)})
	get_window().size = Vector2i(980, 620)
	_mapa._ler()
	await esperar("a nota comprida chega", func() -> bool: return no("Manual da marca") != "", 5)
	_mapa.ver(no("Manual da marca"))
	await passar(600)
	await conferir("na janela pequena, nada fica de fora", _cabe(_mapa._moldura) and _cabe(achar("Nota para todas as salas")) and _cabe(achar("Fechar (Esc)")) and _cabe(_mapa._rola_lado) and _mapa.desenho.size.x > 300 and _mapa.desenho.size.y > 250)
	await foto("o9-pequena")
	get_window().size = Vector2i(1360, 820)
	await passar(300)


## Muita coisa: continua leve e legível.
func enorme() -> void:
	var nos := [{"id": "sala", "tipo": "sala", "titulo": "Sala"}]
	var pares := []
	for i in 14:
		nos.append({"id": "a%d" % i, "tipo": "assunto", "titulo": "Assunto %d" % i})
		pares.append(["sala", "a%d" % i])
	for i in 320:
		nos.append({"id": "m%d" % i, "tipo": ["memoria", "nota", "entrega"][i % 3], "titulo": "Uma coisa que a equipe sabe %d" % i})
		pares.append(["a%d" % (i * i % 14), "m%d" % i])
	_mapa.desenho.mostrar(nos, pares)
	_mapa.desenho.ver_tudo()
	var pior := 0
	while not _mapa.desenho.assentado():
		await get_tree().process_frame
		var t := Time.get_ticks_usec()
		_mapa.desenho._process(0)
		pior = maxi(pior, Time.get_ticks_usec() - t)
	await conferir("335 bolinhas: o cálculo não trava a tela (%.1f ms)" % (pior / 1000.0), pior < 16000)
	await passar(200)
	await foto("o8-enorme")
