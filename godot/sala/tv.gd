class_name TvDaSala
extends Node3D
## Uma televisão num pedestal ao lado do quadro de uso: quem está trabalhando e um gráfico
## pequeno. Clicada, abre a tela grande.

const LARGO := 1.5
const ALTO := 0.94
var _titulo: Label3D
var _linha: Label3D
var _barras: Array[MeshInstance3D] = []
var _face := Node3D.new()
var _antes := 0


func _init() -> void:
	add_child(QuadroUso.bloco(Vector3(0.08, 0.75, 0.08), Color("2b2540"), Vector3(0, 0.37, -0.09), true))
	add_child(QuadroUso.bloco(Vector3(0.6, 0.05, 0.4), Color("2b2540"), Vector3(0, 0.025, -0.02)))
	_face.position = Vector3(0, 1.02, 0)
	_face.rotation.x = -0.3
	add_child(_face)
	_face.add_child(QuadroUso.bloco(Vector3(LARGO, ALTO, 0.07), Color("1b1730"), Vector3(0, 0, -0.04), true))
	var vidro := Mural._peca(QuadMesh.new(), null, Vector3(0, 0, 0.0))
	(vidro.mesh as QuadMesh).size = Vector2(LARGO - 0.08, ALTO - 0.08)
	var luz := StandardMaterial3D.new()
	luz.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	luz.albedo_color = Color("16213f")
	vidro.material_override = luz
	_face.add_child(vidro)
	_titulo = Mural._letreiro("TV da equipe", 0.15, LARGO - 0.14, Color("8cf5a8"), Vector3(0, 0.29, 0.012))
	_linha = Mural._letreiro("Ninguém trabalhando", 0.1, LARGO - 0.14, Color.WHITE, Vector3(0, 0.1, 0.012))
	_face.add_child(_titulo)
	_face.add_child(_linha)
	for i in 6:
		var b := Mural._peca(QuadMesh.new(), null, Vector3.ZERO)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		b.material_override = m
		_barras.append(b)
		_face.add_child(b)
	mostrar([], "")


## `agentes`: [{valor, cor}], quantas coisas cada um fez.
func mostrar(agentes: Array, agora: String) -> void:
	var tudo := hash([agentes, agora])
	if tudo == _antes:
		return
	_antes = tudo
	_titulo.text = "● AO VIVO" if agora else "TV da equipe"
	_linha.text = agora.left(34) if agora else "Ninguém trabalhando"
	var maximo := 1.0
	for a: Dictionary in agentes:
		maximo = maxf(maximo, a.valor)
	for i in _barras.size():
		var b := _barras[i]
		var a: Dictionary = agentes[i] if i < agentes.size() else {"valor": maximo * (0.25 + 0.1 * ((i * 3) % 5)), "cor": Color("2d3f6b")}
		var h := maxf(0.02, 0.3 * a.valor / maximo)
		(b.mesh as QuadMesh).size = Vector2(0.15, h)
		b.position = Vector3(-0.52 + i * 0.21, -0.37 + h / 2, 0.013)
		(b.material_override as StandardMaterial3D).albedo_color = a.cor
