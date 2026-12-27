class_name Principal
extends Node3D
## A janela: a sala em 3D por baixo e os cartões por cima.

var e := Estado.new()
var sala: Escritorio
var filmagem: Filmagem
var _previa: Control
var provador: Provador
var mundo := Mundo.new()
var tela := Control.new()
var area := Control.new()
var etiquetas := Etiquetas.new()
var topo: Topo
var comandas: Comandas
var falar: FalarComTodos
var painel: Painel
var cafe: Cafe
var sons: Sons
var radio := Radio.new()
var tocador: Tocador
## Permissões e Configurações, embaixo à direita.
var botoes: PanelContainer
var _permissoes: Button
var _configurar: Button
var _musica: Button
## Só a conversa: a sala 3D não é desenhada.
var _acesso: BotaoAcesso
var _cartao_foco := Ui.cartao(null, Ui.PAPEL, Vector2(18, 12))
var _texto_foco := Ui.paragrafo("", 15, Ui.TINTA, 600)
var _esquerda := MarginContainer.new()
var _meio := CenterContainer.new()
var _meio_antes := 0
var _aviso := Ui.cartao(null, Ui.AMARELO, Vector2(14, 6))
var _texto_aviso := Ui.paragrafo("", 15, Ui.TINTA, 600)
var _dica := Ui.cartao(Ui.rotulo("Solte no armário para trocar de roupa", 15, 700), Ui.AMARELO)
var _jeito := 0
var _aproximar := 1.0
var _desvio := Vector3.ZERO
## Volta da câmera em torno da sala (radianos) e altura dela (graus).
var _angulo := 0.0
var _altura_camera := 50.0
var _de_frente: Button
var _desfoque := CameraAttributesPractical.new()
var _qualidade := ""
var _desloca := 0.0
var _levando: Personagem
## O móvel que está sendo arrastado em "Editar sala": o item, onde pegou no chão e onde os nós estavam.
var _movendo := {}
var _apertou: Vector2
var _apertou_direito: Vector2
var _girando := false
var _menu_do_boneco := PopupMenu.new()
var _do_menu := -1
var _arrastando := false
## O boneco que a câmera acompanha, ou -1.
var seguindo := -1
var _antes_de_seguir := [1.0, Vector3.ZERO]
var _clicado := -1
var _clicado_em := 0
var _ignorar_solta := false
var _dica_seguir := Ui.cartao(null, Ui.PAPEL, Vector2(14, 4))
var _pediu_entrar := false
var _nome_seguido := Ui.rotulo("", 15, 650)
var menu: MenuPrincipal
var decorando: Decorar
## Procura o bilhete do atalho `--falar`.
var _escuta := Timer.new()
var _anotei_o_pid := false
var relogio := RelogioDaTela.new()
var _ja_abriu_menu := false
var _giro := 0.0
## Quem foi abrir a caixa de primeiros socorros, ou -1. Sem equipe, 0: ela abre sozinha.
var socorrista := -1
var balao: BalaoSaude

## Em que lugar do quadro branco cada um está pensando.
var _no_quadro := {}
## Quem vai ver o que mudou na sala: {id, lugar, texto, ate}.
var _visitas: Array[Dictionary] = []
var _ideia := Ui.cartao(null, Ui.PAPEL, Vector2(14, 6))
var _ideia_antes := 0
var tutorial: Tutorial
var _ja_ofereceu := false
## Quem mostra a sala no tutorial, e onde está agora.
var _guia := -1
var _lugar_do_guia: Mapa.Lugar
## O último item da lixeira que a sala já mostrou.
var _na_lixeira := -1


func _ready() -> void:
	# A escolha da placa de vídeo (abrir.sh) vale só para esta janela, não para o que os agentes abrirem.
	OS.unset_environment("VK_LOADER_DRIVERS_DISABLE")
	RenderingServer.set_default_clear_color(Escritorio.FUNDOS[0])
	get_window().min_size = Vector2i(980, 620)
	get_window().title = MenuPrincipal.NOME
	add_child(mundo)
	var camada := CanvasLayer.new()
	add_child(camada)
	tela.theme = Ui.tema()
	# As janelinhas (menus e dicas) seguem o mesmo visual.
	get_window().theme = tela.theme
	Ui.atravessa(tela).set_anchors_preset(Control.PRESET_FULL_RECT)
	camada.add_child(tela)
	area.set_anchors_preset(Control.PRESET_FULL_RECT)
	area.gui_input.connect(_mouse)
	tela.add_child(area)
	tela.add_child(etiquetas)
	_montar()
	add_child(e)
	e.mudou.connect(_atualizar)
	_atualizar()
	add_to_group("principal")
	e.na_frente = get_window().has_focus()
	e.chamaram.connect(_chamaram)
	e.missao_pronta.connect(_festejar)
	e.trocar.connect(_trocar_de_versao)
	sons = Sons.new(e)
	add_child(sons)
	var vozes := Vozes.new()
	# Lendo uma resposta, a música espera.
	vozes.mudou.connect(func(id: int) -> void: radio.abafar(id >= 0))
	add_child(vozes)
	get_window().files_dropped.connect(_largaram)
	get_window().size_changed.connect(_caber_letras)
	_escuta.wait_time = 0.3
	_escuta.autostart = true
	_escuta.timeout.connect(_ouvir_atalho)
	add_child(_escuta)
	e.iniciar()


func _montar() -> void:
	topo = Topo.new(e)
	topo.quer_quadro.connect(func() -> void: abrir(Cartoes.quadro(e)))
	topo.quer_sala.connect(_nova_sala)
	topo.quer_salas.connect(ver_salas)
	topo.quer_menu.connect(abrir_menu)
	topo.quer_decorar.connect(decorar)
	topo.quer_debate.connect(func() -> void: abrir(TelaDebate.new(e)))
	topo.quer_reserva.connect(func() -> void: e.soltar_reserva())
	topo.quer_reuniao.connect(func() -> void: abrir(TelaReuniao.new(e)))
	topo.quer_estante.connect(func() -> void: abrir(TelaEstante.new(e)))
	topo.quer_mudancas.connect(func() -> void: abrir(TelaMudancas.new(e)))
	topo.quer_testes.connect(func() -> void: abrir(TelaTestes.new(e)))
	topo.quer_rotinas.connect(func() -> void: abrir(TelaRotinas.new(e)))
	topo.quer_resumo.connect(func() -> void: abrir(TelaResumo.new(e)))
	topo.quer_personalizar.connect(func() -> void: abrir(Personalizar.new(e)))
	topo.quer_ajuda.connect(_explicar_sala)
	topo.quer_jogos.connect(func() -> void: abrir(TelaJogos.new(e)))
	topo.quer_uso.connect(func() -> void: abrir(TelaUso.new(e)))
	topo.quer_teto.connect(_mudar_teto)
	topo.quer_refazer.connect(_refazer)
	topo.quer_plano.connect(func() -> void: abrir(TelaPlano.new(e)))
	topo.quer_responder.connect(func() -> void: abrir(TelaEntrevista.new(e)))
	topo.quer_versao.connect(func() -> void: abrir(TelaAtualizacao.new(e)))
	topo.quer_noite.connect(func() -> void: abrir(TelaNoite.new(e)))
	topo.quer_entrar.connect(func() -> void: abrir(TelaEntrar.new(e)))
	topo.quer_detetive.connect(func() -> void: abrir(TelaDetetive.new(e)))
	topo.quer_ferramentas.connect(func() -> void: abrir(Cartoes.ferramentas(e, ver_campeonato)))
	comandas = Comandas.new(e)
	falar = FalarComTodos.new(e)
	falar.quer_foco.connect(mudar_foco)
	falar.quer_fila.connect(func() -> void: abrir(TelaFila.new(e)))
	painel = Painel.new(e)
	painel.quer_editar.connect(func() -> void: abrir(EditarAgente.new(e, e.aberto)))
	painel.quer_vestir.connect(func() -> void: provar(e.aberto))
	painel.quer_trazer.connect(func() -> void: abrir(TelaConversas.new(e, e.aberto)))
	painel.quer_passar.connect(_passar_bastao)
	_permissoes = Ui.botao("Permissões", func() -> void: abrir(TelaPermissoes.new(e)), "Leve", "O que os agentes podem acessar, e desfazer o que você liberou")
	_permissoes.icon = Ui.icone("escudo")
	_configurar = Ui.botao("Configurações", func() -> void: abrir(TelaConfiguracoes.new(e, sons)), "Leve", "Configurações: sons, avisos, gasto, câmera e cópia de segurança")
	_configurar.icon = Ui.icone("engrenagem")
	_de_frente = Ui.botao("Câmera de frente", func() -> void:
		_angulo = 0.0
		_altura_camera = 50.0
		_enquadrar(), "Leve", "Voltar a câmera para o lugar (ela gira arrastando com o botão direito)")
	_de_frente.visible = false
	for b in [_permissoes, _configurar]:
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_musica = Ui.botao("Música", alternar_tocador, "Leve", "O toca-fitas: músicas do computador, YouTube ou Spotify")
	_musica.icon = Ui.icone("musica")
	botoes = Ui.cartao(Ui.coluna([_de_frente, _musica, _permissoes, _configurar], 2), Ui.PAPEL, Vector2(5, 5))
	botoes.size_flags_horizontal = Control.SIZE_SHRINK_END | Control.SIZE_EXPAND
	botoes.size_flags_vertical = Control.SIZE_SHRINK_END
	falar.size_flags_vertical = Control.SIZE_SHRINK_END
	_dica_seguir.add_child(Ui.linha([_nome_seguido, Ui.botao("Soltar", soltar_camera, "Leve", "Voltar a câmera (Esc)")]))
	_dica_seguir.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_dica_seguir.visible = false
	Ui.atravessa(_meio).size_flags_vertical = Control.SIZE_EXPAND_FILL
	_texto_aviso.custom_minimum_size.x = 380
	_aviso.add_child(Ui.linha([_texto_aviso, Ui.botao("Fechar", func() -> void:
		e.aviso = ""
		e.avisar(), "Leve")]))
	_aviso.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	Ui.atravessa(_dica).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_dica.visible = false
	var folga := Ui.atravessa(Control.new())
	folga.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var embaixo := Ui.atravessa(Ui.linha([relogio, folga, falar, botoes], 12))
	_ideia.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ideia.visible = false
	_texto_foco.custom_minimum_size.x = 420
	_cartao_foco.add_child(_texto_foco)
	_cartao_foco.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_cartao_foco.visible = false
	_acesso = BotaoAcesso.new(e)
	_acesso.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var c: Control = Ui.atravessa(Ui.coluna([topo, _acesso, _dica, comandas, _cartao_foco, _meio, _dica_seguir, _ideia, _aviso, embaixo], 12))
	Ui.atravessa(_esquerda).set_anchors_preset(Control.PRESET_FULL_RECT)
	for l in ["left", "right", "top", "bottom"]:
		_esquerda.add_theme_constant_override("margin_" + l, 16)
	_esquerda.add_child(c)
	tela.add_child(_esquerda)
	tela.add_child(painel)
	cafe = Cafe.new(e, func() -> Escritorio: return sala)
	tela.add_child(cafe)
	add_child(radio)
	filmagem = Filmagem.new(e)
	filmagem.mudou.connect(func() -> void: Engine.max_fps = _teto())
	add_child(filmagem)
	tocador = Tocador.new(e, radio)
	tela.add_child(tocador)


