class_name Cartoes
## Diálogos pequenos: sala nova, sala vazia e o quadro de tarefas.

const _NOMES := {"pendente": "Na fila", "fazendo": "Fazendo", "entregue": "Pronta", "falhou": "Falhou"}
const _CORES := {"pendente": Ui.LILAS, "fazendo": Ui.AMARELO, "entregue": Color("bdebcf"), "falhou": Color("ffc9bc")}


## Em que pé está a tarefa, contando a conferência do colega.
static func _estado(t: Dictionary) -> String:
	var r: Dictionary = {} if t.revisoes.is_empty() else t.revisoes[-1]
	var quem: String = r.revisor if r.get("revisor") else "um colega"
	if t.estado == "fazendo" and t.fase != "trabalho":
		return "Sendo conferida por " + quem if t.fase == "revisao" else "Corrigindo o que %s apontou" % quem
	match t.conferida:
		"aprovada": return "Pronta, aprovada por " + quem
		"ressalvas": return "Pronta, com ressalvas de " + quem
		"nao_conferida": return "Pronta, mas ninguém conseguiu conferir"
	return _NOMES.get(t.estado, t.estado)


static func _detalhe(t: Dictionary) -> String:
	var texto := str(t.resultado) if t.get("resultado") else str(t.descricao)
	for r: Dictionary in t.revisoes:
		if r.aprovado != null and r.motivo:
			texto += "\n\n%s %s: %s" % [r.revisor if r.get("revisor") else "Um colega", "aprovou" if r.aprovado else "devolveu", r.motivo]
	return texto


static func sala_vazia(e: Estado, montar: Callable) -> Control:
	var c := Ui.coluna([Ui.paragrafo("Ninguém trabalha aqui ainda", 20, Ui.TINTA, 800), Ui.paragrafo("Escolha uma equipe para ocupar as mesas.")], 9)
	var n := e.sessoes.size()
	if n:
		c.add_child(Ui.paragrafo("Há 1 conversa guardada aqui. Monte a equipe e procure por ela na busca geral." if n == 1
			else "Há %d conversas guardadas aqui. Monte a equipe e procure por elas na busca geral." % n, 15, Ui.SUAVE))
	c.add_child(Ui.botao("Equipe de desenvolvimento", e.montar_equipe.bind("desenvolvimento")))
	c.add_child(Ui.botao("Equipe de negócios", e.montar_equipe.bind("negocios")))
	if not e.projeto.is_empty():
		c.add_child(Ui.botao("Montar a minha equipe", montar, "Leve", "Escolher quantas pessoas e a profissão de cada uma"))
	var p := Ui.cartao(c, Ui.PAPEL, Vector2(22, 20))
	p.custom_minimum_size.x = 420
	return p


## Dá a nota e diz o que aconteceu.
static func _refazer(e: Estado, d: Dialogo, id: int) -> void:
	var t := await Dialogo.perguntar(d.get_parent(), "O que deve mudar?", "Ex.: O texto ficou longo. Quero só três frases.", 3, "", "Refazer")
	if t:
		await _avaliar(e, d, id, false, t)


static func _avaliar(e: Estado, d: Dialogo, id: int, gostou: bool, texto := "") -> void:
	var r := await e.dar_nota(id, gostou, texto)
	if not is_instance_valid(d):
		return
	d.falhar(e.aviso if r == "erro" else "")
	if r == "erro":
		e.aviso = ""
	elif not gostou:
		d.fechar()


