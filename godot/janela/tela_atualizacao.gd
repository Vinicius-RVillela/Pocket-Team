class_name TelaAtualizacao
extends Dialogo
## Procura versões nas pastas do programa e troca, sempre com uma cópia de tudo antes.

var e: Estado
var _tudo := Ui.coluna([], 12)
var _procurar: Button
var _atualizar: Button
var _fechar: Button
var _antes := 0
var _erro_lido := false


func _init(estado: Estado) -> void:
	super("Atualizações", 660)
	e = estado
	corpo.add_child(_tudo)
	_procurar = Ui.botao("Procurar de novo", _consultar, "Leve")
	_atualizar = Ui.botao("Copiar tudo e atualizar", _comecar, "Verde")
	_fechar = Ui.botao("Agora não", fechar, "Leve")
	pe.add_child(_procurar)
	pe.add_child(Ui.esticar(Control.new()))
	pe.add_child(_fechar)
	pe.add_child(_atualizar)
	e.mudou.connect(_mostrar)
	_mostrar()
	_consultar.call_deferred()


func _consultar() -> void:
	_procurar.disabled = true
	var r := await e.procurar_versao()
	if is_inside_tree():
		_procurar.disabled = false
		falhar(r)


func _comecar() -> void:
	_atualizar.disabled = true
	_erro_lido = true
	if not await e.atualizar_programa():
		falhar(e.aviso)
		e.aviso = ""
		_atualizar.disabled = false
	else:
		falhar("")


func _mostrar() -> void:
	var a := e.atualizacoes
	var andando := e.trocando()
	var agora := hash([a, andando])
	if agora == _antes or a.is_empty():
		return
	_antes = agora
	var nova := e.versao_nova()
	var trocando: bool = andando.has("passo") or andando.has("pronta")
	Ui.limpar(_tudo)
	_procurar.visible = not trocando and a.get("pasta") != null
	_atualizar.visible = not nova.is_empty() and not trocando
	_atualizar.disabled = false
	_fechar.visible = not trocando
	_fechar.text = "Agora não" if _atualizar.visible else "Fechar"
	_tudo.add_child(Ui.paragrafo("Você usa a versão %s" % a.atual, 17, Ui.TINTA, 700))
	if andando.get("erro") and _erro_lido:
		falhar(str(andando.erro))
	if trocando:
		_tudo.add_child(Ui.paragrafo("%s…" % andando.passo if andando.has("passo") else "Pronto. Abrindo a versão nova…", 15, Ui.TINTA, 600))
		_tudo.add_child(Ui.paragrafo("Pode levar alguns minutos. Não desligue o computador. O programa fecha e abre sozinho no fim.", 14, Ui.SUAVE))
		return
	if a.get("pasta") == null:
		_tudo.add_child(Ui.paragrafo("Para atualizar por aqui, abra o programa pelo abrir.sh da pasta dele.", 15))
		return
	if nova.is_empty():
		_tudo.add_child(Ui.paragrafo("É a mais nova que encontrei.", 15))
	else:
		var c := Ui.coluna([Ui.paragrafo("Versão %s" % nova.versao, 18, Ui.TINTA, 800), Ui.paragrafo("%s, %s, em “%s”" % [nova.data, String.humanize_size(int(nova.tamanho_bytes)), nova.pasta], 13, Ui.SUAVE)], 5)
		for n: String in nova.novidades:
			c.add_child(Ui.texto_livre("• " + n, 14))
		_tudo.add_child(TelaDaSala.quadradinho(c))
		_tudo.add_child(Ui.paragrafo("Antes de trocar, o programa guarda uma cópia de tudo: conversas, salas, agentes, memória e arquivos da equipe. Se a cópia ou o ensaio da versão nova falhar, nada muda.", 14))
		_tudo.add_child(Ui.paragrafo("As conversas continuam na versão nova. Só o Claude vai pedir para você entrar de novo.", 14))
		_tudo.add_child(Ui.paragrafo("O Firefox da equipe e o modelo de voz continuam no lugar, mas não entram na cópia.", 13, Ui.SUAVE))
	for r: Dictionary in a.recusadas:
		_tudo.add_child(TelaDaSala.quadradinho(Ui.texto_livre("“%s”, em “%s”, não serve: %s" % [r.nome, r.pasta, r.motivo], 14, Ui.TINTA, 600), Ui.AMARELO))
	_tudo.add_child(Ui.paragrafo("Onde eu procuro", 14, Ui.TINTA, 700))
	for p: String in a.pastas:
		_tudo.add_child(Ui.texto_livre(str(a.pasta) + "/" + p, 13, Ui.SUAVE))
	_tudo.add_child(Ui.paragrafo("Use só versões que você ou alguém de confiança colocou nessas pastas.", 13, Ui.SUAVE))
