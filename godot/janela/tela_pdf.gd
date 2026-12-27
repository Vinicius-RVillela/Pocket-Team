class_name TelaPdf
extends TelaDaSala
## Ver as páginas de um PDF e montar outro: mudar a ordem, girar, tirar, juntar e escrever por cima.

const _ONDE := [["topo", "no alto"], ["meio", "no meio"], ["rodape", "no pé"]]
var _material := {}
## {material, pagina, giro, texto, onde, foto}
var paginas: Array[Dictionary] = []
var _lista := Ui.fluxo([], 10)
var _nomes := {}
var _estado := Ui.paragrafo("", 14, Ui.SUAVE, 600)
var _pe_salvar: Array[Button] = []


func _init(estado: Estado, material := {}) -> void:
	super(estado, "Editar PDF", 900)
	corpo.add_child(Ui.paragrafo("Mude a ordem, gire, tire ou junte páginas e escreva por cima. O texto que já está no PDF não dá para reescrever.", 14, Ui.SUAVE))
	corpo.add_child(_lista)
	corpo.add_child(_estado)
	pe.add_child(Ui.botao("Juntar PDF…", _escolher_arquivo, "Leve", "Põe as páginas de outro PDF no fim"))
	_pe_salvar = [Ui.botao("Salvar uma cópia", salvar.bind(false), "Verde", "Cria um arquivo \"(editado)\"; o original não muda"),
		Ui.botao("Salvar no original", _trocar_original, "Leve", "Grava no primeiro PDF, guardando antes uma cópia \"(antes)\"")]
	for b in _pe_salvar:
		pe.add_child(b)
	pe.add_child(Ui.botao("Fechar", fechar))
	if material:
		juntar(material)
	else:
		_listar()


static func serve(m: Dictionary) -> bool:
	return m.tipo == "arquivo" and str(m.origem).get_extension().to_lower() == "pdf"


func _listar() -> void:
	Ui.limpar(_lista)
	_acender()
	await e.carregar_materiais()
	Ui.limpar(_lista)
	for m: Dictionary in e.materiais.filter(serve):
		if m.estado != "lendo":
			_lista.add_child(Ui.botao("Abrir " + Estado.curto(m.titulo, 40), juntar.bind(m), "Leve"))
	if _lista.get_child_count() == 0:
		_estado.text = "Escolha um PDF deste computador em \"Juntar PDF…\"."


func _escolher_arquivo() -> void:
	var f := FileDialog.new()
	f.use_native_dialog = true
	f.access = FileDialog.ACCESS_FILESYSTEM
	f.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	f.title = "Escolher PDF"
	f.filters = PackedStringArray(["*.pdf;PDF"])
	f.current_dir = OS.get_environment("HOME")
	f.file_selected.connect(func(c: String) -> void:
		f.queue_free()
		trazer(c))
	f.canceled.connect(f.queue_free)
	add_child(f)
	f.popup_centered(Vector2i(800, 560))


## Um PDF de fora entra nos materiais da sala e depois na montagem.
func trazer(caminho: String) -> void:
	_estado.text = "Lendo o arquivo…"
	await e.carregar_materiais()
	if not e.material_vivo(caminho):
		var r := await pedir("POST", "materiais", {"caminho": caminho})
		if not r or not r.certo():
			return
		await e.carregar_materiais()
	var ruim := await e.esperar_materiais([caminho])
	for m: Dictionary in e.materiais:
		if str(m.get("origem")) == caminho and m.estado == "pronto":
			await juntar(m)
			return
	falhar(ruim if ruim else "Não consegui ler esse PDF.")


func juntar(m: Dictionary) -> void:
	_estado.text = "Abrindo as páginas…"
	var r := await pedir("POST", "/v1/materiais/%d/pdf" % m.id, {})
	if not r or not r.certo():
		_estado.text = ""
		return
	if paginas.is_empty():
		_material = m
	_nomes[int(m.id)] = m.titulo
	for i in int(r.dados.paginas):
		var foto: Texture2D = null
		if i < r.dados.miniaturas.size():
			var img := Image.load_from_file(r.dados.miniaturas[i])
			if img:
				foto = ImageTexture.create_from_image(img)
		paginas.append({"material": int(m.id), "pagina": i + 1, "giro": 0, "texto": "", "onde": "rodape", "foto": foto})
	_estado.text = ""
	_mostrar()