## As estrelas e "Refaça", ou o que já foi respondido.
static func _nota(e: Estado, d: Dialogo, m: Dictionary) -> Control:
	var n: Variant = m.get("nota")
	var com: bool = n is Dictionary and n.get("estrelas") != null
	if n == null or com or n.gostou:
		var est := Estrelas.new(int(n.estrelas) if com else 0, 22)
		est.escolheu.connect(func(k: int) -> void: await _com_estrelas(e, d, m.id, k, str(n.texto) if n and k else ""))
		var l := Ui.linha([Ui.paragrafo("O que achou? A equipe guarda o seu gosto na memória." if n == null else str(n.texto) if n.texto else "A equipe lembra desta nota." if com else "Você gostou desta entrega. A equipe lembra disso.", 14), est])
		if n and not com:
			l.add_child(Ui.botao("Desfazer", func() -> void: e.tirar_nota(m.id), "Leve", "A equipe esquece esta nota"))
			return l
		if n:
			l.add_child(Ui.botao("Mudar o porquê" if n.texto else "Dizer por quê", func() -> void:
				var t := await Dialogo.perguntar(d.get_parent(), "Por que essa nota?", "Ex.: Gostei do tom direto, mas ficou longo.", 3, str(n.texto), "Guardar")
				if t and is_instance_valid(d):
					_com_estrelas(e, d, m.id, est.nota, t), "Leve"))
		l.add_child(Ui.botao("Refaça", _refazer.bind(e, d, m.id), "Tomate", "Diga o que mudar e a equipe refaz"))
		return l
	if n is Dictionary:
		return Ui.linha([Ui.paragrafo("Você pediu para refazer: " + str(n.texto), 14, Ui.TINTA, 600),
			Ui.botao("Desfazer", func() -> void: e.tirar_nota(m.id), "Leve", "A equipe esquece esta nota")])
	return Control.new()


## A estrela é só opinião; para mudar a entrega existe o "Refaça".
static func _com_estrelas(e: Estado, d: Dialogo, id: int, n: int, texto: String) -> void:
	var foi := await e.dar_estrelas_a_missao(id, n, texto)
	if is_instance_valid(d):
		d.falhar("" if foi else e.aviso)
	if not foi:
		e.aviso = ""


## A missão inteira num documento, na pasta Documentos.
static func _exportar(e: Estado, d: Dialogo, linha: HBoxContainer, missao: Callable, formato: String) -> void:
	Ui.limpar(linha)
	d.falhar("")
	linha.add_child(Ui.paragrafo("Montando o documento…", 14, Ui.SUAVE))
	var r := await e.programa.pedir("POST", "/v1/missoes/%d/exportar" % missao.call().id, {"formato": formato}, 120)
	if not is_instance_valid(d):
		return
	Ui.limpar(linha)
	if not r.certo():
		d.falhar(r.erro)
		return
	var caminho := str(r.dados.caminho)
	var abrir := func(pasta: bool) -> void:
		var x := await e.programa.pedir("POST", "/v1/exportados/abrir", {"caminho": caminho, "pasta": pasta})
		if is_instance_valid(d):
			d.falhar(x.erro)
	var nome := Ui.paragrafo("Salvo: " + caminho.get_file(), 14, Ui.VERDE, 650)
	nome.tooltip_text = caminho
	nome.mouse_filter = Control.MOUSE_FILTER_STOP
	linha.add_child(nome)
	linha.add_child(Ui.botao("Abrir", abrir.bind(false), "Leve", "Abrir o documento"))
	linha.add_child(Ui.botao("Pasta", abrir.bind(true), "Leve", "Mostrar o documento na pasta"))


## Vai para a missão ligada a esta, em outra sala.
static func _ir(e: Estado, d: Dialogo, antiga: bool, id: int) -> void:
	if not await e.ver_missao_antiga(id):
		d.falhar(e.aviso)
		e.aviso = ""
	elif not antiga and is_instance_valid(d):
		d.get_parent().add_child(quadro(e, true))


