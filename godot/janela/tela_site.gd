class_name TelaSite
extends TelaDaSala
## Uma foto do site do projeto, tirada por um Firefox escondido e sem rede: fontes e
## imagens de fora não aparecem.

var _foto := TextureRect.new()
var _estado := Ui.paragrafo("", 14, Ui.SUAVE)
var _botoes: Array[Button] = []


func _init(estado: Estado) -> void:
	super(estado, "Ver o site", 760)
	pe.add_child(Ui.botao("Fechar", fechar, "Leve"))
	if sem_pasta():
		return
	_botoes = [Ui.botao("Celular", _ver.bind(390), "Leve"), Ui.botao("Computador", _ver.bind(1280), "Leve")]
	corpo.add_child(Ui.linha([_botoes[0], _botoes[1], Ui.esticar(_estado)], 8))
	_foto.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	_foto.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	corpo.add_child(_foto)
	_ver.call_deferred(1280)


func _ver(largura: int) -> void:
	for b in _botoes:
		b.disabled = true
	_estado.text = "Abrindo o site…"
	var r := await pedir("GET", "site/%d" % largura, null, [], 90)
	if not r:
		return
	for b in _botoes:
		b.disabled = false
	_estado.text = ""
	if r.certo():
		var i := Image.new()
		if i.load_png_from_buffer(Marshalls.base64_to_raw(r.dados.foto)) == OK:
			_foto.texture = ImageTexture.create_from_image(i)
