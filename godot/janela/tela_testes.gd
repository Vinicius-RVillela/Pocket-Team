class_name TelaTestes
extends Dialogo
## O comando que prova se o projeto funciona, e o resultado de cada vez que rodou.

const _NOMES := {"pendente": "Vai começar", "rodando": "Testando agora…", "passou": "Passou", "falhou": "Falhou", "erro": "Não conseguiu rodar", "parado": "Parado"}
const _CORES := {"pendente": Ui.AMARELO, "rodando": Ui.AMARELO, "passou": Ui.VERDE, "falhou": Ui.TOMATE, "erro": Ui.TOMATE, "parado": Color("cfc6e2")}
var e: Estado
var _sala: int
var _comando: LineEdit
var _sugestoes := Ui.fluxo([])
var _acao: Button
var _desligar: Button
var _lista := Ui.coluna([], 6)
var _abertas := {}
var _vez := 0
var _rodando := false


func _init(estado: Estado) -> void:
	super("Testes do projeto", 740)
	e = estado
	_sala = e.projeto.id
	corpo.add_child(Ui.paragrafo("Quando uma missão mexe em arquivos, o programa roda este comando antes de entregar. Se falhar, um agente econômico acha o motivo e a equipe conserta, até duas vezes.", 14, Ui.SUAVE))
	pe.add_child(Ui.botao("Fechar", fechar, "Leve"))
	if not e.projeto.get("pasta"):
		corpo.add_child(Ui.paragrafo("Esta sala ainda não tem uma pasta de trabalho. Escolha uma em Personalizar, na aba Ajustes, e volte aqui.", 15, Ui.TINTA, 650))
		return
	_comando = Ui.campo(str(e.projeto.get("teste_comando", "")), "Ex.: npm test")
	_comando.add_theme_font_override("font", Ui.letra(0))
	_comando.text_submitted.connect(func(_t: String) -> void: _testar())
	_desligar = Ui.botao("Não testar", _parar_de_testar, "Leve", "As missões voltam a entregar sem testar")
	corpo.add_child(Ui.com_nome("Comando que testa o projeto", Ui.linha([_comando, _desligar])))
	corpo.add_child(_sugestoes)
	corpo.add_child(Ui.paragrafo("Roda isolado: sem internet, sem ver seus documentos e só podendo gravar na pasta da sala. Para em 10 minutos. Se passar, não gasta nada do seu limite.", 13, Ui.SUAVE))
	corpo.add_child(_lista)
	_acao = Ui.botao("Testar agora", _testar)
	pe.add_child(_acao)
	e.programa.evento.connect(_chegou)
	_carregar()
	_sugerir()


func _chegou(x: Dictionary) -> void:
	if x.tipo == "teste" and x.get("projeto_id") == _sala:
		_carregar()


func _sugerir() -> void:
	var r := await e.programa.pedir("GET", "/v1/projetos/%d/testes/sugestoes" % _sala)
	if not r.certo() or not is_inside_tree():
		return
	for s: String in r.dados:
		_sugestoes.add_child(Ui.botao(s, func() -> void: _comando.text = s, "Chip", "Usar este comando"))
	if r.dados:
		var l := Ui.rotulo("Achei na pasta:", 14, 400, Ui.SUAVE)
		_sugestoes.add_child(l)
		_sugestoes.move_child(l, 0)


func _carregar() -> void:
	_vez += 1
	var vez := _vez
	var r := await e.programa.pedir("GET", "/v1/projetos/%d/testes" % _sala)
	if vez != _vez or not is_inside_tree():
		return
	if not r.certo():
		falhar(r.erro)
		return
	_rodando = r.dados.any(func(t: Dictionary) -> bool: return t.estado in ["pendente", "rodando"])
	_acao.text = "Parar o teste" if _rodando else "Testar agora"
	_acao.disabled = false
	_desligar.visible = e.projeto.get("teste_comando", "") != ""
	Ui.limpar(_lista)
	if r.dados.is_empty():
		_lista.add_child(Ui.paragrafo("Nenhum teste ainda.", 14, Ui.SUAVE))
	for t: Dictionary in r.dados:
		_lista.add_child(linha(t, _abertas))


## Um teste, com o que ele escreveu. `abertas` lembra quais a pessoa abriu.
static func linha(t: Dictionary, abertas: Dictionary) -> Control:
	var saida := Ui.texto_livre(str(t.saida).strip_edges(), 13)
	saida.add_theme_font_override("normal_font", Ui.letra(0))
	saida.visible = abertas.get(t.id, false)
	var quem := "pedido por você" if t.get("missao_id") == null else "em uma missão"
	var l := Ui.linha([Ui.bolinha(_CORES.get(t.estado, Ui.LILAS), 7), Ui.esticar(Ui.coluna([Ui.paragrafo(_NOMES.get(t.estado, t.estado), 15, Ui.TINTA, 700),
		Ui.paragrafo("%s, %s, %s" % [t.comando, Ui.quando(t.criada_em), quem], 13, Ui.SUAVE)], 0))], 10)
	if saida.text:
		var b := Ui.botao("Esconder" if saida.visible else "Ver", func() -> void: pass, "Leve", "Ver o que o teste escreveu (%s)" % str(_NOMES.get(t.estado, t.estado)).to_lower())
		b.pressed.connect(func() -> void:
			saida.visible = not saida.visible
			abertas[t.id] = saida.visible
			b.text = "Esconder" if saida.visible else "Ver")
		l.add_child(b)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.caixa(Ui.LILAS, 12, Vector2(13, 8)))
	p.add_child(Ui.coluna([l, saida], 6))
	return p


func _certo(foi: bool) -> bool:
	falhar("" if foi else e.aviso)
	if not foi:
		e.aviso = ""
	return foi


func _guardar(texto: String) -> bool:
	return e.projeto.get("teste_comando", "") == texto or _certo(await e.editar_sala({"teste_comando": texto}))


func _testar() -> void:
	if _acao.disabled:
		return
	_acao.disabled = true
	if _rodando:
		_certo(await e._fazer("POST", "/v1/projetos/%d/testes/parar" % _sala))
	else:
		var t := _comando.text.strip_edges()
		if t.is_empty():
			falhar("Escreva o comando ou escolha uma sugestão.")
		elif await _guardar(t):
			_certo(await e._fazer("POST", "/v1/projetos/%d/testes" % _sala))
	_carregar()


func _parar_de_testar() -> void:
	if await _guardar(""):
		_comando.text = ""
		_carregar()
