class_name DesenhoMapa
extends Control
## O desenho do mapa da memória: bolinhas ligadas por linhas. Arrastar move, a roda do mouse aproxima.

signal escolheu(id: String)

const CORES := {"sala": Color("5b3fc4"), "geral": Color("c78a00"), "assunto": Color("1e8553"), "memoria": Color("e0633a"), "nota": Color("2f7fc2"), "entrega": Color("8d7a97")}
const RAIOS := {"sala": 26.0, "geral": 20.0, "assunto": 16.0, "memoria": 9.0, "nota": 10.0, "entrega": 8.0}
const _PASSOS := 260
const _PERTO := 150.0
const _LETRAS := 24
const _AO_LADO: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]

class Bola:
	var id: String
	var tipo: String
	var titulo: String
	var onde: Vector2
	var raio: float
	var vizinhas: Array[int] = []

var bolas: Array[Bola] = []
var ligacoes: Array[Vector2i] = []
var escolhida := ""
## Tipos escondidos pela legenda.
var escondidos := {}
var _acesas := {}
var _por_id := {}
var _centro := Vector2.ZERO
var _perto := 1.0
var _faltam := 0
var _enquadrar := true
var _sobre := -1
var _pega := -1
var _apertou := false
var _andou := 0.0


func _init() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_NONE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	resized.connect(func() -> void:
		if _enquadrar:
			ver_tudo())
	mouse_exited.connect(func() -> void: _passar(-1))


## Quem já estava no mapa fica onde a pessoa deixou.
func mostrar(nos: Array, pares: Array) -> void:
	var antes := {}
	for b in bolas:
		antes[b.id] = b.onde
	bolas.clear()
	ligacoes.clear()
	_por_id.clear()
	_sobre = -1
	_pega = -1
	for n: Dictionary in nos:
		var b := Bola.new()
		b.id = n.id
		b.tipo = n.tipo
		b.titulo = str(n.titulo).replace("\n", " ")
		b.raio = RAIOS.get(b.tipo, 9.0)
		_por_id[b.id] = bolas.size()
		bolas.append(b)
	for p: Array in pares:
		if _por_id.has(p[0]) and _por_id.has(p[1]):
			var l := Vector2i(_por_id[p[0]], _por_id[p[1]])
			ligacoes.append(l)
			bolas[l.x].vizinhas.append(l.y)
			bolas[l.y].vizinhas.append(l.x)
	_espalhar(antes)
	_faltam = _PASSOS if antes.is_empty() else 90
	# Um pouco já assentado antes de aparecer, sem travar a tela.
	var fim := Time.get_ticks_msec() + 12
	while _faltam > 0 and Time.get_ticks_msec() < fim:
		_assentar()
	set_process(_faltam > 0)
	if _enquadrar:
		ver_tudo()
	queue_redraw()


## Em volta de quem está ligado, a partir da sala, cada ramo no seu lado.
func _espalhar(antes: Dictionary) -> void:
	if bolas.is_empty():
		return
	var visto := {0: true}
	var fila: Array = [[0, 0.0, TAU, 0]]
	bolas[0].onde = antes.get(bolas[0].id, Vector2.ZERO)
	var i := 0
	while i < fila.size():
		var f: Array = fila[i]
		i += 1
		var filhas := bolas[f[0]].vizinhas.filter(func(v: int) -> bool: return not visto.has(v))
		var peso := 0.0
		for v: int in filhas:
			visto[v] = true
			peso += 1.0 + bolas[v].vizinhas.size()
		var giro: float = f[1]
		for v: int in filhas:
			var parte: float = f[2] * (1.0 + bolas[v].vizinhas.size()) / peso
			var rumo := Vector2.from_angle(giro + parte / 2)
			bolas[v].onde = antes.get(bolas[v].id, bolas[f[0]].onde + rumo * (150.0 if f[3] == 0 else 90.0))
			fila.append([v, giro, parte, f[3] + 1])
			giro += parte
	# O que não se liga à sala ainda assim aparece.
	for v in bolas.size():
		if not visto.has(v):
			bolas[v].onde = antes.get(bolas[v].id, Vector2.from_angle(v * 2.4) * (260 + v))


