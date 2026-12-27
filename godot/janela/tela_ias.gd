class_name TelaIas
extends Dialogo
## Conectar as outras IAs da pessoa. Cada uma entra pela página oficial dela, e o programa não vê a senha.

var e: Estado
var _lista := Ui.coluna([], 12)
var _antes := 0


func _init(estado: Estado) -> void:
	super("Contas de IA", 720)
	e = estado
	corpo.add_child(Ui.paragrafo("Conecte as contas que você já tem e use cada IA como um agente da equipe. Você entra na página oficial de cada empresa, e o programa não vê nem guarda a sua senha.", 15))
	corpo.add_child(_lista)
	_lista.add_child(Ui.paragrafo("Conferindo…"))
	corpo.add_child(Ui.paragrafo("Esses agentes leem a pasta da sala e escrevem entregas, mas não mudam arquivos nem rodam comandos. O que eles leem vai para a empresa da IA, por isso não entram em salas privadas.", 13, Ui.SUAVE))
	pe.add_child(Ui.botao("Conferir de novo", _ler, "Leve", "Depois de instalar um programa"))
	pe.add_child(Ui.botao("Fechar", fechar))
	e.mudou.connect(_mostrar)
	ready.connect(_ler)


func _ler() -> void:
	if not await e.ler_ias() and is_inside_tree():
		falhar(e.aviso)
		e.aviso = ""


func _mostrar() -> void:
	var agora := hash([e.ias, e.entrando_na_ia, e.erro_da_ia])
	if agora == _antes or e.ias.is_empty():
		return
	_antes = agora
	Ui.limpar(_lista)
	for i: Dictionary in e.ias:
		_lista.add_child(TelaDaSala.quadradinho(_cartao(i), Ui.LILAS if i.ligada else Ui.PAPEL))


func _cartao(i: Dictionary) -> Control:
	var pronta: bool = i.ligada and i.instalada
	var cor := Ui.VERDE if pronta else Color("8a5a00")
	var c := Ui.coluna([Ui.linha([Ui.bolinha(cor, 6), Ui.rotulo(i.nome, 17, 800), Ui.esticar(Ui.rotulo(i.empresa, 14, 500, Ui.SUAVE)),
		Ui.rotulo("Conectada" if pronta else ("Falta entrar" if i.instalada else "Falta instalar"), 14, 700, cor)], 9),
		Ui.paragrafo(i.conta, 14), Ui.paragrafo(i.aviso, 13, Ui.SUAVE)], 4)
	if e.erro_da_ia.get(i.id):
		c.add_child(Ui.paragrafo(e.erro_da_ia[i.id], 14, Ui.TOMATE, 650))
	if not i.instalada:
		c.add_child(Ui.paragrafo("Falta o programa oficial do %s. Para instalar, rode no terminal:" % i.nome, 13, Ui.SUAVE))
		c.add_child(Ui.linha([Ui.texto_livre(i.instalar, 13, Ui.TINTA, 0), Ui.botao("Copiar", func() -> void: DisplayServer.clipboard_set(i.instalar), "Leve", "Copiar o comando do " + i.nome),
			Ui.botao("Página oficial", func() -> void: e.programa.pedir("POST", "/v1/ias/%s/pagina" % i.id), "Leve", "Abrir a página do " + i.nome)]))
	elif pronta:
		c.add_child(Ui.linha([Ui.esticar(Ui.paragrafo("Já dá para escolher %s ao criar ou editar um agente." % i.nome, 13, Ui.SUAVE)),
			Ui.botao("Desligar daqui", func() -> void: e.desligar_ia(i.id), "Leve", "A equipe para de usar o %s. A sua conta continua aberta no programa oficial" % i.nome)]))
	else:
		var b := Ui.botao("Esperando você entrar…" if e.entrando_na_ia == i.id else "Entrar", func() -> void: e.entrar_na_ia(i.id), "Verde", "Entrar no %s pela página oficial" % i.nome)
		b.disabled = not e.entrando_na_ia.is_empty()
		c.add_child(Ui.linha([Ui.esticar(Ui.paragrafo("Abre um terminal e o navegador.", 13, Ui.SUAVE)), b]))
	return c
