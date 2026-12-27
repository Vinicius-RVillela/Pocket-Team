class_name TelaLixeira
extends Dialogo
## O que entra aqui vai para a lixeira do sistema, de onde dá para trazer de volta.

var e: Estado
var _lista := Ui.coluna([], 6)
var _ficaram := Ui.coluna([], 4)
var _botoes: Array[Button] = []
var _antes := 0


func _init(estado: Estado) -> void:
	super("Lixeira", 700)
	e = estado
	corpo.add_child(TelaLixeira.area_de_soltar("Solte aqui o que é para jogar fora", "Vai na hora para a lixeira do sistema. Nada é apagado de vez: dá para trazer de volta aqui embaixo.", self, receber, _botoes))
	corpo.add_child(_ficaram)
	corpo.add_child(_lista)
	pe.add_child(Ui.botao("Abrir a lixeira do sistema", func() -> void: _certo(await e.programa.pedir("POST", "/v1/lixeira/abrir")), "Leve", "Ver tudo o que está nela e esvaziar por lá"))
	pe.add_child(Ui.botao("Fechar", fechar))
	e.mudou.connect(_atualizar)
	_atualizar()
	e.ler_detetive()


## O quadro onde se soltam arquivos, com os botões para quem prefere escolher.
static func area_de_soltar(titulo: String, sobre: String, onde: Dialogo, pronto: Callable, botoes: Array[Button]) -> Control:
	var c := PanelContainer.new()
	var s := Ui.caixa(Color("eef6ff"), 14, Vector2(18, 16), 2, Color("5a8fd0"))
	c.add_theme_stylebox_override("panel", s)
	var t := Ui.rotulo(titulo, 18, 800)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var p := Ui.paragrafo(sobre, 14, Ui.SUAVE)
	p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	botoes.append(Ui.botao("Escolher arquivos", func() -> void: escolher(onde, titulo, false, pronto)))
	botoes.append(Ui.botao("Escolher pasta", func() -> void: escolher(onde, titulo, true, pronto), "Leve"))
	var l := Ui.linha([botoes[-2], botoes[-1]])
	l.alignment = BoxContainer.ALIGNMENT_CENTER
	c.add_child(Ui.coluna([t, p, l], 8))
	return c


static func escolher(onde: Node, titulo: String, pasta: bool, pronto: Callable) -> void:
	var f := FileDialog.new()
	f.use_native_dialog = true
	f.access = FileDialog.ACCESS_FILESYSTEM
	f.file_mode = FileDialog.FILE_MODE_OPEN_DIR if pasta else FileDialog.FILE_MODE_OPEN_FILES
	f.title = titulo
	f.current_dir = OS.get_environment("HOME")
	f.files_selected.connect(func(l: PackedStringArray) -> void:
		f.queue_free()
		pronto.call(l))
	f.dir_selected.connect(func(d: String) -> void:
		f.queue_free()
		pronto.call(PackedStringArray([d])))
	f.canceled.connect(f.queue_free)
	onde.add_child(f)
	f.popup_centered(Vector2i(800, 560))


func _certo(r: Programa.Resposta) -> bool:
	if is_inside_tree():
		falhar(r.erro)
	return r.certo()


func receber(caminhos: PackedStringArray) -> void:
	for b in _botoes:
		b.disabled = true
	var r := await e.jogar_fora(caminhos)
	if not is_inside_tree():
		return
	for b in _botoes:
		b.disabled = false
	Ui.limpar(_ficaram)
	if not _certo(r):
		return
	for x: Dictionary in r.dados.ficaram:
		_ficaram.add_child(Ui.paragrafo("%s ficou onde está. %s" % [x.nome, x.motivo], 14, Ui.TOMATE, 600))


func _voltar(x: Dictionary) -> void:
	if _certo(await e.programa.pedir("POST", "/v1/lixeira/%d/voltar" % x.id)):
		e.ler_detetive()


func _atualizar() -> void:
	var l: Array = e.detetive.get("lixeira", [])
	if hash(l) == _antes:
		return
	_antes = hash(l)
	Ui.limpar(_lista)
	if l.is_empty():
		_lista.add_child(Ui.paragrafo("Nada foi jogado fora por aqui ainda.", 14, Ui.SUAVE))
		return
	_lista.add_child(Ui.rotulo("Jogados fora por aqui", 16, 800))
	for x: Dictionary in l:
		var nome := TelaDetetive.uma_linha(str(x.nome), str(x.caminho))
		var quem := "O detetive jogou fora" if x.quem == "detetive" else "Você jogou fora"
		var linha := Ui.linha([Ui.esticar(Ui.coluna([nome, Ui.paragrafo("%s, %s" % ["Voltou para o lugar" if x.voltou else quem, Ui.quando(x.criado_em)], 13, Ui.SUAVE)], 0))], 6)
		if not x.voltou:
			linha.add_child(Ui.botao("Trazer de volta", _voltar.bind(x), "Leve", "Trazer de volta: " + str(x.nome)))
		_lista.add_child(linha)
