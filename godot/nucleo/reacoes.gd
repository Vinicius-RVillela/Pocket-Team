class_name Reacoes
## O que os agentes acham da decoração. As falas nascem aqui, sem gastar pedido nenhum.

const PAREDES := ["azul", "verde", "lilás", "laranja", "roxa", "amarela", "grafite", "coral", "verde-petróleo", "sálvia", "pêssego", "azul-clara", "violeta", "creme"]
const _NOVA := ["Olha só, chegou: %s! Adorei.", "%s? Agora sim, isto parece uma casa.", "Já quero usar: %s!", "Que ideia boa: %s.", "%s ficou bem nesse canto."]
const _TIRADA := ["Ué, cadê isto: %s? Eu gostava.", "Vou sentir falta de uma coisa: %s.", "Adeus, %s. Foi bom enquanto durou.", "%s já estava na hora de trocar mesmo."]
const _PAREDE := ["Parede %s! A sala ficou mais alegre.", "Gostei da parede %s. Descansa a vista.", "Parede %s? Ousado. Aprovei.", "Com a parede %s até o café fica melhor."]
const _PISO := ["Piso novo! Dá até pena de pisar.", "Esse piso combina com a parede.", "Alguém encerou? Dá para ver o meu reflexo."]
const _SOFA := ["O sofá mudou de cor! Vou testar.", "Essa cor de sofá ficou ótima."]
const _MAIOR := ["Quanto espaço! Dá para correr aqui.", "A sala cresceu! Falta encher de coisa boa."]
const _MENOR := ["Ficou mais aconchegante.", "Apertou um pouco, mas a gente se ajeita."]
## Quando falta algo deste grupo na sala: [peças, o que dizem].
const _FALTA := [
	[["planta_grande", "planta_mesa", "cacto"], "Falta um verde aqui. Que tal: %s?"],
	[["tv_moderna", "tv_antiga"], "Nas pausas eu veria um filme. Que tal: %s?"],
	[["cafe"], "Eu renderia mais com isto por perto: %s."],
	[["poltrona", "poltrona_relax", "poltrona_design", "banquinho"], "Queria um canto para sentar. Que tal: %s?"],
	[["caixa_de_som", "radio"], "Uma música ia bem. Que tal: %s?"],
	[["tapete_redondo", "tapete_retangular", "tapete_quadrado", "tapete_macio"], "O chão está meio vazio. Que tal: %s?"],
	[["estante_larga", "estante_alta", "mesa_centro"], "Tenho livros sem lugar. Que tal: %s?"],
	[["abajur_redondo", "abajur_quadrado"], "De noite falta uma luz. Que tal: %s?"],
	[["urso"], "Não ria, mas eu queria um abraço às vezes: %s."],
	[["cama"], "Um cochilo de dez minutos muda o dia. Que tal: %s?"],
]


static func _numero(a: Dictionary, campo: String, padrao := 0) -> int:
	var v: Variant = a.get(campo, padrao)
	return int(v) if v is int or v is float else padrao


## O que mudou entre duas aparências da sala.
static func diferencas(antes: Dictionary, depois: Dictionary) -> Dictionary:
	var a := Decoracao.postas(antes)
	var b := Decoracao.postas(depois)
	var d := {"novas": [], "tiradas": [], "parede": -1, "piso": false, "sofa": false, "tamanho": _numero(depois, "tamanho") - _numero(antes, "tamanho")}
	for v: String in b:
		if a.get(v) != b[v]:
			d.novas.append([v, b[v]])
	for v: String in a:
		if a[v] != b.get(v) and a[v] not in b.values():
			d.tiradas.append([v, a[v]])
	if _numero(antes, "parede") != _numero(depois, "parede"):
		d.parede = _numero(depois, "parede") % PAREDES.size()
	_comparar_obra(antes.get("planta"), depois.get("planta"), d)
	d.piso = d.piso or _numero(antes, "piso") != _numero(depois, "piso")
	d.sofa = _numero(antes, "sofa", 4) != _numero(depois, "sofa", 4)
	return d