func alternar_tocador() -> void:
	tocador.visible = not tocador.visible


## Fica no canto de baixo, à esquerda, acima do relógio.
func _por_tocador() -> void:
	if tocador.visible:
		tocador.position = Vector2(16, maxf(tela.size.y - tocador.size.y - 120, 8))


func mudar_foco() -> void:
	var ligar: bool = not e.pref("foco", false)
	if not await e.mudar_pref({"foco": ligar}):
		return
	if ligar and not e.aberto:
		for a in e.agentes:
			if a.coordena:
				e.abrir(a)
				break


func em_foco() -> bool:
	return e.pref("foco", false) and not e.agentes.is_empty() and sala != null and provador == null and not decorando and not menu


## Mostra um diálogo por cima de tudo.
func abrir(d: Dialogo) -> void:
	tela.add_child(d)


func _com_dialogo() -> bool:
	return tela.get_children().any(func(c: Node) -> bool: return c is Dialogo and not c.is_queued_for_deletion())


# Menu e salas

func abrir_menu() -> void:
	if menu or provador:
		return
	if decorando:
		decorando.fechar()
	soltar_camera(false)
	_fechar_socorros()
	menu = MenuPrincipal.new(e, sons)
	menu.quer_sala.connect(_nova_sala)
	menu.quer_editar.connect(func() -> void: abrir(Personalizar.new(e)))
	menu.quer_ajustes.connect(func() -> void: abrir(TelaConfiguracoes.new(e, sons)))
	menu.quer_cofres.connect(func() -> void: abrir(TelaCofre.new(e)))
	menu.quer_atualizar.connect(func() -> void: abrir(TelaAtualizacao.new(e)))
	menu.quer_salas.connect(ver_salas)
	menu.quer_sair.connect(_sair)
	menu.quer_reabrir.connect(_trocar_de_versao.bind(ProjectSettings.globalize_path("res://abrir.sh"), "Feche o programa e abra de novo para ligar o Ultra."))
	menu.saiu.connect(func() -> void:
		menu = null
		_giro = 0
		_aproximar = 1.0
		_desvio = Vector3.ZERO
		_esquerda.visible = true
		painel.modulate.a = 1)
	_esquerda.visible = false
	painel.modulate.a = 0
	tela.add_child(menu)


## Todas as salas ao vivo. Quem veio do menu e escolhe uma já cai dentro dela.
func ver_salas() -> void:
	var d := TelaSalas.new(e)
	d.entrou.connect(func() -> void:
		if menu:
			menu.fechar())
	abrir(d)


func _nova_sala() -> void:
	var antes: Variant = e.projeto.get("id")
	var d := TelaEquipe.new(e)
	d.fechou.connect(func() -> void:
		if menu and e.projeto.get("id") != antes:
			menu.fechar())
	abrir(d)


# Decoração

func decorar() -> void:
	if not sala or provador or decorando:
		return
	if menu:
		menu.fechar()
	soltar_camera()
	_fechar_socorros()
	e.abrir(null)
	decorando = Decorar.new(e, func() -> Array[Decoracao.Vaga]: return sala.vagas, func() -> Escritorio: return sala)
	decorando.olhou.connect(func(v: String) -> void: sala.marcar(v))
	decorando.terminou.connect(func(antes: Dictionary, depois: Dictionary, perguntar: bool) -> void:
		var na_obra := decorando.obra.visible
		decorando = null
		_esquerda.visible = true
		sala.marcar("")
		if na_obra:
			_mover_camera(1.0, Vector3.ZERO)
		_reagir_a_casa(Reacoes.diferencas(antes, depois), perguntar))
	decorando.obra.visibility_changed.connect(func() -> void:
		# De mais longe e um pouco para a esquerda: é preciso ver para onde a sala cresce.
		# Ao sair da aba, ela volta para o lugar de sempre.
		if not decorando or not decorando.is_inside_tree() or decorando.is_queued_for_deletion():
			return
		if decorando.obra.visible:
			_mover_camera(1.45, Vector3(-2.2, 0, 0.8))
		else:
			_mover_camera(1.0, Vector3.ZERO))
	_esquerda.visible = false
	sala.marcar(decorando.vaga)
	abrir(decorando)


## Um agente opina de verdade, se a pessoa quis; os outros vão ver a novidade e falam sem gastar nada.
func _reagir_a_casa(d: Dictionary, perguntar: bool) -> void:
	if not Reacoes.mudou_algo(d) or e.agentes.is_empty():
		return
	var livres := e.agentes.filter(func(a: Agente) -> bool: return a.execucoes.is_empty() and a.fala.is_empty() and not e.na_mesa().has(a.id))
	livres.shuffle()
	if perguntar and not livres.is_empty() and not e.em_missao():
		e.comentar_casa(livres.pop_back(), Reacoes.contar(d))
	var acaso := RandomNumberGenerator.new()
	var falas := Reacoes.falas(d, acaso)
	_visitas.clear()
	for i in mini(mini(falas.size(), livres.size()), 4):
		var lugar: Mapa.Lugar
		if falas[i][1]:
			lugar = sala.para_ver(falas[i][1], i)
		_visitas.append({"id": livres[i].id, "lugar": lugar, "texto": falas[i][0], "ate": Time.get_ticks_msec() + 14000, "de": Time.get_ticks_msec() + 700 + i * 1500})


func _andar_visitas() -> void:
	for v: Dictionary in _visitas.duplicate():
		var p := sala.pessoa(v.id)
		var a := e._agente(v.id)
		if not p or not a or not a.execucoes.is_empty():
			_visitas.erase(v)
			continue
		var agora := Time.get_ticks_msec()
		if v.lugar and p.destino != v.lugar and p.a_toa():
			p.convidar(v.lugar, sala.mapa_de(p))
		if agora < v.de or (v.lugar and (p.andando() or p.destino != v.lugar) and agora < v.ate):
			continue
		_visitas.erase(v)
		e.dizer(a, v.texto)


func _mostrar_ideia() -> void:
	var s := e.sugestao
	_ideia.visible = s.has("peca") and not decorando
	if hash(s) == _ideia_antes:
		return
	_ideia_antes = hash(s)
	Ui.limpar(_ideia)
	if not s.has("peca"):
		return
	var texto := Ui.paragrafo("%s sugere para a sala: %s." % [s.agente, Decoracao.nome_na_frase(s.peca)], 15, Ui.TINTA, 600)
	texto.custom_minimum_size.x = 300
	_ideia.add_child(Ui.linha([texto, Ui.botao("Pôr na sala", _por_ideia, "Verde"), Ui.botao("Agora não", func() -> void:
		e.sugestao = {}
		e.avisar(), "Leve")]))


func _por_ideia() -> void:
	var peca: String = e.sugestao.peca
	var aparencia: Dictionary = e.projeto.aparencia.duplicate(true) if e.projeto.get("aparencia") is Dictionary else {}
	var postas := Decoracao.postas(aparencia)
	e.sugestao = {}
	for v in sala.vagas:
		if v.nivel == 0 and v.tipo == Decoracao.PECAS[peca][2] and not postas.has(v.id):
			postas[v.id] = peca
			aparencia["moveis"] = postas
			await e.editar_sala({"aparencia": aparencia})
			return
	# Não sobrou lugar: a pessoa escolhe o que sai.
	e.avisar()
	decorar()


# Primeiros socorros

## Alguém para o que faz, vai até a caixa, abre e conta como está o notebook. O trabalho dele no Claude continua.
func ver_saude() -> void:
	if socorrista >= 0 or not sala:
		return
	soltar_camera()
	if sala.pessoas.is_empty():
		socorrista = 0
		return
	var lugar := sala.socorros.lugar.onde
	var quem := sala.pessoas.duplicate()
	quem.sort_custom(func(a: Personagem, b: Personagem) -> bool:
		return [int(a.humor != Personagem.Humor.LIVRE), int(not a.a_toa()), a.onde.distance_to(lugar)] < [int(b.humor != Personagem.Humor.LIVRE), int(not b.a_toa()), b.onde.distance_to(lugar)])
	socorrista = quem[0].id
	_atualizar_sala()


func _fechar_socorros() -> void:
	if socorrista < 0:
		return
	socorrista = -1
	if is_instance_valid(balao):
		balao.queue_free()
	balao = null
	if sala:
		sala.socorros.aberta = false
		_atualizar_sala()


func _andar_socorros() -> void:
	if socorrista < 0:
		return
	var p := sala.pessoa(socorrista)
	if socorrista > 0 and not p:
		_fechar_socorros()
		return
	if p and (p.andando() or p.destino != sala.socorros.lugar):
		return
	sala.socorros.aberta = true
	if not sala.socorros.escancarada():
		return
	if not balao:
		var a := e._agente(socorrista)
		balao = BalaoSaude.new(a.nome + " abriu a caixa" if a else "Saúde do notebook")
		balao.fechou.connect(_fechar_socorros)
		tela.add_child(balao)
		# Por baixo de qualquer diálogo.
		tela.move_child(balao, painel.get_index())
		_ler_saude(balao)
	if is_instance_valid(balao):
		balao.perto_de(sala.camera.unproject_position(p.topo() if p else sala.socorros.global_position), Vector2(tela.size.x - _desloca, tela.size.y))


func _ler_saude(b: BalaoSaude) -> void:
	var r := await e.programa.pedir("GET", "/v1/notebook")
	if not is_instance_valid(b):
		return
	if not r.certo():
		b.falhar(r.erro)
		return
	b.mostrar(r.dados)
	var espera := b.esperar("Atualizações")
	r = await e.programa.pedir("GET", "/v1/notebook/atualizacoes")
	if is_instance_valid(b):
		if r.certo() and r.dados is Dictionary:
			b.trocar(espera, r.dados)
		elif is_instance_valid(espera):
			espera.queue_free()


