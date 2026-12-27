class_name Decoracao
## As trinta peças que dá para pôr na sala, onde cabem e o que os agentes fazem com elas.

## Onde cada tipo de peça cabe: sofá do canto, peça grande, peça pequena ou tapete.
enum Tipo { SOFA, GRANDE, PEQUENA, TAPETE }

const GRUPOS := ["Sofá do canto", "Descanso", "Diversão", "Estantes e armários", "Plantas e luz", "Mesas e cozinha", "Tapetes"]
## id: [nome, grupo, tipo, largura, profundidade, [o que fazem nela, ação, sentado, à frente]]
const PECAS := {
	"sofa_classico": ["Sofá clássico", 0, Tipo.SOFA, 3.26, 1.27, []],
	"sofa_lounge": ["Sofá de pés de madeira", 0, Tipo.SOFA, 2.5, 1.1, []],
	"sofa_design": ["Sofá moderno", 0, Tipo.SOFA, 2.7, 1.0, []],
	"sofa_canto": ["Sofá com chaise", 0, Tipo.SOFA, 2.25, 1.89, []],
	"poltrona": ["Poltrona", 1, Tipo.PEQUENA, 1.1, 0.9, ["descansando na poltrona", "", true, 0.12]],
	"poltrona_relax": ["Poltrona reclinável", 1, Tipo.PEQUENA, 0.95, 1.2, ["relaxando na poltrona", "", true, 0.05]],
	"poltrona_design": ["Poltrona moderna", 1, Tipo.PEQUENA, 1.25, 0.8, ["descansando na poltrona", "", true, 0.1]],
	"banquinho": ["Puff", 1, Tipo.PEQUENA, 0.85, 0.85, ["sentado no puff", "celular", true, 0.0]],
	"cama": ["Cama do cochilo", 1, Tipo.GRANDE, 1.14, 2.25, ["tirando um cochilo", "cochilar", true, 0.35]],
	"tv_moderna": ["TV grande", 2, Tipo.GRANDE, 1.9, 0.7, ["vendo TV", "tv", false, 1.35]],
	"tv_antiga": ["TV antiga", 2, Tipo.GRANDE, 1.52, 0.75, ["vendo TV", "tv", false, 1.25]],
	"caixa_de_som": ["Caixa de som", 2, Tipo.PEQUENA, 0.4, 0.4, ["dançando", "dancar", false, 0.95]],
	"radio": ["Rádio na mesinha", 2, Tipo.PEQUENA, 0.77, 0.32, ["dançando", "dancar", false, 1.0]],
	"urso": ["Ursinho de pelúcia", 2, Tipo.PEQUENA, 0.75, 0.8, ["abraçando o ursinho", "abracar", false, 0.72]],
	"estante_larga": ["Estante larga", 3, Tipo.GRANDE, 1.7, 0.6, ["lendo um livro", "ler", false, 0.85]],
	"estante_alta": ["Estante alta", 3, Tipo.PEQUENA, 0.9, 0.6, ["lendo um livro", "ler", false, 0.85]],
	"armarinho": ["Armarinho", 3, Tipo.PEQUENA, 1.0, 0.62, ["procurando no armário", "mexer", false, 0.85]],
	"cabideiro": ["Cabideiro", 3, Tipo.PEQUENA, 0.6, 0.6, []],
	"abajur_redondo": ["Abajur de chão", 4, Tipo.PEQUENA, 0.4, 0.4, []],
	"abajur_quadrado": ["Luminária de chão", 4, Tipo.PEQUENA, 0.4, 0.4, []],
	"planta_grande": ["Planta de vaso", 4, Tipo.PEQUENA, 0.6, 0.6, ["regando a planta", "regar", false, 0.85]],
	"planta_mesa": ["Plantinha na mesa", 4, Tipo.PEQUENA, 0.75, 0.4, ["regando a plantinha", "regar", false, 0.85]],
	"cacto": ["Cacto", 4, Tipo.PEQUENA, 0.43, 0.38, ["olhando o cacto", "", false, 0.95]],
	"cafe": ["Máquina de café", 5, Tipo.PEQUENA, 0.85, 0.95, ["tomando um café", "cafe", false, 1.05]],
	"mesa_centro": ["Mesa de centro", 5, Tipo.GRANDE, 1.2, 0.75, ["folheando um livro", "ler", false, 0.95]],
	"lavadora": ["Máquina de lavar", 5, Tipo.PEQUENA, 0.85, 1.0, ["esperando a roupa lavar", "", false, 1.1]],
	"banco": ["Banco estofado", 1, Tipo.PEQUENA, 0.92, 0.5, ["sentado no banco", "celular", true, 0.0]],
	"banqueta": ["Banqueta alta", 1, Tipo.PEQUENA, 0.55, 0.5, ["ao lado da banqueta", "celular", false, 0.7]],
	"beliche": ["Beliche", 1, Tipo.GRANDE, 1.14, 2.2, ["tirando um cochilo", "cochilar", true, 0.35]],
	"frigobar": ["Frigobar", 5, Tipo.PEQUENA, 0.86, 0.6, ["pegando uma bebida", "mexer", false, 0.8]],
	"mesa_redonda": ["Mesa redonda", 5, Tipo.GRANDE, 1.12, 1.28, ["folheando um livro", "ler", false, 0.95]],
	"tapete_redondo": ["Tapete redondo", 6, Tipo.TAPETE, 2.9, 2.9, []],
	"tapete_retangular": ["Tapete retangular", 6, Tipo.TAPETE, 3.7, 2.2, []],
	"tapete_quadrado": ["Tapete quadrado", 6, Tipo.TAPETE, 2.7, 2.7, []],
	"tapete_macio": ["Tapete oval", 6, Tipo.TAPETE, 3.7, 2.2, []],
}
## O que toda sala tem até a pessoa mudar.
const DE_FABRICA := {"sofa": "sofa_classico", "p1": "abajur_redondo"}
const LUZES := ["abajur_redondo", "abajur_quadrado"]


