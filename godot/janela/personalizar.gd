class_name Personalizar
extends Dialogo
## Tudo o que dá para mudar numa sala, em seis abas.

const ABAS := ["Contexto", "Memória", "Equipe", "Aparência", "Vizinhas", "Ajustes"]
var e: Estado
var _nome: LineEdit
var _contexto: TextEdit
var _pasta: LineEdit
var _paginas: Array[VBoxContainer] = []
var _chips: Array[Button] = []
var _materiais := VBoxContainer.new()
var _memorias := VBoxContainer.new()
var _notas := VBoxContainer.new()
var _equipe := VBoxContainer.new()
var _salas := Ui.coluna([], 10)
var _antes := 0


func _init(estado: Estado) -> void:
	super("", 720)
	e = estado
	var p := e.projeto
	_nome = Ui.campo(p.nome, "Nome da sala")
	_nome.add_theme_font_size_override("font_size", 20)
	_contexto = Ui.campo(str(p.objetivo), "Ex.: Vendemos canecas personalizadas para mães. O tom é divertido e simples.", 5)
	_pasta = Ui.campo(str(p.pasta) if p.get("pasta") else "", "/home/voce/projetos/meu-site")
	var abas := Ui.linha([])
	for i in ABAS.size():
		_chips.append(Ui.esticar(Ui.chip(ABAS[i], i == 0, mostrar.bind(i))))
		abas.add_child(_chips[i])
	corpo.add_child(Ui.com_nome("Nome da sala", _nome))
	corpo.add_child(abas)
	_paginas = [_aba_contexto(), _aba_memoria(), Ui.coluna([_equipe]), _aba_aparencia(), Ui.coluna([Ui.paragrafo("O coordenador desta sala pode pedir uma parte do trabalho à equipe de outra sala. A resposta volta para o quadro daqui, e o gasto conta no teto da sala que ajudou.", 14, Ui.SUAVE), _salas]), _aba_ajustes()]
	for x in _paginas:
		x.custom_minimum_size.y = 405
		x.add_theme_constant_override("separation", 12)
		corpo.add_child(x)
	mostrar(0)
	pe.add_child(Ui.botao("?", explicar, "Leve", "Para que serve esta tela"))
	pe.add_child(Ui.botao("Concluir", _concluir))
	e.mudou.connect(_atualizar)
	_atualizar()
	e.carregar_materiais()
	e.carregar_memorias()
	e.carregar_notas()
	_ler_salas()


func mostrar(qual: int) -> void:
	for i in ABAS.size():
		_paginas[i].visible = i == qual
		_chips[i].set_pressed_no_signal(i == qual)


func _mudar(d: Dictionary) -> bool:
	return _certo(await e.editar_sala(d))


## Mostra o erro aqui dentro, e não na sala.
func _certo(foi: bool) -> bool:
	falhar("" if foi else e.aviso)
	if not foi:
		e.aviso = ""
	return foi


func _concluir() -> void:
	var p := e.projeto
	var d := {}
	if _nome.text.strip_edges() != p.nome:
		d.nome = _nome.text.strip_edges()
	if _contexto.text.strip_edges() != str(p.objetivo):
		d.objetivo = _contexto.text.strip_edges()
	if _pasta.text.strip_edges() != (str(p.pasta) if p.get("pasta") else ""):
		d.pasta = _pasta.text.strip_edges()
	if d.is_empty() or await _mudar(d):
		fechar()