## Uma obra conta como sala maior ou menor, e a tinta nova numa parede só também é assunto.
static func _comparar_obra(antes: Variant, depois: Variant, d: Dictionary) -> void:
	if antes == depois:
		return
	var a := Planta.new(antes, 11.2)
	var b := Planta.new(depois, 11.2)
	if absf(a.area() - b.area()) > 0.9 and d.tamanho == 0:
		d.tamanho = signi(int(b.area() - a.area()))
	d.piso = b.pisos.hash() != a.pisos.hash() and not b.pisos.is_empty()
	if d.parede < 0:
		for k: Vector3i in b.paredes:
			if a.paredes.get(k) != b.paredes[k]:
				d.parede = b.paredes[k] % PAREDES.size()


static func mudou_algo(d: Dictionary) -> bool:
	return not d.novas.is_empty() or not d.tiradas.is_empty() or d.parede >= 0 or d.piso or d.sofa or d.tamanho != 0


## Falas para o que mudou: [texto, vaga para onde olhar ou vazio]. As mais importantes primeiro.
static func falas(d: Dictionary, g: RandomNumberGenerator) -> Array:
	var l := []
	var uma := func(opcoes: Array) -> String: return opcoes[g.randi() % opcoes.size()]
	for n: Array in d.novas:
		l.append([_maiuscula(uma.call(_NOVA) % Decoracao.nome_na_frase(n[1])), n[0]])
	if d.parede >= 0:
		l.insert(mini(1, l.size()), [uma.call(_PAREDE) % PAREDES[d.parede], ""])
	for n: Array in d.tiradas:
		l.insert(mini(2, l.size()), [_maiuscula(uma.call(_TIRADA) % Decoracao.nome_na_frase(n[1])), ""])
	if d.tamanho:
		l.push_front([uma.call(_MAIOR if d.tamanho > 0 else _MENOR), ""])
	if d.piso:
		l.append([uma.call(_PISO), ""])
	if d.sofa:
		l.append([uma.call(_SOFA), "sofa"])
	return l


static func _maiuscula(t: String) -> String:
	return t.left(1).to_upper() + t.substr(1)


## A mudança contada em uma ou duas frases, para o agente que vai comentar.
static func contar(d: Dictionary) -> String:
	var l: Array[String] = []
	var nomes := func(x: Array) -> String: return ", ".join(x.map(func(n: Array) -> String: return Decoracao.nome_na_frase(n[1])))
	if d.novas:
		l.append("Chegou: %s." % nomes.call(d.novas))
	if d.tiradas:
		l.append("Saiu: %s." % nomes.call(d.tiradas))
	if d.parede >= 0:
		l.append("A parede agora é %s." % PAREDES[d.parede])
	if d.piso:
		l.append("O piso mudou de cor.")
	if d.sofa:
		l.append("O sofá mudou de cor.")
	if d.tamanho:
		l.append("A sala ficou %s." % ("maior" if d.tamanho > 0 else "menor"))
	return " ".join(l)


## Até `quantas` sugestões do que falta: {vaga, peca, texto}. Só peças do catálogo, em lugares vazios.
static func sugerir(aparencia: Dictionary, vagas: Array[Decoracao.Vaga], quantas: int, g: RandomNumberGenerator) -> Array:
	var postas := Decoracao.postas(aparencia)
	var livres := vagas.filter(func(v: Decoracao.Vaga) -> bool: return not postas.has(v.id))
	var faltam := _FALTA.filter(func(f: Array) -> bool: return not f[0].any(func(p: String) -> bool: return p in postas.values()))
	var l := []
	while l.size() < quantas and not faltam.is_empty():
		var f: Array = faltam.pop_at(g.randi() % faltam.size())
		var peca: String = f[0][g.randi() % f[0].size()]
		for v: Decoracao.Vaga in livres:
			if v.tipo == Decoracao.PECAS[peca][2]:
				livres.erase(v)
				l.append({"vaga": v.id, "peca": peca, "texto": _maiuscula(f[1] % Decoracao.nome_na_frase(peca))})
				break
	return l