## Clicaram num aviso: vem para a frente e mostra do que ele falava.
func _chamaram(destino: Dictionary) -> void:
	var w := get_window()
	if w.mode == Window.MODE_MINIMIZED:
		w.mode = Window.MODE_WINDOWED
	w.grab_focus()
	w.request_attention()
	if provador:
		return
	if menu:
		menu.fechar()
	for p: Dictionary in e.projetos:
		if p.id == destino.get("projeto_id") and p.id != e.projeto.get("id"):
			if not await e.trocar_projeto(p):
				return
	for f in tela.get_children():
		if f is Dialogo:
			# Há algo aberto pela metade: não esconde nem descarta.
			return
	match destino.get("tela"):
		"quadro" when e.entrevista_esperando(): abrir(TelaEntrevista.new(e))
		"quadro": abrir(TelaPlano.new(e) if e.plano_esperando() else Cartoes.quadro(e))
		"ideias": abrir(TelaIdeias.new(e))
		"reuniao": abrir(TelaReuniao.new(e))
		"rotinas": abrir(TelaRotinas.new(e))
		"noite": abrir(TelaNoite.new(e))
		"uso": abrir(TelaUso.new(e))
		"fila": abrir(TelaFila.new(e))
		"detetive": abrir(TelaDetetive.new(e))
		"conversa":
			var a := e._agente(destino.get("agente_id"))
			if a:
				e.abrir(a)


# Atalho de qualquer tela

## Antes de sair: o atalho não pode achar que esta janela ainda ouve.
func _parar_de_ouvir() -> void:
	_escuta.stop()
	DirAccess.remove_absolute(Programa._pasta() + "/janela.pid")
	_anotei_o_pid = false


## `abrir.sh --falar` deixa um bilhete na pasta de execução. A janela anota lá o próprio
## número, para o atalho saber que ela está aberta.
func _ouvir_atalho() -> void:
	var pasta := Programa._pasta()
	if not DirAccess.dir_exists_absolute(pasta):
		return
	if not _anotei_o_pid:
		var f := FileAccess.open(pasta + "/janela.pid", FileAccess.WRITE)
		if f:
			f.store_string(str(OS.get_process_id()))
			_anotei_o_pid = true
	# `pocket --anexar`: os arquivos entram na caixa de falar, e só a pessoa envia.
	var anexos := pasta + "/anexar"
	if e.pronto and FileAccess.file_exists(anexos):
		var idade_dos_anexos := Time.get_unix_time_from_system() - FileAccess.get_modified_time(anexos)
		var caminhos := FileAccess.get_file_as_string(anexos).split("\n", false)
		DirAccess.remove_absolute(anexos)
		if idade_dos_anexos < 60:
			falar.anexar(caminhos)
	var bilhete := pasta + "/falar"
	if not e.pronto or not FileAccess.file_exists(bilhete):
		return
	var idade := Time.get_unix_time_from_system() - FileAccess.get_modified_time(bilhete)
	DirAccess.remove_absolute(bilhete)
	# Um bilhete velho, de uma vez em que o programa não abriu, não vale mais.
	if idade < 60:
		falar_agora()


## Vem para a frente com o cursor na caixa de falar com a equipe.
func falar_agora() -> void:
	var w := get_window()
	if w.mode == Window.MODE_MINIMIZED:
		w.mode = Window.MODE_WINDOWED
	w.grab_focus()
	w.request_attention()
	# Com algo aberto pela metade, não esconde nem descarta.
	if provador or decorando or _com_dialogo():
		return
	if menu:
		menu.fechar()
	await get_tree().process_frame
	if falar.is_visible_in_tree():
		falar.escrita.campo.grab_focus()


# Funções que abrem outras telas

func _mudar_teto() -> void:
	for s: Dictionary in e.uso.get("salas", []):
		if s.id == e.projeto.get("id"):
			abrir(TelaUso.teto(e, s))


func _refazer() -> void:
	var id := e.a_avaliar
	var t := await Dialogo.perguntar(tela, "O que deve mudar?", "Ex.: O texto ficou longo. Quero só três frases.", 3, "", "Refazer")
	if t:
		e.dar_nota(id, false, t)


func _passar_bastao(mensagem: int, de: Agente) -> void:
	var d := Dialogo.new("Passar adiante", 480)
	var recado := Ui.campo("", "Recado, se quiser. Ex.: Transforme isso num post curto.", 3)
	var quem: Array[Agente] = [null]
	var chips := Ui.fluxo([])
	# Numa conversa de uma pergunta só, o resumo repetiria a resposta.
	var resumo := [e.mensagens.size() > 2]
	var custo := Ui.paragrafo("", 13, Ui.SUAVE)
	var contar := func() -> void:
		custo.text = "Gasta duas mensagens: o resumo e o trabalho do colega. A conversa dele abre quando o resumo chegar." if resumo[0] else "Gasta uma mensagem. A conversa de quem recebe abre em seguida."
	contar.call()
	var passar := Ui.botao("Passar", func() -> void:
		if await e.passar_bastao(mensagem, quem[0], str(recado.get("text")).strip_edges(), resumo[0]):
			d.fechar()
			return
		d.falhar(e.aviso)
		e.aviso = "")
	passar.disabled = true
	for a in e.agentes:
		if a != de:
			chips.add_child(TelaUso._opcao(chips, a.nome, false, "q", func() -> void:
				quem[0] = a
				passar.disabled = false))
	d.corpo.add_child(Ui.com_nome("Quem continua a partir da resposta de %s?" % de.nome, chips))
	d.corpo.add_child(recado)
	d.corpo.add_child(Ui.chave("Com um resumo da conversa", "%s conta ao colega o que você pediu, o que já foi feito e o que falta." % de.nome, resumo[0], func(v: bool) -> bool:
		resumo[0] = v
		contar.call()
		return true))
	d.corpo.add_child(custo)
	d.pe.add_child(Ui.botao("Cancelar", d.fechar, "Leve"))
	d.pe.add_child(passar)
	abrir(d)


func buscar() -> void:
	var d := TelaBusca.new(e)
	d.quer_abrir.connect(_abrir_achado.bind(d))
	abrir(d)


## Leva até onde o resultado da busca está. Conversas e tarefas abrem por cima, sem trocar de sala.
func _abrir_achado(a: Dictionary, d: TelaBusca) -> void:
	if a.tipo == "conversa":
		abrir(TelaBusca.leitor(e, a.id))
		return
	if a.tipo in ["missao", "tarefa"] and a.get("missao_id"):
		if await e.ver_missao_antiga(a.missao_id):
			abrir(Cartoes.quadro(e, true))
		else:
			d.falhar(e.aviso)
			e.aviso = ""
		return
	if a.projeto_id != e.projeto.get("id"):
		for p: Dictionary in e.projetos:
			if p.id == a.projeto_id and not await e.trocar_projeto(p):
				d.falhar(e.aviso)
				e.aviso = ""
				return
	if is_instance_valid(d):
		d.fechar()
	match a.tipo:
		"arquivo": abrir(TelaEstante.new(e, a.id))
		"fila": abrir(TelaFila.new(e))
		_:
			var x := Personalizar.new(e)
			abrir(x)
			x.mostrar(1 if a.tipo == "memoria" else 0)


func _festejar() -> void:
	if sala and not provador:
		sala.bicho.pular()
	if not e.pref("confete", true) or not sala or provador:
		return
	Efeitos.confete(sala, sala.fundo)
	for p in sala.pessoas:
		p.reagir()


func _largaram(arquivos: PackedStringArray) -> void:
	if not e.pronto or provador or arquivos.is_empty():
		return
	# A tela aberta diz para onde vai. Sem nenhuma, a pessoa escolhe: o sistema não conta em que lugar da sala soltaram.
	var abertas := tela.get_children()
	abertas.reverse()
	for f in abertas:
		if f is Dialogo and not f.is_queued_for_deletion() and f.has_method("receber"):
			f.receber(arquivos)
			return
	# Na conversa de um agente, vão com a próxima mensagem para ele.
	if painel.is_visible_in_tree() and not e.ver_missao and (painel._escrita.campo.has_focus() or painel.get_global_rect().has_point(get_viewport().get_mouse_position())):
		painel.anexar(arquivos)
		return
	# Sobre a caixa de falar, ou escrevendo nela, vão com o pedido.
	if falar.is_visible_in_tree() and (falar.escrita.campo.has_focus() or falar.get_global_rect().has_point(get_viewport().get_mouse_position())):
		falar.anexar(arquivos)
		return
	abrir(TelaChegou.new(e, arquivos, _guardar_material, falar.anexar if falar.is_visible_in_tree() else Callable()))


func _guardar_material(arquivos: PackedStringArray) -> void:
	var d := Personalizar.new(e)
	abrir(d)
	d.receber(arquivos)


## Só abre a nova depois que o motor desta saiu: as duas não podem usar o banco juntas.
func _trocar_de_versao(abridor: String, se_nao_der := "A versão nova está instalada. Feche o programa e abra de novo.") -> void:
	set_process(false)
	_parar_de_ouvir()
	await e.fechar()
	if e.programa.e_daqui():
		e.aviso = se_nao_der
		set_process(true)
		_escuta.start()
		e.avisar()
		return
	OS.create_process(abridor, [])
	_garantir_saida()
	get_tree().quit()


func salvar_e_sair() -> void:
	# Se não der para guardar, o programa continua aberto e o aviso diz por quê.
	if await e.salvar_trabalho():
		_sair()


func _sair() -> void:
	set_process(false)
	_parar_de_ouvir()
	filmagem.fechar()
	await e.fechar()
	_garantir_saida()
	get_tree().quit()


func _notification(o_que: int) -> void:
	match o_que:
		NOTIFICATION_WM_CLOSE_REQUEST:
			_sair()
		NOTIFICATION_APPLICATION_FOCUS_IN:
			e.na_frente = true
			Engine.max_fps = _teto()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			# Sem foco, a sala continua viva, mas gasta a metade.
			@warning_ignore("integer_division")
			e.na_frente = false
			Engine.max_fps = _teto()


## Quadros por segundo da janela agora. Filmando, 50: a câmera pega um sim, um não, e dá 25 certos.
func _teto() -> int:
	if filmagem and filmagem.ativa():
		return 50
	var q := Qualidade.quadros()
	if not e.na_frente:
		@warning_ignore("integer_division")
		return q / 2
	@warning_ignore("integer_division")
	return q / 3 if get_viewport().disable_3d else q


func abrir_filmagem() -> void:
	if _previa:
		return
	filmagem.previa = true
	var quadro := TextureRect.new()
	quadro.texture = filmagem.imagem()
	quadro.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	quadro.custom_minimum_size = Vector2(400, 225)
	var titulo := Ui.rotulo("Mini câmera · ao vivo", 15, 800)
	_previa = Ui.cartao(Ui.coluna([Ui.linha([Ui.esticar(titulo), Ui.botao("Fechar", fechar_filmagem, "Leve")], 8), quadro], 8), Ui.PAPEL, Vector2(12, 10))
	tela.add_child(_previa)
	_previa.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	_previa.grow_vertical = Control.GROW_DIRECTION_BEGIN


