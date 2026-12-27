class_name Socorros
extends Node3D
## A caixa de primeiros socorros na parede: quem abre conta como está o notebook.

var aberta := false
var lugar: Mapa.Lugar
var _tampa: MeshInstance3D
var _abertura := 0.0


func _init(mat: Material) -> void:
	add_child(Pecas.objeto("socorros", mat))
	_tampa = Pecas.objeto("socorros_tampa", mat)
	_tampa.position = Vector3(-0.43, 0, 0.26)
	add_child(_tampa)


func escancarada() -> bool:
	return _abertura > 0.85


func andar(dt: float) -> void:
	var alvo := 1.0 if aberta else 0.0
	if absf(alvo - _abertura) > 0.001:
		_abertura = lerpf(_abertura, alvo, 1 - exp(-dt * 6))
		_tampa.rotation.y = -2.1 * _abertura
