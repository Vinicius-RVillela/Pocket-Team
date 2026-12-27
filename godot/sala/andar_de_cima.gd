class_name AndarDeCima
extends Node3D
## O segundo andar: um terraço ao lado da varanda, com escada, porta, paredes e computadores.
## Fica fora da sala para não tapar nada. A origem é o canto da frente, na beirada direita da varanda.
## O que a pessoa escolhe fica em `aparencia.cima`; a porta é guardada à parte, para mudar sem refazer a sala.

const ALTO := 2.009
## Meio da escada (x), e o quanto ela fica para trás da beirada da frente (z).
const ESCADA := Vector2(0.07, -3.5)
const COMPRIDA := 2.735
## Onde quem sobe começa, também contando da origem.
const PE := Vector2(-1.65, -3.5)
## Onde começa o piso, depois da escada, e metade do vão da porta.
const X0 := ESCADA.x + COMPRIDA / 2
const MEIA_PORTA := 0.72
const TAMANHOS := ["Pequeno", "Médio", "Grande", "Enorme"]
const _LARGURAS := [3.7, 5.6, 7.6, 9.6]
const _FUNDOS := [-6.95, -8.4, -9.6, -11.0]
const _FRENTES := [-1.45, -0.7, -0.1, 0.3]
const LADOS := [["tras", "Atrás"], ["direita", "Direita"], ["frente", "Frente"]]

var aberta := true
var tamanho := 0
## O piso, contado da origem: x para a direita, z (o y daqui) para trás.
var piso: Rect2
## Os computadores de lá: onde se senta, a mesa e a tela de cada um.
var computadores: Array[Mapa.Lugar] = []
var telas: Array[ShaderMaterial] = []
var _mat: Material
var _folha: Node3D


static func escolhas(aparencia: Dictionary) -> Dictionary:
	var c: Variant = aparencia.get("cima")
	return c if c is Dictionary else {}


static func area_de(aparencia: Dictionary) -> Rect2:
	var t := clampi(Reacoes._numero(escolhas(aparencia), "tamanho"), 0, TAMANHOS.size() - 1)
	return Rect2(X0, _FUNDOS[t], _LARGURAS[t], _FRENTES[t] - _FUNDOS[t])


## Quantos computadores cabem neste tamanho, e quantos a pessoa quer.
static func cabem(aparencia: Dictionary) -> int:
	return 2 * _colunas(area_de(aparencia))


static func quantos(aparencia: Dictionary) -> int:
	return clampi(Reacoes._numero(escolhas(aparencia), "computadores", 2), 0, cabem(aparencia))


static func _colunas(a: Rect2) -> int:
	return clampi(int(a.size.x / 2.35), 1, 4)


func _init(mat: Material, aparencia: Dictionary) -> void:
	_mat = mat
	tamanho = clampi(Reacoes._numero(escolhas(aparencia), "tamanho"), 0, TAMANHOS.size() - 1)
	piso = area_de(aparencia)
	var escada := Pecas.objeto("m_escada", mat)
	escada.position = Vector3(ESCADA.x, 0, ESCADA.y)
	add_child(escada)
	var c := escolhas(aparencia)
	var cor_piso: Color = Escritorio.PISOS[clampi(Reacoes._numero(c, "piso"), 0, Escritorio.PISOS.size() - 1)]
	var cor_parede: Color = Escritorio.PAREDES[clampi(Reacoes._numero(c, "cor"), 0, Escritorio.PAREDES.size() - 1)]
	var x1 := piso.end.x
	var zb := piso.position.y
	var zf := piso.end.y
	var meio := Vector3(piso.get_center().x, 0, piso.get_center().y)
	_bloco(Vector3(piso.size.x, 0.16, piso.size.y), cor_piso, meio + Vector3(0, ALTO - 0.085, 0))
	for i in int(piso.size.y / 0.6):
		_bloco(Vector3(piso.size.x - 0.06, 0.012, 0.04), cor_piso.darkened(0.22), Vector3(meio.x, ALTO, zb + 0.4 + i * 0.6))
	for x: float in [X0 + 0.12, x1 - 0.12]:
		for z: float in [zb + 0.1, zf - 0.1]:
			_bloco(Vector3(0.18, ALTO, 0.18), Color("7a4a33"), Vector3(x, ALTO / 2, z))
	var paredes: Dictionary = c.get("paredes") if c.get("paredes") is Dictionary else {}
	# A da frente fica baixa, para não esconder quem está lá.
	_lado(Vector2(X0, zb), Vector2(x1, zb), bool(paredes.get("tras", false)), 1.7, cor_parede)
	_lado(Vector2(x1, zb), Vector2(x1, zf), bool(paredes.get("direita", false)), 1.7, cor_parede)
	_lado(Vector2(X0, zf), Vector2(x1, zf), bool(paredes.get("frente", false)), 0.6, cor_parede)
	_grade(Vector2(X0, zb), Vector2(X0, ESCADA.y - MEIA_PORTA))
	_grade(Vector2(X0, ESCADA.y + MEIA_PORTA), Vector2(X0, zf))
	_porta()


