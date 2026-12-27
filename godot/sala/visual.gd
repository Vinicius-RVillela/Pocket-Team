class_name Visual
## O jeito de um boneco, guardado junto com o agente. As listas só crescem no fim:
## o que fica guardado é a posição.

const ARMARIO := {
	"peca": ["Moletom", "Camiseta", "Avental de chef", "Terno", "Macacão", "Jaqueta",
		"Armadura", "Túnica de mago", "Roupa de patrulheiro", "Capuz de ladino", "Roupa de bárbaro", "Sobretudo de detetive"],
	"chapeu": ["", "Boné", "Chapéu de chef", "Gorro", "Fone", "Capacete", "Coroa", "Elmo", "Chapéu de mago", "Gorro de urso", "Chapéu de detetive", "Chapéu de palha", "Cartola", "Capelo de formatura", "Chapéu de elfo"],
	"rosto": ["", "Óculos", "Óculos escuros", "Bigode", "Óculos dourados"],
	"costas": ["", "Mochila", "Capa", "Aljava"],
}
const ESTILOS := ["Curto", "Espetado", "Coque", "Cacheado", "Comprido", "Rabo de cavalo"]
const CORES: Array[Color] = [Color("f2542d"), Color("2e86de"), Color("2fa36b"), Color("f9b22e"),
	Color("9b5de5"), Color("e84a8a"), Color("18a5a7"), Color("8d5b3e")]
const NOMES_DAS_CORES := ["laranja", "azul", "verde", "amarelo", "roxo", "rosa", "turquesa", "marrom"]
const PELES: Array[Color] = [Color("ffdcc0"), Color("f6c9a0"), Color("e2a272"), Color("b87848"), Color("8a5535"), Color("6b4028")]
const CABELOS: Array[Color] = [Color("4a2e1e"), Color("241d30"), Color("7a4526"), Color("c96f2b"),
	Color("e9c46a"), Color("b9b4c4"), Color("5b3a78"), Color("e84a8a")]
## Calça que combina com cada fantasia.
const _CALCAS := {6: Color("8c93ab"), 7: Color("4c3f86"), 8: Color("6f4c33"), 9: Color("3d3a55"), 10: Color("7a5237"), 11: Color("4a4038")}

const OLHOS_VERDES := Color("2fae62")

var v := {}
var estagiario := false
## É um agente do Muse: pode ser o fantasma ou a menina, conforme `v.fantasma`.
var muse := false


## Quem nunca foi personalizado ganha um jeito próprio pelo número.
static func de(agente: Dictionary) -> Visual:
	var g = agente.get("aparencia")
	var guardado: Dictionary = g if g is Dictionary else {}
	var id := int(agente.id)
	var ler := func(c: String, padrao: int, total: int) -> int:
		var x = guardado.get(c)
		return absi(int(x) if x is float or x is int else padrao) % total
	var estilo: int = ler.call("estilo", id, ESTILOS.size())
	var chapeu := 0
	var rosto := 0
	if not guardado.has("chapeu"):
		# Antes do armário, boné e fone eram penteados.
		rosto = 1 if guardado.get("oculos", id % 4 == 3) else 0
		if estilo == 1 or estilo == 5:
			chapeu = 1 if estilo == 1 else 4
			estilo = 0
	var r := Visual.new()
	r.muse = str(agente.get("modelo", "")).begins_with("muse:")
	r.v = {
		"roupa": ler.call("roupa", id, CORES.size()),
		"pele": ler.call("pele", id * 3 + 1, PELES.size()),
		"cabelo": ler.call("cabelo", id * 2 % 5, CABELOS.size()),
		"estilo": estilo,
		"peca": ler.call("peca", id % 6 if guardado.is_empty() else 0, ARMARIO.peca.size()),
		"chapeu": ler.call("chapeu", chapeu, ARMARIO.chapeu.size()),
		"rosto": ler.call("rosto", rosto, ARMARIO.rosto.size()),
		"costas": ler.call("costas", 0, ARMARIO.costas.size()),
		"fantasma": ler.call("fantasma", 1, 2),
	}
	# O estagiário usa o uniforme verde até passar na prova.
	if str(agente.get("papel", "")) == "estagiario":
		r.estagiario = true
		r.v.roupa = 2
		r.v.peca = 0
	return r


