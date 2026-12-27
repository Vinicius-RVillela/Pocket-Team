extends "res://testes/projeto.gd"
## Debate, ajustar um trecho, missões ligadas, skills, legenda e reserva.


func lista(dica: String) -> OptionButton:
	for o: OptionButton in p.tela.find_children("*", "OptionButton", true, false):
		if o.tooltip_text == dica and o.is_visible_in_tree():
			return o
	return null


func ferramenta(nome: String) -> void:
	await clicar("Duas soluções, versões", "Button", true)
	await clicar("Abrir: " + nome)
	await passar(150)


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4 and p.sala.pessoas.size() == 4)
	await passar(500)
	await debate()
	await trecho()
	await ligadas()
	await skills()
	await legenda()
	await reserva()


func debate() -> void:
	for x in p.sala.pessoas:
		x.onde = Vector2(-6.5 + x.id % 5, p.sala.fundo / 2 - 0.6)
		x._rota.clear()
		x.destino = null
		x._pausa = 4
	await passar(80)
	await clicar_em(p.sala.camera.unproject_position(p.sala.botao_debate.position + Vector3(0, 0.75, 0)))
	await passar(250)
	await conferir("o botão verde abre o debate", achar("Debate na mesa de vidro", "Label") != null)
	await escrever("Ex.: Lançar agora ou esperar o Natal?", "Cor PRENDE")
	await escrever("A favor", "Azul")
	await conferir("diz quanto gasta", achar("Gasta 5 mensagens do seu plano.", "Label") != null)
	var o := lista("Quem dá o veredito")
	o.select(1)
	o.item_selected.emit(1)
	await conferir("a mesma pessoa não julga a si mesma", (achar("Começar o debate") as Button).disabled)
	o.select(0)
	o.item_selected.emit(0)
	await foto("n1-debate")
	await clicar("Começar o debate")
	await esperar("começou", func() -> bool: return e.em_debate() and e.na_mesa().size() == 3, 6)
	await passar(300)
	await clicar("Fechar")
	await esperar("os três vão para a mesa de vidro", func() -> bool: return p.sala.bancada.lugares.all(func(l: Mapa.Lugar) -> bool: return p.sala.pessoas.any(func(x: Personagem) -> bool: return x.posto == l and x.onde.distance_to(l.onde) < 0.05)), 20)
	await foto("n2-mesa-de-vidro")
	gravar("libera", "")
	await esperar("veredito", func() -> bool: return e.reuniao.get("resultado") == "Veredito: vamos de azul.", 15)
	DirAccess.remove_absolute(_pasta + "/libera")


func trecho() -> void:
	await esperar("a equipe fica livre", func() -> bool: return achar("O que a equipe deve fazer?") != null, 5)
	await escrever("O que a equipe deve fazer?", "Um texto")
	tecla(KEY_ENTER)
	await esperar("missão pronta", func() -> bool: return e.missao.get("estado") == "concluida", 20)
	await passar(400)
	await clicar("Quadro", "Button", true)
	await passar(150)
	await clicar("Ajustar só um trecho")
	await passar(150)
	var d: TelaTrecho = p.tela.get_child(-1)
	await conferir("mostra o resultado", d._texto.text == "Resposta final")
	await escrever("O que mudar neste trecho? Ex.: deixe mais curto", "Troque")
	await clicar("Enviar")
	await conferir("sem marcar, explica", d.erro.visible)
	d._texto.select(0, 9, 0, 14)
	d._marcou()
	await conferir("marca o trecho", achar("Trecho marcado: “final”", "Label") != null)
	await foto("n3-trecho")
	await clicar("Enviar")
	await esperar("só o trecho muda", func() -> bool: return d._texto.text == "Resposta pedaço NOVO", 10)
	await clicar("Desfazer o último ajuste")
	await esperar("e dá para desfazer", func() -> bool: return d._texto.text == "Resposta final", 5)
	await clicar("Fechar")
	while dialogos():
		(p.tela.get_children().filter(func(c: Node) -> bool: return c is Dialogo and not c.is_queued_for_deletion())[-1] as Dialogo).fechar()


