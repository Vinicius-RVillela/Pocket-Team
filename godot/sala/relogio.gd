class_name RelogioDeParede
extends Node3D
## Marca a hora do notebook.

var _ponteiros: Array[Node3D] = []


func _init() -> void:
	var aro := BotaoBusca._redondo(0.36, 0.07, Color("3a3354"), 0)
	aro.rotation.x = PI / 2
	add_child(aro)
	var face := BotaoBusca._redondo(0.29, 0.08, Color("fffaf0"), 0)
	face.rotation.x = PI / 2
	add_child(face)
	for i in 12:
		var a := i * TAU / 12
		add_child(QuadroUso.bloco(Vector3(0.022, 0.06 if i % 3 == 0 else 0.03, 0.01), Color("3a3354"), Vector3(sin(a) * 0.25, cos(a) * 0.25, 0.044)))
		get_child(-1).rotation.z = -a
	for p: Array in [[0.15, 0.034, Color("3a3354")], [0.22, 0.024, Color("3a3354")], [0.23, 0.01, Color("e8432e")]]:
		var n := Node3D.new()
		n.position.z = 0.05 + _ponteiros.size() * 0.008
		n.add_child(QuadroUso.bloco(Vector3(p[1], p[0], 0.008), p[2], Vector3(0, p[0] / 2 - 0.02, 0)))
		add_child(n)
		_ponteiros.append(n)
	acertar()


func acertar() -> void:
	var h := Mundo.agora()
	var s: float = h.second
	_ponteiros[0].rotation.z = -TAU * (h.hour % 12 + h.minute / 60.0) / 12
	_ponteiros[1].rotation.z = -TAU * (h.minute + s / 60.0) / 60
	_ponteiros[2].rotation.z = -TAU * s / 60
