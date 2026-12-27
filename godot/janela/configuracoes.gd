class_name TelaConfiguracoes
extends Dialogo
## O que vale para o programa todo: sons, avisos, gasto, câmera, festa e cópia de segurança.

const ABAS := ["Sons", "Avisos e voz", "Gasto", "Sala e câmera", "Atalhos e café", "Cópia"]
## A ação esperando a tecla nova, ou vazio.
var _trocando := ""
static var _aba := 0
var e: Estado
var sons: Sons
var _paginas: Array[Control] = []
var _chips: Array[Button] = []
var _tetos := Ui.coluna([], 6)
var _tetos_antes := 0
var _copias := Ui.coluna([], 12)
var _clima := Ui.coluna([], 7)
var _clima_antes := 0
## Deslizadores mexidos e ainda não guardados.
var _pendentes := {}
var _abas: HBoxContainer
var _busca := LineEdit.new()
var _nada := Ui.paragrafo("Nada com esse nome. Tente outra palavra.", 15, Ui.SUAVE)


func _init(estado: Estado, s: Sons) -> void:
	super("Configurações", 700)
	e = estado
	sons = s
	_busca.placeholder_text = "Procurar um ajuste… (som, letras, gráficos)"
	_busca.clear_button_enabled = true
	_busca.text_changed.connect(func(_t: String) -> void: _procurar())
	corpo.add_child(_busca)
	_abas = Ui.linha([])
	var abas := _abas
	for i in ABAS.size():
		_chips.append(Ui.esticar(Ui.chip(ABAS[i], false, mostrar.bind(i))))
		abas.add_child(_chips[i])
	corpo.add_child(abas)
	for i in ABAS.size():
		_paginas.append(_pagina(i))
		corpo.add_child(_paginas[i])
	_nada.visible = false
	corpo.add_child(_nada)
	pe.add_child(Ui.botao("Salvar e sair", func() -> void:
		get_tree().call_group("principal", "salvar_e_sair"), "Verde", "Pausa e guarda o que a equipe está fazendo e fecha o programa. Na volta, escreva voltei para a equipe."))
	pe.add_child(Ui.botao("Procurar atualizações", func() -> void:
		get_parent().add_child(TelaAtualizacao.new(e))
		fechar(), "Leve", "Ver se há uma versão nova nas pastas do programa"))
	pe.add_child(Ui.botao("Ver o tutorial", func() -> void:
		fechar()
		get_tree().call_group("principal", "ensinar"), "Leve", "Alguém da sala mostra onde fica cada coisa"))
	pe.add_child(Ui.botao("Contas de IA", func() -> void:
		get_parent().add_child(TelaIas.new(e))
		fechar(), "Leve", "Conectar ChatGPT, Gemini, Grok e Muse"))
	pe.add_child(Ui.esticar(Control.new()))
	pe.add_child(Ui.botao("Concluir", fechar))
	e.mudou.connect(_atualizar)
	_atualizar()
	mostrar(_aba)
	e.programa.evento.connect(func(x: Dictionary) -> void:
		if x.tipo == "backup":
			_ler_copias())
	_ler_copias()


func _pagina(i: int) -> Control:
	var c: VBoxContainer = [_aba_sons, _aba_avisos, _aba_gasto, _aba_camera, _aba_atalhos, _aba_copia][i].call()
	c.custom_minimum_size.y = 420
	c.add_theme_constant_override("separation", 13)
	return c


func mostrar(qual: int) -> void:
	_aba = qual
	for i in ABAS.size():
		_paginas[i].visible = i == qual
		_chips[i].set_pressed_no_signal(i == qual)


## Com algo na busca, mostra de todas as abas só o que tem a palavra.
func _procurar() -> void:
	var q := _simples(_busca.text)
	_abas.visible = q.is_empty()
	var achou := false
	for i in ABAS.size():
		var algum := false
		for c: Node in _paginas[i].get_children():
			if c is Control and not c is Timer:
				var tem := q.is_empty() or _simples(_texto_de(c)).contains(q)
				c.visible = tem
				algum = algum or tem
		_paginas[i].visible = algum if q else i == _aba
		_paginas[i].custom_minimum_size.y = 0 if q else 420
		achou = achou or algum
	_nada.visible = not q.is_empty() and not achou


