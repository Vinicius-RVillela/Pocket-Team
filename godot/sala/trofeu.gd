class_name Trofeu
extends Node3D
## A taça do pebolim, em cima da estante. Aparece quando alguém ganha a primeira partida do mês.

const _OURO := Color("ffc93c")
var dono := ""
var _nome: Label3D


static func _torneado(baixo: float, cima: float, alto: float, y: float, mat: Material) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = baixo
	c.top_radius = cima
	c.height = alto
	c.radial_segments = 22
	c.rings = 1
	var m := Mural._peca(c, mat, Vector3(0, y, 0))
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return m


func _init() -> void:
	var ouro := QuadroUso.liso(_OURO, 0.22)
	ouro.metallic = 0.25
	ouro.emission_enabled = true
	ouro.emission = Color("b87400")
	ouro.emission_energy_multiplier = 0.35
	add_child(QuadroUso.bloco(Vector3(0.34, 0.15, 0.34), Color("4a2f63"), Vector3(0, 0.075, 0), true))
	add_child(_torneado(0.12, 0.05, 0.06, 0.18, ouro))
	add_child(_torneado(0.032, 0.032, 0.1, 0.25, ouro))
	add_child(_torneado(0.05, 0.17, 0.11, 0.345, ouro))
	add_child(_torneado(0.17, 0.19, 0.17, 0.485, ouro))
	add_child(_torneado(0.165, 0.165, 0.012, 0.567, QuadroUso.liso(Color("a86a00"))))
	for l in [-1.0, 1.0]:
		var t := TorusMesh.new()
		t.inner_radius = 0.062
		t.outer_radius = 0.09
		t.rings = 18
		t.ring_segments = 8
		var asa := Mural._peca(t, ouro, Vector3(l * 0.21, 0.46, 0))
		asa.rotation.x = PI / 2
		add_child(asa)
	_nome = Mural._letreiro("", 0.075, 0.32, Color("ffe9a8"), Vector3(0, 0.075, 0.172))
	add_child(_nome)
	visible = false


## Verdadeiro se o troféu trocou de mão agora.
func entregar(nome: String) -> bool:
	if nome == dono:
		return false
	var trocou := not dono.is_empty() and not nome.is_empty()
	dono = nome
	visible = not nome.is_empty()
	_nome.text = Estado.curto(nome, 14)
	return trocou