## Um passo: ligadas se puxam, próximas se afastam. Só olha as vizinhas de quadrícula.
func _assentar() -> void:
	_faltam -= 1
	var calor := maxf(float(_faltam) / _PASSOS, 0.05)
	var casas := {}
	for i in bolas.size():
		var c := Vector2i((bolas[i].onde / _PERTO).floor())
		if not casas.has(c):
			casas[c] = PackedInt32Array()
		casas[c].append(i)
	var forca := PackedVector2Array()
	forca.resize(bolas.size())
	for c: Vector2i in casas:
		# Metade das vizinhas basta: cada par conta uma vez.
		for ao_lado: Vector2i in _AO_LADO:
			if not casas.has(c + ao_lado):
				continue
			var outras: PackedInt32Array = casas[c + ao_lado]
			for a: int in casas[c]:
				var minha := bolas[a]
				for b: int in outras:
					if ao_lado == Vector2i.ZERO and b <= a:
						continue
					var d := minha.onde - bolas[b].onde
					var longe := d.length()
					if longe >= _PERTO:
						continue
					if longe < 0.5:
						d = Vector2.from_angle(a * 2.4) * 0.5
						longe = 0.5
					var f := d * ((_PERTO - longe) / longe * (0.16 + (minha.raio + bolas[b].raio) * 0.004))
					forca[a] += f
					forca[b] -= f
	for l in ligacoes:
		var d := bolas[l.y].onde - bolas[l.x].onde
		var quer := 62.0 + (bolas[l.x].raio + bolas[l.y].raio) * 1.6
		var f := d * (d.length() - quer) / maxf(d.length(), 1) * 0.09
		forca[l.x] += f
		forca[l.y] -= f
	var maior := 0.0
	for i in bolas.size():
		if i == _pega or i == 0:
			continue
		var passo := (forca[i] - bolas[i].onde * 0.004).limit_length(26 * calor + 1)
		bolas[i].onde += passo
		maior = maxf(maior, passo.length())
	if maior < 0.25:
		_faltam = 0


func assentado() -> bool:
	return _faltam <= 0


func _process(_dt: float) -> void:
	if _faltam <= 0:
		set_process(false)
		return
	var fim := Time.get_ticks_usec() + 3000
	while _faltam > 0 and Time.get_ticks_usec() < fim:
		_assentar()
	if _enquadrar:
		ver_tudo()
	queue_redraw()


## Aproxima ou afasta até caber tudo.
func ver_tudo() -> void:
	_enquadrar = true
	if bolas.is_empty() or size.x < 10:
		return
	var r := Rect2(bolas[0].onde, Vector2.ZERO)
	for b in bolas:
		if not escondidos.has(b.tipo):
			r = r.expand(b.onde - Vector2(b.raio + 50, b.raio + 14)).expand(b.onde + Vector2(b.raio + 50, b.raio + 30))
	_centro = r.get_center()
	_perto = clampf(minf(size.x / r.size.x, size.y / r.size.y), 0.25, 1.5)
	queue_redraw()


func na_tela(i: int) -> Vector2:
	return (bolas[i].onde - _centro) * _perto + size / 2


## Onde está uma bolinha, para levar o olho até ela.
func qual(id: String) -> int:
	return _por_id.get(id, -1)


func escolher(id: String, levar := false) -> void:
	escolhida = id if _por_id.has(id) else ""
	if levar and escolhida:
		_enquadrar = false
		_perto = maxf(_perto, 1.0)
		_centro = bolas[_por_id[id]].onde
	queue_redraw()


## Só estas ficam fortes; vazio acende todas.
func acender(ids: Array) -> void:
	_acesas.clear()
	for id: String in ids:
		_acesas[id] = true
	queue_redraw()


func esconder(tipo: String, sim: bool) -> void:
	if sim:
		escondidos[tipo] = true
	else:
		escondidos.erase(tipo)
	queue_redraw()


func _debaixo(p: Vector2) -> int:
	var melhor := -1
	var menor := INF
	for i in bolas.size():
		if escondidos.has(bolas[i].tipo):
			continue
		var d := na_tela(i).distance_to(p) - bolas[i].raio * _perto
		if d < 7 and d < menor:
			menor = d
			melhor = i
	return melhor


func _passar(i: int) -> void:
	if i == _sobre:
		return
	_sobre = i
	mouse_default_cursor_shape = Control.CURSOR_ARROW if i < 0 else Control.CURSOR_POINTING_HAND
	queue_redraw()