## O quadro da parede, de perto. Acompanha a missão enquanto está aberto.
## Com `antiga`, mostra a missão guardada em `e.detalhe`.
static func quadro(e: Estado, antiga := false) -> Dialogo:
	var d := Dialogo.new("Quadro de tarefas", 760)
	var abertas := {}
	var testes := {}
	var antes := [0]
	var montar := func() -> void:
		var m := e.detalhe if antiga else e.missao
		if hash(m) == antes[0]:
			return
		antes[0] = hash(m)
		Ui.limpar(d.corpo)
		if m.is_empty():
			d.corpo.add_child(Ui.paragrafo("Nenhuma missão ainda. Peça algo para a equipe na barra de baixo."))
			return
		if m.get("mae_id") != null:
			d.corpo.add_child(Ui.linha([Ui.paragrafo("Ajuda pedida por outra sala", 14, Ui.SUAVE, 650), Ui.botao("Ver quem pediu", _ir.bind(e, d, antiga, m.mae_id), "Leve")]))
		d.corpo.add_child(Ui.texto_livre(str(m.pedido)))
		for t: Dictionary in m.get("tarefas", []):
			var detalhe := Ui.texto_livre(_detalhe(t), 14)
			detalhe.visible = abertas.get(t.id, false)
			var b := Button.new()
			b.text = "Esconder" if detalhe.visible else "Ver"
			b.theme_type_variation = "Leve"
			b.pressed.connect(func() -> void:
				detalhe.visible = not detalhe.visible
				abertas[t.id] = detalhe.visible
				b.text = "Esconder" if detalhe.visible else "Ver")
			var quem: String = t.agente if t.get("agente") else "Sem agente"
			if t.get("trocou_de"):
				quem += " (assumiu no lugar de %s)" % t.trocou_de
			if t.get("sala") or t.get("filha_id"):
				quem = "Sala " + str(t.sala) if t.get("sala") else "Sala que foi excluída"
			var botoes := Ui.linha([b], 2)
			if t.get("filha_id"):
				botoes.add_child(Ui.botao("Ver na sala", _ir.bind(e, d, antiga, t.filha_id), "Leve", "O quadro da missão na outra sala"))
			var c := PanelContainer.new()
			c.add_theme_stylebox_override("panel", Ui.caixa(_CORES.get(t.estado, Ui.LILAS), 12, Vector2(14, 9)))
			c.add_child(Ui.coluna([Ui.linha([Ui.esticar(Ui.coluna([Ui.paragrafo(str(t.titulo), 15, Ui.TINTA, 700),
				Ui.paragrafo("%s · %s%s" % [quem, _estado(t), "" if not t.get("escolha") else " · %s, porque: %s" % [Estado.nome_do_modelo(str(t.modelo)), str(t.escolha).to_lower()]], 13, Ui.SUAVE)], 1)), botoes]), detalhe], 6))
			d.corpo.add_child(c)
		if m.get("plano") == "esperando" and m.estado == "ativa" and not antiga:
			d.corpo.add_child(Ui.linha([Ui.paragrafo("A equipe espera você aprovar este plano.", 15, Ui.TINTA, 700), Ui.botao("Ver o plano", func() -> void: d.get_parent().add_child(TelaPlano.new(e)), "Verde")]))
		if m.get("entrevista") == "esperando" and m.estado == "ativa" and not antiga:
			d.corpo.add_child(Ui.linha([Ui.paragrafo("O coordenador quer saber algumas coisas antes de começar.", 15, Ui.TINTA, 700), Ui.botao("Responder", func() -> void: d.get_parent().add_child(TelaEntrevista.new(e)), "Verde")]))
		if m.get("forma") == "duelo" and m.estado == "concluida":
			d.corpo.add_child(Ui.linha([Ui.paragrafo("Compare as duas soluções e escolha uma." if not m.tarefas.any(func(t: Dictionary) -> bool: return t.escolhida) else "Você já escolheu a solução.", 15, Ui.TINTA, 700),
				Ui.botao("Comparar", func() -> void: d.get_parent().add_child(TelaDuelo.new(e, m)), "Verde")]))
		if m.get("testes"):
			d.corpo.add_child(Ui.rotulo("Testes", 17, 800))
			for t: Dictionary in m.testes:
				d.corpo.add_child(TelaTestes.linha(t, testes))
		if m.get("resultado"):
			d.corpo.add_child(Ui.rotulo("Resultado", 17, 800))
			var pesquisa: bool = m.get("forma") == "pesquisa"
			d.corpo.add_child(Ui.texto_livre(TelaPesquisa.sem_fontes(str(m.resultado)) if pesquisa else str(m.resultado)))
			if m.estado == "concluida":
				var ajustar := Ui.botao("Ajustar só um trecho", func() -> void: d.get_parent().add_child(TelaTrecho.new(e, m)), "Leve", "Mudar uma parte do resultado sem refazer o resto")
				ajustar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				d.corpo.add_child(ajustar)
			if pesquisa:
				d.corpo.add_child(TelaPesquisa.fontes(m.get("fontes", [])))
		if m.get("estado") == "concluida" and m.get("tipo") == "missao" and m.get("mae_id") == null:
			d.corpo.add_child(_nota(e, d, m))
	montar.call()
	e.mudou.connect(montar)
	d.fechou.connect(func() -> void: e.mudou.disconnect(montar))
	var qual := func() -> Dictionary: return e.detalhe if antiga else e.missao
	if qual.call():
		var salvo := Ui.linha([])
		d.pe.get_parent().add_child(salvo)
		d.pe.get_parent().move_child(salvo, d.pe.get_index())
		d.pe.add_child(Ui.botao("Salvar em PDF", _exportar.bind(e, d, salvo, qual, "pdf"), "Leve", "Pedido, tarefas e resultado num PDF em Documentos"))
		d.pe.add_child(Ui.botao("Salvar em Word", _exportar.bind(e, d, salvo, qual, "docx"), "Leve", "Pedido, tarefas e resultado num documento do Word em Documentos"))
		d.pe.add_child(Ui.botao("Arquivos mudados", func() -> void: d.get_parent().add_child(TelaMudancas.new(e, qual.call())), "Leve", "O que esta missão mudou nos arquivos, com desfazer"))
	d.pe.add_child(Ui.botao("Fechar", d.fechar))
	return d