func fechar_filmagem() -> void:
	filmagem.previa = false
	if _previa:
		_previa.queue_free()
		_previa = null
	Engine.max_fps = _teto()


## No Wayland, o Godot 4.8 às vezes trava ao se despedir da tela, com tudo já salvo.
## Se este processo ainda existir em quatro segundos, é encerrado.
static func _garantir_saida() -> void:
	OS.create_process("sh", ["-c", 'sleep 4; [ "$(readlink "/proc/$1/exe")" = "$2" ] && kill -9 "$1"', "sh", str(OS.get_process_id()), OS.get_executable_path()])


func _largura_do_painel() -> float:
	return minf(430, tela.size.x * 0.42)


func _atualizar() -> void:
	topo.atualizar()
	_mostrar_ideia()
	if e.pronto and not _ja_abriu_menu:
		_ja_abriu_menu = true
		if e.pref("menu_ao_abrir", true) and OS.get_environment("EQUIPE_CLAUDIO_SEM_MENU").is_empty():
			abrir_menu()
	if e.pronto and e.falta_entrar() and not _pediu_entrar:
		_pediu_entrar = true
		abrir(TelaEntrar.new(e))
	comandas.atualizar()
	falar.atualizar()
	painel.atualizar()
	_texto_aviso.text = e.aviso
	_aviso.visible = e.pronto and not e.aviso.is_empty()
	var agora := hash([e.pronto, e.agentes.is_empty(), e.projeto.get("id"), e.sessoes.size(), "" if e.pronto else e.aviso])
	if agora != _meio_antes:
		_meio_antes = agora
		Ui.limpar(_meio)
		if not e.pronto:
			_meio.add_child(Ui.cartao(Ui.rotulo(e.aviso if e.aviso else "Abrindo o escritório…", 16, 600), Ui.PAPEL, Vector2(22, 16)))
		elif e.agentes.is_empty():
			_meio.add_child(Cartoes.sala_vazia(e, func() -> void: abrir(TelaEquipe.new(e, false))))
	if e.pronto:
		_atualizar_sala()
		_abrir_perguntas()


## As perguntas aparecem sozinhas só se a pessoa não está no meio de outra coisa.
func _abrir_perguntas() -> void:
	if not e.quer_respostas:
		return
	e.quer_respostas = false
	if e.entrevista_esperando() and not _com_dialogo() and not menu and not provador and not decorando and falar.escrita.campo.text.is_empty():
		abrir(TelaEntrevista.new(e))


func _atualizar_sala() -> void:
	var aparencia := Escritorio.aparencia_de(e.projeto)
	aparencia["estacao"] = Estacao.de(e.clima.get("lat"))
	var equipe := []
	var jeitos := []
	for a in e.agentes:
		var v := Visual.de(a.dados)
		equipe.append([a.id, v])
		jeitos.append([a.id, v.chave()])
	var jeito := hash([e.projeto.get("id"), aparencia, jeitos])
	if not sala or jeito != _jeito:
		_jeito = jeito
		var onde := {}
		if sala:
			onde["cima"] = []
			for p in sala.pessoas:
				onde[p.id] = p.onde
				if p.nivel == 1:
					onde["cima"].append(p.id)
			onde[Detetive.NUMERO] = sala.detetive.onde
			onde[Bicho.NUMERO] = sala.bicho.onde
			sala.queue_free()
		var velha := sala
		_levando = null
		_movendo = {}
		_dica.visible = false
		sala = Escritorio.new(equipe, aparencia, onde)
		_por_a_porta()
		var ruins := sala.atrapalhados()
		if not ruins.is_empty():
			var limpa: Dictionary = aparencia.duplicate(true)
			for id in ruins:
				limpa.posicoes.erase(id)
			sala.free()
			sala = Escritorio.new(equipe, limpa, onde)
			_por_a_porta()
			(func() -> void:
				e.aviso = "Um móvel ficou em cima de outro ou tampando uma cadeira, e voltou ao lugar."
				e.avisar()).call_deferred()
		sala.visible = provador == null
		add_child(sala)
		filmagem.sala = sala
		sala.pebolim.bateu.connect(func() -> void: sons.tocar("bola"))
		sala.pebolim.acabou.connect(func(v: Personagem, d: Personagem, sofridos: int) -> void: e.guardar_partida(v.id, d.id, sofridos))
		if decorando and not decorando.obra.visible:
			sala.marcar(decorando.vaga)
		_enquadrar()
		if decorando and velha:
			_segurar_camera(velha)
		mundo.enfeitar(Qualidade.nivel != "baixa", sala)
		mundo.acertar(sala)
		if not provador:
			sala.camera.make_current()
	# `abrir.sh` lê este bilhete antes de a janela existir.
	_caber_letras()
	if e.pronto and Qualidade.de(e) != _qualidade:
		_qualidade = Qualidade.de(e)
		Qualidade.aplicar(get_viewport(), _qualidade)
		# O `abrir.sh` lê este bilhete antes de a janela existir.
		if _qualidade == "ultra":
			FileAccess.open("user://ultra", FileAccess.WRITE)
		else:
			DirAccess.remove_absolute("user://ultra")
		mundo.enfeitar(_qualidade != "baixa", sala)
		mundo.acertar(sala)
	if mundo.tempo != e.tempo():
		mundo.tempo = e.tempo()
		mundo.acertar(sala)
		relogio.mostrar_tempo(e.tempo())
	var tabela: Array = e.campeonato.get("mes", [])
	if sala.trofeu.entregar(str(tabela[0].nome) if tabela else "") and sala.is_visible_in_tree():
		Efeitos.estrelas(sala, sala.trofeu.position + Vector3(0, 0.45, 0), Ui.AMARELO, 0.35)
	sala.quadro_negro.escrever(e.aviso_dos_gratuitos(), e.recado(), e.cota_gratis)
	_atualizar_detetive()
	sala.reuniao = e.em_reuniao() and not e.em_debate()
	var cores := {}
	for p in sala.pessoas:
		cores[p.id] = p.visual.cor()
	sala.mural.mostrar(e.missao, cores)
	sala.quadro_ideias.mostrar(e.ideias[0] if not e.ideias.is_empty() else {}, cores)
	var gastos := []
	for x: Dictionary in e.uso.get("agentes", []):
		if x.projeto_id == e.projeto.get("id"):
			gastos.append({"id": x.agente_id, "nome": x.nome if x.get("nome") else ("Ex-colega" if x.get("agente_id") else "Sem agente"), "valor": x.custo_usd, "cor": cores.get(x.agente_id, Color("b9b2c9"))})
	gastos.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.valor > b.valor)
	sala.quadro_uso.mostrar(gastos, e.limite(), e.agentes.filter(func(a: Agente) -> bool: return a.rodando()).size())
	var na_tv := []
	var ao_vivo := ""
	for a: Agente in e.agentes:
		na_tv.append({"valor": float(a.feitos.size()), "cor": cores.get(a.id, Ui.ROXO)})
		if not ao_vivo and a.rodando():
			ao_vivo = "%s: %s" % [Estado.curto(a.nome, 12), a.agora]
	for i in mini(sala.pessoas.size(), sala.objetos.size()):
		var a := e._agente(sala.pessoas[i].id)
		sala.objetos[i].mostrar(ObjetoDaMesa.de(a.agora, a.alvo) if a and a.rodando() else "")
	sala.tv.mostrar(na_tv if e.agentes.any(func(a: Agente) -> bool: return not a.feitos.is_empty()) else [], ao_vivo)
	var mesa := e.na_mesa()
	var pensando := e.pensando()
	for id: int in _no_quadro.keys():
		if id not in pensando:
			_no_quadro.erase(id)
	for id: int in pensando:
		for k in 5:
			if not _no_quadro.has(id) and k not in _no_quadro.values():
				_no_quadro[id] = k
	var visitados := e.agentes.map(func(a: Agente) -> int: return a.visita)
	for p in sala.pessoas:
		var a := e._agente(p.id)
		sala.postar(p, mesa.find(p.id), a.visita, e.em_debate(), _no_quadro.get(p.id, -1))
		# Quem recebe o parecer espera na própria mesa.
		if not p.posto and p.id in visitados:
			p.posto = p.mesa
		p.discursa = a.rodando()
		# Quem está comentando a roupa não corre para a mesa.
		p.humor = Personagem.Humor.LIVRE if a.comentando else e.humor(a)
		p.prosa = a.comentando or not a.fala.is_empty()
		if e.perguntando(a) or (a.execucoes.is_empty() and not a.feitos.is_empty() and a.feitos[0].erro):
			p.expressao = "confuso"
		elif int(e.cansaco.get(a.id, 0)) >= Cafe.CANSA * 0.6:
			p.expressao = "cansado"
		elif a.rodando():
			p.expressao = "concentrado"
		else:
			p.expressao = ""
		if p.id == socorrista:
			p.posto = sala.socorros.lugar
			p.folha = false
			p.discursa = false
			p.humor = Personagem.Humor.LIVRE
		if p.id == _guia and _lugar_do_guia:
			p.posto = _lugar_do_guia
			p.folha = false
			p.humor = Personagem.Humor.LIVRE
	sala.escolher(e.aberto.id if e.aberto else -1)


## Até onde a rodinha afasta; nas paredes, mais.
func _longe() -> float:
	return 1.8 if decorando and decorando.obra.visible else 1.3


## A sala mudou de tamanho no meio da obra: a borda da frente continua no mesmo lugar da tela.
func _segurar_camera(velha: Escritorio) -> void:
	if velha.alvo == sala.alvo and velha.fundo == sala.fundo:
		return
	_desvio += velha.alvo - sala.alvo + Vector3(0, 0, (sala.fundo - velha.fundo) / 2)
	_aproximar = clampf(_aproximar * velha.distancia / sala.distancia, 0.35, _longe())
	_enquadrar()


