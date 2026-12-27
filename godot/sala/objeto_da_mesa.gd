class_name ObjetoDaMesa
extends Node3D
## O que o agente está fazendo, em cima da mesa dele: planilha, código, desenho, internet,
## leitura, comando ou texto.

const _EXT := {"planilha": ["xlsx", "xls", "xlsm", "csv", "tsv", "ods"], "desenho": ["png", "jpg", "jpeg", "svg", "gif", "webp", "css"],
	"codigo": ["rs", "gd", "py", "js", "ts", "tsx", "jsx", "html", "json", "toml", "yml", "yaml", "sh", "sql", "java", "c", "cpp", "go", "php"]}
var tipo := ""


## O que pôr na mesa, pelo que o agente diz estar fazendo e em que está mexendo.
static func de(agora: String, alvo: String) -> String:
	if agora.begins_with("Pesquisando") or agora.begins_with("Lendo um site") or "Firefox" in agora or "página" in agora:
		return "internet"
	if agora.begins_with("Rodando"):
		return "comando"
	var fim := alvo.get_extension().to_lower() if alvo else agora.get_extension().to_lower()
	for k: String in _EXT:
		if fim in _EXT[k]:
			return k
	if "planilha" in agora or "contas" in agora:
		return "planilha"
	if agora.begins_with("Lendo") or agora.begins_with("Procurando"):
		return "leitura"
	return "texto"


func mostrar(novo: String) -> void:
	if novo == tipo:
		return
	tipo = novo
	for f in get_children():
		f.queue_free()
	visible = not tipo.is_empty()
	match tipo:
		"planilha":
			_tela(Color("e8f6ec"))
			for i in 4:
				_por(Vector3(0.36, 0.014, 0.006), Color("1e8553"), Vector3(0, 0.09 + i * 0.065, 0.022))
				_por(Vector3(0.014, 0.26, 0.006), Color("1e8553"), Vector3(-0.15 + i * 0.1, 0.19, 0.022))
		"codigo", "comando":
			_tela(Color("1b1730"))
			for i in 5:
				var larga: float = [0.2, 0.28, 0.14, 0.24, 0.1][i]
				_por(Vector3(larga, 0.022, 0.006), Color("8cf5a8") if tipo == "comando" or i % 2 else Color("7ec8ff"), Vector3(-0.17 + larga / 2, 0.29 - i * 0.05, 0.022))
		"desenho":
			_por(Vector3(0.36, 0.03, 0.28), Color("c9955f"), Vector3(0, 0.015, 0))
			for i in 5:
				_bola(0.035, [Color("eb5757"), Color("f2c94c"), Color("2f80ed"), Color("27ae60"), Color("9b51e0")][i], Vector3(-0.12 + i * 0.06, 0.05, -0.05 + 0.04 * (i % 2)))
			_por(Vector3(0.3, 0.02, 0.02), Color("5a3b24"), Vector3(0, 0.05, 0.09))
		"internet":
			_por(Vector3(0.16, 0.02, 0.16), Color("8d86a3"), Vector3(0, 0.01, 0))
			_por(Vector3(0.025, 0.1, 0.025), Color("8d86a3"), Vector3(0, 0.06, 0))
			_bola(0.14, Color("2f80ed"), Vector3(0, 0.23, 0))
			for p: Vector3 in [Vector3(0.06, 0.28, 0.1), Vector3(-0.07, 0.2, 0.1), Vector3(0.02, 0.32, -0.04)]:
				_bola(0.055, Color("27ae60"), p)
		"leitura":
			for l: float in [-1.0, 1.0]:
				_por(Vector3(0.2, 0.03, 0.27), Color("8e3b46"), Vector3(l * 0.1, 0.02, 0), l * 0.12)
				_por(Vector3(0.18, 0.03, 0.25), Color("fdf6e3"), Vector3(l * 0.095, 0.04, 0), l * 0.12)
		"texto":
			_tela(Color("fdfcff"))
			for i in 5:
				_por(Vector3(0.3 if i < 4 else 0.17, 0.02, 0.006), Color("4b4166"), Vector3(0 if i < 4 else -0.065, 0.29 - i * 0.05, 0.022))


## Uma telinha em pé, virada para a sala.
func _tela(cor: Color) -> void:
	_por(Vector3(0.14, 0.02, 0.1), Color("3a3354"), Vector3(0, 0.01, -0.02))
	_por(Vector3(0.4, 0.3, 0.025), cor, Vector3(0, 0.19, 0))


func _por(tam: Vector3, cor: Color, onde: Vector3, giro := 0.0) -> void:
	var b := QuadroUso.bloco(tam, cor, onde, true)
	b.rotation.z = giro
	add_child(b)


func _bola(raio: float, cor: Color, onde: Vector3) -> void:
	var m := SphereMesh.new()
	m.radius = raio
	m.height = raio * 2
	m.radial_segments = 14
	m.rings = 8
	add_child(Mural._peca(m, QuadroUso.liso(cor, 0.5), onde))
