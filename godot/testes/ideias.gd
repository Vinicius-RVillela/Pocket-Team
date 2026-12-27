extends "res://testes/novas.gd"
## Chamar pelo nome, entrevista antes da missão e tempestade de ideias no quadro branco.


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4 and p.sala.pessoas.size() == 4)
	await passar(400)
	nomes()
	await pelo_nome()
	await entrevista()
	await tempestade()
	await virar()


func nomes() -> void:
	var l: Array[Agente] = []
	for n: String in ["Ana", "Ana Júlia", "João Souza"]:
		l.append(Agente.new({"id": l.size() + 1, "nome": n, "modelo": "", "papel": ""}))
	var quem := func(t: String) -> Array:
		var r := Chamar.quem(t, l)
		return [r.agente.nome, r.resto, r.certo] if r else []
	conferir("com vírgula", quem.call("ana, revise isso") == ["Ana", "Revise isso", true])
	conferir("o nome mais comprido ganha", quem.call("Ana Julia: veja") == ["Ana Júlia", "Veja", true])
	conferir("sem acento e só o primeiro nome", quem.call("joao, oi") == ["João Souza", "Oi", true])
	conferir("com arroba", quem.call("@ana revise") == ["Ana", "Revise", true])
	conferir("sem vírgula, fica em dúvida", quem.call("Ana revise") == ["Ana", "Revise", false])
	conferir("nome no meio não conta", quem.call("Peça para Ana, por favor") == [] and quem.call("Anacleto, oi") == [] and quem.call("Ana,") == [])


func pelo_nome() -> void:
	await escrever("O que a equipe deve fazer?", "programador, conte as linhas")
	await conferir("diz para quem vai", achar("Vai só para Programador") != null)
	await foto("i1-pelo-nome")
	tecla(KEY_ENTER)
	await esperar("abre a conversa dele", func() -> bool: return e.aberto == agente("Programador") and e.mensagens.any(func(m: Dictionary) -> bool: return m.autor == "usuario" and m.texto == "Conte as linhas"), 6)
	await conferir("a equipe não recebeu nada", e.missao.is_empty() and achar("Vai só para Programador") == null)
	await esperar("ele responde", func() -> bool: return agente("Programador").execucoes.is_empty(), 8)
	e.abrir(null)
	await passar(100)
	await escrever("O que a equipe deve fazer?", "Programador bom precisa de café")
	await conferir("sem vírgula, só oferece", achar("Mandar só para Programador") != null and not p.falar.so_para_um())
	await clicar("Mandar só para Programador")
	await conferir("e a pessoa escolhe", p.falar.so_para_um())
	await clicar("Vai só para Programador")
	await conferir("e desfaz", not p.falar.so_para_um())


func entrevista() -> void:
	await escrever("O que a equipe deve fazer?", "ENTREVISTE Um convite")
	await clicar("Perguntar antes")
	await esperar("guarda a escolha", func() -> bool: return e.pref("entrevista", false), 3)
	await clicar("Enviar")
	await esperar("as perguntas aparecem sozinhas", func() -> bool: return achar("Para quem é?", "Label") != null, 12)
	await clicar("Clientes")
	await escrever("Ou escreva do seu jeito", "Só os antigos")
	await foto("i2-entrevista")
	await clicar("Fechar (Esc)")
	await passar(200)
	await conferir("fechar não perde: o topo lembra", achar("Responder") != null and achar("Quadro: esperando você") != null)
	await foto("i3-topo")
	await clicar("Responder")
	await passar(300)
	await conferir("as três perguntas", (p.tela.get_child(-1) as TelaEntrevista)._respostas.size() == 3)
	await clicar("Clientes")
	await escrever("Ou escreva do seu jeito", "Só os antigos")
	await clicar("Começar a missão")
	await esperar("a missão anda", func() -> bool: return e.missao.get("entrevista") == "feita" and dialogos() == 0, 6)
	await conferir("com as respostas guardadas", e.missao.perguntas[0].resposta == "Clientes. Só os antigos")
	await esperar("e termina", func() -> bool: return e.missao.get("estado") == "concluida", 20)
	await e.mudar_pref({"entrevista": false})


func no_quadro() -> Vector2:
	return p.sala.camera.unproject_position(p.sala.quadro_ideias.position + Vector3(0, 0.82, 0.02))