func mover(i: int, para: int) -> void:
	if para < 0 or para >= paginas.size():
		return
	var p := paginas[i]
	paginas.remove_at(i)
	paginas.insert(para, p)
	_mostrar()


func girar(i: int) -> void:
	paginas[i].giro = (int(paginas[i].giro) + 90) % 360
	_mostrar()


func tirar(i: int) -> void:
	paginas.remove_at(i)
	_mostrar()


func _mostrar() -> void:
	Ui.limpar(_lista)
	for i in paginas.size():
		var p := paginas[i]
		var foto := TextureRect.new()
		foto.texture = p.foto
		foto.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		foto.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		foto.custom_minimum_size = Vector2(160, 160)
		foto.pivot_offset = Vector2(80, 80)
		foto.rotation = deg_to_rad(p.giro)
		var caixa := Control.new()
		caixa.custom_minimum_size = Vector2(160, 160)
		caixa.add_child(foto)
		foto.size = Vector2(160, 160)
		var nome := Ui.rotulo("Página %d%s" % [i + 1, "  ✎" if p.texto else ""], 13, 700)
		nome.tooltip_text = "%s, página %d" % [_nomes.get(p.material, ""), p.pagina]
		nome.mouse_filter = Control.MOUSE_FILTER_STOP
		var botoes := Ui.linha([Ui.botao("‹", mover.bind(i, i - 1), "Leve", "Uma posição antes"), Ui.botao("↻", girar.bind(i), "Leve", "Girar"),
			Ui.botao("Aa", _escrever.bind(i), "Leve", "Escrever nesta página"), Ui.botao("×", tirar.bind(i), "Leve", "Tirar esta página"),
			Ui.botao("›", mover.bind(i, i + 1), "Leve", "Uma posição depois")], 0)
		_lista.add_child(Ui.cartao(Ui.coluna([caixa, nome, botoes], 4), Ui.LILAS, Vector2(6, 6)))
	_acender()


func _acender() -> void:
	for b in _pe_salvar:
		b.disabled = paginas.is_empty()


func _escrever(i: int) -> void:
	var p := paginas[i]
	var d := Dialogo.new("Escrever na página %d" % (i + 1), 460)
	var campo: LineEdit = Ui.campo(p.texto, "Ex.: Aprovado em 27/12")
	var lugares := Ui.linha([], 6)
	var onde := [p.onde]
	for o: Array in _ONDE:
		lugares.add_child(TelaUso._opcao(lugares, o[1], p.onde == o[0], "onde", func() -> void: onde[0] = o[0]))
	d.corpo.add_child(campo)
	d.corpo.add_child(lugares)
	d.pe.add_child(Ui.botao("Cancelar", d.fechar, "Leve"))
	d.pe.add_child(Ui.botao("Escrever", func() -> void:
		p.texto = campo.text.strip_edges()
		p.onde = onde[0]
		d.fechar()
		_mostrar()))
	get_parent().add_child(d)
	campo.grab_focus()


func _trocar_original() -> void:
	if await Dialogo.confirmar(get_parent(), "Salvar no próprio arquivo?", "O primeiro PDF será trocado. Antes, uma cópia com \"(antes)\" no nome fica na mesma pasta.", "Salvar"):
		salvar(true)


func salvar(substituir: bool) -> void:
	_estado.text = "Montando o PDF…"
	var l := paginas.map(func(p: Dictionary) -> Dictionary:
		return {"material": p.material, "pagina": p.pagina, "giro": p.giro, "texto": p.texto, "onde": p.onde})
	var r := await pedir("POST", "/v1/pdf/montar", {"paginas": l, "substituir": substituir}, [], 180.0)
	_estado.text = "Salvo em %s" % r.dados.caminho if r and r.certo() else ""
