class_name Obra
extends VBoxContainer
## Mexer nas paredes e no piso vendo a sala: puxar, desenhar cômodos, tirar e pintar.

enum Ferramenta { PUXAR, DESENHAR, TIRAR, PAREDE, PISO }

const _NOMES := ["Puxar parede", "Desenhar cômodo", "Tirar piso", "Pintar parede", "Pintar piso"]
const _COMO := [
	"Arraste uma seta: para fora a sala cresce, para dentro ela volta. A parede do fundo e a da varanda andam inteiras.",
	"Arraste para fazer um cômodo quadrado. Para outro formato, clique ponto por ponto e feche no primeiro.",
	"Clique num cômodo somado para tirar ele todo, ou arraste para tirar só um pedaço.",
	"Escolha a cor e clique numa parede.",
	"Escolha a cor e clique num quadrado, ou arraste por vários."]

var decorar: Decorar
var ferramenta := Ferramenta.PUXAR
var cor_parede := 7
var cor_piso := 3
## Os pontos já clicados de um cômodo de formato livre.
var pontos := PackedVector2Array()
var ocupada := false
var _sala: Callable
var _marcas: MarcasDaObra
var _da_sala: Escritorio
var _chips: Array[Button] = []
var _como := Ui.paragrafo("", 14, Ui.SUAVE)
var _cores := Ui.coluna([], 8)
var _voltar: Button
var _refazer: Button
var _antes: Array[Dictionary] = []
var _depois: Array[Dictionary] = []
var _muro := -1
var _inicio := Vector2.INF
var _apertou := Vector2.ZERO
var _arrasta := false
var _duplo := false
var _quanto := 0


## `sala` devolve a sala que está na tela agora.
func _init(d: Decorar, sala: Callable) -> void:
	decorar = d
	_sala = sala
	add_theme_constant_override("separation", 12)
	var f := Ui.fluxo([], 8)
	for i in _NOMES.size():
		_chips.append(Ui.chip(_NOMES[i], i == 0, escolher.bind(i)))
		f.add_child(_chips[i])
	add_child(f)
	add_child(_como)
	add_child(_cores)
	_voltar = Ui.botao("Voltar um passo", voltar, "Leve", "Desfazer a última mudança (Ctrl+Z)")
	_refazer = Ui.botao("Refazer", refazer, "Leve", "Fazer de novo (Ctrl+Shift+Z)")
	add_child(Ui.fluxo([_voltar, _refazer, Ui.botao("Formato original", _original, "Leve", "Tirar tudo o que foi somado e as cores de cada parede")], 8))
	add_child(Ui.paragrafo("Para andar pela sala, arraste com o botão direito. A rodinha aproxima.", 13, Ui.SUAVE))
	escolher(0)


func escolher(qual: int) -> void:
	ferramenta = qual as Ferramenta
	for i in _chips.size():
		_chips[i].set_pressed_no_signal(i == qual)
	_como.text = _COMO[qual]
	Ui.limpar(_cores)
	if ferramenta == Ferramenta.PAREDE:
		_cores.add_child(Ui.amostras("Cor", Escritorio.PAREDES, cor_parede, func(i: int) -> void: cor_parede = i, 28))
		_cores.add_child(Ui.fluxo([Ui.botao("Pintar todas as paredes", pintar_tudo.bind("parede"), "Verde")]))
	elif ferramenta == Ferramenta.PISO:
		_cores.add_child(Ui.amostras("Cor", Escritorio.PISOS, cor_piso, func(i: int) -> void: cor_piso = i, 28))
		_cores.add_child(Ui.fluxo([Ui.botao("Pintar todo o piso", pintar_tudo.bind("piso"), "Verde")]))
	_largar()
	decorar.falhar("")
	_acertar()


func _acertar() -> void:
	_voltar.disabled = _antes.is_empty() or ocupada
	_refazer.disabled = _depois.is_empty() or ocupada
	if is_instance_valid(_marcas):
		_marcas.mostrar_setas(ferramenta == Ferramenta.PUXAR)
		_marcas.limpar()


func _largar() -> void:
	pontos.clear()
	_inicio = Vector2.INF
	_arrasta = false
	_muro = -1
	_quanto = 0


