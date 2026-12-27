class_name Premios
extends RefCounted
## O que os jogos da pausa liberam. Cada vitória vale 1, 2 ou 3 pontos, pela dificuldade.

## [chave, pontos para liberar, nome], do primeiro ao último.
const LISTA := [["chapeu:11", 3, "Chapéu de palha"], ["m_banco", 6, "Banco estofado"], ["chapeu:14", 10, "Chapéu de elfo"], ["m_banqueta", 15, "Banqueta alta"],
	["rosto:4", 20, "Óculos dourados"], ["m_frigobar", 26, "Frigobar"], ["chapeu:13", 32, "Capelo de formatura"], ["m_mesa_redonda", 40, "Mesa redonda"],
	["chapeu:12", 48, "Cartola"], ["m_beliche", 60, "Beliche"]]


## Quantos pontos faltam para usar isto; 0 se já pode (ou nunca foi prêmio).
static func faltam(chave: String, pontos: int) -> int:
	for p: Array in LISTA:
		if p[0] == chave:
			return maxi(p[1] - pontos, 0)
	return 0


static func proximo(pontos: int) -> Array:
	for p: Array in LISTA:
		if p[1] > pontos:
			return p
	return []


## Os nomes do que se ganhou ao ir de `antes` para `depois` pontos.
static func liberados(antes: int, depois: int) -> Array:
	return LISTA.filter(func(p: Array) -> bool: return p[1] > antes and p[1] <= depois).map(func(p: Array) -> String: return p[2])