func _process(dt: float) -> void:
	var largo := _largura_do_painel()
	if painel.visible:
		painel.position = Vector2(tela.size.x - largo - 16, 16)
		painel.size = Vector2(largo, tela.size.y - 34)
	var some := largo + 14 if painel.visible else 0.0
	if decorando:
		some = Decorar.LARGURA + 10
	_esquerda.add_theme_constant_override("margin_right", int(16 + some))
	var livre := tela.size.x - some - 32
	topo.largura = livre
	# Com espaço, os botões dizem o nome; sem ele, ficam só os desenhos.
	relogio.visible = e.pronto and livre > 720
	var hora := relogio.size.x + 12 if relogio.visible else 0.0
	var com_nome := livre - hora > 690 + 2 * 200
	if (_permissoes.text != "") != com_nome:
		_permissoes.text = "Permissões" if com_nome else ""
		_configurar.text = "Configurações" if com_nome else ""
		_musica.text = "Música" if com_nome else ""
	falar.custom_minimum_size.x = minf(690, livre - hora - (12 + botoes.size.x if falar.visible else 0.0))
	botoes.visible = e.pronto
	_por_tocador()
	var baixa := tela.size.y < 740
	# Em janela baixa ele fica só em Permissões; ligado, continua à vista.
	_acesso.visible = e.pronto and (not baixa or _acesso.ligado())
	comandas.caber(64.0 if baixa else 150.0)
	falar.apertar(baixa)
	falar.escrita.linhas = 1 if baixa and comandas.visible else 5
	if filmagem.ativa():
		Engine.max_fps = _teto()
	if not sala or provador:
		etiquetas.visible = false
		if provador:
			filmagem.avisar_escondida("No computador, o provador de roupas está aberto.")
		return
	var foco := em_foco()
	if foco != get_viewport().disable_3d:
		get_viewport().disable_3d = foco
		area.visible = not foco
		Engine.max_fps = _teto()
	_cartao_foco.visible = foco
	falar.foco.text = "Ver a sala" if foco else "Foco"
	# Em janela baixa não cabem; sem a sala à vista, o de voltar fica.
	falar.foco.visible = foco or not baixa
	if foco:
		# Sem o quadro negro à vista, o que ele diria aparece aqui.
		var aviso := e.aviso_dos_gratuitos()
		var dizer := aviso if aviso else e.recado()
		_texto_foco.text = dizer if dizer else "Modo foco. A sala continua trabalhando."
		# A tela grande não desenha a sala no foco, mas a mini câmera continua vendo.
		sala.visible = filmagem.ativa()
		etiquetas.visible = false
		if filmagem.ativa():
			sala.andar(dt)
		return
	# O painel de todas as salas toma o lugar dela.
	var coberta := get_tree().get_node_count_in_group(TelaSalas.GRUPO) > 0 and not filmagem.ativa()
	if sala.visible == coberta:
		sala.visible = not coberta
	# Com o painel aberto, a sala desliza para o espaço que sobra.
	_desloca = lerpf(_desloca, 0.0 if menu else some, 1 - exp(-dt * 9))
	if menu:
		# Atrás do menu, a câmera passeia devagar pela sala.
		_giro += dt
		_aproximar = 0.72
		_desvio = Vector3(sin(_giro * 0.09) * 3.4, 0, cos(_giro * 0.07) * 1.1 - 0.6)
	sala.andar(dt)
	mundo.andar(dt, sala)
	_seguir(dt)
	sons.andar(dt, sala.pessoas, clampf(1.25 - _aproximar * 0.5, 0.6, 1.0))
	_andar_visitas()
	_andar_socorros()
	sala.varanda.escancarar = tela.get_children().any(func(c: Node) -> bool: return c is TelaLixeira and not c.is_queued_for_deletion())
	_oferecer_tutorial()
	_enquadrar()
	_rotular()
	etiquetas.visible = not menu and not (decorando and decorando.obra.visible)


func _seguir(dt: float) -> void:
	if seguindo < 0:
		return
	for p in sala.pessoas:
		if p.id == seguindo:
			var k := 1 - exp(-dt * 4)
			_desvio = _desvio.lerp(Vector3(p.onde.x, 0.75, p.onde.y) - Vector3(sala.alvo.x, 0.4, sala.alvo.z), k)
			return
	soltar_camera()


## A câmera vai atrás deste boneco até alguém soltar.
func seguir(id: int) -> void:
	var a := e._agente(id)
	if not a or not e.pref("acompanhar", true):
		return
	if seguindo < 0:
		_antes_de_seguir = [_aproximar, _desvio]
	seguindo = id
	_nome_seguido.text = "Acompanhando " + Estado.curto(a.nome, 24)
	_dica_seguir.visible = true
	_mover_camera(float(e.pref("perto", 0.45)), null)


func soltar_camera(voltar := true) -> void:
	if seguindo < 0:
		return
	seguindo = -1
	_dica_seguir.visible = false
	if voltar:
		_mover_camera(_antes_de_seguir[0], _antes_de_seguir[1])
	elif _camera_anda:
		_camera_anda.kill()


var _camera_anda: Tween
func _mover_camera(perto: float, desvio: Variant) -> void:
	if _camera_anda:
		_camera_anda.kill()
	_camera_anda = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_camera_anda.tween_property(self, "_aproximar", perto, 0.7)
	if desvio is Vector3:
		_camera_anda.tween_property(self, "_desvio", desvio, 0.7)


## O segundo clique pode cair no painel que o primeiro abriu: por isso é visto antes de todos.
func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
		_ignorar_solta = false
		if ev.double_click and _clicado >= 0 and Time.get_ticks_msec() - _clicado_em < 600 and not provador:
			seguir(_clicado)
			_clicado = -1
			_ignorar_solta = true
			get_viewport().set_input_as_handled()


func _unhandled_key_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("ui_cancel") and e.pronto and not provador and not menu and not _com_dialogo():
		if socorrista >= 0:
			_fechar_socorros()
		elif seguindo >= 0:
			soltar_camera()
		elif e.aberto:
			e.abrir(null)
		else:
			abrir_menu()
		get_viewport().set_input_as_handled()
	elif ev is InputEventKey and ev.pressed and not ev.echo and e.pronto:
		var acao := Atalhos.de(e, ev)
		if acao == "parar":
			e.parar_tudo()
		elif acao.is_empty() or provador or menu or _com_dialogo():
			return
		elif acao == "buscar":
			buscar()
		elif acao == "copiado" and not e.projeto.is_empty():
			abrir(TelaCopiado.new(e))
		elif acao == "musica":
			alternar_tocador()
		elif acao == "falar" and falar.is_visible_in_tree():
			falar.escrita.campo.grab_focus()
		elif acao == "salas":
			ver_salas()
		elif acao == "camera":
			_angulo = 0.0
			_altura_camera = 50.0
			_enquadrar()
		else:
			return
		get_viewport().set_input_as_handled()


func _enquadrar() -> void:
	sala.enquadrar((tela.size.x - _desloca) / tela.size.y, _aproximar, _desvio, _angulo, _altura_camera)
	var d := sala.camera.position.distance_to(sala.alvo + _desvio)
	# Seguindo alguém, o fundo e a frente saem um pouco de foco.
	var segue: bool = seguindo >= 0 and Qualidade.dados().desfoque
	_desfoque.dof_blur_far_enabled = segue
	_desfoque.dof_blur_near_enabled = segue
	if segue:
		_desfoque.dof_blur_far_distance = d + 1.2
		_desfoque.dof_blur_far_transition = 2.0
		_desfoque.dof_blur_near_distance = maxf(d - 1.6, 1.0)
		_desfoque.dof_blur_near_transition = 1.4
		_desfoque.dof_blur_amount = 0.16
	sala.camera.attributes = _desfoque if segue else null
	if _de_frente:
		_de_frente.visible = not is_zero_approx(_angulo) or not is_equal_approx(_altura_camera, 50.0)
	sala.camera.h_offset = _desloca / tela.size.y * d * tan(deg_to_rad(15))


func _rotular() -> void:
	# Mexendo nas paredes, os nomes tapariam as setas.
	etiquetas.visible = not (decorando and decorando.obra.visible)
	var l: Array[Dictionary] = []
	for p in sala.pessoas:
		var a := e._agente(p.id)
		if a:
			l.append({"id": p.id, "nome": a.nome, "fala": _texto(a, p), "cor": p.visual.cor(), "onde": sala.camera.unproject_position(p.topo()),
				"fundo": p.onde.y, "chama": p.humor == Personagem.Humor.CHAMANDO, "aberto": a == e.aberto})
	var d := sala.detetive
	l.append({"id": Detetive.NUMERO, "nome": "Detetive", "fala": _fala_do_detetive(), "cor": d.visual.cor(), "onde": sala.camera.unproject_position(d.topo()),
		"fundo": d.onde.y, "chama": int(e.detetive.get("esperando", 0)) > 0, "aberto": false})
	etiquetas.mostrar(l)


func _fala_do_detetive() -> String:
	var d := sala.detetive
	if d.folha:
		return "Isto vai para a lixeira"
	if d.examinando:
		for c: Dictionary in e.detetive.get("casos", []):
			if c.veredito == "examinando":
				return "Examinando " + Estado.curto(c.nome, 40)
	var n := int(e.detetive.get("esperando", 0))
	if n > 0:
		return "Preciso que você decida um caso" if n == 1 else "Preciso que você decida %d casos" % n
	return d.o_que_faz() if e.pref("baloes", true) else ""


## O que entrou na lixeira desde a última olhada: se foi ele, leva até lá; se foi você, cai direto.
func _atualizar_detetive() -> void:
	var casos: Array = e.detetive.get("casos", [])
	sala.detetive.examinando = casos.any(func(c: Dictionary) -> bool: return c.veredito == "examinando")
	var ultimo := _na_lixeira
	for x: Dictionary in e.detetive.get("lixeira", []):
		ultimo = maxi(ultimo, x.id)
		if _na_lixeira < 0 or x.id <= _na_lixeira:
			continue
		if x.quem == "detetive":
			sala.detetive.levar = mini(sala.detetive.levar + 1, 3)
		else:
			sala.varanda.jogar(Vector3(sala.recuo + Varanda.LIXEIRA.x - 1.5, 3.2, sala.fundo / 2 + 0.5))
			sons.tocar("papel")
	if e.pronto:
		_na_lixeira = maxi(ultimo, 0)


# Tutorial

## Na primeira vez, espera o menu, o login e qualquer outra tela saírem da frente.
func _oferecer_tutorial() -> void:
	if tutorial or _ja_ofereceu or not e.pronto or menu or decorando or e.projeto.is_empty() or e.falta_entrar() or _com_dialogo():
		return
	_ja_ofereceu = true
	if not e.pref("tutorial_visto", false) and OS.get_environment("EQUIPE_CLAUDIO_SEM_TUTORIAL").is_empty():
		ensinar()


func ensinar() -> void:
	if tutorial or not sala or provador:
		return
	if menu:
		menu.fechar()
	soltar_camera(false)
	_fechar_socorros()
	e.abrir(null)
	_aproximar = 1.0
	_desvio = Vector3.ZERO
	_guia = -1
	for a in e.agentes:
		if a.execucoes.is_empty() and _guia < 0:
			_guia = a.id
	var a := e._agente(_guia)
	if not a:
		_guia = Detetive.NUMERO
	tutorial = Tutorial.new(a.nome if a else "Detetive", _passos(a))
	tutorial.ocupada = func() -> bool: return _com_dialogo() or menu != null or provador != null or not sala
	tutorial.mudou_de_passo = _guiar
	tutorial.acabou.connect(func() -> void:
		tutorial = null
		_lugar_do_guia = null
		_guia = -1
		if sala:
			sala.detetive.guiar = null
			_atualizar_sala())
	tela.add_child(tutorial)
	e.mudar_pref({"tutorial_visto": true})