## As ferramentas que não cabem no topo, cada uma com o que faz.
static func ferramentas(e: Estado, pebolim := Callable()) -> Dialogo:
	var d := Dialogo.new("Ferramentas da sala", 720)
	var g := GridContainer.new()
	g.columns = 2
	for s in ["h_separation", "v_separation"]:
		g.add_theme_constant_override(s, 10)
	for f: Array in [["Duas soluções", "Dois agentes fazem o mesmo pedido, cada um do seu jeito, e você fica com o melhor.", TelaDuelo],
			["Versões", "Guarde o projeto como está agora e volte quando quiser. Tudo neste computador, com o Git.", TelaVersoes],
			["Rodar o projeto", "Ligue o site ou programa da sala e veja funcionando no navegador.", TelaRodar],
			["Segurança", "Ache SQL injection, senhas fracas e chaves expostas no código, e mande consertar.", TelaSeguranca],
			["Pesquisa com fontes", "Pergunte à web e receba a resposta com os endereços de onde saiu.", TelaPesquisa],
			["Planilhas", "Some, filtre e separe dados de Excel e CSV sem gastar IA.", TelaPlanilha],
			["Jogos da pausa", "Velha, quatro em linha, damas, xadrez, memória e batalha naval contra o computador.", TelaJogos],
			["Editar PDF", "Mude a ordem, gire, tire e junte páginas, e escreva por cima.", TelaPdf],
			["Meu estilo", "Mostre textos seus e escolha quem da equipe escreve do seu jeito.", TelaEstilo],
			["Modo noturno", "Missões que começam sozinhas de noite, com o limite folgado, para ver de manhã.", TelaNoite],
			["Skills dos agentes", "Importe ou crie skills e arraste a foto de quem vai usar cada uma. Também no botão roxo da sala.", TelaSkills],
			["Transcrever e resumir", "Escreve o que um vídeo ou áudio diz, e resume vídeos do YouTube.", TelaLegendas],
			["Celular", "Acompanhe e peça coisas à equipe por um aplicativo Android.", TelaCelular],
			["Debate", "Dois agentes defendem lados opostos na mesa de vidro e um terceiro decide.", TelaDebate],
			["Tempestade de ideias", "Cada um cola ideias no quadro branco, você vota e a melhor vira missão.", TelaIdeias],
			["Mapa da memória", "Tudo o que a equipe sabe, ligado por assunto, e as notas que valem para todas as salas.", TelaMapa],
			["Decisões da sala", "O que ficou decidido, por quê e o que ficou de fora, para consultar depois.", TelaDecisoes],
			["Cofres do Obsidian", "A memória de cada sala em notas suas, com nome e senha.", TelaCofre],
			["Prévia de post", "Veja como o texto e a imagem ficam no Instagram, no Facebook e no TikTok. Não publica nada.", TelaPrevia],
			["Ver o site", "Uma foto do index.html da pasta da sala, no celular e no computador. Sem rede: o que vem de fora não aparece.", TelaSite],
			["Texto copiado", "Copie um texto em qualquer programa e traduza, resuma ou responda. Atalho: Ctrl+V.", TelaCopiado],
			["Detetive", "Ele examina arquivos suspeitos num lugar isolado e tira os perigosos, sem gastar IA.", TelaDetetive],
			["Lixeira", "O que você soltar nela vai para a lixeira do sistema, e dá para trazer de volta.", TelaLixeira],
			["Proteção do programa", "Confere a segurança do próprio programa e arruma o que der.", TelaProtecao]]:
		var abrir := Ui.botao("Abrir", func() -> void:
			var onde := d.get_parent()
			d.fechar()
			onde.add_child(f[2].new(e)), "", "Abrir: " + f[0])
		abrir.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var sobre := Ui.paragrafo(f[1], 14, Ui.SUAVE)
		sobre.size_flags_vertical = Control.SIZE_EXPAND_FILL
		g.add_child(TelaDaSala.quadradinho(Ui.coluna([Ui.paragrafo(f[0], 17, Ui.TINTA, 800), sobre, abrir], 6)))
	if pebolim.is_valid():
		var ver := Ui.botao("Abrir", func() -> void:
			d.fechar()
			pebolim.call(), "", "Abrir: Campeonato de pebolim")
		ver.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var conta := Ui.paragrafo("As partidas da equipe contam pontos, e o primeiro do mês fica com o troféu.", 14, Ui.SUAVE)
		conta.size_flags_vertical = Control.SIZE_EXPAND_FILL
		g.add_child(TelaDaSala.quadradinho(Ui.coluna([Ui.paragrafo("Campeonato de pebolim", 17, Ui.TINTA, 800), conta, ver], 6)))
	d.corpo.add_child(g)
	d.pe.add_child(Ui.botao("Fechar", d.fechar, "Leve"))
	return d


