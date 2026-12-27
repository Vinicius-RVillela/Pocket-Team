class_name TelaCelulas
extends TelaDaSala
## Editar uma planilha célula por célula. O arquivo só muda quando a pessoa salva.

const EXTENSOES := ["xlsx", "xlsm", "csv", "tsv"]
const POR_VEZ := 25
var _material: Dictionary
var _aba := ""
var _celulas: Array = []
## "linha,coluna" → o texto novo.
var _mudou := {}
var _inicio := 0
var _grade := GridContainer.new()
var _janela := ScrollContainer.new()
var _abas := Ui.fluxo([])
var _onde := Ui.rotulo("", 13, 600, Ui.SUAVE)
var _estado := Ui.paragrafo("", 14, Ui.SUAVE, 600)
var _copia: Button
var _original: Button


func _init(estado: Estado, material: Dictionary) -> void:
	super(estado, "Editar planilha", 920)
	_material = material
	corpo.add_child(Ui.paragrafo(material.titulo, 17, Ui.TINTA, 800))
	corpo.add_child(_abas)
	_grade.add_theme_constant_override("h_separation", 2)
	_grade.add_theme_constant_override("v_separation", 2)
	_janela.custom_minimum_size.y = 320
	_janela.add_child(_grade)
	corpo.add_child(_janela)
	corpo.add_child(Ui.linha([Ui.botao("‹ Linhas antes", _virar.bind(-POR_VEZ), "Leve"), Ui.esticar(_onde), Ui.botao("Linhas depois ›", _virar.bind(POR_VEZ), "Leve")], 8))
	corpo.add_child(_estado)
	_copia = Ui.botao("Salvar uma cópia", salvar.bind(false), "Verde", "Cria um arquivo \"(editado)\" ao lado; o original não muda")
	_original = Ui.botao("Salvar no original", _trocar_original, "Leve", "Grava no próprio arquivo, guardando antes uma cópia \"(antes)\"")
	pe.add_child(_copia)
	pe.add_child(_original)
	pe.add_child(Ui.botao("Fechar", fechar))
	_ler()


static func serve(m: Dictionary) -> bool:
	return m.tipo == "arquivo" and str(m.origem).get_extension().to_lower() in EXTENSOES


func _ler() -> void:
	var r := await pedir("POST", "/v1/materiais/%d/celulas" % _material.id, {"aba": _aba} if _aba else {})
	if not r or not r.certo():
		return
	_aba = r.dados.aba
	_celulas = r.dados.celulas
	_mudou.clear()
	_inicio = 0
	Ui.limpar(_abas)
	if r.dados.abas.size() > 1:
		for a: String in r.dados.abas:
			_abas.add_child(Ui.chip(a, a == _aba, _ir_para.bind(a)))
	if r.dados.cortada:
		_estado.text = "Planilha grande: aqui aparecem as primeiras 200 linhas e 26 colunas. O resto fica como está."
	_mostrar()


func _ir_para(aba: String) -> void:
	if not _mudou.is_empty() and not await Dialogo.confirmar(get_parent(), "Trocar de aba?", "O que você mudou nesta aba ainda não foi salvo e será perdido.", "Trocar"):
		return
	_aba = aba
	_ler()


func _virar(quanto: int) -> void:
	_inicio = clampi(_inicio + quanto, 0, maxi(_celulas.size() - POR_VEZ, 0))
	_mostrar()


static func _letra(n: int) -> String:
	return String.chr(65 + n)


func _mostrar() -> void:
	Ui.limpar(_grade)
	if _celulas.is_empty():
		return
	var colunas: int = _celulas[0].size()
	_grade.columns = colunas + 1
	_grade.add_child(Control.new())
	for c in colunas:
		var t := Ui.rotulo(_letra(c), 12, 700, Ui.SUAVE)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_grade.add_child(t)
	var fim := mini(_inicio + POR_VEZ, _celulas.size())
	for l in range(_inicio, fim):
		_grade.add_child(Ui.rotulo(str(l + 1), 12, 700, Ui.SUAVE))
		for c in colunas:
			var x: Dictionary = _celulas[l][c]
			var chave := "%d,%d" % [l, c]
			var campo := LineEdit.new()
			campo.custom_minimum_size.x = 118
			campo.text = _mudou.get(chave, x.t)
			if x.has("f"):
				campo.editable = false
				campo.tooltip_text = "Conta: =%s. Mude as células que ela usa." % x.f
			else:
				campo.text_changed.connect(escrever.bind(l, c))
			_grade.add_child(campo)
	_onde.text = "Linhas %d a %d de %d" % [_inicio + 1, fim, _celulas.size()]
	_acender()


## Anota o que a pessoa digitou. Voltar ao texto de antes desfaz a anotação.
func escrever(texto: String, l: int, c: int) -> void:
	var chave := "%d,%d" % [l, c]
	if texto == str(_celulas[l][c].t):
		_mudou.erase(chave)
	else:
		_mudou[chave] = texto
	_acender()


func _acender() -> void:
	_copia.disabled = _mudou.is_empty()
	_original.disabled = _mudou.is_empty()
	if not _mudou.is_empty():
		_estado.text = "1 célula mudada." if _mudou.size() == 1 else "%d células mudadas." % _mudou.size()


func _trocar_original() -> void:
	if await Dialogo.confirmar(get_parent(), "Salvar no próprio arquivo?", "Antes, uma cópia com \"(antes)\" no nome fica na mesma pasta.", "Salvar"):
		salvar(true)


func salvar(substituir: bool) -> void:
	var mudancas := []
	for chave: String in _mudou:
		var p := chave.split(",")
		mudancas.append({"linha": int(p[0]), "coluna": int(p[1]), "valor": _mudou[chave]})
	var r := await pedir("POST", "/v1/materiais/%d/editar" % _material.id, {"aba": _aba, "mudancas": mudancas, "substituir": substituir})
	if not r or not r.certo():
		return
	if substituir:
		await _ler()
	else:
		_mudou.clear()
		_copia.disabled = true
		_original.disabled = true
	_estado.text = "Salvo em %s" % r.dados.caminho