## Um lugar marcado para uma peça.
class Vaga:
	var id: String
	var tipo: Tipo
	var onde: Vector2
	var giro: float
	var nome: String
	var nivel := 0

	func _init(i: String, t: Tipo, o: Vector2, g: float, n: String) -> void:
		id = i
		tipo = t
		onde = o
		giro = g
		nome = n


## As vagas de uma sala, das que aparecem mais para as que aparecem menos. `ate` é o z da última fileira de mesas.
static func vagas(fundo: float, ate: float, recuo := 0.0) -> Array[Vaga]:
	var zf := -fundo / 2
	var fr := fundo / 2
	var l: Array[Vaga] = [
		Vaga.new("sofa", Tipo.SOFA, Vector2(7.7, 0.35), -PI / 2, "canto de descanso"),
		Vaga.new("g1", Tipo.GRANDE, Vector2(11.6, zf + 0.6), 0, "parede da ala"),
		Vaga.new("p1", Tipo.PEQUENA, Vector2(7.95, 2.75), -PI / 2, "ao lado do sofá"),
		Vaga.new("p2", Tipo.PEQUENA, Vector2(13.0 + recuo, -0.4 - (fundo - 11.2) / 4), -PI / 2, "parede da direita"),
		Vaga.new("p3", Tipo.PEQUENA, Vector2(-8.0, -2.35), PI / 2, "parede da esquerda"),
		Vaga.new("p4", Tipo.PEQUENA, Vector2(-8.0, 1.75), PI / 2, "perto da estante"),
		Vaga.new("t1", Tipo.TAPETE, Vector2(Escritorio.PEBOLIM_X, Escritorio.pebolim_z(fundo)), 0, "embaixo do pebolim"),
		Vaga.new("t2", Tipo.TAPETE, Vector2(Escritorio.DEBATE_X, fr - 2.1), 0, "embaixo da mesa de vidro"),
	]
	# Cada fileira que sobra na sala maior abre um cantinho novo.
	var k := 0
	var z := ate + 3.0
	while z < fr - 4.6:
		l.append(Vaga.new("g%d" % (2 + k * 2), Tipo.GRANDE, Vector2(-5.2, z - 0.5), 0, "cantinho %d, esquerda" % (k + 1)))
		l.append(Vaga.new("g%d" % (3 + k * 2), Tipo.GRANDE, Vector2(0.2, z - 0.5), 0, "cantinho %d, direita" % (k + 1)))
		l.append(Vaga.new("p%d" % (5 + k * 2), Tipo.PEQUENA, Vector2(-2.5, z - 0.6), 0, "cantinho %d, meio" % (k + 1)))
		l.append(Vaga.new("p%d" % (6 + k * 2), Tipo.PEQUENA, Vector2(3.0, z - 0.6), 0, "cantinho %d, corredor" % (k + 1)))
		l.append(Vaga.new("t%d" % (3 + k), Tipo.TAPETE, Vector2(-2.5, z + 0.3), 0, "cantinho %d, chão" % (k + 1)))
		z += 3.0
		k += 1
	return l


## O que o andar de cima tem até a pessoa mudar. É guardado à parte (`moveis_cima`), e "" é vaga esvaziada.
const DE_CIMA := {"c_p1": "poltrona", "c_p2": "planta_grande", "c_t1": "tapete_redondo"}


## As peças de uma sala: vaga -> peça. O que não existe mais é ignorado.
static func postas(aparencia: Dictionary) -> Dictionary:
	var m: Variant = aparencia.get("moveis")
	var l: Dictionary = m if m is Dictionary else DE_FABRICA
	var r := {}
	for v: Variant in l:
		if l[v] is String and PECAS.has(l[v]) and not str(v).begins_with("c_"):
			r[str(v)] = l[v]
	var cima: Dictionary = DE_CIMA.duplicate()
	if aparencia.get("moveis_cima") is Dictionary:
		cima.merge(aparencia.moveis_cima, true)
	for v: Variant in cima:
		if cima[v] is String and PECAS.has(cima[v]):
			r[str(v)] = cima[v]
	return r


## O nome no meio de uma frase.
static func nome_na_frase(peca: String) -> String:
	var n := nome(peca)
	return n if n.begins_with("TV") else n.left(1).to_lower() + n.substr(1)


static func nome(peca: String) -> String:
	return PECAS[peca][0]
