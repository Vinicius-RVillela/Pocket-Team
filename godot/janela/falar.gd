class_name FalarComTodos
extends PanelContainer
## A barra de baixo: missão em equipe ou recado para cada um.

var e: Estado
var escrita: Escrita
var _missao := true
var _chips: Array[Button] = []
## A pessoa quer ver as missões anotadas.
signal quer_foco
signal quer_fila

var _fila: Button
var _plano: Button
var _perguntar: Button
## Com quem a pessoa está falando, pelo nome no começo do texto: {agente, resto, certo}.
var _chamado := {}
var _para: Button
## Aparece quando um pedido curto vai para um agente no modelo mais caro.
var _leve: Button
var _texto := ""
## Arquivos que vão com o próximo pedido.
var anexos := PackedStringArray()
## Anexos que já viraram material, para não entrarem duas vezes.
var _postos := {}
var foco: Button
var _anexar: Button
var _etiquetas := Ui.fluxo([])
## O que ela decidiu sobre o nome achado, por agente: mandar só para ele ou não.
var _escolheu := {}
var _baixa := false
var _titulo := Ui.rotulo("Falar com todos", 15, 800)
var _dica := Ui.rotulo("", 13, 400, Ui.SUAVE)


func _init(estado: Estado) -> void:
	e = estado
	_chips.append(Ui.chip("Missão em equipe", true, _escolher.bind(true)))
	_chips.append(Ui.chip("Recado para cada um", false, _escolher.bind(false)))
	_fila = Ui.botao("Fila", func() -> void: quer_fila.emit(), "Leve", "Missões anotadas para depois")
	_plano = Ui.botao("Ver o plano antes", func() -> void:
		if not await e.editar_sala({"plano_antes": _plano.button_pressed}):
			atualizar(), "Chip", "Aprovar a divisão do trabalho antes de a equipe começar")
	_plano.toggle_mode = true
	_plano.add_theme_font_size_override("font_size", 14)
	_perguntar = Ui.botao("Perguntar antes", func() -> void:
		if not await e.mudar_pref({"entrevista": _perguntar.button_pressed}):
			atualizar(), "Chip", "O coordenador faz até três perguntas rápidas antes de dividir o trabalho. Gasta uma mensagem a mais")
	_perguntar.toggle_mode = true
	_perguntar.add_theme_font_size_override("font_size", 14)
	_para = Ui.botao("", func() -> void:
		_escolheu = {_chamado.agente.id: _para.button_pressed}
		atualizar(), "Chip", "Ligado, só esta pessoa recebe. Desligado, vai para a equipe")
	_para.toggle_mode = true
	_para.add_theme_font_size_override("font_size", 14)
	_para.visible = false
	_leve = Ui.botao("", func() -> void:
		var a := _caro()
		if a:
			await e.salvar_agente(a, {"modelo": "sonnet"})
			atualizar(), "Chip", "O modelo atual gasta bem mais. Dá para voltar em Personalizar")
	_leve.add_theme_font_size_override("font_size", 14)
	_leve.visible = false
	_dica.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	escrita = Escrita.new("", e.pedir_equipe).com_voz(e)
	escrita.mexeu.connect(_mexeu)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var clipe := Ui.botao("Anexar", _escolher_arquivos, "Leve", "Anexar arquivos ao pedido. Também dá para arrastar para cá")
	_anexar = clipe
	_etiquetas.visible = false
	foco = Ui.botao("Foco", quer_foco.emit, "Leve", "Modo foco: esconde a sala e deixa só a conversa, gastando menos bateria")
	add_child(Ui.coluna([Ui.fluxo([_titulo, _para, _chips[0], _chips[1], _plano, _perguntar, _fila, clipe, foco, _leve, _dica]), _etiquetas, escrita]))


func _mexeu(texto: String) -> void:
	var antes: Variant = _chamado.get("agente")
	var era: Variant = _chamado.get("certo")
	_texto = texto
	var oferecia := _caro() != null
	_chamado = Chamar.quem(texto, e.agentes)
	if _chamado.is_empty() and texto.strip_edges().is_empty():
		_escolheu = {}
	if _chamado.get("agente") != antes or _chamado.get("certo") != era or (_caro() != null) != oferecia:
		atualizar()