func _process(_dt: float) -> void:
	var s: Escritorio = _sala.call()
	var a_vista := is_visible_in_tree() and s != null
	if is_instance_valid(_marcas) and (not a_vista or s != _da_sala):
		_marcas.queue_free()
		_marcas = null
	if a_vista and not is_instance_valid(_marcas):
		_da_sala = s
		_marcas = MarcasDaObra.new(planta())
		s.add_child(_marcas)
		_largar()
		_acertar()


func _exit_tree() -> void:
	if is_instance_valid(_marcas):
		_marcas.queue_free()


## A planta como está agora. Sala sem obra também tem uma, vazia.
func planta() -> Planta:
	var s: Escritorio = _sala.call()
	return s.planta.copia() if s.planta else Planta.new(null, s.fundo)


# Guardar e voltar

func _por(p: Planta, mais := {}) -> void:
	p.limpar()
	var d := decorar.atual()
	d.merge(mais, true)
	if p.vazia():
		d.erase("planta")
	else:
		d["planta"] = p.guardar()
	if hash(d) == hash(decorar.atual()):
		return
	_antes.append(decorar.atual())
	if _antes.size() > 60:
		_antes.pop_front()
	_depois.clear()
	await _guardar(d)


func _guardar(d: Dictionary) -> void:
	ocupada = true
	_largar()
	_acertar()
	decorar.falhar("")
	await decorar._guardar(d)
	ocupada = false
	if not is_inside_tree():
		return
	_acertar()
	var s: Escritorio = _sala.call()
	if s and s.tapado:
		decorar.falhar("Os móveis tapam a entrada do espaço novo, e ninguém vai conseguir ir lá. Aumente a abertura ou mude os móveis de lugar.")


## Só o que é da obra volta: os móveis postos no meio do caminho ficam.
func _so_a_obra(d: Dictionary) -> Dictionary:
	var r := decorar.atual()
	for c in ["planta", "parede", "piso"]:
		if d.has(c):
			r[c] = d[c]
		else:
			r.erase(c)
	return r


func voltar() -> void:
	if _antes.is_empty() or ocupada:
		return
	_depois.append(decorar.atual())
	await _guardar(_so_a_obra(_antes.pop_back()))


func refazer() -> void:
	if _depois.is_empty() or ocupada:
		return
	_antes.append(decorar.atual())
	await _guardar(_so_a_obra(_depois.pop_back()))


func _original() -> void:
	if not ocupada:
		await _por(Planta.new(null, planta()._base))


func pintar_tudo(campo: String) -> void:
	if ocupada:
		return
	var p := planta()
	if campo == "parede":
		p.paredes.clear()
	else:
		p.pisos.clear()
	await _por(p, {campo: cor_parede if campo == "parede" else cor_piso})


# Mouse

## O ponto da planta debaixo do ponteiro, no chão.
func _ponto(onde: Vector2) -> Vector2:
	var c := _da_sala.camera
	var o := c.project_ray_origin(onde)
	var d := c.project_ray_normal(onde)
	var q := o - d * (o.y / d.y)
	return _marcas.planta.na_planta(Vector2(q.x, q.z))


func _seta_em(onde: Vector2) -> int:
	var qual := -1
	var menor := 30.0
	for i in _marcas.setas.size():
		var d := _da_sala.camera.unproject_position(_marcas.setas[i].position).distance_to(onde)
		if d < menor:
			menor = d
			qual = i
	return qual


## A parede debaixo do ponteiro; entre duas, a que está na frente.
func _parede_em(onde: Vector2) -> int:
	var qual := -1
	var frente := -INF
	var p := _marcas.planta
	var c := _da_sala.camera
	for i in p.muros().size():
		var m := p.muros()[i]
		var alto := Vector3(0, Casca.altura(p, m) + 0.1, 0)
		for forma: Array in _marcas.parede(m, Color.WHITE):
			var l := PackedVector2Array()
			for v: Vector3 in [forma[0][0], forma[0][1], forma[0][1] + alto, forma[0][0] + alto]:
				l.append(c.unproject_position(v))
			var perto := Geometry2D.is_point_in_polygon(onde, l)
			for k in 4:
				perto = perto or Geometry2D.get_closest_point_to_segment(onde, l[k], l[(k + 1) % 4]).distance_to(onde) < 7
			var z := p.no_mundo(m.meio()).y
			if perto and z > frente:
				frente = z
				qual = i
	return qual


