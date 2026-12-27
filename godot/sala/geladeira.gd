class_name Geladeira
extends Node3D
## Abre as portas para quem chega, e a pessoa sai dela com um lanche ou uma bebida de verdade na mão.

## Peça da mão: [o que dizem, é bebida]
const LANCHES := {"mao_sanduiche": ["comendo um sanduíche", false], "mao_tomate": ["comendo um tomate", false], "mao_cenoura": ["comendo uma cenoura", false],
	"mao_queijo": ["beliscando um queijo", false], "mao_rosquinha": ["comendo uma rosquinha", false], "mao_suco": ["tomando um suco", true], "mao_lata": ["tomando um refrigerante", true],
	"mao_espeto": ["comendo um churrasquinho", false]}

var _portas: Array[MeshInstance3D] = []
var _abertura := 0.0
var _luz := OmniLight3D.new()
var _tempo := 0.0
var _quem: Personagem
var _acaso := RandomNumberGenerator.new()


func _init(mat: Material) -> void:
	add_child(Pecas.objeto("geladeira", mat))
	for i in 2:
		var p := Pecas.objeto("geladeira_porta", mat)
		p.position = Vector3(-0.78 if i == 0 else 0.78, 0, 1.03)
		if i == 1:
			# A outra porta é a mesma, espelhada.
			p.scale.x = -1
		add_child(p)
		_portas.append(p)
	_luz.position = Vector3(0, 1.5, 1.0)
	_luz.light_color = Color("dff1ff")
	_luz.omni_range = 2.4
	_luz.visible = false
	add_child(_luz)


func aberta() -> bool:
	return _abertura > 0.5


## `p` é quem está na frente dela, se houver alguém.
func andar(dt: float, p: Personagem) -> void:
	if p != _quem:
		_quem = p
		_tempo = 0.0
	var abre := false
	if p:
		_tempo += dt
		abre = _tempo > 0.15 and _tempo < 2.1
		# Põe a mão lá dentro, escolhe e tira.
		p.alcance = smoothstep(0.7, 1.2, _tempo) - smoothstep(1.7, 2.1, _tempo)
		if _tempo > 1.45 and p.lanche.is_empty():
			# O churrasquinho só sai da churrasqueira.
			var l := LANCHES.keys().filter(func(n: String) -> bool: return n != "mao_espeto")
			p.pegar_lanche(l[_acaso.randi() % l.size()])
		if _tempo > 2.7:
			p.alcance = 0.0
			p.sair()
	var alvo := 1.0 if abre else 0.0
	if absf(alvo - _abertura) < 0.001:
		return
	_abertura = lerpf(_abertura, alvo, 1 - exp(-dt * 8))
	_portas[0].rotation.y = -1.85 * _abertura
	_portas[1].rotation.y = 1.85 * _abertura
	_luz.visible = _abertura > 0.03
	_luz.light_energy = _abertura * 1.6
