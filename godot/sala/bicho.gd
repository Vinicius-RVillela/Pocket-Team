class_name Bicho
extends Node3D
## O bicho da sala (gato ou cachorro, à escolha). Passeia, dorme quando chove e pula quando chega uma entrega.
## Não é agente e não gasta IA.

## Chave dele em `onde`, para continuar no lugar quando a sala é remontada.
const NUMERO := 1000000008
const VELOCIDADE := 0.9
const _ESCURO := Color("2b2340")
## Os que a pessoa pode escolher. O número é guardado na aparência da sala: não mudar a ordem.
const MODELOS := ["Gato tigrado", "Gato british", "Cachorro golden", "Cachorro corgi", "Gato siamês", "Cachorro shiba", "Cachorro corgi ruivo"]
## [arquivo em arte/bichos, a malha (nos arquivos com mais de um), altura na sala, quadril (só os sem esqueleto)]
const _ARQUIVOS := [["gatos", "Cat_Tabby", 0.66], ["gatos", "Cat_British", 0.62], ["golden", "", 0.95, 0.36], ["corgi", "", 0.78], ["gatos", "Cat_Siamese", 0.68], ["shiba", "", 0.86, 0.36], ["corgi2", "", 0.76, 0.22]]
const _SHADER := preload("res://sala/patas.gdshader")
## Chão percorrido numa volta completa das quatro patas (dos sem esqueleto).
const _PASSADA := 0.42
## Onde cada pata está na volta: frente esquerda, frente direita, trás esquerda, trás direita.
const _VEZ := [0.75, 0.25, 0.25, 0.75]
const _APOIO := 0.6
## Um pulinho: agacha, voa e pousa.
const _PULINHO := 0.56

## Arquivo lido uma vez só: as salas são remontadas a toda hora.
static var _lidos := {}

## Posição no chão.
var onde := Vector2.ZERO
var dormindo := false
var cachorro := false
var _rota := PackedVector2Array()
var _pausa := 3.0
var _pulo := -1.0
## Quanto ainda dura o carinho.
var _carinho := 0.0
var _tempo := 0.0
var _corpo := Node3D.new()
## Só nos com esqueleto.
var _animacao: AnimationPlayer
## Só nos sem esqueleto: o material que mexe as patas.
var _patas: ShaderMaterial
var _acaso := RandomNumberGenerator.new()
## Quanto de passo já deu (em voltas) e quanto está andando, de 0 a 1.
var _passo := 0.0
var _andando := 0.0


func _init(mapa: Mapa, inicio: Vector2, modelo := 0, nome := "") -> void:
	_acaso.randomize()
	onde = mapa.mais_perto(inicio)
	add_child(_corpo)
	modelo = clampi(modelo, 0, MODELOS.size() - 1)
	cachorro = MODELOS[modelo].begins_with("Cachorro")
	_montar(_ARQUIVOS[modelo])
	if not nome.is_empty():
		var placa := Label3D.new()
		placa.text = nome
		placa.font_size = 44
		placa.pixel_size = 0.0055
		placa.outline_size = 14
		placa.modulate = Color.WHITE
		placa.outline_modulate = _ESCURO
		placa.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		placa.no_depth_test = true
		placa.position.y = float(_ARQUIVOS[modelo][2]) + 0.25
		add_child(placa)
	position = Vector3(onde.x, 0, onde.y)


static func _cena(arquivo: String) -> Node:
	if not _lidos.has(arquivo):
		var doc := GLTFDocument.new()
		var estado := GLTFState.new()
		if doc.append_from_buffer(FileAccess.get_file_as_bytes("res://arte/bichos/%s.glb" % arquivo), "", estado) != OK:
			return null
		var cena := doc.generate_scene(estado)
		var pacote := PackedScene.new()
		# Só é guardado no pacote o que tem dono.
		for n in cena.find_children("*", "", true, false):
			n.owner = cena
		pacote.pack(cena)
		cena.free()
		_lidos[arquivo] = pacote
	return (_lidos[arquivo] as PackedScene).instantiate()