static func _quadrados(a: Vector2, b: Vector2) -> Rect2i:
	var de := a.min(b).floor()
	return Rect2i(Vector2i(de), Vector2i((a.max(b).ceil() - de).max(Vector2.ONE)))


static func _forma(r: Rect2i) -> PackedVector2Array:
	var a := Vector2(r.position)
	var b := Vector2(r.end)
	return PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])


## Verdadeiro se este movimento é da obra, e não da câmera.
func mouse(ev: InputEvent) -> bool:
	if ocupada or not is_instance_valid(_marcas):
		return ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			_apertou = ev.position
			# O clique duplo só vem marcado ao apertar.
			_duplo = ev.double_click
			_arrasta = false
			_inicio = _ponto(ev.position)
			if ferramenta == Ferramenta.PUXAR:
				_muro = _seta_em(ev.position)
				# Longe das setas, o arrasto é da câmera.
				if _muro < 0:
					_inicio = Vector2.INF
					return false
			return true
		if not _inicio.is_finite():
			return ferramenta != Ferramenta.PUXAR
		_soltar(ev)
		return true
	if ev is InputEventMouseMotion:
		if ev.button_mask & MOUSE_BUTTON_MASK_LEFT and not _inicio.is_finite():
			return ferramenta != Ferramenta.PUXAR
		if ev.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
			return false
		if ev.button_mask & MOUSE_BUTTON_MASK_LEFT and ev.position.distance_to(_apertou) > 6:
			_arrasta = true
		_mostrar(ev.position)
		return true
	return false


## O que aconteceria se soltasse agora: [a planta nova, por que não dá].
func _tentar(onde: Vector2) -> Array:
	var p := _marcas.planta.copia()
	var agora := _ponto(onde)
	match ferramenta:
		Ferramenta.PUXAR:
			var m := p.muros()[_muro]
			var para := Vector2(m.para)
			_quanto = roundi((agora - _inicio).dot(para) / para.length_squared())
			return [p, p.puxar(m, _quanto)]
		Ferramenta.DESENHAR:
			if _arrasta:
				return [p, p.somar(_forma(_quadrados(_inicio, agora)))]
			return [p, p.somar(Planta.fechar_forma(pontos))]
		Ferramenta.TIRAR:
			if _arrasta:
				return [p, p.tirar(_forma(_quadrados(_inicio, agora)))]
			return [p, p.tirar_parte(Vector2i(agora.floor()))]
	return [p, ""]


func _soltar(ev: InputEventMouseButton) -> void:
	var agora := _ponto(ev.position)
	match ferramenta:
		Ferramenta.PAREDE:
			var i := _parede_em(ev.position)
			_inicio = Vector2.INF
			if i >= 0:
				var p := _marcas.planta.copia()
				p.pintar_muro(p.muros()[i], cor_parede)
				_por(p)
			return
		Ferramenta.PISO:
			var p := _marcas.planta.copia()
			p.pintar_piso(_quadrados(_inicio if _arrasta else agora, agora), cor_piso)
			_inicio = Vector2.INF
			_por(p)
			return
		Ferramenta.DESENHAR:
			if not _arrasta:
				_inicio = Vector2.INF
				_novo_ponto(agora, _duplo)
				return
			pontos.clear()
	var r := _tentar(ev.position)
	var mexeu := ferramenta != Ferramenta.PUXAR or _quanto != 0
	_largar()
	_marcas.acender(-1)
	_marcas.limpar()
	if not mexeu:
		return
	if r[1]:
		decorar.falhar(r[1])
	else:
		_por(r[0])


func _novo_ponto(agora: Vector2, acabou: bool) -> void:
	var q := agora.round() if pontos.is_empty() else Planta.endireitar(pontos[-1], agora)
	if pontos.size() > 2 and (q.is_equal_approx(pontos[0]) or agora.distance_to(pontos[0]) < 0.6 or acabou):
		fechar_comodo()
		return
	if pontos.is_empty() or not q.is_equal_approx(pontos[-1]):
		pontos.append(q)
		decorar.falhar("")


func fechar_comodo() -> void:
	var r := _tentar(_apertou)
	pontos.clear()
	_marcas.limpar()
	if r[1]:
		decorar.falhar(r[1])
	else:
		_por(r[0])