func _porta() -> void:
	for z: float in [ESCADA.y - MEIA_PORTA, ESCADA.y + MEIA_PORTA]:
		_bloco(Vector3(0.13, 1.45, 0.13), Color("7a4a33"), Vector3(X0, ALTO + 0.72, z))
	_folha = Node3D.new()
	_folha.position = Vector3(X0, ALTO, ESCADA.y - MEIA_PORTA + 0.07)
	add_child(_folha)
	var larga := MEIA_PORTA * 2 - 0.14
	_folha.add_child(QuadroUso.bloco(Vector3(0.09, 1.25, larga), Color("c2703d"), Vector3(0, 0.66, larga / 2), true))
	for y: float in [0.38, 0.94]:
		_folha.add_child(QuadroUso.bloco(Vector3(0.11, 0.34, larga - 0.3), Color("a85a2e"), Vector3(0, y, larga / 2), true))
	_folha.add_child(QuadroUso.bloco(Vector3(0.17, 0.09, 0.09), Color("f9c22e"), Vector3(0, 0.66, larga - 0.13), true))


## Abre ou fecha a porta; `ja` é sem animação, para a sala recém-montada.
func abrir(sim: bool, ja := false) -> void:
	aberta = sim
	var giro := -PI * 0.55 if sim else 0.0
	if ja or not is_inside_tree():
		_folha.rotation.y = giro
	else:
		create_tween().tween_property(_folha, "rotation:y", giro, 0.45).set_trans(Tween.TRANS_SINE)


## Uma mesa com computador em `onde`. Devolve a mesa, que a sala põe no mundo como as outras, para arrastar.
func computador(onde: Vector2, cor: Color) -> Node3D:
	var mat := Pecas.material({"roupa": cor, "luz": cor})
	var mesa := Pecas.objeto("mesa", mat)
	mesa.position = Vector3(onde.x, ALTO, onde.y)
	telas.append(mat)
	var l := Mapa.Lugar.new(onde + Vector2(0, -0.82), 0, "trabalhando no computador lá de cima", true)
	l.nivel = 1
	computadores.append(l)
	return mesa


## Os lugares de fábrica das mesas, no mundo: uma fileira atrás e outra na frente.
func lugares_das_mesas(n: int) -> Array[Vector2]:
	var l: Array[Vector2] = []
	var colunas := _colunas(piso)
	var passo := (piso.size.x - 0.2) / colunas
	for i in n:
		@warning_ignore("integer_division")
		var fileira := i / colunas
		l.append(Vector2(position.x + X0 + passo * (i % colunas + 0.5), position.z + (piso.position.y + 1.5 if fileira == 0 else piso.end.y - 0.7)))
	return l


