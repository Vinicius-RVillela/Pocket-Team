class_name Estacao
## A estação do ano, pela data do computador e pelo lado do mundo em que ele está.

const NOMES := ["primavera", "verao", "outono", "inverno"]
## folhas, mistura, grama na raiz e na ponta, chão, o que cai e de que cor
const JEITOS := {
	"primavera": {"folhas": Color("6fbf4a"), "tingir": 0.3, "raiz": Color("70b552"), "ponta": Color("b9ea72"), "chao": Color("6fae52"), "cai": Color("ffb3cf"), "quantos": 90},
	"verao": {"folhas": Color("3f9e45"), "tingir": 0.0, "raiz": Color("75b357"), "ponta": Color("b3e675"), "chao": Color("6fae52"), "cai": Color.TRANSPARENT, "quantos": 0},
	"outono": {"folhas": Color("d9822b"), "tingir": 0.85, "raiz": Color("9a9040"), "ponta": Color("e0c062"), "chao": Color("8d8a45"), "cai": Color("e8761f"), "quantos": 110},
	"inverno": {"folhas": Color("7f9a88"), "tingir": 0.6, "raiz": Color("9db8b4"), "ponta": Color("eef5f4"), "chao": Color("c3d3d4"), "cai": Color("ffffff"), "quantos": 260},
}


## Sul ou norte: pela latitude da cidade escolhida; sem ela, pelo fuso horário (a oeste
## do meridiano, entre -2 e -5 horas, é quase sempre o Brasil ou vizinhos do sul).
static func no_sul(lat: Variant) -> bool:
	if lat != null:
		return float(lat) < 0
	var fuso := int(Time.get_time_zone_from_system().bias) / 60
	return fuso <= -2 and fuso >= -4


## Os testes escolhem outra data com EQUIPE_CLAUDIO_DATA=04-15.
static func de(lat: Variant = null, mes := 0, dia := 0) -> String:
	if mes == 0:
		var t := OS.get_environment("EQUIPE_CLAUDIO_DATA")
		var d := Time.get_date_dict_from_system()
		mes = int(t.get_slice("-", 0)) if t else int(d.month)
		dia = int(t.get_slice("-", 1)) if t else int(d.day)
	var n := mes * 100 + dia
	var i := 3 if n >= 1221 or n < 320 else (0 if n < 621 else (1 if n < 922 else 2))
	if no_sul(lat):
		i = (i + 2) % 4
	return NOMES[i]