func tempestade() -> void:
	for x in p.sala.pessoas:
		x.onde = Vector2(-6.5 + x.id % 5, p.sala.fundo / 2 - 0.6)
		x._rota.clear()
		x.destino = null
		x._pausa = 4
	await passar(80)
	await clicar_em(no_quadro())
	await passar(300)
	await conferir("o quadro branco abre a tela de ideias", achar("Sobre o que a equipe deve ter ideias?", "Label") != null)
	var d: TelaIdeias = p.tela.get_child(-1)
	await conferir("quase na tela cheia", d._moldura.size.x > p.tela.size.x * 0.9 and d._moldura.size.y > p.tela.size.y * 0.85)
	await conferir("não começa sem tema", (achar("Pedir ideias") as Button).disabled)
	await escrever("Ex.: Como vender mais canecas no Dia das Mães?", "PRENDE Natal da loja")
	await conferir("diz quanto gasta", achar("Gasta 3 mensagens do seu plano.", "Label", true) != null)
	await foto("i4-tema")
	await clicar("Pedir ideias")
	await esperar("cada um aparece pensando", func() -> bool: return achar("Programador está pensando…", "Label") != null and e.pensando().size() == 3, 6)
	await conferir("não é uma reunião", not e.em_reuniao() and e.reuniao.is_empty() and e.na_mesa().is_empty())
	await clicar("Fechar (Esc)")
	await esperar("os três vão para trás do quadro", func() -> bool: return p.sala.quadro_ideias.lugares.slice(0, 3).all(func(l: Mapa.Lugar) -> bool: return p.sala.pessoas.any(func(x: Personagem) -> bool: return x.posto == l and x.onde.distance_to(l.onde) < 0.05)), 20)
	await foto("i5-pensando")
	gravar("libera", "")
	await esperar("as ideias chegam ao quadro da sala", func() -> bool: return p.sala.quadro_ideias.papeis() >= 2 and e.pensando().is_empty(), 12)
	DirAccess.remove_absolute(_pasta + "/libera")
	await passar(500)
	await foto("i6-papeis")
	p.abrir(TelaIdeias.new(e))
	await passar(300)
	await escrever("Cole a sua ideia. Ex.: Brinde na primeira compra", "Brinde: um chaveiro na primeira compra")
	await clicar("Colar")
	await esperar("cola a da pessoa", func() -> bool: return achar("Brinde", "Label") != null and achar("Você", "Label") != null, 4)
	var antes: int = e.ideias[0].ideias.size()
	await clicar("Dar 3 votos a Brinde")
	await esperar("guarda os votos", func() -> bool: return e.ideias[0].ideias[-1].votos == 3, 4)
	await passar(200)
	await clicar("Dar 1 voto a Vitrine viva")
	await esperar("e os de outra", func() -> bool: return achar("Só as votadas (2)") != null, 4)
	await foto("i7-votos")
	get_window().size = Vector2i(980, 620)
	await passar(400)
	await foto("i9-pequena")
	await conferir("cabe na janela pequena", ["Colar", "Mais ideias", "Fechar (Esc)"].all(func(t: String) -> bool: return Rect2(Vector2.ZERO, p.tela.size).encloses(achar(t).get_global_rect())))
	get_window().size = Vector2i(1360, 820)
	await passar(300)
	await clicar("Só as votadas (2)")
	await passar(150)
	await conferir("mostra a mais votada primeiro", (p.tela.get_child(-1) as TelaIdeias)._papeis.get_child_count() == 2 and achar("Vale-troca", "Label", true) == null)
	await clicar("Só as votadas (2)")
	await passar(150)
	await clicar("Tirar do quadro: Vitrine viva")
	await esperar("tira do quadro", func() -> bool: return e.ideias[0].ideias.size() == antes - 1, 4)
	await passar(200)
	await clicar("Mais ideias")
	await passar(200)
	await conferir("outra rodada diz o preço", achar("Gasta 3 mensagens do seu plano.", "Label") != null)
	gravar("libera", "")
	await clicar("Pedir")
	await esperar("e cola as que faltavam", func() -> bool: return e.pensando().is_empty() and e.ideias[0].ideias.any(func(i: Dictionary) -> bool: return i.titulo == "Vitrine viva"), 12)


func virar() -> void:
	var antes: int = e.missao.id
	await passar(300)
	await clicar("Pedir à equipe para fazer: Brinde")
	await passar(250)
	await foto("i8-virar")
	await clicar("Começar a missão")
	await esperar("a vencedora vira missão", func() -> bool: return e.missao.id > antes and str(e.missao.pedido).begins_with("Brinde: um chaveiro") and dialogos() == 0, 6)
	await esperar("e a equipe faz", func() -> bool: return e.missao.estado == "concluida", 20)
	DirAccess.remove_absolute(_pasta + "/libera")
	p.abrir(TelaIdeias.new(e))
	await passar(250)
	await clicar("Apagar")
	await passar(200)
	await clicar("Apagar o quadro")
	await esperar("apagado, volta a pedir um tema", func() -> bool: return e.ideias.is_empty() and achar("Sobre o que a equipe deve ter ideias?", "Label") != null, 5)
	await clicar("Fechar (Esc)")
