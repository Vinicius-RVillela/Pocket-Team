class_name TelaChegou
extends Dialogo
## Soltaram arquivos na janela: material, exame ou lixeira?

var e: Estado
## Guarda como material da sala. Quem abre a tela é a janela principal.
var guardar: Callable
## Se houver a caixa de falar, os arquivos podem ir com o próximo pedido.
var anexar: Callable
var _caminhos := PackedStringArray()
var _nomes := Ui.paragrafo("", 15, Ui.TINTA, 600)
var _material: Button


func _init(estado: Estado, caminhos: PackedStringArray, como_material: Callable, no_pedido := Callable()) -> void:
	super("O que fazer com isto?", 560)
	e = estado
	guardar = como_material
	anexar = no_pedido
	corpo.add_child(_nomes)
	if anexar:
		corpo.add_child(_opcao("Anexar ao próximo pedido", "Vai junto com o que você escrever, e fica nos materiais da sala.", "estante", func() -> void: anexar.call(_caminhos)))
	_material = _opcao("Guardar como material da sala", "A equipe toda pode ler. Antes, o detetive confere.", "estante", func() -> void: guardar.call(_caminhos))
	corpo.add_child(_material)
	corpo.add_child(_opcao("Mandar o detetive examinar", "Ele diz se é seguro. A equipe não lê.", "escudo", func() -> void:
		var d := TelaDetetive.new(e)
		get_parent().add_child(d)
		d.receber(_caminhos)))
	corpo.add_child(_opcao("Jogar na lixeira", "Vai para a lixeira do sistema. Dá para trazer de volta.", "lixeira", func() -> void:
		var d := TelaLixeira.new(e)
		get_parent().add_child(d)
		d.receber(_caminhos)))
	pe.add_child(Ui.botao("Cancelar", fechar, "Leve"))
	receber(caminhos)


func _opcao(nome: String, sobre: String, icone: String, acao: Callable) -> Button:
	var b := Ui.botao("", func() -> void:
		acao.call()
		fechar(), "Chip", nome)
	b.custom_minimum_size.y = 62
	var i := TextureRect.new()
	i.texture = Ui.icone(icone)
	i.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	i.custom_minimum_size.x = 34
	var l := Ui.linha([i, Ui.esticar(Ui.coluna([Ui.rotulo(nome, 16, 750), Ui.rotulo(sobre, 13, 400, Ui.SUAVE)], 1))], 12)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	for c: Control in [l] + l.find_children("*", "Control", true, false):
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	return b


func receber(caminhos: PackedStringArray) -> void:
	_caminhos.append_array(caminhos)
	var n := _caminhos.size()
	_material.disabled = e.projeto.is_empty()
	_nomes.text = _caminhos[0].get_file() if n == 1 else "%s e mais %d" % [_caminhos[0].get_file(), n - 1]