func _atualizar() -> void:
	if e.projeto.is_empty():
		return
	var agora := hash([e.materiais, e.memorias, e.notas, e.agentes.map(func(a: Agente) -> Dictionary: return a.dados)])
	if agora == _antes:
		return
	_antes = agora
	Ui.limpar(_materiais)
	for m: Dictionary in e.materiais:
		var falhou: bool = m.estado == "erro"
		var aviso := str(m.aviso) if m.get("aviso") else "Pronto, %s letras" % m.letras
		var texto := Ui.paragrafo(m.titulo, 15, Ui.TINTA, 600)
		texto.autowrap_mode = TextServer.AUTOWRAP_OFF
		texto.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var cor := Ui.TOMATE if falhou else (Ui.AMARELO if m.estado == "lendo" else Ui.VERDE)
		var linha := Ui.linha([Ui.bolinha(cor, 6), Ui.esticar(Ui.coluna([texto,
			Ui.paragrafo("Lendo…" if m.estado == "lendo" else aviso, 13, Ui.TOMATE if falhou else Ui.SUAVE)], 0)),
			Ui.botao("×", e.tirar_material.bind(m), "Leve", "Tirar da sala")], 10)
		if TelaPlanilha.serve(m) and m.estado != "lendo":
			var ver := Ui.botao("Ver contas", func() -> void: get_parent().add_child(TelaPlanilha.new(e, m)), "Leve", "Somar, filtrar e separar esta planilha")
			linha.add_child(ver)
			linha.move_child(ver, 2)
		if m.estado != "lendo" and (TelaCelulas.serve(m) or TelaPdf.serve(m)):
			var editar := Ui.botao("Editar", func() -> void: get_parent().add_child(TelaPdf.new(e, m) if TelaPdf.serve(m) else TelaCelulas.new(e, m)), "Leve", "Editar este arquivo aqui no programa")
			linha.add_child(editar)
			linha.move_child(editar, 2)
		_materiais.add_child(linha)
	Ui.limpar(_memorias)
	for m: Dictionary in e.memorias:
		var quem: String = "Você" if m.do_usuario else (m.agente if m.get("agente") else "Ex-colega")
		_memorias.add_child(Ui.linha([Ui.esticar(Ui.coluna([Ui.paragrafo(m.texto, 15),
			Ui.paragrafo("%s%s, %s" % [str(m.assunto) + ". " if m.get("assunto") else "", quem, Ui.quando(m.criada_em)], 13, Ui.SUAVE)], 0)),
			Ui.botao("Corrigir", _corrigir.bind(m), "Leve"), Ui.botao("×", _esquecer.bind(m), "Leve", "Apagar da memória")], 6))
	if e.memorias.is_empty():
		_memorias.add_child(Ui.paragrafo("Nada anotado ainda. Os agentes anotam enquanto trabalham, e você também pode anotar.", 14, Ui.SUAVE))
	Ui.limpar(_notas)
	if not e.notas.is_empty():
		_notas.add_child(Ui.rotulo("O que você achou das entregas", 15, 800))
	for n: Dictionary in e.notas:
		_notas.add_child(Ui.linha([Ui.bolinha(Ui.VERDE if n.gostou else Ui.TOMATE, 6), Ui.esticar(Ui.coluna([Ui.paragrafo("%d de 5 estrelas%s" % [n.estrelas, ": " + str(n.texto) if n.texto else ""] if n.get("estrelas") != null else "Gostou" if n.gostou else "Pediu para refazer: " + str(n.texto), 15),
			Ui.paragrafo("%s, %s" % [Estado.curto(n.pedido, 80), Ui.quando(n.criada_em)], 13, Ui.SUAVE)], 0)), Ui.botao("×", _tirar_nota.bind(n), "Leve", "Esquecer esta nota")], 8))
	Ui.limpar(_equipe)
	for a in e.agentes:
		var b := Ui.botao("Editar", _editar.bind(a), "Leve", "Editar " + a.nome)
		_equipe.add_child(Ui.linha([Ui.bolinha(Visual.de(a.dados).cor(), 15), Ui.esticar(Ui.coluna([
			Ui.paragrafo(a.nome, 15, Ui.TINTA, 700), Ui.paragrafo(Estado.modelo_e_nivel(a), 13, Ui.SUAVE)], 0)), b], 12))
	var novo := Ui.botao("Novo agente", _editar.bind(null))
	novo.disabled = e.agentes.size() >= TelaEquipe.MAXIMO
	novo.tooltip_text = "Cada sala tem até %d pessoas" % TelaEquipe.MAXIMO if novo.disabled else ""
	novo.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_equipe.add_child(novo)


func _editar(a: Agente) -> void:
	get_parent().add_child(EditarAgente.new(e, a))