## O que falta para falar em vez de digitar.
static func preparar_voz(e: Estado) -> Dialogo:
	var d := Dialogo.new("Falar em vez de digitar", 560)
	d.corpo.add_child(Ui.paragrafo("Segure o microfone, fale e solte: o texto aparece no campo para você conferir antes de enviar. Tudo acontece neste computador, e o áudio é apagado em seguida."))
	var faltam := [["gravador", "Falta o gravador do sistema:", Programa.instalar("pipewire-audio", "pipewire-bin")], ["programa", "Falta o programa que entende a fala:", "sudo pacman -S whisper-cpp"],
		["modelo", "Falta o arquivo com o que ele sabe de português (190 MB):", ProjectSettings.globalize_path("res://voz.sh")]]
	for f: Array in faltam:
		if e.voz.get(f[0], false):
			continue
		var comando := Ui.texto_livre(f[2], 14, Ui.TINTA, 0)
		var c := PanelContainer.new()
		c.add_theme_stylebox_override("panel", Ui.caixa(Ui.LILAS, 12, Vector2(13, 10)))
		c.add_child(Ui.linha([comando, Ui.botao("Copiar", func() -> void: DisplayServer.clipboard_set(f[2]), "Leve")]))
		d.corpo.add_child(Ui.coluna([Ui.paragrafo(f[1], 15, Ui.TINTA, 650), c], 5))
	d.pe.add_child(Ui.botao("Fechar", d.fechar))
	return d


static func escolher(titulo: String, agentes: Array[Agente], pronto: Callable) -> Dialogo:
	var d := Dialogo.new(titulo, 380)
	d.corpo.add_theme_constant_override("separation", 4)
	for a in agentes:
		var b := Ui.botao(a.nome, func() -> void:
			d.fechar()
			pronto.call(a), "Leve")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		d.corpo.add_child(b)
	d.pe.add_child(Ui.botao("Cancelar", d.fechar, "Leve"))
	return d