func _montar(a: Array) -> void:
	# A cópia publicada do código não traz os modelos sem licença de redistribuição:
	# nela, o corgi (CC0) faz o papel de qualquer bicho que falte.
	if not FileAccess.file_exists("res://arte/bichos/%s.glb" % a[0]):
		a = ["corgi", "", a[2]]
	var cena := _cena(a[0]) as Node3D
	if not cena:
		return
	var malha: MeshInstance3D
	for m: MeshInstance3D in cena.find_children("*", "MeshInstance3D", true, false):
		if a[1] == "" or m.name == a[1]:
			malha = m
		else:
			# Os outros gatos do mesmo arquivo saem, com o esqueleto deles.
			var rig: Node = m
			while rig.get_parent() != cena:
				rig = rig.get_parent()
			rig.free()
	var caixa := malha.get_aabb()
	var k: float = float(a[2]) / caixa.size.y
	var centro := caixa.get_center()
	# Os gatos vêm lado a lado no arquivo: o escolhido volta para o meio.
	var rig_x := 0.0
	var no: Node = malha
	while no != cena:
		rig_x += (no as Node3D).position.x if no is Node3D else 0.0
		no = no.get_parent()
	cena.scale = Vector3.ONE * k
	cena.position = Vector3(-(centro.x + rig_x) * k, -caixa.position.y * k, -centro.z * k)
	_corpo.add_child(cena)
	var tocadores := cena.find_children("*", "AnimationPlayer", true, false)
	if tocadores:
		_animacao = tocadores[0]
		for n in _animacao.get_animation_list():
			if n != "Jump":
				_animacao.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		_animacao.playback_default_blend_time = 0.2
		return
	var antes := malha.mesh.surface_get_material(0) as BaseMaterial3D
	_patas = ShaderMaterial.new()
	_patas.shader = _SHADER
	_patas.set_shader_parameter("cor", antes.albedo_texture)
	_patas.set_shader_parameter("relevo", antes.normal_texture)
	_patas.set_shader_parameter("quadril", caixa.position.y + caixa.size.y * float(a[3]))
	# Onde estão as patas: a média do que encosta no chão, de cada lado do meio.
	var soma := [0.0, 0.0]
	var quantos := [0, 0]
	for v: Vector3 in malha.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if v.y < caixa.position.y + caixa.size.y * 0.08:
			var i := 0 if v.z > centro.z else 1
			soma[i] += v.z
			quantos[i] += 1
	_patas.set_shader_parameter("frente", soma[0] / maxi(quantos[0], 1))
	_patas.set_shader_parameter("tras", soma[1] / maxi(quantos[1], 1))
	_patas.set_shader_parameter("meio_x", centro.x)
	malha.material_override = _patas


## A pessoa clicou nele: para, vira para ela, se mexe de contente e sobem corações.
func carinho() -> void:
	_carinho = 2.6
	dormindo = false
	_rota.clear()
	for i in 4:
		var c := Label3D.new()
		c.text = "♥"
		c.font_size = 72
		c.pixel_size = 0.0045
		c.outline_size = 14
		c.modulate = Color("ff5c8a")
		c.outline_modulate = Color.WHITE
		c.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		c.position = Vector3(-0.3 + 0.2 * i, 0.6, 0.1)
		add_child(c)
		var t := c.create_tween()
		t.tween_interval(i * 0.22)
		t.tween_property(c, "position:y", 1.55, 1.2).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(c, "modulate:a", 0.0, 1.2).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(c, "outline_modulate:a", 0.0, 1.2).set_ease(Tween.EASE_IN)
		t.tween_callback(c.queue_free)


## Uma entrega chegou: acorda, se estiver dormindo, e dá um pulo.
func pular() -> void:
	_pulo = 0.0


func andar(dt: float, mapa: Mapa, chovendo: bool) -> void:
	_tempo += dt
	if _pulo >= 0:
		_pulo += dt
		# Três pulinhos.
		if _pulo >= _PULINHO * 3:
			_pulo = -1.0
	_carinho = maxf(_carinho - dt, 0.0)
	dormindo = chovendo and _pulo < 0 and _carinho <= 0
	var antes := onde
	if dormindo:
		_rota.clear()
	elif _carinho > 0:
		rotation.y = lerp_angle(rotation.y, 0.0, 1 - exp(-dt * 8))
	elif _pulo < 0:
		_passear(dt, mapa)
	var andou := antes.distance_to(onde)
	# O passo segue o chão percorrido, para a pata não escorregar.
	_passo = fposmod(_passo + andou / _PASSADA, 1.0)
	_andando = move_toward(_andando, 1.0 if andou > 0.0005 else 0.0, dt * 5)
	_posar()