func _aba_contexto() -> VBoxContainer:
	return Ui.coluna([
		Ui.com_nome("O que todos desta sala precisam saber", _contexto),
		Ui.coluna([Ui.rotulo("Materiais", 17, 800),
			Ui.paragrafo("Todos os agentes desta sala podem ler. Aceita MD, PDF, Word, planilhas, fotos, vídeos, sites e YouTube. Também dá para arrastar arquivos para a janela.", 14, Ui.SUAVE)], 2),
		Ui.linha([Ui.botao("Arquivos", _arquivos), Ui.botao("Link", _link), Ui.botao("Texto", _texto)]),
		Ui.linha([Ui.paragrafo("Já conversou sobre isso no Claude Code? Um agente continua de onde parou.", 14, Ui.SUAVE), Ui.botao("Trazer conversa", _conversa, "Leve")]),
		_materiais])


func _arquivos() -> void:
	var f := FileDialog.new()
	f.use_native_dialog = true
	f.access = FileDialog.ACCESS_FILESYSTEM
	f.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	f.title = "Materiais da sala"
	f.current_dir = OS.get_environment("HOME")
	f.files_selected.connect(guardar)
	f.files_selected.connect(func(_l: PackedStringArray) -> void: f.queue_free())
	f.canceled.connect(f.queue_free)
	add_child(f)
	f.popup_centered(Vector2i(800, 560))


func receber(caminhos: PackedStringArray) -> void:
	guardar(caminhos)


func guardar(caminhos: PackedStringArray) -> void:
	for c in caminhos:
		if not _certo(await e.novo_material({"caminho": c})):
			return


func _link() -> void:
	var t := await Dialogo.perguntar(get_parent(), "Adicionar link", "Endereço do site ou vídeo", 1)
	if t:
		_certo(await e.novo_material({"link": t}))


func _conversa() -> void:
	if e.agentes.is_empty():
		falhar("Crie antes um agente nesta sala.")
		return
	var d := TelaConversas.new(e)
	get_parent().add_child(d)


func _texto() -> void:
	var t := await Dialogo.perguntar(get_parent(), "Adicionar texto", "Escreva ou cole aqui", 7)
	if t:
		_certo(await e.novo_material({"texto": t}))


func _aba_memoria() -> VBoxContainer:
	var nova := Ui.botao("Anotar", _anotar)
	var mapa := Ui.botao("Ver o mapa", func() -> void: get_parent().add_child(TelaMapa.new(e)), "Leve", "As anotações, notas e entregas, ligadas entre si")
	return Ui.coluna([
		Ui.chave("Memória da equipe", "Cada agente anota o que aprende nesta sala e todos usam nos próximos pedidos. O que você escreve ou corrige, eles não mudam.",
			e.projeto.memoria, func(v: bool) -> bool: return await _mudar({"memoria": v})),
		Ui.fluxo([nova, mapa, Ui.botao("Decisões", func() -> void: get_parent().add_child(TelaDecisoes.new(e)), "Leve", "O que ficou decidido nesta sala, e por quê")], 8), _cofre_da_sala(), _memorias, _notas])


func _cofre_da_sala() -> Control:
	var c := e.cofre_da_sala(e.projeto.id)
	var b := Ui.botao("Cofre do Obsidian", func() -> void: get_parent().add_child(TelaCofre.new(e)), "Leve", "Criar, abrir ou trancar o cofre desta sala")
	return Ui.linha([Ui.paragrafo("Esta sala ainda não tem um cofre do Obsidian." if c.is_empty() else "Cofre \"%s\": %s." % [c.nome, "aberto" if c.aberto else "trancado"], 14, Ui.SUAVE), b])


func _anotar() -> void:
	get_parent().add_child(TelaMapa.anotacao(e, {}))


func _corrigir(m: Dictionary) -> void:
	get_parent().add_child(TelaMapa.anotacao(e, m))


func _esquecer(m: Dictionary) -> void:
	_certo(await e.tirar_memoria(m))


func _tirar_nota(n: Dictionary) -> void:
	_certo(await e.tirar_nota(n.missao_id))


