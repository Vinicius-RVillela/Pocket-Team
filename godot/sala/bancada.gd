class_name Bancada
extends Node3D
## A mesa branca de vidro, que só serve para os debates.

## Quem defende um lado, quem defende o outro e quem decide.
var lugares: Array[Mapa.Lugar] = []


func _init(mat: Material, onde: Vector2) -> void:
	add_child(Pecas.objeto("mesa_vidro", mat))
	var c := BoxMesh.new()
	c.size = Vector3(2.4, 0.055, 1.25)
	var v := StandardMaterial3D.new()
	v.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	v.albedo_color = Color(0.86, 0.95, 1.0, 0.42)
	v.roughness = 0.06
	v.metallic_specular = 0.9
	v.rim_enabled = true
	v.rim = 0.7
	add_child(Mural._peca(c, v, Vector3(0, 0.845, 0)))
	# A borda branca, que é o que dá o contorno do vidro.
	for l in [-1.0, 1.0]:
		add_child(QuadroUso.bloco(Vector3(2.46, 0.07, 0.035), Color.WHITE, Vector3(0, 0.845, l * 0.635), true))
		add_child(QuadroUso.bloco(Vector3(0.035, 0.07, 1.3), Color.WHITE, Vector3(l * 1.215, 0.845, 0), true))
	position = Vector3(onde.x, 0, onde.y)
	for l in [-1.0, 1.0]:
		lugares.append(Mapa.Lugar.new(onde + Vector2(l * 1.6, 0), -l * PI / 2 + l * 0.35, "", true))
	lugares.append(Mapa.Lugar.new(onde + Vector2(0, -1.0), 0))
