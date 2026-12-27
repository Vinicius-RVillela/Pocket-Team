class_name TelaEntrar
extends Dialogo
## Depois de atualizar, cada IA paga pede para a pessoa entrar de novo.

var e: Estado
var _tudo := Ui.coluna([], 12)
var _antes := 0


func _init(estado: Estado) -> void:
	super("Entre de novo nas suas contas", 600)
	e = estado
	corpo.add_child(Ui.paragrafo("O programa foi atualizado e as suas conversas estão aqui. A equipe volta a trabalhar quando você entrar.", 15))
	corpo.add_child(_tudo)
	corpo.add_child(Ui.paragrafo("A entrada é a oficial do Claude Code: abre um terminal e o navegador. O programa não vê a sua senha.", 14, Ui.SUAVE))
	pe.add_child(Ui.botao("Fechar", fechar, "Leve", "Dá para olhar as conversas antes de entrar"))
	e.mudou.connect(_mostrar)
	_mostrar()


func _mostrar() -> void:
	var agora := hash([e.contas, e.entrando, e.erro_da_conta, e.falta_entrar()])
	if agora == _antes:
		return
	_antes = agora
	falhar(e.erro_da_conta)
	if not e.falta_entrar():
		if is_inside_tree():
			fechar()
		return
	Ui.limpar(_tudo)
	for c: Dictionary in e.contas:
		var b := Ui.botao("Esperando você entrar…" if e.entrando else "Entrar", func() -> void: e.entrar_no_claude(), "Verde", "Entrar no " + c.nome)
		b.disabled = e.entrando
		b.visible = c.pendente
		_tudo.add_child(TelaDaSala.quadradinho(Ui.linha([Ui.esticar(Ui.coluna([Ui.paragrafo(c.nome, 17, Ui.TINTA, 800), Ui.paragrafo("Falta entrar" if c.pendente else "Pronto", 13, Ui.SUAVE)], 0)), b])))