func ligadas() -> void:
	await e.anotar_na_fila("Primeira DEVAGAR")
	await e.anotar_na_fila("Segunda", false, true)
	p.abrir(TelaFila.new(e))
	await esperar("mostra de quem depende", func() -> bool: return achar("Ligada: usa o resultado de", "Label", true) != null, 5)
	await foto("n4-ligadas")
	gravar("libera", "")
	await esperar("a segunda recebe o resultado da primeira", func() -> bool: return str(e.missao.get("pedido", "")).contains("Segunda") and e.missao.estado == "concluida", 25)
	(p.tela.get_child(-1) as Dialogo).fechar()


func skills() -> void:
	await ferramenta("Skills dos agentes")
	await clicar("Escrever a minha")
	await escrever("Ex.: Legenda para Instagram", "Resumo curto")
	await escrever("Ex.: Quando pedirem um texto para o Instagram", "Quando pedirem resumo")
	await escrever("Ex.: 1. Comece com uma pergunta. 2. Use frases curtas. 3. Termine com um convite.", "Use três frases.")
	await clicar("Salvar skill")
	await esperar("skill na lista", func() -> bool: return dialogos() == 1 and achar("Resumo curto", "Label") != null, 5)
	(p.tela.get_child(-1) as Dialogo).fechar()
	p.tela.add_child(TelaSkillsDoAgente.new(e, agente("Programador")))
	await passar(300)
	await clicar("Usar a skill Resumo curto", "CheckButton")
	await esperar("ligada", func() -> bool: return achar("1 de 8 ligadas", "Label") != null, 4)
	await foto("n5-skills")
	var r := await e.programa.pedir("GET", "/v1/agentes/%d/skills" % agente("Programador").id)
	await conferir("guardada no agente certo", r.dados.size() == 1)
	await clicar("Fechar")


func legenda() -> void:
	DirAccess.make_dir_recursive_absolute(_pasta + "/dados/voz")
	gravar("dados/voz/ggml-x.bin", "x")
	OS.execute("ffmpeg", ["-v", "error", "-y", "-f", "lavfi", "-i", "color=c=blue:s=160x120:d=1:r=10", "-f", "lavfi", "-i", "sine=d=1", _pasta + "/filme.mp4"])
	await ferramenta("Transcrever e resumir")
	(p.tela.get_child(-1) as TelaLegendas).usar(_pasta + "/filme.mp4")
	await clicar("Transcrever")
	await esperar("legenda pronta", func() -> bool: return e.legenda.get("estado") == "pronta" and achar("Pronto: filme", "Label", true) != null, 20)
	await conferir("ao lado do vídeo", FileAccess.file_exists(_pasta + "/filme.srt"))
	await foto("n6-legenda")
	await clicar("Fechar")


func reserva() -> void:
	await clicar("Configurações: sons, avisos, gasto, câmera e cópia de segurança")
	await clicar("Gasto")
	await passar(150)
	await conferir("40% do limite de 5 horas e 20% da semana", achar("guardar 40%", "Label") != null and achar("guardar 20%", "Label") != null)
	await foto("n7-reserva")
	await clicar("Concluir")
	gravar("uso", "0.7 4102444800\n")
	e.falar(e.agentes[1], "Oi")
	await esperar("avisa que a reserva está guardada", func() -> bool: return achar("Reserva guardada: os últimos 40% do limite de 5 horas são seus.", "Label") != null, 8)
	await foto("n8-aviso")
	e.falar(e.agentes[2], "Espere a vez")
	await conferir("com o número certo", achar("A equipe já usou 70%", "Label", true) != null)
	await esperar("fica na fila", func() -> bool: return not e.agentes[2].execucoes.is_empty(), 3)
	await passar(700)
	await conferir("a equipe espera", not e.agentes[2].rodando() and not e.agentes[2].execucoes.is_empty())
	await clicar("Usar a reserva")
	await esperar("você libera e ela anda", func() -> bool: return e.agentes[2].execucoes.is_empty() and e.reserva.is_empty(), 8)
