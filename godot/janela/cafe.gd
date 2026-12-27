class_name Cafe
extends Control
## Pausa para o café: depois de muito trabalho seguido, um agente às vezes pergunta se pode
## parar um pouco. Ignorado, ele continua trabalhando. Nada para sem a pessoa dizer que sim.

## Quantos passos (ferramentas usadas) seguidos cansam.
const CANSA := 25
## O mesmo agente não pergunta de novo antes disto, em segundos.
const INTERVALO := 1800
## O que a pessoa escolheu nas configurações: [passos, intervalo].
const RITMOS := {"muito": [12, 900], "normal": [CANSA, INTERVALO], "pouco": [50, 3600]}
## Sem resposta, o balão some.
const ESPERA := 180

var e: Estado
var sala: Callable
var _balao: Button
var _quem := -1
var _desde := 0.0
var _perguntou := {}
## Quem foi descansar: id → o que fazia.
var descansando := {}
var _voltas := {}
var _fundo: ColorRect


## `a_sala` devolve o escritório de agora, que é remontado de vez em quando.
func _init(estado: Estado, a_sala: Callable) -> void:
	e = estado
	sala = a_sala
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_balao = _fazer_balao()
	_balao.pressed.connect(func() -> void: perguntar(_quem))


func _fazer_balao() -> Button:
	var b := Ui.botao("Café?", func() -> void: pass, "Tomate", "Clique para ver o que ele quer")
	b.visible = false
	add_child(b)
	return b


func _agora() -> float:
	return Time.get_ticks_msec() / 1000.0


func _process(_d: float) -> void:
	var s: Escritorio = sala.call()
	var ver: bool = e.pronto and s != null and s.visible and not get_viewport().disable_3d and not _fundo
	if _quem >= 0:
		var a := e._agente(_quem)
		if not a or not a.rodando() or _agora() - _desde > ESPERA:
			_sumir()
	var escolha := str(e.pref("cafe", "normal"))
	var ritmo: Array = RITMOS.get(escolha, RITMOS.normal)
	if escolha == "nunca" and _quem >= 0:
		_quem = -1
	if _quem < 0 and escolha != "nunca":
		for a in e.agentes:
			if a.rodando() and not descansando.has(a.id) and int(e.cansaco.get(a.id, 0)) >= int(ritmo[0]) and _agora() - float(_perguntou.get(a.id, -ritmo[1])) >= int(ritmo[1]):
				_quem = a.id
				_desde = _agora()
				_perguntou[a.id] = _desde
				break
	_por(_balao, _quem, ver, s)
	for id: int in _voltas:
		_por(_voltas[id], id, ver, s)


func _por(b: Button, id: int, ver: bool, s: Escritorio) -> void:
	var p: Personagem = s.pessoa(id) if ver and id >= 0 else null
	b.visible = p != null
	if p:
		var onde := s.camera.unproject_position(p.topo())
		b.position = (onde - Vector2(b.size.x / 2, b.size.y + 92)).clamp(Vector2.ZERO, size - b.size)


func _sumir() -> void:
	e.cansaco.erase(_quem)
	_quem = -1
	_balao.visible = false


# A conversa de perto

## O boneco vem para a frente, com o resto desfocado.
func _de_perto(a: Agente, fala: String, botoes: Array) -> void:
	_fechar()
	_fundo = ColorRect.new()
	var sombra := Shader.new()
	sombra.code = "shader_type canvas_item;
uniform sampler2D tela : hint_screen_texture, filter_linear_mipmap;
void fragment() {
	COLOR = vec4(textureLod(tela, SCREEN_UV, 3.2).rgb * 0.55 + vec3(0.05, 0.03, 0.1), 1.0);
}"
	var m := ShaderMaterial.new()
	m.shader = sombra
	_fundo.material = m
	_fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	var boneco := Retrato.new(Visual.de(a.dados))
	var alto := clampf(size.y - 330, 190, 460)
	boneco.custom_minimum_size = Vector2(alto * 0.9, alto)
	boneco.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var opcoes := Ui.fluxo([])
	opcoes.alignment = FlowContainer.ALIGNMENT_CENTER
	for o: Array in botoes:
		opcoes.add_child(Ui.botao(o[0], o[1], o[2]))
	var texto := Ui.paragrafo(fala, 17, Ui.TINTA, 650)
	texto.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var cartao := Ui.cartao(Ui.coluna([Ui.rotulo(a.nome, 22, 850), texto, opcoes], 10), Ui.PAPEL, Vector2(22, 16))
	cartao.custom_minimum_size.x = minf(620, size.x - 40)
	cartao.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var coluna := Ui.coluna([boneco, cartao], 6)
	coluna.alignment = BoxContainer.ALIGNMENT_CENTER
	coluna.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fundo.add_child(coluna)
	add_child(_fundo)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var entra := create_tween().set_parallel()
	_fundo.modulate.a = 0.0
	entra.tween_property(_fundo, "modulate:a", 1.0, 0.25)


func _fechar() -> void:
	if is_instance_valid(_fundo):
		_fundo.queue_free()
	_fundo = null
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func aberta() -> bool:
	return is_instance_valid(_fundo)


func _unhandled_key_input(ev: InputEvent) -> void:
	if aberta() and ev.is_action_pressed("ui_cancel"):
		_fechar()
		get_viewport().set_input_as_handled()


