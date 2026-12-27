class_name TelaDaSala
extends Dialogo
## Base das ferramentas de uma sala: pedidos ao programa com o erro mostrado aqui dentro.

var e: Estado
var _sala: int


func _init(estado: Estado, titulo: String, largura: float) -> void:
	super(titulo, largura)
	e = estado
	_sala = e.projeto.id


## Faz o pedido e mostra o erro, menos os códigos que a tela trata. Nulo se a tela fechou.
func pedir(metodo: String, resto: String, dados: Variant = null, trata: Array = [], prazo := 60.0) -> Programa.Resposta:
	var r := await e.programa.pedir(metodo, resto if resto.begins_with("/") else "/v1/projetos/%d/%s" % [_sala, resto], dados, prazo)
	if not is_inside_tree():
		return null
	falhar("" if r.codigo in trata else r.erro)
	return r


## Verdadeiro, com a explicação na tela, se a sala não tem pasta de trabalho.
func sem_pasta() -> bool:
	if e.projeto.get("pasta"):
		return false
	corpo.add_child(Ui.paragrafo("Esta sala ainda não tem uma pasta de trabalho. Escolha uma em Personalizar, na aba Ajustes, e volte aqui.", 15, Ui.TINTA, 650))
	return true


static func quadradinho(filho: Control, cor := Ui.LILAS) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.caixa(cor, 12, Vector2(13, 9)))
	p.add_child(filho)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return p


## Um arquivo que mudou, com as linhas de antes e de depois ao clicar. `ler` devolve a resposta.
static func arquivo(x: Dictionary, conta: String, ler: Callable, antes: Control = null) -> Control:
	var nome := Ui.paragrafo(str(x.caminho), 14, Ui.TINTA, 600)
	nome.autowrap_mode = TextServer.AUTOWRAP_OFF
	nome.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nome.tooltip_text = x.caminho
	nome.mouse_filter = Control.MOUSE_FILTER_STOP
	var dentro := Ui.coluna([], 6)
	dentro.visible = false
	var ver := Ui.botao("Ver", func() -> void: pass, "Leve", "Ver o que mudou em " + str(x.caminho).get_file())
	ver.pressed.connect(func() -> void:
		dentro.visible = not dentro.visible
		ver.text = "Esconder" if dentro.visible else "Ver"
		if dentro.visible and dentro.get_child_count() == 0:
			var r: Programa.Resposta = await ler.call()
			if r and r.certo() and is_instance_valid(dentro) and dentro.get_child_count() == 0:
				TelaMudancas.diferencas(dentro, r.dados))
	var l := Ui.linha([Ui.esticar(Ui.coluna([nome, Ui.paragrafo(conta, 13, Ui.SUAVE)], 0)), ver], 6)
	if antes:
		l.add_child(antes)
		l.move_child(antes, 0)
	return Ui.coluna([l, dentro], 4)