func _aba_aparencia() -> VBoxContainer:
	var c := Ui.coluna([], 14)
	var atual := func() -> Dictionary: return e.projeto.aparencia.duplicate() if e.projeto.get("aparencia") is Dictionary else {}
	var mudar := func(i: int, campo: String) -> void:
		var d: Dictionary = atual.call()
		d[campo] = i
		_mudar({"aparencia": d})
	for item: Array in [["Paredes", "parede", Escritorio.PAREDES, 0], ["Piso", "piso", Escritorio.PISOS, 0], ["Sofá", "sofa", Visual.CORES, 4], ["Fundo", "fundo", Escritorio.FUNDOS, 0]]:
		c.add_child(Ui.amostras(item[0], item[2], int(atual.call().get(item[1], item[3])), mudar.bind(item[1])))
	# A cor do fundo só aparece quando não há jardim.
	var fundo: Control = c.get_child(-1)
	fundo.visible = not atual.call().get("jardim", true)
	var temas := Ui.fluxo([])
	var tema: int = atual.call().get("tema", Escritorio.tema_do_nome(e.projeto.nome))
	for i in Escritorio.TEMAS.size():
		var b := Ui.chip(Escritorio.TEMAS[i], i == tema, mudar.bind(i, "tema"))
		b.pressed.connect(func() -> void:
			for o: Button in temas.get_children():
				o.set_pressed_no_signal(o == b))
		temas.add_child(b)
	var fora := Ui.fluxo([])
	for i in 2:
		fora.add_child(Ui.chip(["Cor lisa", "Jardim"][i], bool(atual.call().get("jardim", true)) == (i == 1), func() -> void:
			for o: Button in fora.get_children():
				o.set_pressed_no_signal(o.get_index() == i)
			var d: Dictionary = atual.call()
			d.jardim = i == 1
			fundo.visible = i == 0
			_mudar({"aparencia": d})))
	var f := Ui.rotulo("Lá fora", 15, 600)
	f.custom_minimum_size.x = 72
	c.add_child(Ui.linha([f, fora]))
	var andares := Ui.fluxo([])
	for i in 2:
		andares.add_child(Ui.chip(["Só o térreo", "Com segundo andar"][i], bool(atual.call().get("andar", true)) == (i == 1), func() -> void:
			for o: Button in andares.get_children():
				o.set_pressed_no_signal(o.get_index() == i)
			var d: Dictionary = atual.call()
			d.andar = i == 1
			_mudar({"aparencia": d})))
	var r2 := Ui.rotulo("Andar", 15, 600)
	r2.custom_minimum_size.x = 72
	c.add_child(Ui.linha([r2, andares]))
	c.add_child(Decorar.tamanhos(int(atual.call().get("tamanho", 0)), mudar.bind("tamanho")))
	var r := Ui.rotulo("Móveis", 15, 600)
	r.custom_minimum_size.x = 72
	c.add_child(Ui.linha([r, temas]))
	var bichos := Ui.fluxo([])
	var qual := int(atual.call().get("bicho", 0))
	for i in Bicho.MODELOS.size():
		bichos.add_child(Ui.chip(Bicho.MODELOS[i], i == qual, func() -> void:
			for o: Button in bichos.get_children():
				o.set_pressed_no_signal(o.get_index() == i)
			mudar.call(i, "bicho")))
	var nb := Ui.rotulo("Bicho", 15, 600)
	nb.custom_minimum_size.x = 72
	c.add_child(Ui.linha([nb, bichos]))
	var nome: LineEdit = Ui.campo(str(atual.call().get("bicho_nome", "")), "Nome do bicho")
	nome.max_length = 20
	nome.custom_minimum_size.x = 240
	var dar_nome := func() -> void:
		var d: Dictionary = atual.call()
		if nome.text.strip_edges() != str(d.get("bicho_nome", "")):
			d.bicho_nome = nome.text.strip_edges()
			_mudar({"aparencia": d})
	nome.text_submitted.connect(func(_t: String) -> void: dar_nome.call())
	nome.focus_exited.connect(dar_nome)
	var vazio := Control.new()
	vazio.custom_minimum_size.x = 72
	c.add_child(Ui.linha([vazio, nome]))
	var decorar := Ui.botao("Decorar com a sala à vista", func() -> void:
		await _concluir()
		get_tree().call_group("principal", "decorar"), "", "Escolher entre trinta móveis e tapetes")
	decorar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	c.add_child(decorar)
	return c