func perguntar(id: int) -> void:
	var a := e._agente(id)
	if a:
		_de_perto(a, "Trabalhei bastante sem parar. Posso dar uma pausa?", [["Sim, pode", _como.bind(id), "Verde"], ["Não, continue", func() -> void:
			_fechar()
			_sumir(), "Leve"]])


## O que dizer do limite, sem fingir que a pausa dá mais.
func _do_limite() -> String:
	var uso: Variant = e.limite()
	if uso == null:
		return ""
	var renova: Variant = Estado._dic(Estado._dic(e.limites.get("unifiedWindows")).get("five_hour")).get("resetsAt")
	return "\nDo limite de 5 horas já foram %d%%%s. A pausa não aumenta o limite: o que ajuda é eu voltar numa conversa nova e leve, que gasta menos por pedido." % [roundi(float(uso) * 100), (", e ele renova " + Ui.hora(float(renova))) if renova else ""]


func _na_missao(a: Agente) -> bool:
	return a.execucoes.values().any(func(x: Dictionary) -> bool: return x.get("missao_id") != null)


func _como(id: int) -> void:
	var a := e._agente(id)
	if not a:
		return _fechar()
	var continuar := ["Deixa, continue", func() -> void:
		_fechar()
		_sumir(), "Leve"]
	if _na_missao(a):
		_de_perto(a, "Estou numa missão: se eu parar, a equipe toda para junto, e você pode retomar depois." + _do_limite(), [["Pausar a missão", _descansar.bind(id), "Verde"], continuar])
		return
	var botoes := [["Descansar e voltar depois", _descansar.bind(id), "Verde"]]
	for o in e.agentes:
		if o.id != id and botoes.size() < 5:
			botoes.append(["Passar para " + Estado.curto(o.nome, 18), _passar.bind(id, o.id), ""])
	botoes.append(continuar)
	_de_perto(a, "Obrigado! Prefere que eu descanse ou que um colega continue? Se eu descansar, chame-me antes de fechar o programa." + _do_limite(), botoes)


## Para o trabalho e devolve o que ele fazia: o pedido, a conversa e a última resposta.
func _parar_e_anotar(a: Agente) -> Dictionary:
	var r := {"pedido": "", "sessao": 0, "missao": 0, "resposta": "", "mensagem": 0}
	for x: Dictionary in a.execucoes.values():
		if x.estado == "rodando" or r.pedido.is_empty():
			r.pedido = str(x.get("pedido", ""))
			r.sessao = int(x.get("sessao_id", 0))
			r.missao = int(x.get("missao_id") if x.get("missao_id") != null else 0)
	await e.parar(a)
	if r.sessao:
		var l := await e.programa.pedir("GET", "/v1/sessoes/%d/mensagens" % r.sessao)
		if l.certo():
			for m: Dictionary in l.dados:
				if m.autor == "agente":
					r.resposta = str(m.texto)
					r.mensagem = int(m.id)
	return r


func _descansar(id: int) -> void:
	var a := e._agente(id)
	_fechar()
	_sumir()
	if not a or descansando.has(id):
		return
	if a.execucoes.is_empty():
		e.aviso = "%s já terminou o que estava fazendo." % a.nome
		e.avisar()
		return
	descansando[id] = await _parar_e_anotar(a)
	var b := _fazer_balao()
	b.text = "Voltar?"
	b.pressed.connect(func() -> void:
		var quem := e._agente(id)
		if quem:
			_de_perto(quem, "Estou descansando. Posso voltar ao que estava fazendo?" + _do_limite(), [["Sim, volte", _voltar.bind(id), "Verde"], ["Ainda não", _fechar, "Leve"]]))
	_voltas[id] = b


func _esquecer(id: int) -> void:
	descansando.erase(id)
	if _voltas.has(id):
		_voltas[id].queue_free()
		_voltas.erase(id)


func _voltar(id: int) -> void:
	_fechar()
	var a := e._agente(id)
	var o: Dictionary = descansando.get(id, {})
	if not a or o.is_empty():
		return _esquecer(id)
	if o.missao:
		if await e._fazer("POST", "/v1/missoes/%d/retomar" % o.missao):
			_esquecer(id)
		return
	# Conversa nova: não carrega a antiga inteira, e cada pedido gasta menos.
	var s := await e.programa.pedir("POST", "/v1/projetos/%d/sessoes" % e.projeto.id, {"titulo": "Depois do café", "agente_id": id})
	if not s.certo():
		e._feito(s.erro)
		return
	var texto := "Voltei do café. Continue de onde parou.\n\nO pedido era:\n" + str(o.pedido)
	if o.resposta:
		texto += "\n\nA última resposta que você tinha dado, só para lembrar:\n" + str(o.resposta).left(4000)
	if await e._fazer("POST", "/v1/sessoes/%d/mensagens" % s.dados.id, {"texto": texto.left(30000)}):
		_esquecer(id)
		await e._recarregar_sessoes()


func passar_trabalho(id: int, para: int) -> void:
	await _passar(id, para)


func _passar(id: int, para: int) -> void:
	var a := e._agente(id)
	var colega := e._agente(para)
	_fechar()
	_sumir()
	if not a or not colega:
		return
	var o := await _parar_e_anotar(a)
	var recado := "%s foi descansar no meio do trabalho. Continue no lugar. O pedido era:\n%s" % [a.nome, str(o.pedido).left(15000)]
	if o.mensagem:
		await e._fazer("POST", "/v1/mensagens/%d/passar" % o.mensagem, {"agente_id": para, "recado": recado, "resumo": false})
	else:
		await e.falar(colega, recado)