func _guiar(p: Dictionary) -> void:
	e.abrir(null)
	_lugar_do_guia = null
	if p.has("ir"):
		var onde: Vector2 = p.ir
		_lugar_do_guia = Mapa.Lugar.new(sala.mapa.mais_perto(onde), 0, "mostrando a sala")
	if _guia == Detetive.NUMERO:
		sala.detetive.guiar = _lugar_do_guia
	_atualizar_sala()


func _passos(a: Agente) -> Array[Dictionary]:
	var fr := sala.fundo / 2
	var bloco := func(o: Vector3, meio: Vector3) -> Rect2: return _quadro(o - Vector3(meio.x, 0, meio.z), o + Vector3(meio.x, meio.y, meio.z))
	var no := func(c: Control) -> Rect2: return c.get_global_rect() if c and c.is_visible_in_tree() else Rect2()
	var l: Array[Dictionary] = [
		{"titulo": "Bem-vindo ao escritório!", "texto": "%s e vou mostrar a sala. Leva uns dois minutos, você experimenta cada coisa e nada disso gasta IA." % ("Meu nome é " + a.nome if a else "Sou o detetive da casa"), "ir": Vector2(5.2, fr - 2.4)}]
	if a:
		l.append({"titulo": "Fale com um agente", "texto": "Clique em alguém para abrir a conversa. Dois cliques fazem a câmera ir atrás. Clique em mim!", "clicar": true, "olhar": 2.0, "ir": Vector2(5.2, fr - 2.4),
			"alvo": func() -> Rect2:
				var p := sala.pessoa(_guia)
				return bloco.call(Vector3(p.onde.x, 0, p.onde.y), Vector3(0.6, 2.1, 0.4)) if p else Rect2()})
		l.append({"titulo": "Peça para a equipe toda", "texto": "Escreva aqui o que precisa. O coordenador divide o trabalho, e cada um faz uma parte. Este é o pedido que usa o seu plano.", "alvo": no.bind(falar)})
	l.append_array([
		{"titulo": "Quadro da missão", "texto": "Os papéis são as tarefas, e andam sozinhos até Prontas. Clique para ver de perto e depois feche.", "clicar": true, "ir": Vector2(-0.4, -fr + 1.3), "alvo": func() -> Rect2: return _quadro(Vector3(-4.5, 0.85, -fr), Vector3(-0.3, 2.7, -fr))},
		{"titulo": "Estante de entregas", "texto": "Tudo o que a equipe entrega fica guardado aqui. O que é antigo vai para o arquivo morto. Clique para abrir.", "clicar": true, "ir": Vector2(-6.9, 1.3), "alvo": func() -> Rect2: return _quadro(Vector3(-8.36, 0, -1), Vector3(-7.75, 1.95, 1))},
		{"titulo": "Armário", "texto": "Arraste alguém até o armário, ou clique nele, para trocar roupa, chapéu e cabelo.", "ir": Vector2(-5.6, -fr + 1.6), "alvo": func() -> Rect2: return _quadro(Vector3(-8.4, 0, -fr), Vector3(-6.1, 2.4, -fr + 1.05))},
		{"titulo": "Busca geral", "texto": "Procura em todas as salas, conversas e arquivos. Clique no botão vermelho. O atalho é Ctrl+F. O roxo, à esquerda, guarda as skills da equipe.", "clicar": true, "ir": Vector2(4.2, fr - 1.9), "alvo": func() -> Rect2: return bloco.call(sala.botao_busca.position, Vector3(0.8, 1.5, 0.4))},
		{"titulo": "Quadro de ideias", "texto": "A equipe cola sugestões, você vota e a melhor vira missão. O botão verde ao lado começa um debate.", "ir": Vector2(7.2, fr - 1.9), "alvo": func() -> Rect2: return bloco.call(sala.quadro_ideias.position, Vector3(QuadroIdeias.LARGO / 2, 1.4, 0.4))},
		{"titulo": "Hora do descanso", "texto": "Geladeira, pebolim e churrasqueira funcionam de verdade. Clique na rede e veja quem estiver livre ir balançar.", "clicar": a != null, "olhar": 2.5, "ir": Vector2(15.4 + sala.recuo, fr - 4.1), "alvo": func() -> Rect2: return bloco.call(Vector3(sala.recuo + Varanda.REDE.x, 0.3, fr + Varanda.REDE.y), Vector3(0.6, 0.7, 1.5))},
		{"titulo": "O detetive", "texto": "Ele examina o que chega de fora antes de a equipe ler. Clique nele para ver os casos.", "clicar": true, "alvo": func() -> Rect2:
			var d := sala.detetive
			return bloco.call(Vector3(d.onde.x, 0, d.onde.y), Vector3(0.75, 2.2, 0.5))},
		{"titulo": "Lixeira de verdade", "texto": "Clique nela e solte um arquivo: ele vai direto para a lixeira do sistema. Dá para trazer de volta.", "clicar": true, "alvo": func() -> Rect2: return bloco.call(Vector3(sala.recuo + Varanda.LIXEIRA.x, 0, fr + Varanda.LIXEIRA.y), Vector3(0.55, 1.15, 0.55))},
		{"titulo": "Saúde do notebook", "texto": "A caixa de primeiros socorros mostra bateria, memória, espaço e atualizações. Acima dela, o relógio marca a hora certa.", "ir": Vector2(9.0, -fr + 2.0), "alvo": func() -> Rect2: return bloco.call(sala.socorros.position + Vector3(0, -0.4, 0.15), Vector3(0.5, 0.8, 0.15))},
		{"titulo": "Barra de cima", "texto": "Troque de sala, decore, veja mudanças e abra as Ferramentas: versões, pesquisa, planilhas, texto copiado e muito mais.", "alvo": no.bind(topo)},
		{"titulo": "Permissões e Configurações", "texto": "Agentes pedem antes de mexer no computador. O que você liberou fica em Permissões; sons, gasto e este tutorial, em Configurações.", "alvo": no.bind(botoes)},
		{"titulo": "Pronto!", "texto": "Agora é com você. Quando quiser rever, abra Configurações e clique em Ver o tutorial.", "ir": Vector2(5.2, fr - 2.4)}])
	return l


func _texto(a: Agente, p: Personagem) -> String:
	if not e.pref("baloes", true) and p.humor != Personagem.Humor.CHAMANDO and not p.no_ar:
		return ""
	if p.no_ar:
		return "Opa!"
	if a.visita >= 0 and a.fala:
		return a.fala
	if e.na_mesa().has(a.id) and not a.rodando():
		return a.fala if a.fala else "Ouvindo"
	if a.comentando:
		return "Olhando a novidade" if a.vendo_casa else "Se olhando no espelho"
	if p.id == socorrista:
		return "Indo ver a saúde do notebook" if p.andando() else "Vendo a saúde do notebook"
	if p.humor != Personagem.Humor.LIVRE:
		return e.fazendo(a)
	if a.fala:
		return a.fala
	return p.o_que_faz()


# Mouse na sala

func onde_esta(id: int) -> Vector2:
	for p in sala.pessoas:
		if p.id == id:
			return sala.camera.unproject_position(p.meio())
	return Vector2.INF


func onde_fica_o_armario() -> Vector2:
	return sala.camera.unproject_position(sala.armario.position + Vector3(0, 1.2, 0.5))


## O boneco debaixo do ponteiro, do pé à etiqueta.
## O ponteiro está na porta do andar de cima. Ela ganha de quem estiver atrás.
func _na_porta(onde: Vector2) -> bool:
	if not sala.andar_de_cima:
		return false
	var porta := sala.andar_de_cima.position + Vector3(AndarDeCima.X0, AndarDeCima.ALTO, AndarDeCima.ESCADA.y)
	return _em_volta(onde, porta, Vector3(0.12, 1.3, AndarDeCima.MEIA_PORTA - 0.1))


func _quem(onde: Vector2) -> Personagem:
	var perto: Personagem
	if _na_porta(onde):
		return null
	# Em cima de um objeto de clicar, quem está só ao lado não rouba o clique.
	var menor := (16.0 if _coisa(onde) else 46.0) / _aproximar
	for p in sala.pessoas:
		if etiquetas.caixas.has(p.id) and etiquetas.caixas[p.id].has_point(onde):
			return p
		var c := Geometry2D.get_closest_point_to_segment(onde, sala.camera.unproject_position(p.meio()), sala.camera.unproject_position(p.topo()))
		if c.distance_to(onde) < menor:
			menor = c.distance_to(onde)
			perto = p
	return perto


## Verdadeiro se o ponteiro está sobre um bloco da sala.
func _sobre(onde: Vector2, a: Vector3, b: Vector3) -> bool:
	return _quadro(a, b).has_point(onde)


## O retângulo que um bloco da sala ocupa na tela.
func _quadro(a: Vector3, b: Vector3) -> Rect2:
	var r := Rect2(sala.camera.unproject_position(a), Vector2.ZERO)
	for i in 8:
		r = r.expand(sala.camera.unproject_position(Vector3(a.x if i & 1 else b.x, a.y if i & 2 else b.y, a.z if i & 4 else b.z)))
	return r


func _no_armario(onde: Vector2) -> bool:
	var z := -sala.fundo / 2
	return _sobre(onde, Vector3(-8.4, 0, z), Vector3(-6.1, 2.4, z + 1.05))


func _na_estante(onde: Vector2) -> bool:
	return _sobre(onde, Vector3(-8.36, 0, -1), Vector3(-7.75, 1.95, 1))


func _na_mesa_redonda(onde: Vector2) -> bool:
	var z := sala.fundo / 2 - 2.15
	return _sobre(onde, Vector3(-3.4, 0.6, z - 0.7), Vector3(-1.4, 0.8, z + 0.7))


func abrir_tv() -> void:
	var cores := {}
	for x in sala.pessoas:
		cores[x.id] = x.visual.cor()
	abrir(TelaTv.new(e, cores))


## O quadro de uso, de rodinhas, embaixo da janela.
func _no_uso(onde: Vector2) -> bool:
	var q := sala.quadro_uso.position
	return _sobre(onde, q + Vector3(-QuadroUso.LARGO / 2, 0.3, 0), q + Vector3(QuadroUso.LARGO / 2, 1.38, 0.1))


## Um botão de pedestal, com a placa dele.
func _no_botao(b: BotaoBusca, onde: Vector2) -> bool:
	var q := b.position
	return _sobre(onde, q + Vector3(-0.48, 0.1, -0.35), q + Vector3(0.48, 1.0, 0.4)) or _sobre(onde, q + Vector3(-0.8, 1.15, -0.4), q + Vector3(0.8, 1.5, -0.2))


