class_name TelaRecado
extends TelaDaSala
## O seu recado no quadro negro da sala.

const MAXIMO := 70
var _campo: LineEdit


func _init(estado: Estado) -> void:
	super(estado, "Recado no quadro negro", 460)
	_campo = Ui.campo(e.recado(), "Ex.: Entregar a loja até sexta")
	_campo.max_length = MAXIMO
	_campo.text_submitted.connect(func(_t: String) -> void: _guardar(_campo.text))
	corpo.add_child(_campo)
	corpo.add_child(Ui.paragrafo("Fica escrito no quadro desta sala. Quando a cota grátis acaba, o aviso aparece no lugar até ela voltar.", 14, Ui.SUAVE))
	pe.add_child(Ui.botao("Apagar", _guardar.bind("")))
	pe.add_child(Ui.botao("Escrever no quadro", func() -> void: _guardar(_campo.text), "destaque"))


func _guardar(texto: String) -> void:
	if await e.escrever_recado(texto.strip_edges()):
		if is_inside_tree():
			fechar()
	elif is_inside_tree():
		falhar(e.aviso)