## Palavras de quem pede um trabalho que pede o modelo forte.
const _PESADO := ["código", "codigo", "arquitet", "analis", "revis", "planej", "projet", "program", "bug", "erro", "segurança", "refator", "estrat", "pesquis"]


static func pedido_simples(texto: String) -> bool:
	var t := texto.strip_edges().to_lower()
	return t.length() >= 3 and t.length() <= 90 and not "\n" in t and not _PESADO.any(func(p: String) -> bool: return p in t)


## Quem receberia sozinho um pedido simples e está no modelo mais caro.
func _caro() -> Agente:
	if not so_para_um() or not pedido_simples(_chamado.resto):
		return null
	var a: Agente = _chamado.agente
	return a if a.modelo == "opus" else null


## Quanto uma missão tem de gastar, ou onde o limite chegaria, para valer um aviso.
static func pesa(gasta: Variant, usado: Variant) -> bool:
	var g := float(gasta) if gasta != null else 0.0
	return g >= 10.0 or (usado != null and float(usado) * 100 + g >= 85.0)


## O texto vai só para quem foi chamado pelo nome.
func so_para_um() -> bool:
	return not _chamado.is_empty() and _chamado.agente in e.agentes and _escolheu.get(_chamado.agente.id, _chamado.certo)


func anexar(arquivos: PackedStringArray) -> void:
	for c in arquivos:
		if c not in anexos:
			anexos.append(c)
	_listar_anexos()


func _listar_anexos() -> void:
	Ui.limpar(_etiquetas)
	for c in anexos:
		_etiquetas.add_child(Ui.botao(Estado.curto(c.get_file(), 30) + "  ×", func() -> void:
			anexos.remove_at(anexos.find(c))
			_postos.erase(c)
			_listar_anexos(), "Chip", "Tirar do pedido"))
	_etiquetas.visible = not anexos.is_empty()


func _escolher_arquivos() -> void:
	var f := FileDialog.new()
	f.use_native_dialog = true
	f.access = FileDialog.ACCESS_FILESYSTEM
	f.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	f.title = "Anexar ao pedido"
	f.current_dir = OS.get_environment("HOME")
	f.files_selected.connect(anexar)
	f.files_selected.connect(func(_l: PackedStringArray) -> void: f.queue_free())
	f.canceled.connect(f.queue_free)
	add_child(f)
	f.popup_centered(Vector2i(800, 560))


## Os anexos viram materiais da sala, que todos os agentes leem, e o pedido diz quais são.
func _mandar(texto: String, para: int, enviar: Callable) -> bool:
	var vao := anexos.duplicate()
	if not vao.is_empty():
		var nomes: Array[String] = []
		for c in vao:
			# Já entrou na tentativa anterior: só falta terminar de ler.
			if c in _postos and e.material_vivo(c):
				nomes.append(c.get_file())
				continue
			# Se um falhar, o texto e os anexos continuam ali.
			if not await e.novo_material({"caminho": c}):
				return false
			_postos[c] = true
			nomes.append(c.get_file())
		var ruim := await e.esperar_materiais(vao)
		if not ruim.is_empty():
			e.aviso = ruim
			e.avisar()
			return false
		texto += "\n\nAnexei aos materiais da sala: " + ", ".join(nomes)
	if not await _pode_gastar(texto, para):
		return false
	if not await _entregar(texto, para, enviar):
		return false
	for c in vao:
		var i := anexos.find(c)
		if i >= 0:
			anexos.remove_at(i)
		_postos.erase(c)
	_listar_anexos()
	return true


