class_name Agente
## Um agente da equipe e o que ele anda fazendo.

var dados: Dictionary
## Pedidos na fila ou rodando, pelo número.
var execucoes := {}
## O que já fez, do mais novo para o mais antigo: {texto, erro, hora}.
var feitos: Array[Dictionary] = []
var agora := ""
## Em que está mexendo: o arquivo, comando ou endereço da última ferramenta.
var alvo := ""
## O que ele disse sobre a roupa nova, mostrado no balão por um tempo.
var fala := ""
var comentando := false
## O comentário é sobre a sala, e não sobre a roupa.
var vendo_casa := false
## Número do colega em cuja mesa ele está, levando o parecer da revisão.
var visita := -1

var id: int:
	get: return dados.id
var nome: String:
	get: return dados.nome
var modelo: String:
	get: return dados.modelo
var coordena: bool:
	get: return dados.papel == "coordenador"


func _init(d: Dictionary) -> void:
	dados = d


func rodando() -> bool:
	return execucoes.values().any(func(e: Dictionary) -> bool: return e.estado == "rodando")


func anotar(texto: String, erro := false) -> void:
	feitos.push_front({"texto": texto, "erro": erro, "hora": Time.get_time_string_from_system().left(5)})
	if feitos.size() > 60:
		feitos.pop_back()