static func _texto_de(n: Node) -> String:
	var t := ""
	if n is Label or n is Button:
		t = str(n.text)
	if n is Control:
		t += " " + str(n.tooltip_text)
	for c in n.get_children(true):
		t += " " + _texto_de(c)
	return t


static func _simples(t: String) -> String:
	t = t.to_lower().strip_edges()
	for par: Array in [["áàâã", "a"], ["éê", "e"], ["í", "i"], ["óôõ", "o"], ["ú", "u"], ["ç", "c"]]:
		for l: String in par[0]:
			t = t.replace(l, par[1])
	return t


func _certo(foi: bool) -> bool:
	falhar("" if foi else e.aviso)
	if not foi:
		e.aviso = ""
	return foi


func _pref(d: Dictionary) -> bool:
	return _certo(await e.mudar_pref(d))


func _chave_pref(nome: String, dica: String, chave: String, padrao := true) -> Control:
	return Ui.chave(nome, dica, e.pref(chave, padrao), func(v: bool) -> bool: return await _pref({chave: v}))


## Um deslizador de 0 a 100. `movendo` recebe cada valor; `soltou`, o último.
func _deslizador(nome: String, valor: float, minimo: float, maximo: float, movendo: Callable, soltou: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = minimo
	s.max_value = maximo
	s.step = 1
	s.set_value_no_signal(valor)
	s.tooltip_text = nome
	s.custom_minimum_size = Vector2(150, 26)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Rolar a página não pode mudar um volume sem querer.
	s.scrollable = false
	# Guarda ao soltar o mouse. No teclado, quando a pessoa para de mexer.
	var t := Timer.new()
	t.one_shot = true
	t.wait_time = 0.3
	s.add_child(t)
	s.value_changed.connect(func(v: float) -> void:
		movendo.call(v)
		_pendentes[s] = soltou
		t.start())
	t.timeout.connect(_gravar.bind(s))
	s.drag_ended.connect(func(_mudou: bool) -> void: _gravar(s))
	return s


func _gravar(s: HSlider) -> void:
	if _pendentes.has(s):
		var guardar: Callable = _pendentes[s]
		_pendentes.erase(s)
		await guardar.call(s.value)


## Quem mexe e fecha logo em seguida não perde o ajuste.
func fechar() -> void:
	for s: HSlider in _pendentes.keys():
		await _gravar(s)
	super.fechar()


func _volume(nome: String, valor: float, guardar: Callable, provar: Callable) -> Control:
	var n := Ui.rotulo("%d%%" % roundi(valor * 100), 14, 650)
	n.custom_minimum_size.x = 46
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var s := _deslizador("Volume: " + nome, valor * 100, 0, 100, func(v: float) -> void: n.text = "%d%%" % roundi(v), func(v: float) -> void:
		if await guardar.call(v / 100):
			provar.call())
	return Ui.linha([s, n])


func _aba_sons() -> Control:
	var c := Ui.coluna([_chave_pref("Sons do escritório", "Desligado, a sala fica muda. Enquanto o microfone grava, ela também fica.", "som")])
	var geral := Ui.rotulo("Volume geral", 15, 700)
	geral.custom_minimum_size.x = 190
	var linha := _volume("geral", float(e.pref("volume", Sons.GERAL)), func(v: float) -> bool: return await _pref({"volume": v}), sons.provar.bind("mensagem"))
	c.add_child(Ui.linha([geral, Ui.esticar(linha)], 12))
	var toques := Ui.fluxo([])
	for t: String in Sons.TOQUES:
		toques.add_child(TelaUso._opcao(toques, Sons.TOQUES[t], e.pref("toque", "sino") == t, "t", func() -> void:
			if await _pref({"toque": t}):
				sons.provar("chamado")))
	var nome := Ui.rotulo("Toque", 15, 700)
	nome.custom_minimum_size.x = 190
	c.add_child(Ui.linha([nome, toques], 12))
	for t: Array in Sons.TIPOS:
		var texto := Ui.coluna([Ui.rotulo(t[1], 15, 650), Ui.paragrafo(t[2], 12, Ui.SUAVE)], 0)
		texto.custom_minimum_size.x = 190
		var guardar := func(v: float) -> bool:
			var todos := Estado._dic(e.pref("volumes", {})).duplicate()
			todos[t[0]] = v
			return await _pref({"volumes": todos})
		var l := Ui.linha([texto, Ui.esticar(_volume(t[1], sons.volume(t[0]), guardar, sons.provar.bind(t[0])))], 12)
		if t[0] != "ambiente":
			l.add_child(Ui.botao("Ouvir", sons.provar.bind(t[0]), "Leve", "Ouvir: " + t[1]))
		c.add_child(l)
	var atras := Ui.fluxo([])
	for par: Array in [["Só o que chama você", "chamados"], ["Tudo", "tudo"], ["Nada", "nada"]]:
		atras.add_child(TelaUso._opcao(atras, par[0], e.pref("som_atras", "chamados") == par[1], "a", func() -> void: _pref({"som_atras": par[1]})))
	c.add_child(Ui.com_nome("Com outra janela na frente, tocar", atras))
	var volta := Ui.botao("Voltar aos sons de fábrica", func() -> void:
		if await _pref({"som": true, "volume": Sons.GERAL, "volumes": {}, "toque": "sino", "som_atras": "chamados"}):
			_refazer(0), "Leve")
	volta.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	c.add_child(volta)
	return c


func _refazer(i: int) -> void:
	var nova := _pagina(i)
	corpo.add_child(nova)
	corpo.move_child(nova, _paginas[i].get_index())
	_pendentes.clear()
	_paginas[i].queue_free()
	_paginas[i] = nova
	mostrar(_aba)


func _aba_avisos() -> Control:
	var c := Ui.coluna([Ui.chave("Avisos do sistema", "Avisa quando uma missão termina ou alguém precisa de você, se esta janela não estiver na frente. Vale para todas as salas.",
		e.ajustes.get("avisos", true), func(v: bool) -> bool: return _certo(await e.mudar_ajustes({"avisos": v})))])
	var pronta: bool = e.voz.get("pronta", false)
	c.add_child(Ui.linha([Ui.bolinha(Ui.VERDE if pronta else Ui.AMARELO, 7), Ui.esticar(Ui.coluna([Ui.paragrafo("Falar em vez de digitar", 15, Ui.TINTA, 700),
		Ui.paragrafo("Pronto. Segure o microfone ao lado do campo de texto, fale e solte." if pronta else "Falta instalar alguma coisa.", 13, Ui.SUAVE)], 0)),
		Ui.botao("Como funciona" if pronta else "Ver o que falta", func() -> void: get_parent().add_child(Cartoes.preparar_voz(e)), "Leve")], 10))
	c.add_child(Ui.linha([Ui.esticar(Ui.coluna([Ui.paragrafo("Pedidos pelo WhatsApp", 15, Ui.TINTA, 700),
		Ui.paragrafo("Mande missões para a sala aberta pela conversa com você mesmo.", 13, Ui.SUAVE)], 0)),
		Ui.botao("Configurar", func() -> void:
			get_parent().add_child(TelaWhatsapp.new(e)), "Leve", "Conectar o WhatsApp Web no Firefox ou no Chrome")], 10))
	return c


func _aba_gasto() -> Control:
	var c := Ui.coluna([Ui.chave("Plano B gratuito", "Quando o limite do Claude acaba, um agente gratuito cobre a equipe nas salas abertas. Arquivos, comandos e salas privadas esperam o Claude voltar, e aí tudo continua sozinho.",
		e.ajustes.get("plano_b", true), func(v: bool) -> bool: return _certo(await e.mudar_ajustes({"plano_b": v}))), Ui.chave("Modo econômico", "Perto do fim do limite de 5 horas, revisões, falas de reunião e tarefas marcadas como simples usam um modelo mais leve. O modelo de cada agente não muda.",
		e.ajustes.get("economico", true), func(v: bool) -> bool: return _certo(await e.mudar_ajustes({"economico": v})))])
	var em := int(e.ajustes.get("economico_em", 80))
	var n := Ui.rotulo("%d%% usado" % em, 14, 650)
	n.custom_minimum_size.x = 84
	var l := Ui.rotulo("Começa com", 15, 650)
	l.custom_minimum_size.x = 110
	c.add_child(Ui.linha([l, _deslizador("Começo do modo econômico", em, 50, 99, func(v: float) -> void: n.text = "%d%% usado" % roundi(v),
		func(v: float) -> void: _certo(await e.mudar_ajustes({"economico_em": roundi(v)}))), n], 12))
	var juntos := Ui.fluxo([])
	c.add_child(_reserva())
	for i: int in [1, 2, 3]:
		juntos.add_child(TelaUso._opcao(juntos, str(i), e.ajustes.get("simultaneos", 2) == i, "j", func() -> void: _certo(await e.mudar_ajustes({"simultaneos": i}))))
	c.add_child(Ui.coluna([Ui.com_nome("Quantos agentes trabalham ao mesmo tempo em cada sala", juntos), Ui.paragrafo("Com mais, a equipe termina antes e o limite de 5 horas também acaba antes.", 13, Ui.SUAVE)], 4))
	var ao_todo := Ui.fluxo([])
	for i: int in range(1, 7):
		ao_todo.add_child(TelaUso._opcao(ao_todo, "%d ao todo" % i, e.ajustes.get("paralelos", 5) == i, "p", func() -> void: _certo(await e.mudar_ajustes({"paralelos": i}))))
	c.add_child(Ui.com_nome("Somando todas as salas", ao_todo))
	c.add_child(Ui.coluna([Ui.rotulo("Teto de gasto por sala", 15, 700), Ui.paragrafo("Ao chegar no teto, a sala para e avisa. É uma estimativa, nada é cobrado.", 13, Ui.SUAVE), _tetos], 6))
	return c


## Quanto do limite o programa nunca gasta sozinho.
func _reserva() -> Control:
	var c := Ui.coluna([Ui.chave("Reserva para você", "A equipe para antes de acabar com o seu limite do Claude, e o resto fica para você usar onde quiser. Os agentes gratuitos continuam.",
		e.ajustes.get("reserva", true), func(v: bool) -> bool: return _certo(await e.mudar_ajustes({"reserva": v})))], 6)
	for r: Array in [["Do limite de 5 horas", "reserva_janela", 40], ["Do limite da semana", "reserva_semana", 20]]:
		var agora := int(e.ajustes.get(r[1], r[2]))
		var n := Ui.rotulo("guardar %d%%" % agora, 14, 650)
		n.custom_minimum_size.x = 98
		var l := Ui.rotulo(r[0], 15, 650)
		l.custom_minimum_size.x = 170
		c.add_child(Ui.linha([l, _deslizador("Reserva: " + r[0], agora, 0, 90, func(v: float) -> void: n.text = "guardar %d%%" % roundi(v),
			func(v: float) -> void: _certo(await e.mudar_ajustes({r[1]: roundi(v)}))), n], 12))
	return c


func _atualizar() -> void:
	_mostrar_clima()
	var salas: Array = e.uso.get("salas", [])
	if hash(salas) == _tetos_antes:
		return
	_tetos_antes = hash(salas)
	Ui.limpar(_tetos)
	for s: Dictionary in salas:
		var t := "Sem teto" if s.teto_usd <= 0 else "%s por %s, já usou %s" % [Graficos.dinheiro(s.teto_usd), s.teto_periodo, Graficos.dinheiro(s.gasto_usd)]
		_tetos.add_child(Ui.linha([Ui.paragrafo(s.nome, 15, Ui.TINTA, 600), Ui.rotulo(t, 14, 400, Ui.SUAVE),
			Ui.botao("Teto", func() -> void: get_parent().add_child(TelaUso.teto(e, s)), "Leve", "Mudar o teto de " + s.nome)]))


func _aba_camera() -> Control:
	var perto := float(e.pref("perto", 0.45))
	var c := Ui.coluna([_clima,
		Ui.coluna([Ui.rotulo("Gráficos", 16, 750), SeletorDeQualidade.new(e)], 6),
		_letras(),
		_chave_pref("Modo simples", "Esconde as ferramentas avançadas da barra de cima: mudanças, testes, ferramentas e rotinas.", "simples", false),
		_chave_pref("Menu ao abrir", "Mostra as suas salas quando o programa começa.", "menu_ao_abrir"),
		_chave_pref("Câmera que acompanha", "Dois cliques num boneco e a câmera vai atrás dele. Esc, arrastar ou clicar no chão solta.", "acompanhar"),
		Ui.linha([Ui.rotulo("De longe", 14), _deslizador("Distância da câmera ao acompanhar", (1 - perto) * 100, 20, 70, func(_v: float) -> void: pass,
			func(v: float) -> void: _pref({"perto": 1 - v / 100})), Ui.rotulo("De perto", 14)], 12),
		_chave_pref("Comemoração", "Confete e pulos quando uma missão fica pronta.", "confete"),
		_chave_pref("Balões de atividade", "Mostra em cima de cada boneco o que ele está fazendo. Os pedidos de permissão aparecem sempre.", "baloes")])
	return c


func _letras() -> Control:
	var linha := Ui.linha([], 6)
	for o: Array in [["Normal", 1.0], ["Grande", 1.15], ["Maior", 1.3]]:
		linha.add_child(TelaUso._opcao(linha, o[0], is_equal_approx(float(e.pref("letras", 1.0)), o[1]), "letras", func() -> void: _pref({"letras": o[1]})))
	return Ui.coluna([Ui.rotulo("Tamanho das letras e dos botões", 16, 750), linha], 6)


func _mostrar_clima() -> void:
	var agora := hash(e.clima)
	if agora == _clima_antes:
		return
	_clima_antes = agora
	Ui.limpar(_clima)
	_clima.add_child(Ui.rotulo("Clima na janela", 16, 750))
	var cidade := str(e.clima.get("cidade", ""))
	if cidade:
		var t := e.tempo()
		_clima.add_child(Ui.linha([Ui.esticar(Ui.coluna([Ui.paragrafo(cidade, 15, Ui.TINTA, 650), Ui.paragrafo(RelogioDaTela.frase(t) if t else "Ainda sem notícia do tempo. O programa tenta de novo sozinho.", 13, Ui.SUAVE)], 0)),
			Ui.botao("Desligar", func() -> void: _certo(await e.morar_em({"cidade": ""})), "Leve", "Desligar o clima e esquecer a cidade")]))
		_clima.add_child(Ui.paragrafo("Clima: Open-Meteo.com, a cada meia hora.", 13, Ui.SUAVE))
		return
	_clima.add_child(Ui.paragrafo("Chove lá fora, chove na janela da sala. Escreva a sua cidade: só o nome dela e a posição aproximada vão para o Open-Meteo.com, nada sobre você.", 13, Ui.SUAVE))
	var campo: LineEdit = Ui.campo("", "Sua cidade")
	var achadas := Ui.fluxo([], 6)
	var procurar := Ui.botao("Procurar", func() -> void: pass, "", "Procurar a cidade")
	var ir := func() -> void:
		if procurar.disabled:
			return
		procurar.disabled = true
		var r := await e.programa.pedir("POST", "/v1/clima/cidades", {"nome": campo.text.strip_edges()})
		if not is_instance_valid(achadas):
			return
		procurar.disabled = false
		Ui.limpar(achadas)
		falhar(r.erro if not r.certo() else "Não achei essa cidade. Confira o nome." if r.dados.is_empty() else "")
		if r.certo():
			for l: Dictionary in r.dados:
				achadas.add_child(Ui.botao(l.cidade, func() -> void: _certo(await e.morar_em(l)), "Chip", "Usar o clima de " + l.cidade))
	procurar.pressed.connect(ir)
	campo.text_submitted.connect(func(_t: String) -> void: ir.call())
	_clima.add_child(Ui.linha([campo, procurar]))
	_clima.add_child(achadas)


func _aba_atalhos() -> Control:
	var c := Ui.coluna([Ui.rotulo("Atalhos do teclado", 16, 750)])
	for a: Array in Atalhos.ACOES:
		var nome := Ui.paragrafo(a[1], 15, Ui.TINTA, 650)
		var agora := Ui.rotulo("aperte a tecla… (Esc cancela)" if _trocando == a[0] else Atalhos.bonito(Atalhos.tecla(e, a[0])), 14, 700, Ui.SUAVE)
		c.add_child(Ui.linha([Ui.esticar(nome), agora, Ui.botao("Trocar", func() -> void:
			_trocando = a[0]
			_refazer(_aba), "Leve", "Trocar o atalho de " + a[1])], 12))
	var volta := Ui.botao("Voltar aos atalhos de fábrica", func() -> void:
		_trocando = ""
		if await _pref({"atalhos": {}}):
			_refazer(_aba), "Leve")
	volta.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	c.add_child(volta)
	c.add_child(Ui.paragrafo("O atalho Meta+Alt+F, que chama o programa de qualquer lugar, é do KDE. Em outros ambientes, crie um atalho para o comando abrir.sh --falar.", 13, Ui.SUAVE))
	var ritmos := Ui.fluxo([])
	for par: Array in [["Muitas", "muito"], ["Normal", "normal"], ["Poucas", "pouco"], ["Nunca", "nunca"]]:
		ritmos.add_child(TelaUso._opcao(ritmos, par[0], e.pref("cafe", "normal") == par[1], "c", func() -> void: _pref({"cafe": par[1]})))
	c.add_child(Ui.com_nome("Pausas para o café", ritmos))
	return c


## Enquanto espera o atalho novo, a tecla é desta tela e de mais ninguém.
func _input(ev: InputEvent) -> void:
	if _trocando.is_empty() or not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return
	if ev.keycode in [KEY_CTRL, KEY_SHIFT, KEY_ALT, KEY_META]:
		return
	get_viewport().set_input_as_handled()
	if ev.keycode != KEY_ESCAPE:
		var nao := Atalhos.recusa(e, _trocando, ev)
		if nao:
			falhar(nao)
			return
		var meus := Estado._dic(e.pref("atalhos", {})).duplicate()
		meus[_trocando] = Atalhos.escrita(ev)
		if not await _pref({"atalhos": meus}):
			return
	falhar("")
	_trocando = ""
	_refazer(_aba)


func _aba_copia() -> Control:
	return Ui.coluna([Ui.paragrafo("Uma vez por dia o programa guarda as conversas, as salas e os arquivos que a equipe criou. Ficam as 7 cópias mais novas. O Firefox da equipe não entra, porque guarda logins.", 14, Ui.SUAVE), _copias])


func _ler_copias() -> void:
	_mostrar_copias(await e.programa.pedir("GET", "/v1/backup"))


func _mudar_copia(d: Dictionary) -> bool:
	var r := await e.programa.pedir("PATCH", "/v1/backup", d)
	_mostrar_copias(r)
	return r.certo()


func _mostrar_copias(r: Programa.Resposta) -> void:
	if not is_inside_tree():
		return
	if not r.certo():
		falhar(r.erro)
		return
	falhar("")
	Ui.limpar(_copias)
	var s: Dictionary = r.dados
	_copias.add_child(Ui.chave("Cópia automática", "Última cópia: " + Ui.quando(s.ultima_em) if s.get("ultima_em") else "Ainda não há nenhuma. A primeira sai dois minutos depois de abrir o programa.",
		s.ligado, func(v: bool) -> bool: return await _mudar_copia({"ligado": v})))
	if s.erro:
		_copias.add_child(Ui.paragrafo(s.erro, 14, Ui.TOMATE, 600))
	var onde := Ui.coluna([Ui.rotulo("Onde ficam", 15, 700), Ui.texto_livre(s.pasta, 13, Ui.SUAVE),
		Ui.paragrafo("Num pendrive ou outro disco, a cópia sobrevive até se este computador quebrar. Ela não tem senha: guarde em lugar seu." if s.pasta == s.pasta_padrao else "Se esta pasta não estiver acessível, a cópia vai para a pasta padrão.", 13, Ui.SUAVE)], 1)
	var escolher := Ui.linha([Ui.esticar(onde), Ui.botao("Mudar", _pasta_da_copia, "Leve", "Escolher onde guardar as cópias")])
	if s.pasta != s.pasta_padrao:
		escolher.add_child(Ui.botao("Usar a padrão", func() -> void: _mudar_copia({"pasta": ""}), "Leve"))
	_copias.add_child(escolher)
	var agora := Ui.botao("Copiar agora", func() -> void: pass)
	agora.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	agora.pressed.connect(func() -> void:
		agora.disabled = true
		agora.text = "Copiando…"
		var x := await e.programa.pedir("POST", "/v1/backup", null, 600)
		if x.certo():
			_mostrar_copias(x)
		elif is_inside_tree():
			await _ler_copias()
			falhar(x.erro))
	_copias.add_child(agora)
	if not s.copias.is_empty():
		_copias.add_child(Ui.rotulo("Cópias guardadas", 15, 700))
	for c: Dictionary in s.copias:
		var n: PackedStringArray = str(c.nome).split("-")
		var quando := "%s/%s/%s às %s:%s" % [n[3], n[2], n[1], n[4].left(2), n[4].right(2)]
		_copias.add_child(Ui.linha([Ui.paragrafo(quando, 15, Ui.TINTA, 600), Ui.rotulo(String.humanize_size(int(c.tamanho_bytes)) + ("" if c.arquivos else ", sem os arquivos") + (", antes de sair da " + str(c.versao) if c.get("versao") else ""), 14, 400, Ui.SUAVE),
			Ui.botao("Voltar a esta", _voltar_copia.bind(c.nome, quando), "Leve", "Voltar à cópia de " + quando)]))


func _pasta_da_copia() -> void:
	var f := FileDialog.new()
	f.use_native_dialog = true
	f.access = FileDialog.ACCESS_FILESYSTEM
	f.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	f.title = "Onde guardar as cópias"
	f.current_dir = OS.get_environment("HOME")
	f.dir_selected.connect(func(p: String) -> void:
		_mudar_copia({"pasta": p})
		f.queue_free())
	f.canceled.connect(f.queue_free)
	add_child(f)
	f.popup_centered(Vector2i(800, 560))


func _voltar_copia(nome: String, quando: String) -> void:
	if not await Dialogo.confirmar(get_parent(), "Voltar à cópia de %s?" % quando,
			"Tudo no programa volta a ser como naquele dia: salas, conversas e arquivos da equipe. O que existe agora fica guardado ao lado, na pasta de dados. As pastas dos seus projetos não mudam.", "Voltar"):
		return
	var r := await e.programa.pedir("POST", "/v1/backup/voltar", {"nome": nome})
	if not r.certo():
		falhar(r.erro)
		return
	if not e.programa.e_daqui():
		falhar("Pronto. Feche o programa e abra de novo para usar a cópia.")
		return
	e.reabrir()
	fechar()