func _em_volta(onde: Vector2, o: Vector3, meio: Vector3) -> bool:
	return _sobre(onde, o - Vector3(meio.x, 0, meio.z), o + Vector3(meio.x, meio.y, meio.z))


## O objeto de clicar debaixo do ponteiro: [o que ele faz, a função]. Vazio se não há nenhum.
func _coisa(onde: Vector2) -> Array:
	var z := -sala.fundo / 2
	var fr := sala.fundo / 2
	var d := sala.detetive.onde
	if sala.andar_de_cima:
		if _na_porta(onde):
			return ["Porta do andar de cima: clique para %s" % ("fechar" if sala.andar_de_cima.aberta else "abrir"), _porta]
		var escada := sala.andar_de_cima.position + Vector3(AndarDeCima.ESCADA.x, 0, AndarDeCima.ESCADA.y)
		if _em_volta(onde, escada, Vector3(AndarDeCima.COMPRIDA / 2, 1.8, 0.6)):
			return ["Escada: chamar alguém para o andar de cima", _subir]
	var pet := sala.bicho.onde
	if _em_volta(onde, Vector3(pet.x, 0, pet.y), Vector3(0.35, 0.9, 0.35)):
		return ["Fazer carinho", func() -> void: sala.bicho.carinho()]
	if etiquetas.caixas.get(Detetive.NUMERO, Rect2()).has_point(onde) or _em_volta(onde, Vector3(d.x, 0.1, d.y), Vector3(0.45, 1.9, 0.2)):
		return ["Detetive: examina arquivos suspeitos", func() -> void: abrir(TelaDetetive.new(e))]
	if _em_volta(onde, Vector3(sala.recuo + Varanda.LIXEIRA.x, 0, fr + Varanda.LIXEIRA.y), Vector3(0.5, 1.05, 0.45)):
		return ["Lixeira: o que entra vai para a lixeira do sistema", func() -> void: abrir(TelaLixeira.new(e))]
	if _em_volta(onde, Vector3(sala.recuo + Varanda.REDE.x, 0.4, fr + Varanda.REDE.y), Vector3(0.55, 0.5, 1.5)):
		return ["Rede: chamar alguém para descansar", _para_a_varanda.bind(sala.varanda.na_rede)]
	if _em_volta(onde, Vector3(sala.recuo + Varanda.CHURRASQUEIRA.x, 0, fr + Varanda.CHURRASQUEIRA.y), Vector3(0.85, 1.2, 0.45)):
		return ["Churrasqueira: chamar alguém para assar", _para_a_varanda.bind(sala.varanda.na_churrasqueira)]
	if _no_botao(sala.botao_busca, onde):
		return ["Buscar em tudo (Ctrl+F)", func() -> void:
			sala.botao_busca.apertar()
			buscar()]
	if _no_botao(sala.botao_debate, onde):
		return ["Debate: dois agentes defendem lados opostos e um terceiro decide", func() -> void:
			sala.botao_debate.apertar()
			abrir(TelaDebate.new(e))]
	if _no_botao(sala.botao_skills, onde):
		return ["Skills: importar, criar e escolher quem usa", func() -> void:
			sala.botao_skills.apertar()
			abrir(TelaSkills.new(e))]
	if _em_volta(onde, sala.quadro_ideias.position + Vector3(0, 0.3, 0), Vector3(QuadroIdeias.LARGO / 2, 1.05, 0.5)):
		return ["Quadro de ideias: a equipe sugere e você vota", func() -> void: abrir(TelaIdeias.new(e))]
	if _em_volta(onde, sala.quadro_negro.position + Vector3(0, 0.5, 0), Vector3(QuadroNegro.LARGO / 2, 1.6, 0.35)) and not e.projeto.is_empty():
		return ["Quadro negro: escreva um recado", func() -> void: abrir(TelaRecado.new(e))]
	var na_tv := sala.tv.position
	if _sobre(onde, na_tv + Vector3(-TvDaSala.LARGO / 2, 0.55, 0), na_tv + Vector3(TvDaSala.LARGO / 2, 1.5, 0.1)):
		return ["TV: o que os agentes estão fazendo", abrir_tv]
	if _em_volta(onde, sala.filmadora.position + Vector3(0, Filmadora.ALTURA - 0.35, 0), Vector3(0.45, 0.7, 0.45)):
		return ["Mini câmera: ver a filmagem ao vivo", abrir_filmagem]
	if _no_uso(onde):
		return ["Quem está gastando mais", func() -> void: abrir(TelaUso.new(e))]
	if _em_volta(onde, sala.socorros.position + Vector3(0, -0.35, 0.15), Vector3(0.48, 0.75, 0.15)):
		return ["Primeiros socorros: a saúde do notebook", ver_saude]
	if _em_volta(onde, sala.pebolim.position + Vector3(0, 0.55, 0), Vector3(0.72, 0.5, 0.98)):
		return ["Pebolim: chamar dois para jogar", chamar_para_o_pebolim]
	if _em_volta(onde, sala.bancada.position + Vector3(0, 0.75, 0), Vector3(1.2, 0.15, 0.62)):
		return ["Mesa de vidro: só para os debates", func() -> void: abrir(TelaDebate.new(e))]
	if _no_armario(onde):
		return ["Armário: trocar a roupa de alguém", func() -> void:
			if e.aberto:
				provar(e.aberto)
			elif not e.agentes.is_empty():
				abrir(Cartoes.escolher("Quem vai trocar de roupa?", e.agentes, provar))]
	if _sobre(onde, Vector3(-4.5, 0.85, z), Vector3(-0.3, 2.7, z)):
		return ["Quadro da missão", func() -> void: abrir(Cartoes.quadro(e))]
	if _em_volta(onde, sala.geladeira.position + Vector3(0, 0, 0.55), Vector3(0.78, 2.1, 0.5)):
		return ["Geladeira: chamar alguém para um lanche", func() -> void: _convidou(sala.chamar_para_comer())]
	if sala.trofeu.visible and _em_volta(onde, sala.trofeu.position, Vector3(0.28, 0.62, 0.28)):
		return ["Troféu do pebolim: está com " + sala.trofeu.dono, ver_campeonato]
	if _na_estante(onde) and not e.projeto.is_empty():
		return ["Estante: as entregas da equipe", func() -> void: abrir(TelaEstante.new(e))]
	if _na_mesa_redonda(onde) and e.agentes.size() > 1:
		return ["Mesa de reunião", func() -> void: abrir(TelaReuniao.new(e))]
	return []


func _para_a_varanda(l: Mapa.Lugar) -> void:
	if sala.varanda.molhada:
		e.aviso = "Está chovendo ou nevando lá fora. A varanda fica para depois."
		e.avisar()
		return
	_convidou(sala.chamar_para(l))


func ver_campeonato() -> void:
	var d := TelaCampeonato.new(e)
	d.quer_jogo.connect(chamar_para_o_pebolim)
	abrir(d)


func chamar_para_o_pebolim() -> void:
	_convidou(sala.chamar_para_jogar(2) > 0 or sala.pebolim.jogando())


## A porta é só da pessoa: nada a abre ou fecha sozinho. Fica guardada por sala.
func _porta() -> void:
	var abrir_ela := not sala.andar_de_cima.aberta
	sala.andar_de_cima.abrir(abrir_ela)
	sons.tocar("bola")
	e.mudar_pref({"porta_%d" % e.projeto.get("id", 0): abrir_ela})


func _por_a_porta() -> void:
	if sala.andar_de_cima:
		sala.andar_de_cima.abrir(e.pref("porta_%d" % e.projeto.get("id", 0), true), true)


func _subir() -> void:
	if not sala.andar_de_cima.aberta:
		e.aviso = "A porta lá de cima está fechada. Clique nela para abrir."
		e.avisar()
		return
	_convidou(sala.chamar_para_cima())


func _convidou(foi: bool) -> void:
	if not foi:
		e.aviso = "Agora ninguém está livre para isso." if not e.agentes.is_empty() else "Esta sala ainda não tem ninguém."
		e.avisar()


## O lugar de decoração mais perto do ponteiro, ou vazio.
func _vaga(onde: Vector2) -> String:
	var perto := ""
	var menor := 80.0 / _aproximar
	for v in sala.vagas:
		var lugar: Vector2 = sala._posto(v.id, v.onde)
		var d := sala.camera.unproject_position(Vector3(lugar.x, (0.0 if v.tipo == Decoracao.Tipo.TAPETE else 0.5) + AndarDeCima.ALTO * v.nivel, lugar.y)).distance_to(onde)
		if d < menor:
			menor = d
			perto = v.id
	return perto


func _mouse(ev: InputEvent) -> void:
	if not sala or provador:
		return
	if decorando and decorando.obra.visible:
		if decorando.obra.mouse(ev):
			return
		if ev is InputEventMouseMotion and ev.button_mask:
			_passar(ev.relative)
			return
		if ev is InputEventMouseMotion or ev.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			return
	if ev is InputEventMouseButton:
		if ev.button_index == MOUSE_BUTTON_RIGHT:
			if ev.pressed:
				_apertou_direito = ev.position
				_girando = false
			elif not _girando and decorando and not decorando.obra.visible:
				var movel := _movel(ev.position)
				if not movel.is_empty():
					decorando.girar(movel.id)
			elif not _girando and not decorando:
				var p := _quem(ev.position)
				if p:
					abrir_menu_do_boneco(p.id, ev.position)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_UP and ev.pressed:
			_aproximar = maxf(_aproximar * 0.92, 0.35)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and ev.pressed:
			_aproximar = minf(_aproximar * 1.08, _longe())
		elif ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
			_apertou = ev.position
			_arrastando = false
			get_viewport().gui_release_focus()
		elif ev.button_index == MOUSE_BUTTON_LEFT:
			if _ignorar_solta:
				_ignorar_solta = false
			elif _levando:
				_soltar()
			elif _movendo:
				_largar_movel()
			elif not _arrastando:
				_clicar(ev.position)
	elif ev is InputEventMouseMotion:
		if ev.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			# Um clique com a mão tremendo abre o menu, não gira.
			_girando = _girando or ev.position.distance_to(_apertou_direito) >= 6
			if _girando:
				_girar(ev.relative)
			return
		if not ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
			var pega := false
			var dica := ""
			if decorando:
				pega = not _vaga(ev.position).is_empty() or not _movel(ev.position).is_empty()
			elif _quem(ev.position):
				pega = true
			else:
				var c := _coisa(ev.position)
				pega = not c.is_empty()
				dica = c[0] if pega else ""
			if area.tooltip_text != dica:
				area.tooltip_text = dica
			area.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if pega else Control.CURSOR_ARROW
			return
		if not _arrastando:
			if ev.position.distance_to(_apertou) < 6:
				return
			_arrastando = true
			_levando = null if decorando else _quem(_apertou)
			if decorando and not decorando.obra.visible:
				_pegar_movel(_apertou)
			_dica.visible = _levando != null
			if not _levando or _levando.id == seguindo:
				soltar_camera(false)
		if _levando:
			_levar(ev.position)
			return
		if _movendo:
			_arrastar_movel(ev.position)
			return
		_passar(ev.relative)


