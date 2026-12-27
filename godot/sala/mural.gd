class_name Mural
extends Node3D
## O quadro da parede: cada papel é uma tarefa da missão, na coluna em que ela está.
## O ponto zero é o meio da face branca.

const COLUNAS := ["A fazer", "Fazendo", "Conferindo", "Prontas"]
const _LARGO := 3.84
const _TOPO := 0.5
static var _fonte: Font
var _papeis := {}
var _missao = null
var _antes := 0
var _riscos: Array[Node3D] = []


func _init() -> void:
	var risco := StandardMaterial3D.new()
	risco.albedo_color = Color("cfc6e2")
	for i in COLUNAS.size():
		_riscos.append(_letreiro(COLUNAS[i], 0.16, 0.95, Color("4b4166"), Vector3(_x(i), 0.65, 0.012)))
		if i:
			var q := QuadMesh.new()
			q.size = Vector2(0.014, 1.4)
			_riscos.append(_peca(q, risco, Vector3(_x(i) - _LARGO / 8, 0, 0.006)))
	for r in _riscos:
		add_child(r)


static func _x(coluna: int) -> float:
	return (coluna - 1.5) * _LARGO / 4


static func _peca(malha: Mesh, mat: Material, onde: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = malha
	m.material_override = mat
	m.position = onde
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


## Vista de longe, a letra precisa das versões reduzidas para não serrilhar.
static func _letra() -> Font:
	if not _fonte:
		_fonte = Ui.letra(750).duplicate()
		_fonte.set("generate_mipmaps", true)
	return _fonte


static func _letreiro(texto: String, altura: float, largura: float, cor: Color, onde: Vector3) -> Label3D:
	var l := Label3D.new()
	l.text = texto
	l.font = _letra()
	l.font_size = 48
	l.pixel_size = altura / 48
	l.width = largura / l.pixel_size
	l.modulate = cor
	l.outline_size = 0
	l.position = onde
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return l


static func coluna(t: Dictionary) -> int:
	match t.estado:
		"pendente": return 0
		"fazendo": return 1 if t.get("fase") != "revisao" else 2
	return 3


func _papel(t: Dictionary, cor: Color, tamanho: Vector2) -> Node3D:
	var n := Node3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(tamanho.x, tamanho.y, 0.02)
	var m := StandardMaterial3D.new()
	m.albedo_color = cor.lerp(Color.WHITE, 0.18)
	m.roughness = 0.9
	n.add_child(_peca(b, m, Vector3(0, 0, 0.012)))
	var tinta := Ui.TINTA if cor.get_luminance() > 0.32 else Color.WHITE
	var titulo := Estado.curto(t.titulo, 34)
	var l := _letreiro(titulo, tamanho.y * 0.21, tamanho.x * 0.9, tinta, Vector3(0, -0.01, 0.026))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.add_child(l)
	# Pequeno inclinado, sempre o mesmo para a mesma tarefa.
	n.rotation.z = (int(t.id) * 37 % 11 - 5) * 0.012
	return n


## Mostra as tarefas da missão. Papel que muda de coluna vai voando até ela.
func mostrar(missao: Dictionary, cores: Dictionary) -> void:
	var tarefas: Array = missao.get("tarefas", [])
	var agora := hash([missao.get("id"), cores, tarefas.map(func(t: Dictionary) -> Array: return [t.id, t.titulo, t.get("agente_id"), t.estado, t.get("fase")])])
	if agora == _antes:
		return
	_antes = agora
	# Na primeira vez, na troca de missão ou de sala, já aparece tudo no lugar.
	var voa: bool = _missao == missao.get("id") and is_inside_tree()
	_missao = missao.get("id")
	var poucas := tarefas.size() <= 6
	var tamanho := Vector2(0.4, 0.34) if poucas else Vector2(0.27, 0.25)
	var por_linha := 2 if poucas else 3
	var ocupados := [0, 0, 0, 0]
	var velhos := _papeis
	_papeis = {}
	for t: Dictionary in tarefas:
		var c := coluna(t)
		var k: int = ocupados[c]
		ocupados[c] += 1
		@warning_ignore("integer_division")
		var alvo := Vector3(_x(c) + (k % por_linha - (por_linha - 1) / 2.0) * (tamanho.x + 0.04), _TOPO - tamanho.y / 2 - (k / por_linha) * (tamanho.y + 0.05), 0)
		var jeito := hash([t.titulo, t.get("agente_id"), cores.get(t.get("agente_id")), t.estado == "falhou", poucas])
		var antes: Array = velhos.get(t.id, [])
		var p: Node3D
		if antes and antes[1] == jeito:
			p = antes[0]
			velhos.erase(t.id)
		else:
			p = _papel(t, cores.get(t.get("agente_id"), Color("b9b2c9")), tamanho)
			p.position = antes[0].position if antes else alvo
			if t.estado == "falhou":
				p.add_child(_letreiro("×", tamanho.y * 1.3, 1, Ui.TOMATE, Vector3(0, 0.02, 0.034)))
			add_child(p)
			if voa and not antes:
				p.scale = Vector3.ONE * 0.01
				p.create_tween().tween_property(p, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_papeis[t.id] = [p, jeito]
		if p.position.is_equal_approx(alvo):
			continue
		if not voa:
			p.position = alvo
			continue
		# Presa ao papel: se ele sair do quadro no caminho, a animação para junto.
		var meio := p.position.lerp(alvo, 0.5) + Vector3(0, 0.05, 0.4)
		var de := p.position
		p.create_tween().tween_method(func(x: float) -> void:
			p.position = de.lerp(meio, x).lerp(meio.lerp(alvo, x), x), 0.0, 1.0, 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for v: Array in velhos.values():
		v[0].queue_free()


## Quantos papéis há em cada coluna.
func contar() -> Array:
	var r := [0, 0, 0, 0]
	for p: Array in _papeis.values():
		r[clampi(int(p[0].position.x / (_LARGO / 4) + 2), 0, 3)] += 1
	return r
