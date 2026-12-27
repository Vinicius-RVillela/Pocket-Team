class_name TelaPrevia
extends TelaDaSala
## Como o post deve ficar em cada rede. É só uma prévia: nada é publicado.

const _REDES := {"Instagram": [2200, "e1306c"], "Facebook": [63206, "1877f2"], "TikTok": [4000, "111111"]}
var _rede := "Instagram"
var _texto: TextEdit
var _redes := Ui.fluxo([])
var _cartao := Ui.coluna([], 8)
var _conta := Ui.paragrafo("", 13, Ui.SUAVE)
var _imagem: Texture2D


func _init(estado: Estado) -> void:
	super(estado, "Prévia de post", 640)
	pe.add_child(Ui.botao("Fechar", fechar, "Leve"))
	for r: String in _REDES:
		_redes.add_child(Ui.chip(r, r == _rede, func() -> void:
			_rede = r
			for o: Button in _redes.get_children():
				o.set_pressed_no_signal(o.text == r)
			_mostrar()))
	corpo.add_child(_redes)
	_texto = Ui.campo("", "Escreva ou cole o texto do post", 4)
	_texto.text_changed.connect(_mostrar)
	corpo.add_child(_texto)
	corpo.add_child(Ui.linha([Ui.botao("Escolher imagem", _escolher, "Leve"), Ui.esticar(_conta)], 10))
	corpo.add_child(_cartao)
	_mostrar()


func _mostrar() -> void:
	var maximo: int = _REDES[_rede][0]
	var n := _texto.text.length()
	_conta.text = "%d de %d letras%s" % [n, maximo, ". Passou do limite!" if n > maximo else ""]
	Ui.limpar(_cartao)
	_cartao.add_child(Ui.linha([Ui.bolinha(Color(_REDES[_rede][1]), 14), Ui.rotulo("sua_conta · " + _rede, 15, 700)], 8))
	var foto: Control
	if _imagem:
		var t := TextureRect.new()
		t.texture = _imagem
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		# TikTok é em pé; os outros, quase quadrados.
		t.custom_minimum_size = Vector2(0, 420 if _rede == "TikTok" else 300)
		foto = t
	else:
		foto = Ui.paragrafo("Sem imagem", 14, Ui.SUAVE)
	var legenda := Ui.paragrafo(_texto.text.left(125) + "… mais" if _texto.text.length() > 125 else _texto.text, 15)
	for x: Control in ([legenda, foto] if _rede == "Facebook" else [foto, legenda]):
		_cartao.add_child(x)


func _escolher() -> void:
	var f := FileDialog.new()
	f.access = FileDialog.ACCESS_FILESYSTEM
	f.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	f.filters = ["*.png, *.jpg, *.jpeg, *.webp ; Imagens"]
	f.use_native_dialog = true
	f.file_selected.connect(func(c: String) -> void:
		var i := Image.load_from_file(c)
		if i:
			_imagem = ImageTexture.create_from_image(i)
			_mostrar())
	add_child(f)
	f.popup_centered(Vector2i(700, 500))
