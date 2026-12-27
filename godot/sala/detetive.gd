class_name Detetive
extends Personagem
## O detetive da casa: sobretudo, chapéu e lupa. Não é um agente da equipe e não gasta IA.
## Fica no posto da varanda, examina o que chega e leva à lixeira o que não presta.

const NUMERO := 1000000007
const JEITO := {"roupa": 7, "pele": 1, "cabelo": 0, "estilo": 0, "peca": 11, "chapeu": 10, "rosto": 3, "costas": 0}

## O que está na fila do exame agora.
var examinando := false
## Quantas coisas ele ainda vai levar à lixeira.
var levar := 0
## Para onde ele vai quando é ele quem mostra a sala.
var guiar: Mapa.Lugar
var _posto: Mapa.Lugar
var _na_lixeira: Mapa.Lugar
var _ronda: Array[Mapa.Lugar] = []
var _jogando := -1.0


static func jeito() -> Visual:
	var v := Visual.new()
	v.v = JEITO.duplicate()
	return v


func _init(varanda: Varanda, mapa: Mapa, fundo: float, inicio := Vector2.INF) -> void:
	_posto = varanda.no_posto
	_na_lixeira = varanda.na_lixeira
	var fr := fundo / 2
	for p: Array in [[Vector2(9.0, fr - 4.1), 0.4], [Vector2(0.3, fr - 3.2), -0.5], [Vector2(14.6 + varanda.position.x, fr - 3.4), 0.0], [Vector2(10.2, -fr + 1.9), PI]]:
		var l := Mapa.Lugar.new(mapa.mais_perto(p[0]), p[1], "procurando pistas")
		l.acao = "lupa"
		_ronda.append(l)
	super(NUMERO, Detetive.jeito(), _posto, inicio if inicio.is_finite() and mapa.dentro(inicio) else _posto.onde)
	destino = _posto
	_pausa = 14


func trabalhar(dt: float, mapa: Mapa, varanda: Varanda) -> void:
	posto = null
	if guiar:
		posto = guiar
		folha = false
		_jogando = -1
	elif _jogando >= 0:
		posto = _na_lixeira
		_jogando += dt
		if folha and _jogando > 0.45:
			folha = false
			varanda.jogar(meio() + Vector3(0.25, 0.5, 0.4))
		if _jogando > 1.7:
			_jogando = -1
			levar -= 1
	elif levar > 0:
		posto = _na_lixeira
		folha = true
		if not andando() and destino == _na_lixeira:
			_jogando = 0
	elif examinando:
		posto = _posto
	andar(dt, mapa, func() -> Array: return _ronda if _acaso.randi() % 2 else [_posto])


## Parado, com a lupa na mão.
func investigando() -> bool:
	return not andando() and destino != null and destino.acao == "lupa"
