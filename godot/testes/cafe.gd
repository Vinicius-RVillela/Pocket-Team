extends "res://testes/novas.gd"
## A pausa para o café, a tradução, o botão de parar tudo e a explicação do comando.


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4 and p.sala.pessoas.size() == 4)
	await passar(500)
	await cafe()
	await traducao()
	await atalhos()


func atalhos() -> void:
	e.abrir(null)
	TelaConfiguracoes._aba = 4
	var tela := TelaConfiguracoes.new(e, p.sons)
	p.abrir(tela)
	await passar(500)
	await foto("c6-atalhos")
	await clicar("Trocar")
	await passar(200)
	tecla(KEY_J)
	await passar(300)
	await conferir("letra sozinha é recusada", achar("Use junto com Ctrl", "Label", true) != null and Atalhos.tecla(e, "camera") == "Ctrl+0")
	var nova := InputEventKey.new()
	nova.keycode = KEY_F
	nova.ctrl_pressed = true
	await conferir("não deixa repetir o de outra ação", not Atalhos.recusa(e, "parar", nova).is_empty())
	nova.keycode = KEY_J
	tecla(KEY_J, 0, false, true)
	await esperar("o atalho novo é guardado", func() -> bool: return Atalhos.tecla(e, "camera") == "Ctrl+J", 6)
	await passar(700)
	await clicar("Nunca")
	await esperar("o café pode ser desligado", func() -> bool: return e.pref("cafe", "normal") == "nunca", 6)
	await foto("c7-atalhos")
	await clicar("Voltar aos atalhos de fábrica")
	await esperar("voltam os de fábrica", func() -> bool: return Atalhos.tecla(e, "camera") == "Ctrl+0", 6)
	tela.fechar()


func cafe() -> void:
	var a: Agente = agente("Revisor")
	var c: Cafe = p.cafe
	await conferir("sem trabalho, ninguém pede café", not c._balao.visible)
	await e.falar(a, "ESPERE um pouco")
	await esperar("ele trabalha", func() -> bool: return a.rodando(), 20)
	e.cansaco[a.id] = Cafe.CANSA
	await esperar("aparece o balão", func() -> bool: return c._balao.visible, 4)
	await passar(300)
	await foto("c1-balao")
	await clicar_em(c._balao.get_global_rect().get_center())
	await passar(600)
	await conferir("o personagem vem à frente e pergunta", c.aberta() and achar("Trabalhei bastante", "Label", true) != null)
	await foto("c2-pergunta")
	await clicar("Sim, pode")
	await passar(600)
	await conferir("oferece descansar ou passar", achar("Descansar e voltar depois") != null and achar("Passar para ", "Button", true) != null)
	await conferir("e ainda não parou nada", a.rodando())
	await foto("c3-como")
	await clicar("Descansar e voltar depois")
	await esperar("ele para", func() -> bool: return not a.rodando(), 10)
	await esperar("e fica o balão de voltar", func() -> bool: return c.descansando.has(a.id) and c._voltas[a.id].visible, 6)
	await passar(300)
	await foto("c4-descansando")
	var antes: int = e.sessoes.size()
	gravar("libera", "")
	await clicar_em(c._voltas[a.id].get_global_rect().get_center())
	await passar(500)
	await clicar("Sim, volte")
	await esperar("volta numa conversa nova", func() -> bool: return e.sessoes.size() > antes and not c.descansando.has(a.id), 15)


func traducao() -> void:
	await esperar("todos livres", func() -> bool: return e.agentes.all(func(x: Agente) -> bool: return x.execucoes.is_empty()), 30)
	var t := await e.traduzir("Bom dia", "en")
	await conferir("a tradução volta", not t.is_empty())
	await e.abrir(agente("Revisor"))
	await passar(1000)
	await conferir("as respostas têm traduzir e ouvir", achar("EN", "Button") != null and achar("Ouvir", "Button") != null)
	await foto("c5-conversa")
