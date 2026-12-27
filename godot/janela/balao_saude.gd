class_name BalaoSaude
extends PanelContainer
## O que o agente leu na caixa de primeiros socorros: a saúde do notebook.

signal fechou

const CORES := {"bom": Ui.VERDE, "atencao": Ui.AMARELO, "ruim": Ui.TOMATE}
var _linhas := Ui.coluna([], 5)
var _titulo := Ui.paragrafo("", 16, Ui.TINTA, 800)
var _frase := Ui.paragrafo("Abrindo a caixa…", 14, Ui.SUAVE)
var medidas: Array = []


func _init(quem: String) -> void:
	add_theme_stylebox_override("panel", Ui.cartao_estilo(Ui.PAPEL, Vector2(16, 12)))
	custom_minimum_size.x = 430
	_titulo.text = quem
	var x := Ui.fechar(fechar, "Fechar a caixa de primeiros socorros")
	add_child(Ui.coluna([Ui.linha([Ui.esticar(Ui.coluna([_titulo, _frase], 0)), x]), _linhas], 8))


func mostrar(l: Array) -> void:
	medidas = l
	var ruins := l.filter(func(m: Dictionary) -> bool: return m.estado == "ruim").size()
	var atencao := l.filter(func(m: Dictionary) -> bool: return m.estado == "atencao").size()
	_frase.text = "O notebook está bem. Tudo certo por aqui." if ruins + atencao == 0 else ("Tem coisa séria para resolver." if ruins else ("1 coisa pede atenção." if atencao == 1 else "%d coisas pedem atenção." % atencao))
	Ui.limpar(_linhas)
	for m: Dictionary in l:
		_juntar(m)


func _juntar(m: Dictionary) -> void:
	var n := Ui.rotulo(m.nome, 14, 650)
	n.custom_minimum_size.x = 162
	var c := Ui.coluna([Ui.paragrafo(m.valor, 14)], 0)
	if m.get("dica") and m.estado != "bom":
		c.add_child(Ui.paragrafo(Estado.curto(m.dica, 90), 13, Ui.SUAVE))
	_linhas.add_child(Ui.linha([Ui.bolinha(CORES.get(m.estado, Ui.SUAVE), 6), n, Ui.esticar(c)], 8))


## As atualizações do sistema demoram mais: chegam depois.
func esperar(nome: String) -> Control:
	var l := Ui.linha([Ui.bolinha(Ui.LILAS, 6), Ui.rotulo(nome, 14, 650), Ui.esticar(Ui.paragrafo("Conferindo…", 14, Ui.SUAVE))], 8)
	(l.get_child(1) as Label).custom_minimum_size.x = 162
	_linhas.add_child(l)
	return l


func trocar(l: Control, m: Dictionary) -> void:
	if is_instance_valid(l):
		l.queue_free()
		medidas.append(m)
		_juntar(m)


func falhar(erro: String) -> void:
	_frase.text = "Não consegui ler a saúde do notebook. " + erro


func fechar() -> void:
	fechou.emit()
	queue_free()


## Perto de `ponto`, sem sair da tela.
func perto_de(ponto: Vector2, tela: Vector2) -> void:
	size = Vector2.ZERO
	var p := ponto + Vector2(-size.x - 46, -60)
	if p.x < 16:
		p.x = ponto.x + 46
	position = Vector2(clampf(p.x, 16, maxf(16, tela.x - size.x - 16)), clampf(p.y, 16, maxf(16, tela.y - size.y - 24)))