func _aba_ajustes() -> VBoxContainer:
	var guardar := Ui.botao("Guardar esta sala", func() -> void:
		if _certo(await e.guardar_sala(e.projeto.id, true)):
			fechar(), "Leve", "Ela para, com tudo salvo, e libera um lugar para outra sala")
	var excluir := Ui.linha([guardar, Ui.botao("Excluir esta sala", _excluir, "Perigo")])
	return Ui.coluna([
		Ui.coluna([Ui.com_nome("Pasta de trabalho", _pasta), Ui.paragrafo("Os agentes leem tudo nela. Para alterar, pedem permissão.", 13, Ui.SUAVE)], 4),
		Ui.chave("Ver o plano antes", "Nas missões, o coordenador divide o trabalho e espera você aprovar. Você pode mudar, tirar ou trocar quem faz.",
			e.projeto.get("plano_antes", false), func(v: bool) -> bool: return await _mudar({"plano_antes": v})),
		Ui.chave("Revisão entre colegas", "Nas missões, outro agente confere cada entrega e devolve se achar erro. Gasta pelo menos uma mensagem a mais por tarefa. Precisa de três agentes ou mais.",
			e.projeto.revisao, func(v: bool) -> bool: return await _mudar({"revisao": v})),
		Ui.chave("Sala privada", "Desligue para usar modelos gratuitos, ChatGPT, Gemini, Grok ou Muse. Eles recebem o contexto, a memória e os materiais, e podem guardar o que leem.",
			e.projeto.privado, func(v: bool) -> bool: return await _mudar({"privado": v})),
		Ui.chave("Ajuda gratuita", "Revisões e reuniões usam modelos gratuitos, sem gastar o seu plano. Eles não abrem arquivos: conferem só o texto da entrega. Sem efeito em sala privada.",
			e.projeto.ajuda_gratuita, func(v: bool) -> bool: return await _mudar({"ajuda_gratuita": v})),
		Ui.paragrafo("Sons, avisos, câmera e modo econômico ficam em Configurações, na engrenagem embaixo à direita.", 13, Ui.SUAVE),
		excluir])


## Quem pode ajudar esta sala. Só o dono do programa liga, e vale num sentido só.
func _ler_salas() -> void:
	var r := await e.programa.pedir("GET", "/v1/projetos/%d/vizinhas" % e.projeto.id)
	if not is_inside_tree():
		return
	if not r.certo():
		falhar(r.erro)
		return
	Ui.limpar(_salas)
	var ajudam: Array = r.dados.ajudam.map(func(s: Dictionary) -> int: return s.id)
	var outras := e.projetos.filter(func(s: Dictionary) -> bool: return s.id != e.projeto.id)
	if outras.is_empty():
		_salas.add_child(Ui.paragrafo("Esta é a sua única sala. Crie outra no botão + lá em cima e ligue as duas aqui."))
		return
	_salas.add_child(Ui.rotulo("Podem ajudar esta sala", 15, 800))
	for s: Dictionary in outras:
		var c := CheckBox.new()
		c.text = s.nome
		c.add_theme_font_override("font", Ui.letra(650))
		c.set_pressed_no_signal(s.id in ajudam)
		c.toggled.connect(_ligar.bind(int(s.id), ajudam))
		var sobre := Estado.curto(s.objetivo, 140) if s.objetivo else "Sem contexto escrito: o coordenador só conhece o nome dela."
		_salas.add_child(Ui.coluna([c, Ui.paragrafo(("Privada. " if s.privado else "") + sobre, 13, Ui.SUAVE)], 0))
	if not r.dados.pedem.is_empty():
		_salas.add_child(Ui.paragrafo("Esta sala ajuda: " + ", ".join(r.dados.pedem.map(func(s: Dictionary) -> String: return s.nome)), 14, Ui.TINTA, 600))
	_salas.add_child(Ui.paragrafo("O que sai de uma sala privada continua privado: nunca vai para um agente gratuito nem para outra IA, nem na sala que ajuda.", 13, Ui.SUAVE))


func _ligar(sim: bool, sala: int, ajudam: Array) -> void:
	var novas := ajudam.filter(func(x: int) -> bool: return x != sala)
	if sim:
		novas.append(sala)
	_certo(await e._fazer("PUT", "/v1/projetos/%d/vizinhas" % e.projeto.id, {"ajudam": novas}))
	_ler_salas()


func _excluir() -> void:
	if await MenuPrincipal.confirmar_exclusao(get_parent(), e, e.projeto) and _certo(await e.excluir_sala()):
		fechar()