func com(campo: String, valor: int) -> Visual:
	var r := Visual.new()
	r.muse = muse
	r.v = v.duplicate()
	r.v[campo] = valor
	return r


func do_muse(sim: bool) -> Visual:
	var r := com("fantasma", v.fantasma)
	r.estagiario = estagiario
	r.muse = sim
	return r


## O fantasma não veste nada por enquanto, mas as roupas dele continuam guardadas.
func fantasma() -> bool:
	return muse and v.fantasma == 1


## Muda sempre que o desenho muda.
func chave() -> Array:
	return [muse, v]


func cor() -> Color:
	return CORES[v.roupa]


## Em palavras, para o próprio agente saber como está vestido.
func descricao() -> String:
	if fantasma():
		return "um fantasma que flutua, sem roupa nenhuma"
	var l: Array[String] = [ARMARIO.peca[v.peca].to_lower()]
	if v.peca < 6:
		l[0] += " " + NOMES_DAS_CORES[v.roupa]
	for c in ["chapeu", "rosto", "costas"]:
		if v[c] > 0:
			l.append(ARMARIO[c][v[c]].to_lower())
	return ", ".join(l)


func tintas() -> Dictionary:
	var noite := Color("2b2340")
	var pele := PELES[v.pele]
	var c := cor()
	if fantasma():
		return {"fantasma": Color("f3f0ff").lerp(c, 0.13), "rubor": Color("ff9db4")}
	var barra := c.lerp(noite, 0.28)
	# Terno e macacão são conjuntos: a calça acompanha.
	var calca: Color = _CALCAS.get(v.peca, barra if v.peca == 3 else (c if v.peca == 4 else Color("414b78")))
	var t := {
		"pele": pele,
		"sombra": pele.lerp(Color("b03a2e"), 0.22),
		"rubor": pele.lerp(Color("ff5d6c"), 0.4),
		"cabelo": CABELOS[v.cabelo],
		"roupa": c,
		"barra": barra,
		"alca": barra,
		"punho": pele if v.peca == 1 else (calca if v.peca > 5 else barra),
		"manga": Color.WHITE if v.peca == 4 else c,
		"calca": calca,
		"tenis": c.lerp(noite, 0.12),
	}
	if muse:
		t.iris = OLHOS_VERDES
		# No cabelo já claro, a mecha quase branca é a que aparece.
		t.luzes = Color("fffaf0") if v.cabelo in [4, 5] else CABELOS[v.cabelo].lerp(Color("ffdf9e"), 0.62)
	return t


## As peças de malha que formam este boneco: [osso, nome].
func partes() -> Array:
	var rosto := [[2, "olhos"], [3, "olhos_fechados"], [4, "olhos_felizes"], [5, "boca"], [6, "boca_aberta"]]
	if fantasma():
		return rosto + [[0, "fantasma"], [1, "fantasma_rosto"], [7, "fantasma_braco"], [8, "fantasma_braco"], [9, "fantasma_mao"], [10, "fantasma_mao"]]
	var p: int = v.peca
	# Fone, coroa e chapéu de mago não achatam o cabelo.
	var coberto: bool = v.chapeu > 0 and v.chapeu not in [4, 6, 8]
	# O espetado e o coque furariam o chapéu de mago: por baixo dele vira o curto.
	var estilo: int = 0 if v.chapeu == 8 and v.estilo in [1, 2] else v.estilo
	var l := [[0, "roupa_%d" % p], [1, "cabeca"], [15, "sobrancelhas"], [1, "cabelo_%d%s" % [estilo, "_baixo" if coberto else ""]]] + rosto
	if v.costas > 0:
		l.append([0, "costas_%d" % v.costas])
	if v.chapeu > 0:
		l.append([1, "chapeu_%d" % v.chapeu])
	if v.rosto > 0:
		l.append([1, "rosto_%d" % v.rosto])
	var braco := "braco_%d" % p if p > 5 else ("braco_curto" if p == 1 else "braco_longo")
	for i in 2:
		l.append_array([[7 + i, braco], [9 + i, "mao_e" if i == 0 else "mao_d"], [11 + i, "perna"], [13 + i, "pe_%d" % p if p > 5 else "pe"]])
	return l
