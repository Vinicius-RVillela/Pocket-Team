class_name QuadroIdeias
extends Node3D
## O quadro branco grande, deitado como uma prancheta: a equipe fica atrás dele e cola os papéis.

const LARGO := 2.62
const ALTO := 1.5
const INCLINA := -0.8
const _COLUNAS := 6
const _LINHAS := 3
## Onde fica cada um que está dando ideias.
var lugares: Array[Mapa.Lugar] = []
var _face := Node3D.new()
var _titulo: Label3D
var _dica: Label3D
var _papeis := {}
var _antes := 0
var _quadro: Variant = null
var _branco: StandardMaterial3D
var _noite := 0.0


func _init(onde: Vector2) -> void:
	position = Vector3(onde.x, 0, onde.y)
	for l in [-1.0, 1.0]:
		add_child(QuadroUso.bloco(Vector3(0.08, 0.92, 0.08), Color("e9e4f2"), Vector3(l * 1.12, 0.46, -0.18), true))
		add_child(QuadroUso.bloco(Vector3(0.1, 0.07, 0.86), Color("e9e4f2"), Vector3(l * 1.12, 0.05, 0), true))
	_face.position = Vector3(0, 0.82, 0.02)
	_face.rotation.x = INCLINA
	add_child(_face)
	_face.add_child(QuadroUso.bloco(Vector3(LARGO, ALTO, 0.06), Color("5b3fc4"), Vector3(0, 0, -0.035), true))
	var folha := QuadroUso.bloco(Vector3(LARGO - 0.1, ALTO - 0.1, 0.02), Color("fdfcff"), Vector3.ZERO)
	_branco = folha.material_override
	_face.add_child(folha)
	_face.add_child(QuadroUso.bloco(Vector3(0.9, 0.045, 0.1), Color("8d86a3"), Vector3(0, -ALTO / 2 - 0.01, 0.05)))
	for i in 3:
		_face.add_child(QuadroUso.bloco(Vector3(0.16, 0.035, 0.035), [Color("2e86de"), Color("e8432e"), Color("23a45a")][i], Vector3(-0.24 + i * 0.24, -ALTO / 2 + 0.03, 0.075)))
	_titulo = Mural._letreiro("Quadro de ideias", 0.25, 2.4, Color("4b4166"), Vector3(0, 0.58, 0.014))
	_dica = Mural._letreiro("Clique para começar", 0.165, 2.4, Color("6b6183"), Vector3(0, 0, 0.014))
	_face.add_child(_titulo)
	_face.add_child(_dica)
	for dx: float in [0.0, -0.62, 0.62, -1.2, 1.2]:
		lugares.append(Mapa.Lugar.new(onde + Vector2(dx, -0.98), 0))


## Os papéis da tempestade mais nova. Papel novo aparece crescendo; os votos viram bolinhas.
func mostrar(tempestade: Dictionary, cores: Dictionary) -> void:
	var ideias: Array = tempestade.get("ideias", [])
	var agora := hash([tempestade.get("id"), tempestade.get("tema"), cores, ideias.map(func(i: Dictionary) -> Array: return [i.id, i.titulo, i.votos])])
	if agora == _antes:
		return
	_antes = agora
	var nova: bool = _quadro == tempestade.get("id") and is_inside_tree()
	_quadro = tempestade.get("id")
	_titulo.text = Estado.curto(tempestade.tema, 34) if tempestade else "Quadro de ideias"
	# Tema comprido usa letra menor, para caber de um lado ao outro.
	_titulo.pixel_size = minf(0.25 / 48, 2.36 / _titulo.font.get_string_size(_titulo.text, 0, -1, 48).x)
	_titulo.width = 2.4 / _titulo.pixel_size
	_dica.visible = ideias.is_empty()
	_dica.text = "A equipe está pensando" if tempestade.get("missao_id") != null else "Clique para começar"
	# Cabem dezoito: as mais votadas primeiro, se for preciso escolher.
	var lista := ideias.duplicate()
	if lista.size() > _COLUNAS * _LINHAS:
		lista.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return [a.votos, a.id] > [b.votos, b.id])
		lista = lista.slice(0, _COLUNAS * _LINHAS)
	var velhos := _papeis
	_papeis = {}
	var tam := Vector2(0.38, 0.32)
	for k in lista.size():
		var i: Dictionary = lista[k]
		@warning_ignore("integer_division")
		var alvo := Vector3((k % _COLUNAS - (_COLUNAS - 1) / 2.0) * (tam.x + 0.035), 0.3 - (k / _COLUNAS) * (tam.y + 0.04), 0)
		var p := _papel(i, cores.get(i.agente_id, Ui.AMARELO), tam)
		p.position = alvo
		_face.add_child(p)
		_papeis[i.id] = p
		_luz((p.get_child(0) as MeshInstance3D).material_override)
		if nova and not velhos.has(i.id):
			p.scale = Vector3.ONE * 0.01
			p.create_tween().tween_property(p, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for v: Node3D in velhos.values():
		v.queue_free()


## De noite o quadro tem luz própria, para dar para ler.
func acender(noite: float) -> void:
	_noite = noite
	_luz(_branco)
	for p: Node3D in _papeis.values():
		_luz((p.get_child(0) as MeshInstance3D).material_override)


func _luz(m: StandardMaterial3D) -> void:
	m.emission_enabled = _noite > 0.02
	m.emission = m.albedo_color
	m.emission_energy_multiplier = _noite * 0.5


static func _papel(i: Dictionary, cor: Color, tam: Vector2) -> Node3D:
	var n := Node3D.new()
	n.add_child(QuadroUso.bloco(Vector3(tam.x, tam.y, 0.02), cor.lerp(Color.WHITE, 0.5), Vector3(0, 0, 0.014)))
	var l := Mural._letreiro(Estado.curto(i.titulo, 30), 0.062, tam.x * 0.9, Ui.TINTA, Vector3(0, 0.03, 0.028))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.add_child(l)
	for v in int(i.votos):
		var b := QuadroUso.bloco(Vector3(0.055, 0.055, 0.02), Ui.TOMATE, Vector3(-0.07 + v * 0.07, -tam.y / 2 + 0.045, 0.026))
		b.rotation.z = PI / 4
		n.add_child(b)
	n.rotation.z = (int(i.id) * 37 % 11 - 5) * 0.012
	return n


func papeis() -> int:
	return _papeis.size()
