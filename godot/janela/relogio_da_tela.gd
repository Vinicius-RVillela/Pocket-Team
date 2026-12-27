class_name RelogioDaTela
extends PanelContainer
## A hora e o dia do notebook, no canto da sala.

const DIAS := ["domingo", "segunda-feira", "terça-feira", "quarta-feira", "quinta-feira", "sexta-feira", "sábado"]
const MESES := ["janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro"]
var _hora := Ui.rotulo("", 30, 850)
var _dia := Ui.rotulo("", 13, 600, Ui.SUAVE)
var _icone := TextureRect.new()
var _de_dia := -1
var _antes := ""
var _tempo := {}
var _graus := Ui.rotulo("", 22, 750, Ui.SUAVE)
## Nome e cor de cada tempo.
const TEMPOS := {"sol": ["céu limpo", Color("f0a500")], "nuvens": ["nublado", Color("8a93ab")], "neblina": ["neblina", Color("8a93ab")], "chuva": ["chuva", Color("3f7fc4")], "tempestade": ["tempestade", Color("5a5fa8")], "neve": ["neve", Color("5fa8d8")]}


func _init() -> void:
	add_theme_stylebox_override("panel", Ui.cartao_estilo(Ui.PAPEL, Vector2(14, 7)))
	_icone.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	size_flags_vertical = Control.SIZE_SHRINK_END
	Ui.atravessa(self)
	_graus.visible = false
	_graus.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	add_child(Ui.linha([_icone, Ui.coluna([Ui.linha([_hora, _graus], 10), _dia], -4)], 11))


static func data() -> String:
	var d := Mundo.agora()
	return "%s, %d de %s" % [DIAS[d.weekday], d.day, MESES[d.month - 1]]


static func texto() -> String:
	var d := Mundo.agora()
	return "%02d:%02d, %s" % [d.hour, d.minute, data()]


## Vazio, o desenho volta a ser só o sol ou a lua.
func mostrar_tempo(t: Dictionary) -> void:
	_tempo = t
	_graus.visible = not t.is_empty()
	if t:
		_graus.text = "%d°" % roundi(t.graus)
	_antes = ""
	_de_dia = -1


## "24 graus, chuva"
static func frase(t: Dictionary) -> String:
	return "%d graus, %s" % [roundi(t.graus), TEMPOS.get(t.tipo, ["tempo variável"])[0]]


func _process(_dt: float) -> void:
	var d := Mundo.agora()
	var t := "%02d:%02d" % [d.hour, d.minute]
	if t == _antes:
		return
	_antes = t
	_hora.text = t
	_dia.text = data()
	var sol := int(d.hour >= 6 and d.hour < 18)
	if sol != _de_dia:
		_de_dia = sol
		var tipo := str(_tempo.get("tipo", "sol"))
		if tipo != "sol" and TEMPOS.has(tipo):
			_icone.texture = Ui.icone(tipo, TEMPOS[tipo][1], 34)
			return
		_icone.texture = Ui.icone("sol" if sol else "lua", Color("f0a500") if sol else Color("6a5acd"), 34)
