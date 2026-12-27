extends "res://testes/novas.gd"
## O tempo na janela da sala e o campeonato de pebolim.


func vidro(qual: String) -> float:
	return (p.sala._janelas[0].material_override as ShaderMaterial).get_shader_parameter(qual)


func na_tela(o: Vector3) -> Vector2:
	return p.sala.camera.unproject_position(o)


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4 and p.sala.pessoas.size() == 4)
	await passar(400)
	await tempo()
	await pebolim()


func tempo() -> void:
	await conferir("sem cidade, nada muda", e.clima.cidade == "" and not p.relogio._graus.visible and vidro("chuva") == 0)
	await clicar("Configurações: sons, avisos, gasto, câmera e cópia de segurança")
	await clicar("Sala e câmera")
	await escrever("Sua cidade", "nada")
	await clicar("Procurar a cidade")
	await esperar("cidade que não existe", func() -> bool: return achar("Não achei essa cidade. Confira o nome.", "Label") != null, 4)
	await escrever("Sua cidade", "vila teste")
	tecla(KEY_ENTER)
	await esperar("mostra as cidades", func() -> bool: return achar("Vila Teste, Estado, País", "Button") != null, 4)
	await foto("w1-cidade")
	await clicar("Vila Teste, Estado, País")
	await esperar("mostra o tempo", func() -> bool: return achar("9 graus, chuva", "Label") != null, 4)
	await conferir("com o crédito", achar("Clima: Open-Meteo.com", "Label", true) != null)
	await foto("w2-ligado")
	await clicar("Concluir")
	await conferir("chove na janela", vidro("chuva") == 1 and vidro("frio") > 0.3 and vidro("neve") == 0)
	await conferir("e os graus ficam ao lado da hora", p.relogio._graus.visible and p.relogio._graus.text == "9°")
	await foto("w3-sala")
	var lugar := {"cidade": "Vila Teste", "lat": -10.1, "lon": -20.9}
	for x: Array in [[75, "neve"], [95, "raio"], [45, "neblina"]]:
		gravar("tempo", '{"temperature_2m": 1, "weather_code": %d}' % x[0])
		await e.morar_em(lugar)
		await conferir(x[1], vidro(x[1]) == 1)
	gravar("tempo", '{"temperature_2m": 27, "weather_code": 0}')
	await e.morar_em(lugar)
	await conferir("com sol, o vidro fica limpo", vidro("cinza") == 0 and vidro("frio") == 0 and p.relogio._graus.text == "27°")
	await e.morar_em({"cidade": ""})
	await esperar("desligar esconde", func() -> bool: return not p.relogio._graus.visible, 2)


func pebolim() -> void:
	await conferir("ninguém tem o troféu ainda", not p.sala.trofeu.visible)
	await clicar("Duas soluções, versões", "Button", true)
	await clicar("Abrir: Campeonato de pebolim")
	await conferir("explica como funciona", achar("Ninguém jogou ainda.", "Label", true) != null and achar("Apagar todas as partidas desta sala") == null)
	await clicar("Quem estiver livre vai até a mesa. Não gasta nada.")
	await esperar("dois vão jogar", func() -> bool: return p.sala.pebolim.jogando(), 20)
	var j := p.sala.pebolim.jogadores.duplicate()
	p.sala.pebolim.placar = [4, 2]
	p.sala.pebolim._marcar(0)
	await esperar("a partida conta", func() -> bool: return not e.campeonato.mes.is_empty(), 5)
	var campeao: String = e._agente(j[0].id).nome
	await conferir("com o placar certo", e.campeonato.mes[0].nome == campeao and e.campeonato.ultimas[0].sofridos == 2)
	await esperar("e o vencedor leva o troféu", func() -> bool: return p.sala.trofeu.visible and p.sala.trofeu.dono == campeao, 2)
	for i in 4:
		await e.guardar_partida(agente("Revisor").id, agente("Testador").id if i % 2 else agente("Programador").id, i)
	await passar(200)
	await conferir("o troféu troca de mão", p.sala.trofeu.dono == e.campeonato.mes[0].nome)
	await e.guardar_partida(9999, agente("Revisor").id, 1)
	await conferir("partida de quem não é da sala não conta", e.campeonato.sempre.reduce(func(s: int, x: Dictionary) -> int: return s + int(x.vitorias), 0) == 5)
	await foto("w4-trofeu")
	for x in p.sala.pessoas:
		x.onde.x = maxf(x.onde.x, -5)
	await passar(60)
	await clicar_em(na_tela(p.sala.trofeu.position + Vector3(0, 0.35, 0)))
	await passar(250)
	await conferir("clicar no troféu abre a tabela", achar("Está com o troféu deste mês", "Label", true) != null)
	await foto("w5-tabela")
	await clicar("Desde o começo")
	await conferir("a tabela de sempre", achar("Últimas partidas", "Label") != null)
	get_window().size = Vector2i(980, 620)
	await passar(400)
	await foto("w6-pequena")
	await conferir("a tabela cabe na janela pequena", Rect2(Vector2.ZERO, p.tela.size).encloses(achar("Quem estiver livre vai até a mesa. Não gasta nada.").get_global_rect()))
	await clicar("Recomeçar do zero")
	await passar(150)
	await clicar("Apagar as partidas")
	await esperar("zera e tira o troféu", func() -> bool: return e.campeonato.sempre.is_empty() and not p.sala.trofeu.visible, 4)
