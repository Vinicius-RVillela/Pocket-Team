class_name Filmadora
extends Node3D
## A mini câmera da sala: presa no alto de um poste, no canto da frente, sempre no mesmo lugar.
## É dela que sai o vídeo que o celular vê.

## Altura da peça na sala. A lente filma de mais alto, para os móveis não taparem ninguém.
const ALTURA := 2.9
const _ALTURA_DA_LENTE := 6.2
## A própria lente não enxerga a peça (camada 20).
const CAMADA := 1 << 19
const _ESCURO := Color("2b2540")

## De onde a lente filma e para onde.
var lente: Transform3D
var _luz := StandardMaterial3D.new()
var _cabeca := Node3D.new()


func _init(onde: Vector3, alvo: Vector3) -> void:
	position = Vector3(onde.x, 0, onde.z)
	var olho := Vector3(onde.x, _ALTURA_DA_LENTE, onde.z)
	lente = Transform3D(Basis.looking_at(alvo - olho), olho)
	_peca(self, Vector3(0.45, 0.06, 0.45), _ESCURO, Vector3(0, 0.03, 0))
	_peca(self, Vector3(0.09, ALTURA - 0.15, 0.09), _ESCURO, Vector3(0, (ALTURA - 0.15) / 2, 0))
	_cabeca.transform = Transform3D(lente.basis, Vector3(0, ALTURA, 0))
	add_child(_cabeca)
	_peca(_cabeca, Vector3(0.46, 0.34, 0.6), Color("f3f0fa"), Vector3(0, 0, 0.05))
	_peca(_cabeca, Vector3(0.52, 0.05, 0.7), _ESCURO, Vector3(0, 0.2, 0))
	var aro := CylinderMesh.new()
	aro.top_radius = 0.13
	aro.bottom_radius = 0.13
	aro.height = 0.16
	var vidro := _malha(_cabeca, aro, _ESCURO, Vector3(0, -0.01, -0.3))
	vidro.rotation.x = PI / 2
	var bola := SphereMesh.new()
	bola.radius = 0.045
	bola.height = 0.09
	var led := _malha(_cabeca, bola, _ESCURO, Vector3(0.14, 0.1, -0.27))
	_luz.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	led.material_override = _luz
	gravando(false)


## A luzinha fica vermelha enquanto alguém está vendo.
func gravando(sim: bool) -> void:
	_luz.albedo_color = Color("ff3b4e") if sim else Color("6f6890")


func _peca(pai: Node3D, tamanho: Vector3, cor: Color, onde: Vector3) -> void:
	var caixa := BoxMesh.new()
	caixa.size = tamanho
	_malha(pai, caixa, cor, onde)


func _malha(pai: Node3D, malha: Mesh, cor: Color, onde: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = malha
	var tinta := StandardMaterial3D.new()
	tinta.albedo_color = cor
	tinta.roughness = 0.5
	m.material_override = tinta
	m.position = onde
	m.layers = CAMADA
	pai.add_child(m)
	return m