## Onde cabem móveis lá em cima, no mundo.
func vagas() -> Array[Decoracao.Vaga]:
	var o := Vector2(position.x, position.z)
	var meio := piso.get_center()
	var x1 := piso.end.x
	var lista := [["c_p1", Decoracao.Tipo.PEQUENA, Vector2(x1 - 0.7, meio.y), -PI / 2, "canto da direita"],
		["c_p2", Decoracao.Tipo.PEQUENA, Vector2(x1 - 0.55, piso.position.y + 0.55), 0.0, "fundo, à direita"],
		["c_g1", Decoracao.Tipo.GRANDE, Vector2(meio.x - 0.2, meio.y - 0.7), 0.0, "meio"],
		["c_t1", Decoracao.Tipo.TAPETE, meio, 0.0, "chão"]]
	if tamanho >= 1:
		lista.append(["c_p3", Decoracao.Tipo.PEQUENA, Vector2(x1 - 0.55, piso.end.y - 0.6), -PI / 2, "frente, à direita"])
	if tamanho >= 2:
		lista.append(["c_g2", Decoracao.Tipo.GRANDE, Vector2(x1 - 2.2, meio.y), 0.0, "meio, à direita"])
		lista.append(["c_s1", Decoracao.Tipo.SOFA, Vector2(X0 + 2.2, meio.y + 0.9), PI, "sofá de cima"])
	var r: Array[Decoracao.Vaga] = []
	for v: Array in lista:
		var vaga := Decoracao.Vaga.new(v[0], v[1], o + v[2], v[3], "lá em cima, " + v[4])
		vaga.nivel = 1
		r.append(vaga)
	return r


## O piso no mundo.
func no_mundo() -> Rect2:
	return Rect2(piso.position + Vector2(position.x, position.z), piso.size)


## Por onde se anda lá em cima.
func mapa() -> Mapa:
	var a := no_mundo()
	return Mapa.new(a.size.x, a.size.y, a.get_center().x, null, a.get_center().y)


## Onde se para antes de atravessar a escada, em cada andar.
func entrada(nivel: int) -> Mapa.Lugar:
	if not _entradas:
		var o := Vector2(position.x, position.z)
		_entradas = [Mapa.Lugar.new(o + PE, PI / 2, "indo para o andar de cima"),
			Mapa.Lugar.new(o + Vector2(X0 + 0.9, ESCADA.y), -PI / 2, "indo descer a escada")]
		_entradas[1].nivel = 1
	return _entradas[nivel]


var _entradas: Array = []


## O caminho da escada saindo do andar `de`.
func trilha(de: int) -> Array[Vector3]:
	var l: Array[Vector3] = [Vector3(PE.x, 0, PE.y), Vector3(ESCADA.x - COMPRIDA / 2, 0, ESCADA.y), Vector3(X0, ALTO, ESCADA.y), Vector3(X0 + 0.9, ALTO, ESCADA.y)]
	for i in l.size():
		l[i] += position
	if de == 1:
		l.reverse()
	return l


func _bloco(tam: Vector3, cor: Color, onde: Vector3) -> void:
	add_child(QuadroUso.bloco(tam, cor, onde, true))


func _lado(a: Vector2, b: Vector2, parede: bool, alto: float, cor: Color) -> void:
	if not parede:
		_grade(a, b)
		return
	var d := b - a
	var c := (a + b) / 2
	var deitada := absf(d.x) > absf(d.y)
	_bloco(Vector3(d.length() + 0.14 if deitada else 0.14, alto, 0.14 if deitada else d.length() + 0.14), cor, Vector3(c.x, ALTO + alto / 2, c.y))
	_bloco(Vector3(d.length() + 0.2 if deitada else 0.2, 0.07, 0.2 if deitada else d.length() + 0.2), Color("fdfaf2"), Vector3(c.x, ALTO + alto, c.y))


func _grade(a: Vector2, b: Vector2) -> void:
	var d := b - a
	if d.length() < 0.2:
		return
	var deitada := absf(d.x) > absf(d.y)
	var c := (a + b) / 2
	_bloco(Vector3(d.length() if deitada else 0.07, 0.07, 0.07 if deitada else d.length()), Color("fdfaf2"), Vector3(c.x, ALTO + 0.6, c.y))
	var n := maxi(2, int(d.length() / 0.55) + 1)
	for i in n:
		var p := a.lerp(b, i / float(n - 1))
		_bloco(Vector3(0.06, 0.6, 0.06), Color("fdfaf2"), Vector3(p.x, ALTO + 0.3, p.y))