func aproximar(quanto: float, em: Vector2) -> void:
	_enquadrar = false
	var novo := clampf(_perto * quanto, 0.25, 3.0)
	_centro += (em - size / 2) * (1 / _perto - 1 / novo)
	_perto = novo
	queue_redraw()


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		if ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if ev.pressed:
				aproximar(1.12 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 1 / 1.12, ev.position)
		elif ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				_apertou = true
				_andou = 0
				_pega = _debaixo(ev.position)
			elif _apertou:
				if _andou < 5:
					escolheu.emit(bolas[_pega].id if _pega >= 0 else "")
				_apertou = false
				_pega = -1
		accept_event()
	elif ev is InputEventMouseMotion:
		if not _apertou:
			_passar(_debaixo(ev.position))
			return
		_andou += ev.relative.length()
		if _andou >= 5:
			_enquadrar = false
			if _pega >= 0:
				bolas[_pega].onde += ev.relative / _perto
			else:
				_centro -= ev.relative / _perto
			queue_redraw()
	elif ev is InputEventMagnifyGesture:
		aproximar(ev.factor, ev.position)
	elif ev is InputEventPanGesture:
		_enquadrar = false
		_centro += ev.delta * 12 / _perto
		queue_redraw()


func _draw() -> void:
	var foco: int = _sobre if _sobre >= 0 else _por_id.get(escolhida, -1)
	var perto_do_foco := {}
	if foco >= 0:
		perto_do_foco[foco] = true
		for v in bolas[foco].vizinhas:
			perto_do_foco[v] = true
	for l in ligacoes:
		if escondidos.has(bolas[l.x].tipo) or escondidos.has(bolas[l.y].tipo):
			continue
		var minha := l.x == foco or l.y == foco
		var fraca := not _acesas.is_empty() and not (_acesas.has(bolas[l.x].id) and _acesas.has(bolas[l.y].id))
		draw_line(na_tela(l.x), na_tela(l.y), Color(Ui.ROXO, 0.85) if minha else Color(Ui.TINTA, 0.06 if fraca else 0.2), 2.5 if minha else 1.5, true)
	var letra := Ui.letra(650)
	var escritos: Array[Rect2] = []
	# As grandes escrevem primeiro: onde falta espaço, o nome menor some.
	var ordem := range(bolas.size())
	ordem.sort_custom(func(a: int, b: int) -> bool:
		if perto_do_foco.has(a) != perto_do_foco.has(b):
			return perto_do_foco.has(a)
		return bolas[a].raio > bolas[b].raio if bolas[a].raio != bolas[b].raio else a < b)
	for i: int in ordem:
		var b := bolas[i]
		if escondidos.has(b.tipo):
			continue
		var p := na_tela(i)
		var r := maxf(b.raio * _perto, 4)
		var forte := _acesas.is_empty() or _acesas.has(b.id)
		var cor: Color = CORES.get(b.tipo, Ui.SUAVE)
		draw_circle(p, r, cor if forte else cor.lerp(Color.WHITE, 0.78), true, -1, true)
		if b.id == escolhida or i == _sobre:
			draw_circle(p, r + 4, Ui.TINTA, false, 2.5, true)
	for i: int in ordem:
		var b := bolas[i]
		if escondidos.has(b.tipo) or not Rect2(Vector2.ZERO, size).grow(60).has_point(na_tela(i)):
			continue
		var forte := _acesas.is_empty() or _acesas.has(b.id)
		var chamada := perto_do_foco.has(i) or (not _acesas.is_empty() and forte)
		if not forte and not chamada:
			continue
		var grande := b.tipo in ["sala", "geral", "assunto"]
		# De longe, só os nomes que guiam.
		if _perto < 0.55 and not grande and not chamada:
			continue
		var tam := 15 if grande else 13
		var t := b.titulo if i == _sobre or b.titulo.length() <= _LETRAS else b.titulo.left(_LETRAS - 1).strip_edges() + "…"
		var largo := letra.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
		var onde := na_tela(i) + Vector2(-largo / 2, maxf(b.raio * _perto, 4) + tam + 3)
		var lugar := Rect2(onde - Vector2(3, tam), Vector2(largo + 6, tam + 5))
		if i != _sobre and b.id != escolhida and escritos.any(func(e: Rect2) -> bool: return e.intersects(lugar)):
			continue
		escritos.append(lugar)
		draw_string_outline(letra, onde, t, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, 5, Color("fdfcff"))
		draw_string(letra, onde, t, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Ui.TINTA if grande or chamada else Ui.SUAVE)