func _posar() -> void:
	var altura := 0.0
	var amassa := 1.0
	var inclina := 0.0
	var angulos := Vector4.ZERO
	var levanta := Vector4.ZERO
	if _pulo >= 0:
		var t := fmod(_pulo, _PULINHO)
		if t < 0.14:
			# Agacha para tomar impulso.
			var k := sin(t / 0.14 * PI / 2)
			amassa = 1.0 - 0.18 * k
		elif t < 0.44:
			var u := (t - 0.14) / 0.3
			altura = 4 * 0.42 * u * (1 - u)
			amassa = 1.0 + 0.07 * (1 - u)
			# Focinho para cima na subida e para baixo na descida: as da frente chegam primeiro.
			inclina = lerpf(-0.38, 0.28, u)
			var f := lerpf(-0.8, -0.35, u)
			var tr := lerpf(0.8, -0.35, u)
			angulos = Vector4(f, f, tr, tr)
		else:
			var k := sin((t - 0.44) / (_PULINHO - 0.44) * PI)
			amassa = 1.0 - 0.14 * k
			inclina = 0.12 * k
	else:
		for i in 4:
			var p := fposmod(_passo + _VEZ[i], 1.0)
			if p < _APOIO:
				angulos[i] = lerpf(-0.42, 0.42, p / _APOIO) * _andando
			else:
				var q := (p - _APOIO) / (1 - _APOIO)
				angulos[i] = lerpf(0.42, -0.42, smoothstep(0.0, 1.0, q)) * _andando
				levanta[i] = sin(q * PI) * _andando
		if _patas:
			altura = absf(sin(_passo * TAU * 2)) * 0.018 * _andando
	if dormindo:
		# Deitado, respirando devagar.
		amassa = 0.62 + sin(_tempo * 1.6) * 0.02
	var gingado := 0.0
	if _carinho > 0 and _pulo < 0:
		gingado = sin(_tempo * 11) * 0.11
		altura = absf(sin(_tempo * 11)) * 0.035
	position = Vector3(onde.x, altura, onde.y)
	_corpo.scale = Vector3(2.0 - amassa if _pulo >= 0 else 1.0, amassa, 1.0)
	_corpo.rotation = Vector3(inclina, gingado, sin(_passo * TAU) * 0.035 * _andando if _patas else 0.0)
	if _patas:
		var alto: float = (_patas.get_shader_parameter("frente") - _patas.get_shader_parameter("tras")) * 0.09
		_patas.set_shader_parameter("angulos", angulos)
		_patas.set_shader_parameter("levanta", levanta * alto)
	elif _animacao:
		_animar()


## Os que têm esqueleto usam as animações do próprio arquivo.
func _animar() -> void:
	var tem := _animacao.has_animation
	var qual := "Walk"
	var ritmo := 1.0
	if _pulo >= 0 and tem.call("Jump"):
		qual = "Jump"
		ritmo = _animacao.get_animation("Jump").length / (_PULINHO * 3)
	elif _andando > 0.05:
		qual = "Trot" if tem.call("Trot") else "Walk"
		ritmo = (1.2 if qual == "Trot" else 1.7) * maxf(_andando, 0.3)
	elif tem.call("Idle"):
		qual = "Idle"
		ritmo = 0.0 if dormindo else 1.0
	else:
		# O gato só veio com o andar: parado, fica no primeiro quadro dele.
		ritmo = 0.0
	if _animacao.assigned_animation != qual or (not _animacao.is_playing() and qual != "Jump"):
		_animacao.play(qual)
		if ritmo == 0.0:
			_animacao.seek(0.0, true)
	_animacao.speed_scale = ritmo


func _passear(dt: float, mapa: Mapa) -> void:
	if _rota.is_empty():
		_pausa -= dt
		if _pausa <= 0:
			_pausa = 4 + _acaso.randf() * 8
			var alvo := onde + Vector2(_acaso.randf_range(-4, 4), _acaso.randf_range(-4, 4))
			if mapa.dentro(alvo) and mapa.livre(alvo):
				_rota = mapa.caminho(onde, alvo)
		return
	var d := onde.distance_to(_rota[0])
	if d > 0.001:
		rotation.y = lerp_angle(rotation.y, atan2(_rota[0].x - onde.x, _rota[0].y - onde.y), 1 - exp(-dt * 10))
	onde = onde.move_toward(_rota[0], VELOCIDADE * dt)
	if onde.is_equal_approx(_rota[0]):
		_rota.remove_at(0)
