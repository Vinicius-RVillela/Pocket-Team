class_name TelaEstante
extends Dialogo
## Tudo o que a equipe entregou: arquivos e respostas. O que é antigo vai para o arquivo morto e continua na busca.

var e: Estado
var _antes := 0
var _abertas := {}
var _morto := false
## O arquivo que a busca achou: se não está na estante, está no arquivo morto.
var _achar := 0
var _abas := Ui.fluxo([])
var _tudo := Ui.coluna([], 14)


func _init(estado: Estado, achar := 0) -> void:
	super("Estante de entregas", 760)
	e = estado
	_achar = achar
	corpo.add_child(_abas)
	corpo.add_child(_tudo)
	_tudo.add_child(Ui.paragrafo("Abrindo…", 15, Ui.SUAVE))
	pe.add_child(Ui.botao("Fechar", fechar))
	e.vendo_estante = true
	e.estante_morta = false
	e.estante = {}
	e.mudou.connect(_atualizar)
	fechou.connect(func() -> void:
		e.vendo_estante = false
		e.estante_morta = false)
	_carregar()


func _carregar() -> void:
	_certo(await e.carregar_estante())
	if _achar and not _morto and not e.estante.is_empty() and not e.estante.arquivos.any(func(a: Dictionary) -> bool: return a.id == _achar) and e.estante.no_arquivo > 0:
		_achar = 0
		_ver(true)
		return
	_atualizar()


func _ver(morto: bool) -> void:
	_morto = morto
	e.estante_morta = morto
	_antes = 0
	_carregar()


func _certo(foi: bool) -> bool:
	falhar("" if foi else e.aviso)
	if not foi:
		e.aviso = ""
	return foi


func _abrir(a: Dictionary, pasta: bool) -> void:
	_certo(await e.abrir_arquivo(a, pasta))


func _tirar(a: Dictionary) -> void:
	_certo(await e.tirar_arquivo(a))


func _guardar(d: Dictionary) -> void:
	_certo(await e.arquivar(d))


func _jogar(a: Dictionary) -> void:
	var r := await e.jogar_fora([a.caminho])
	if not is_inside_tree():
		return
	falhar(r.erro if not r.certo() else (str(r.dados.ficaram[0].motivo) if r.dados.ficaram else ""))
	if r.certo() and r.dados.foram:
		_tirar(a)


func _atualizar() -> void:
	if e.estante.is_empty() or hash(e.estante) == _antes:
		return
	_antes = hash(e.estante)
	Ui.limpar(_abas)
	var n := int(e.estante.get("no_arquivo", 0))
	_abas.add_child(Ui.chip("Na estante", not _morto, _ver.bind(false)))
	_abas.add_child(Ui.chip("Arquivo morto" + (" (%d)" % n if n else ""), _morto, _ver.bind(true)))
	Ui.limpar(_tudo)
	var arquivos: Array = e.estante.arquivos
	var respostas: Array = e.estante.respostas
	if arquivos.is_empty() and respostas.is_empty():
		_tudo.add_child(Ui.paragrafo("O arquivo morto está vazio. Para guardar aqui uma entrega antiga, use Arquivar na estante." if _morto
			else "Ainda está vazia. O que a equipe criar nas missões, reuniões e conversas aparece aqui."))
		return
	if _morto:
		_tudo.add_child(Ui.paragrafo("Estas entregas saíram da estante, mas a busca geral ainda as encontra. Os arquivos continuam na pasta de sempre.", 14, Ui.SUAVE))
	else:
		var velhos := Ui.botao("Arquivar o que tem mais de 30 dias", _guardar.bind({"dias": 30, "guardar": true}), "Leve", "Tudo o que não muda há 30 dias vai para o arquivo morto")
		_abas.add_child(velhos)
	var verbo := "Trazer de volta" if _morto else "Arquivar"
	if not arquivos.is_empty():
		_tudo.add_child(Ui.rotulo("Arquivos", 17, 800))
	for a: Dictionary in arquivos:
		var nome := TelaDetetive.uma_linha(str(a.nome), str(a.caminho))
		var l := Ui.linha([Ui.esticar(Ui.coluna([nome, Ui.paragrafo("%s, %s, %s" % [a.agente if a.get("agente") else "Equipe", Ui.quando(a.atualizado_em), String.humanize_size(int(a.tamanho))], 13, Ui.SUAVE)], 0))], 4)
		if a.abre:
			l.add_child(Ui.botao("Abrir", _abrir.bind(a, false), "", "Abrir " + a.nome))
		l.add_child(Ui.botao("Pasta", _abrir.bind(a, true), "Leve", "Mostrar na pasta"))
		l.add_child(Ui.botao(verbo, _guardar.bind({"arquivos": [a.id], "guardar": not _morto}), "Leve", verbo + ": " + str(a.nome)))
		var fora := Ui.botao("", _jogar.bind(a), "Leve", "Jogar o arquivo na lixeira do sistema: " + str(a.nome))
		fora.icon = Ui.icone("lixeira", Ui.TOMATE, 20)
		l.add_child(fora)
		l.add_child(Ui.botao("×", _tirar.bind(a), "Leve", "Tirar da estante. O arquivo não é apagado."))
		_tudo.add_child(l)
	if not respostas.is_empty():
		_tudo.add_child(Ui.rotulo("Respostas", 17, 800))
	for r: Dictionary in respostas:
		var texto := Ui.texto_livre(str(r.resultado), 14)
		texto.visible = _abertas.get(r.missao_id, false)
		var ver := Ui.botao("Esconder" if texto.visible else "Ler", func() -> void: pass, "Leve")
		ver.pressed.connect(func() -> void:
			texto.visible = not texto.visible
			_abertas[r.missao_id] = texto.visible
			ver.text = "Esconder" if texto.visible else "Ler")
		var copiar := Ui.botao("Copiar", func() -> void: DisplayServer.clipboard_set(str(r.resultado)), "Leve")
		var guardar := Ui.botao(verbo, _guardar.bind({"missoes": [r.missao_id], "guardar": not _morto}), "Leve", verbo + " esta resposta")
		_tudo.add_child(Ui.coluna([Ui.linha([Ui.esticar(Ui.coluna([Ui.paragrafo(Estado.curto(r.pedido, 90), 15, Ui.TINTA, 700),
			Ui.paragrafo("%s, %s" % ["Reunião" if r.tipo == "reuniao" else "Missão", Ui.quando(r.terminada_em)], 13, Ui.SUAVE)], 0)), ver, copiar, guardar], 4), texto], 4))