## Botão direito num boneco: o que mais se faz com ele, sem abrir o painel.
func abrir_menu_do_boneco(id: int, onde: Vector2) -> void:
	var a := e._agente(id)
	if not a:
		return
	if not _menu_do_boneco.is_inside_tree():
		add_child(_menu_do_boneco)
		_menu_do_boneco.id_pressed.connect(_escolheu_do_boneco)
	_do_menu = id
	_menu_do_boneco.clear()
	_menu_do_boneco.add_item("Falar com " + Estado.curto(a.nome, 24), 0)
	if not a.execucoes.is_empty():
		_menu_do_boneco.add_item("Parar o que está fazendo", 1)
	_menu_do_boneco.add_item("Soltar a câmera" if seguindo == id else "Acompanhar com a câmera", 2)
	var colegas := e.agentes.filter(func(o: Agente) -> bool: return o != a)
	if not a.execucoes.is_empty() and not colegas.is_empty():
		var passar := PopupMenu.new()
		passar.name = "Passar"
		for o: Agente in colegas:
			passar.add_item(Estado.curto(o.nome, 24), o.id)
		passar.id_pressed.connect(_passar_trabalho.bind(id))
		var velho := _menu_do_boneco.get_node_or_null("Passar")
		if velho:
			_menu_do_boneco.remove_child(velho)
			velho.queue_free()
		_menu_do_boneco.add_submenu_node_item("Passar o trabalho para", passar, 6)
	_menu_do_boneco.add_separator()
	_menu_do_boneco.add_item("Mudar nome, roupa e IA", 3)
	_menu_do_boneco.add_item("Skills", 4)
	_menu_do_boneco.add_item("Trazer uma conversa antiga", 5)
	_menu_do_boneco.reset_size()
	_menu_do_boneco.popup(Rect2i(Vector2i(onde), Vector2i.ZERO))


func _escolheu_do_boneco(qual: int) -> void:
	var a := e._agente(_do_menu)
	if not a:
		return
	match qual:
		0:
			e.abrir(a, a.execucoes.values().any(func(x: Dictionary) -> bool: return x.get("missao_id") != null))
		1:
			e.parar(a)
		2:
			if seguindo == a.id:
				soltar_camera()
			else:
				seguir(a.id)
		3:
			abrir(EditarAgente.new(e, a))
		4:
			abrir(TelaSkillsDoAgente.new(e, a))
		5:
			abrir(TelaConversas.new(e, a))


## Sem parar a equipe: na missão a tarefa muda de dono, e fora dela vale a conversa.
func _passar_trabalho(para: int, de: int) -> void:
	for t: Dictionary in e.missao.get("tarefas", []):
		if e.em_missao() and t.get("agente_id") == de and t.estado == "fazendo":
			await e._fazer("POST", "/v1/tarefas/%d/trocar" % t.id, {"agente_id": para})
			return
	await cafe.passar_trabalho(de, para)


## Um recado curto na barra de avisos.
func dizer(texto: String) -> void:
	e.aviso = texto
	e.avisar()


func _explicar_sala() -> void:
	var d := Dialogo.new("Como usar a sala", 480)
	d.corpo.add_child(Ui.paragrafo(Ajuda.de("sala")))
	d.pe.add_child(Ui.botao("Entendi", d.fechar))
	abrir(d)


## O tamanho das letras que a pessoa pediu, até onde a janela aguenta.
func _caber_letras() -> void:
	var w := get_window()
	var cabe := maxf(1.0, minf(w.size.x / 1180.0, w.size.y / 720.0))
	var quanto := minf(float(e.pref("letras", 1.0)), cabe) if e.pronto else 1.0
	if not is_equal_approx(w.content_scale_factor, quanto):
		w.content_scale_factor = quanto


## Botão direito: gira em volta da sala e muda a altura do olhar.
func _girar(quanto: Vector2) -> void:
	_angulo = wrapf(_angulo - quanto.x * 0.007, -PI, PI)
	_altura_camera = clampf(_altura_camera + quanto.y * 0.25, 28.0, 75.0)
	_enquadrar()


func _passar(quanto: Vector2) -> void:
	if _angulo != 0.0:
		quanto = quanto.rotated(-_angulo)
	var k := 0.022 * _aproximar
	var ate := sala.passeio()
	_desvio.x = clampf(_desvio.x - quanto.x * k, -ate.x, ate.x)
	_desvio.z = clampf(_desvio.z - quanto.y * k * 1.3, -ate.y, ate.y)


func _clicar(onde: Vector2) -> void:
	if decorando:
		var v := _vaga(onde)
		if v:
			decorando.escolher(v)
		return
	var p := _quem(onde)
	if p:
		_clicado = p.id
		_clicado_em = Time.get_ticks_msec()
		var a := e._agente(p.id)
		e.abrir(a, a.execucoes.values().any(func(x: Dictionary) -> bool: return x.get("missao_id") != null))
		return
	var c := _coisa(onde)
	if not c.is_empty():
		(c[1] as Callable).call()
	elif socorrista >= 0:
		_fechar_socorros()
	elif seguindo >= 0:
		soltar_camera()
	elif e.aberto:
		e.abrir(null)


# Arrastar os móveis

## A peça debaixo do ponteiro: a menor, se houver mais de uma.
func _movel(onde: Vector2) -> Dictionary:
	var achado := {}
	var menor := INF
	for x: Dictionary in sala.arrastaveis:
		var p: Vector3 = x.nos[0].position
		var caixa := _quadro(p - Vector3(x.meio.x, 0, x.meio.y), p + Vector3(x.meio.x, x.alto, x.meio.y))
		if caixa.has_point(onde) and caixa.get_area() < menor:
			menor = caixa.get_area()
			achado = x
	return achado


func _no_chao(onde: Vector2, altura := 0.0) -> Vector2:
	var o := sala.camera.project_ray_origin(onde)
	var d := sala.camera.project_ray_normal(onde)
	var c := o + d * ((altura - o.y) / d.y)
	return Vector2(c.x, c.z)


func _pegar_movel(onde: Vector2) -> void:
	var x := _movel(onde)
	if x.is_empty():
		return
	_movendo = {"item": x, "chao": _no_chao(onde, x.chao), "eram": x.nos.map(func(n: Node3D) -> Vector3: return n.position)}


func _arrastar_movel(onde: Vector2) -> void:
	var x: Dictionary = _movendo.item
	var era: Vector3 = _movendo.eram[0]
	var para: Vector2 = Vector2(era.x, era.z) + _no_chao(onde, x.chao) - _movendo.chao
	var novo := sala.dentro_de_cima(para) if x.chao > 0 else sala.dentro_da_sala(para)
	var passo := Vector3(novo.x - era.x, 0, novo.y - era.z)
	for i in x.nos.size():
		x.nos[i].position = _movendo.eram[i] + passo


func _largar_movel() -> void:
	var x: Dictionary = _movendo.item
	_movendo = {}
	if not decorando:
		return
	var p: Vector3 = x.nos[0].position
	var antes: Variant = decorando.atual().get("posicoes")
	var todas: Dictionary = antes.duplicate() if antes is Dictionary else {}
	todas[x.id] = [snappedf(p.x, 0.05), snappedf(p.z, 0.05)]
	decorando._mudar({"posicoes": todas})


# Armário

func _levar(onde: Vector2) -> void:
	# O boneco fica pendurado pelo meio do corpo, no ponteiro.
	var o := sala.camera.project_ray_origin(onde)
	var d := sala.camera.project_ray_normal(onde)
	var c := o + d * ((1.5 - o.y) / d.y)
	var area := sala.planta.limites().position if sala.planta else Vector2i.ZERO
	var la := _no_chao(onde, AndarDeCima.ALTO + 1.0)
	if sala.andar_de_cima and sala.andar_de_cima.no_mundo().has_point(la):
		# Sobre o terraço: é lá que ele fica, com a porta aberta ou fechada.
		_levando.carregar(sala.dentro_de_cima(la), 1)
		sala.abrir_armario = false
		return
	_levando.carregar(Vector2(clampf(c.x, Escritorio.ESQUERDA + area.x + 0.5, Varanda.FIM + sala.recuo - 0.5), clampf(c.z, -sala.fundo / 2 + 1.3, sala.fundo / 2 - area.y - 0.5)))
	sala.abrir_armario = sala.no_armario(_levando.onde) or _no_armario(onde)


func _soltar() -> void:
	var p := _levando
	_levando = null
	_dica.visible = false
	p.soltar(sala.mapa_de(p))
	if sala.abrir_armario:
		provar(e._agente(p.id))


func provar(a: Agente) -> void:
	if provador or not a:
		return
	if Visual.de(a.dados).fantasma():
		sala.abrir_armario = false
		if not await Dialogo.confirmar(tela, "O fantasma não veste roupas", "Por enquanto os cosméticos não servem no fantasma do Muse. A menina do Muse veste tudo. Quer trocar %s para a menina?" % a.nome, "Trocar para a menina"):
			return
		if not await e.salvar_agente(a, {"aparencia": Visual.de(a.dados).com("estilo", 4).com("fantasma", 0).v}) or provador:
			return
	soltar_camera()
	_fechar_socorros()
	provador = Provador.new(a.nome, Visual.de(a.dados), _vestir.bind(a), int(e.pref("pontos", 0)))
	provador.terminou.connect(_voltar)
	sala.visible = false
	_esquerda.visible = false
	painel.modulate.a = 0
	add_child(provador)
	tela.add_child(provador.tela)


func _voltar() -> void:
	provador = null
	sala.visible = true
	sala.abrir_armario = false
	_esquerda.visible = true
	painel.modulate.a = 1
	sala.camera.make_current()


## Salva a roupa; o agente comemora e, se for o caso, comenta.
func _vestir(v: Visual, comentar: bool, a: Agente) -> String:
	if v.v == Visual.de(a.dados).v:
		return ""
	if not await e.salvar_agente(a, {"aparencia": v.v}):
		var erro := e.aviso
		e.aviso = ""
		return erro
	_atualizar_sala()
	for p in sala.pessoas:
		if p.id == a.id:
			p.reagir()
			Efeitos.estrelas(sala, p.meio(), v.cor())
	if comentar:
		e.comentar_roupa(a, v.descricao())
	return ""