## Antes de uma missão pesada, pergunta. Não vale para recado a uma pessoa só.
func _pode_gastar(texto: String, para: int) -> bool:
	var tem_chefe := e.agentes.any(func(a: Agente) -> bool: return a.coordena)
	if para >= 0 or not _missao or not tem_chefe or e.em_missao() or e.em_reuniao() or texto.strip_edges().rstrip("!.").to_lower() == "voltei":
		return true
	var gasta: Variant = e.previsao.get("por_cento")
	var usado: Variant = e.limite()
	if not pesa(gasta, usado):
		return true
	var partes: Array[String] = []
	if usado != null:
		partes.append("O limite de 5 horas já está em %d%%." % roundi(float(usado) * 100))
	if gasta != null:
		partes.append("Uma missão costuma gastar uns %d%%." % maxi(1, roundi(float(gasta))))
	partes.append("Ela pode parar no meio se o limite acabar.")
	return await Dialogo.confirmar(get_tree().get_first_node_in_group("principal").tela, "Essa missão pode gastar muito", " ".join(partes), "Enviar mesmo assim")


func _entregar(texto: String, para: int, enviar: Callable) -> bool:
	# "Voltei" para a equipe toda retoma o que o "Salvar e sair" guardou.
	if para < 0 and texto.strip_edges().rstrip("!.").to_lower() == "voltei":
		return await e.voltei()
	if para < 0:
		return await enviar.call(texto)
	var a := e._agente(para)
	var c := Chamar.quem(texto, e.agentes)
	if not a or c.get("agente") != a or not await e.falar(a, c.resto):
		return false
	# A resposta aparece na conversa dele.
	await e.abrir(a)
	return true


func _escolher(missao: bool) -> void:
	_missao = missao
	atualizar()


func apertar(sim: bool) -> void:
	if sim == _baixa:
		return
	_dica.visible = not sim
	_anexar.visible = not sim
	_baixa = sim
	atualizar()


func atualizar() -> void:
	visible = not e.agentes.is_empty()
	var tem_chefe := e.agentes.any(func(a: Agente) -> bool: return a.coordena)
	var missao := _missao and tem_chefe
	var ocupada: bool = missao and (e.em_missao() or e.em_reuniao())
	_chips[0].disabled = not tem_chefe
	_chips[0].set_pressed_no_signal(missao)
	_chips[1].set_pressed_no_signal(not missao)
	_fila.visible = tem_chefe
	# Sem altura, a chave fica só em Personalizar.
	_plano.visible = missao and not _baixa
	_perguntar.visible = missao and not ocupada and not _baixa
	_perguntar.set_pressed_no_signal(e.pref("entrevista", false))
	_titulo.visible = not missao and not _baixa
	_plano.set_pressed_no_signal(e.projeto.get("plano_antes") == true)
	_fila.text = "Fila: %d" % e.na_fila() if e.na_fila() else "Fila"
	_dica.text = ("Vai para a fila." if ocupada else "O coordenador divide.") if missao else "Gasta %d pedidos." % e.agentes.size()
	var gasta: Variant = e.previsao.get("por_cento")
	if missao and not ocupada and gasta != null:
		_dica.text += " Costuma gastar %s do limite." % ("menos de 1%" if gasta < 1 else "uns %d%%" % roundi(gasta))
	var demora: Variant = e.previsao.get("missao_s")
	if missao and not ocupada and demora != null:
		_dica.text += " Leva %s." % Estado.quanto_leva(demora)
	var um := so_para_um()
	var caro := _caro()
	_leve.visible = caro != null and not _baixa
	if caro:
		_leve.text = "Pedido simples: passar %s para o Sonnet" % Estado.curto(caro.nome, 18)
	_para.visible = not _chamado.is_empty() and _chamado.agente in e.agentes
	if _para.visible:
		_para.text = ("Vai só para " if um else "Mandar só para ") + Estado.curto(_chamado.agente.nome, 24)
		_para.set_pressed_no_signal(um)
	if um:
		_dica.text = "Gasta 1 pedido."
		escrita.mudar("", _mandar.bind(int(_chamado.agente.id), Callable()), true, "Enviar")
		return
	escrita.mudar(("Em reunião. Anote a próxima missão" if e.em_reuniao() else "Em missão. Anote a próxima") if ocupada else ("O que a equipe deve fazer?" if missao else "Escreva para todos"),
		_mandar.bind(-1, e.anotar_na_fila if ocupada else (e.pedir_equipe if missao else e.recado_para_todos)), true, "Anotar" if ocupada else "Enviar")
