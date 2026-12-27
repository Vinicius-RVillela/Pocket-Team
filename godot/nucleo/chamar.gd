class_name Chamar
## "Ana, revise isso": descobre com quem a pessoa está falando.

const _DE := "áàâãäéèêëíìîïóòôõöúùûüçñ"
const _PARA := "aaaaaeeeeiiiiooooouuuucn"


## Minúsculas e sem acento, com o mesmo número de letras.
static func dobrar(t: String) -> String:
	t = t.to_lower()
	for i in _DE.length():
		t = t.replace(_DE[i], _PARA[i])
	return t


## {agente, resto, certo}, ou vazio. `certo` diz que a pessoa marcou o nome, com vírgula, dois-pontos ou @.
## Sem marca, pode ser só o começo da frase: quem chama pergunta antes.
static func quem(texto: String, equipe: Array[Agente]) -> Dictionary:
	var t := texto.strip_edges()
	var arroba := t.begins_with("@")
	if arroba:
		t = t.substr(1)
	var d := dobrar(t)
	var nomes := []
	for a in equipe:
		nomes.append([dobrar(a.nome.strip_edges()), a])
		var primeiro: String = nomes[-1][0].get_slice(" ", 0)
		# O primeiro nome basta, se só um da equipe se chama assim.
		if primeiro != nomes[-1][0] and equipe.filter(func(o: Agente) -> bool: return dobrar(o.nome.strip_edges()).get_slice(" ", 0) == primeiro).size() == 1:
			nomes.append([primeiro, a])
	nomes.sort_custom(func(a: Array, b: Array) -> bool: return a[0].length() > b[0].length())
	for n: Array in nomes:
		if n[0].is_empty() or not d.begins_with(n[0]):
			continue
		var depois := t.substr(n[0].length())
		var limpo := depois.strip_edges(true, false)
		var marcado := limpo.left(1) in [",", ":"] and limpo.length() > 0
		if not marcado and not depois.left(1) in [" ", "\n"]:
			continue
		var resto := (limpo.substr(1) if marcado else limpo).strip_edges()
		if resto.is_empty():
			return {}
		return {"agente": n[1], "resto": resto.left(1).to_upper() + resto.substr(1), "certo": marcado or arroba}
	return {}