## A prévia: verde se dá, vermelha se não dá.
func _mostrar(onde: Vector2) -> void:
	var p := _marcas.planta
	var agora := _ponto(onde)
	var apertado := _inicio.is_finite()
	var texto_em := _marcas.no_chao(agora, 0.9)
	_marcas.limpar()
	match ferramenta:
		Ferramenta.PUXAR:
			if not apertado:
				_marcas.acender(_seta_em(onde))
				return
			_marcas.acender(_muro)
			var r := _tentar(onde)
			var cor: Color = MarcasDaObra.VERMELHO if r[1] else MarcasDaObra.VERDE
			_marcas.desenhar([], _marcas.contorno(p if r[1] else r[0], cor))
			_marcas.escrever("%+d m" % _quanto if _quanto else "", texto_em, cor)
		Ferramenta.DESENHAR, Ferramenta.TIRAR:
			if apertado and _arrasta:
				var q := _quadrados(_inicio, agora)
				var cor: Color = MarcasDaObra.VERMELHO if _tentar(onde)[1] else MarcasDaObra.VERDE
				_marcas.desenhar([[Array(_forma(q)).map(func(x: Vector2) -> Vector3: return _marcas.no_chao(x, 0.05)), Color(cor, 0.4)]], _volta(_forma(q), cor))
				_marcas.escrever("%d x %d m" % [q.size.x, q.size.y], texto_em, cor)
			elif ferramenta == Ferramenta.DESENHAR and not pontos.is_empty():
				var l := pontos.duplicate()
				l.append(pontos[0] if pontos.size() > 2 and agora.distance_to(pontos[0]) < 0.6 else Planta.endireitar(pontos[-1], agora))
				var linhas := []
				for i in l.size() - 1:
					linhas.append([_marcas.no_chao(l[i], 0.06), _marcas.no_chao(l[i + 1], 0.06), MarcasDaObra.VERDE])
				var marcos := l.duplicate()
				_marcas.desenhar(Array(marcos).map(func(x: Vector2) -> Array:
					return [Array(_forma(Rect2i(0, 0, 1, 1))).map(func(c: Vector2) -> Vector3: return _marcas.no_chao(x + (c - Vector2(0.5, 0.5)) * 0.34, 0.07)), Color.WHITE]), linhas)
			elif ferramenta == Ferramenta.DESENHAR:
				var c := agora.round()
				_marcas.desenhar([[Array(_forma(Rect2i(0, 0, 1, 1))).map(func(x: Vector2) -> Vector3: return _marcas.no_chao(c + (x - Vector2(0.5, 0.5)) * 0.34, 0.07)), Color.WHITE]], [])
			else:
				var r := _tentar(onde)
				if r[1] == "":
					_marcas.desenhar([], _marcas.contorno(r[0], MarcasDaObra.VERMELHO))
		Ferramenta.PAREDE:
			var i := _parede_em(onde)
			if i >= 0:
				_marcas.desenhar(_marcas.parede(p.muros()[i], Escritorio.PAREDES[cor_parede]), [])
		Ferramenta.PISO:
			var q := _quadrados(_inicio if apertado and _arrasta else agora, agora)
			var dentro := []
			for u in range(q.position.x, q.end.x):
				for v in range(q.position.y, q.end.y):
					if p.de(Vector2i(u, v)):
						dentro.append([Array(_forma(Rect2i(u, v, 1, 1))).map(func(x: Vector2) -> Vector3: return _marcas.no_chao(x, 0.05)), Color(Escritorio.PISOS[cor_piso], 0.8)])
			_marcas.desenhar(dentro, [])


func _volta(l: PackedVector2Array, cor: Color) -> Array:
	var r := []
	for i in l.size():
		r.append([_marcas.no_chao(l[i], 0.06), _marcas.no_chao(l[(i + 1) % l.size()], 0.06), cor])
	return r


func _unhandled_key_input(ev: InputEvent) -> void:
	if not is_visible_in_tree() or not ev is InputEventKey or not ev.pressed or not decorar._por_cima():
		return
	if ev.keycode == KEY_Z and ev.ctrl_pressed:
		if ev.shift_pressed:
			refazer()
		else:
			voltar()
	elif ev.keycode == KEY_ESCAPE and not pontos.is_empty():
		_largar()
		_marcas.limpar()
	elif ev.keycode in [KEY_ENTER, KEY_KP_ENTER] and pontos.size() > 2:
		fechar_comodo()
	else:
		return
	get_viewport().set_input_as_handled()
