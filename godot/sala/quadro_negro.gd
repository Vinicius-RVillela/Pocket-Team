class_name QuadroNegro
extends Node3D
## O quadro negro da sala, num cavalete: os seus recados, a cota grátis de hoje e o aviso
## de quando os modelos grátis param num limite.

const LARGO := 2.5
const ALTO := 1.55
const _GIZ := Color("f4f1e8")
const _GIZ_AMARELO := Color("ffd966")
var _titulo: Label3D
var _texto: Label3D
var _rodape: Label3D


func _init(onde: Vector2) -> void:
	position = Vector3(onde.x, 0, onde.y)
	var madeira := Color("a8703f")
	for l in [-1.0, 1.0]:
		add_child(QuadroUso.bloco(Vector3(0.07, 1.6, 0.07), madeira, Vector3(l * 1.05, 0.8, -0.1), true))
		add_child(QuadroUso.bloco(Vector3(0.09, 0.06, 0.6), madeira, Vector3(l * 1.05, 0.04, -0.05), true))
	var face := Node3D.new()
	face.position = Vector3(0, 1.3, 0)
	face.rotation.x = -0.35
	add_child(face)
	face.add_child(QuadroUso.bloco(Vector3(LARGO, ALTO, 0.06), madeira, Vector3(0, 0, -0.035), true))
	face.add_child(QuadroUso.bloco(Vector3(LARGO - 0.12, ALTO - 0.12, 0.02), Color("1f2b27"), Vector3.ZERO))
	face.add_child(QuadroUso.bloco(Vector3(0.14, 0.035, 0.05), _GIZ, Vector3(0.45, -ALTO / 2 + 0.05, 0.06)))
	_titulo = Mural._letreiro("", 0.32, LARGO - 0.16, _GIZ, Vector3(0, 0.51, 0.014))
	_texto = Mural._letreiro("", 0.25, LARGO - 0.16, _GIZ, Vector3(0, -0.04, 0.014))
	_texto.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	face.add_child(_titulo)
	face.add_child(_texto)
	_rodape = Mural._letreiro("", 0.2, LARGO - 0.16, _GIZ_AMARELO, Vector3(0, -0.56, 0.014))
	face.add_child(_rodape)
	escrever("")


## O aviso passa na frente do recado. `cota` vazia esconde o rodapé.
func escrever(aviso: String, recado := "", cota := {}) -> void:
	_titulo.text = "ATENÇÃO" if aviso else "Recados"
	_titulo.modulate = _GIZ_AMARELO if aviso else _GIZ
	var corpo := aviso if aviso else recado
	_texto.text = corpo if corpo else "Nenhum aviso"
	_rodape.text = "Grátis hoje: %d de %d" % [cota.restam, cota.limite] if cota else ""


func escrito() -> String:
	return _texto.text


func rodape() -> String:
	return _rodape.text
