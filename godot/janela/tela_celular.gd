class_name TelaCelular
extends Dialogo
## O aplicativo de celular: ligar a porta, parear com o QR code e tirar aparelhos.

var e: Estado
var _tudo := Ui.coluna([], 12)


func _init(estado: Estado) -> void:
	super("Celular", 560)
	e = estado
	corpo.add_child(Ui.paragrafo("Acompanhe e peça coisas à equipe pelo celular, na mesma rede Wi-Fi e com o Pocket Team aberto. Cofres, contas, senhas, “acesso a tudo” e backup continuam só no computador.", 14, Ui.SUAVE))
	corpo.add_child(_tudo)
	pe.add_child(Ui.botao("Fechar", fechar))
	_pedir("GET", "/v1/celular")


func _pedir(metodo: String, caminho: String, dados: Variant = null) -> void:
	var r := await e.programa.pedir(metodo, caminho, dados)
	if not is_inside_tree():
		return
	falhar(r.erro)
	if r.certo():
		_mostrar(r.dados)


func _mostrar(d: Dictionary) -> void:
	Ui.limpar(_tudo)
	var ligado: bool = d.get("ligado", false)
	var chave := Ui.botao("Desligar o acesso" if ligado else "Ligar o acesso pelo celular",
		func() -> void: _pedir("POST", "/v1/celular", {"ligado": not ligado}), "Leve" if ligado else "Verde")
	chave.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_tudo.add_child(chave)
	if not ligado:
		return
	var parear := Ui.botao("Parear um celular", _parear, "Verde")
	parear.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_tudo.add_child(parear)
	var aparelhos: Array = d.get("aparelhos", [])
	_tudo.add_child(Ui.rotulo("Celulares pareados" if aparelhos else "Nenhum celular pareado.", 15, 700))
	for a: Dictionary in aparelhos:
		var id := int(a.id)
		_tudo.add_child(Ui.linha([Ui.esticar(Ui.rotulo(str(a.nome), 14)),
			Ui.botao("Tirar", func() -> void: _pedir("DELETE", "/v1/celular/%d" % id), "Leve", "Ele perde o acesso na hora")]))
	_tudo.add_child(Ui.paragrafo("Se o celular não conectar, o firewall pode estar barrando. No terminal: sudo ufw allow %d/tcp" % int(d.get("porta", 47800)), 13, Ui.SUAVE))


func _parear() -> void:
	var r := await e.programa.pedir("POST", "/v1/celular/codigo")
	if not is_inside_tree():
		return
	falhar(r.erro)
	if not r.certo():
		return
	var d: Dictionary = r.dados
	Ui.limpar(_tudo)
	_tudo.add_child(Ui.paragrafo("Aponte a câmera do celular para o quadrado e toque no aviso que aparecer. Vale por 3 minutos, uma vez.", 14))
	if d.get("qr") is String:
		var img := Image.new()
		if img.load_png_from_buffer(Marshalls.base64_to_raw(d.qr)) == OK:
			var t := TextureRect.new()
			t.texture = ImageTexture.create_from_image(img)
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			t.custom_minimum_size = Vector2(260, 260)
			_tudo.add_child(t)
	_tudo.add_child(Ui.paragrafo("Ou digite no aplicativo:\nEndereço: %s   Porta: %d\nCódigo: %s" % [" ou ".join(PackedStringArray(d.enderecos)), int(d.porta), d.codigo], 15, Ui.TINTA, 700))
	var digital := str(d.digital).to_upper()
	_tudo.add_child(Ui.paragrafo("Digitando, confira se o celular mostra este começo de identificação: %s %s %s" % [digital.substr(0, 4), digital.substr(4, 4), digital.substr(8, 4)], 13, Ui.SUAVE))
	var pronto := Ui.botao("Já pareei", func() -> void: _pedir("GET", "/v1/celular"), "Leve")
	pronto.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_tudo.add_child(pronto)
