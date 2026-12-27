class_name Tocador
extends PanelContainer
## O tocador de músicas com cara de toca-fitas antigo. Fechar só esconde: a música continua.

const _MADEIRA := Color("6b4128")
const _LATAO := Color("d9a441")
const _VISOR := Color("14261c")
const _LETRA := Color("8cf5a8")

var e: Estado
var radio: Radio
## 0 arquivos, 1 rádios, 2 YouTube e Spotify.
var _parte := 0
var _internet := false
var _lista := ItemList.new()
var _estacoes := ItemList.new()
var _so_radio: Array[Control] = []
var _modos: Array[Button] = []
var _lista_antes := 0
var _titulo := Label.new()
var _tempo := Label.new()
var _fitas := Control.new()
var _barra := ProgressBar.new()
var _abas: Array[Button] = []
var _so_arquivos: Array[Control] = []
var _so_internet: Array[Control] = []
var _tocar: Button
var _giro := 0.0


func _init(estado: Estado, r: Radio) -> void:
	e = estado
	radio = r
	visible = false
	var caixa := Ui.caixa(_MADEIRA, 18, Vector2(14, 12), 4, _LATAO)
	add_theme_stylebox_override("panel", caixa)
	custom_minimum_size.x = 330

	for l: Label in [_titulo, _tempo]:
		l.add_theme_color_override("font_color", _LETRA)
		l.add_theme_font_size_override("font_size", 14)
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fitas.custom_minimum_size = Vector2(0, 54)
	_fitas.draw.connect(_desenhar_fitas)
	_barra.show_percentage = false
	_barra.custom_minimum_size.y = 6
	_barra.max_value = 1.0
	_barra.step = 0.001
	_barra.add_theme_stylebox_override("background", Ui.caixa(Color("2b4636"), 3, Vector2.ZERO))
	_barra.add_theme_stylebox_override("fill", Ui.caixa(_LETRA, 3, Vector2.ZERO))
	var visor := PanelContainer.new()
	visor.add_theme_stylebox_override("panel", Ui.caixa(_VISOR, 10, Vector2(12, 8), 2, Color("0a140e")))
	visor.add_child(Ui.coluna([_titulo, _fitas, _barra, _tempo], 4))

	for i in 3:
		_abas.append(Ui.esticar(Ui.chip(["Músicas", "Rádios", "Spotify e YouTube"][i], i == 0, _aba.bind(i))))

	_tocar = _botao("▶", "Tocar ou pausar (Espaço)", _play)
	var botoes := Ui.linha([_botao("⏮", "Música anterior", _pular.bind(-1)), _botao("⏪", "Voltar 5 segundos (seta para a esquerda)", _andar.bind(-5.0)),
		_tocar, _botao("⏩", "Avançar 5 segundos (seta para a direita)", _andar.bind(5.0)), _botao("⏭", "Próxima música", _pular.bind(1))], 6)
	botoes.alignment = BoxContainer.ALIGNMENT_CENTER

	var pasta := _botao("Abrir pasta de músicas", "Escolher a pasta com os arquivos de música", _escolher_pasta)
	var volume := HSlider.new()
	volume.max_value = 100
	volume.set_value_no_signal(float(_pref("volume", 0.7)) * 100)
	volume.tooltip_text = "Volume da música"
	volume.focus_mode = Control.FOCUS_NONE
	volume.scrollable = false
	volume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	volume.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	volume.value_changed.connect(func(v: float) -> void: radio.volume(v / 100))
	volume.drag_ended.connect(func(_m: bool) -> void: _guardar({"volume": volume.value / 100}))
	radio.volume(volume.value / 100)
	_so_arquivos = [pasta]
	for l: ItemList in [_lista, _estacoes]:
		l.custom_minimum_size.y = 126
		l.focus_mode = Control.FOCUS_NONE
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.add_theme_font_size_override("font_size", 13)
		l.add_theme_stylebox_override("panel", Ui.caixa(_VISOR, 8, Vector2(8, 6)))
		l.add_theme_color_override("font_color", Color("cfe8d6"))
		l.add_theme_color_override("font_selected_color", _LETRA)
	_lista.item_clicked.connect(func(i: int, _p: Vector2, _b: int) -> void: radio.tocar(i))
	_estacoes.item_clicked.connect(func(i: int, _p: Vector2, _b: int) -> void: radio.sintonizar(_radios()[i][1]))
	radio.aleatorio = bool(_pref("aleatorio", false))
	radio.repetir = str(_pref("repetir", "lista"))
	_modos = [_botao("", "Tocar em ordem sorteada", _sortear), _botao("", "O que fazer no fim: repetir a lista, repetir a música ou parar", _repetir)]
	var modos := Ui.linha([_modos[0], _modos[1]], 6)
	_so_arquivos.append_array([_lista, modos])
	var endereco := LineEdit.new()
	endereco.placeholder_text = "Endereço de outra rádio (http…)"
	endereco.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	endereco.text_submitted.connect(func(t: String) -> void:
		if await guardar_radio(t.strip_edges()):
			endereco.clear())
	_so_radio = [_estacoes, endereco]

	var sites := Ui.fluxo([])
	for n: String in Radio.SITES:
		sites.add_child(_botao("Abrir " + n, "Abre no seu Chrome. Entre na conta uma vez: o Chrome lembra.", func() -> void:
			if not Radio.abrir_site(Radio.SITES[n]):
				radio.aviso = "Não achei o Chrome neste computador."
				_mostrar()))
	var explica := Ui.paragrafo("A música toca no Chrome, onde você entra na sua conta uma vez só. Estes botões controlam o que está tocando lá.", 12, Color("f5e6c8"))
	_so_internet = [sites, explica]

	var fechar := _botao("×", "Esconder (a música continua)", func() -> void: visible = false)
	var nome := Ui.paragrafo("Toca-fitas", 17, Color("f5e6c8"), 850)
	add_child(Ui.coluna([Ui.linha([Ui.esticar(nome), fechar]), Ui.linha([_abas[0], _abas[1], _abas[2]], 6), visor, botoes, Ui.linha([pasta, volume], 8), modos, _lista, _estacoes, endereco, sites, explica], 8))
	radio.mudou.connect(_mostrar)
	visibility_changed.connect(_ligar)


func _botao(texto: String, dica: String, faz: Callable) -> Button:
	var b := Ui.botao(texto, faz, "", dica)
	b.focus_mode = Control.FOCUS_NONE
	return b


func _pref(chave: String, padrao: Variant) -> Variant:
	return Estado._dic(e.pref("musica", {})).get(chave, padrao)


func _guardar(d: Dictionary) -> void:
	var tudo := Estado._dic(e.pref("musica", {})).duplicate()
	tudo.merge(d, true)
	await e.mudar_pref({"musica": tudo})


## Ao aparecer, volta à pasta e à aba de antes.
func _ligar() -> void:
	if visible:
		var pasta := str(_pref("pasta", ""))
		if radio.musicas.is_empty() and pasta and DirAccess.dir_exists_absolute(pasta):
			radio.abrir_pasta(pasta)
		_aba(int(_pref("parte", 2 if _pref("internet", false) else 0)), false)
	radio.olhar_fora = visible and _internet


func _aba(parte: int, guardar := true) -> void:
	_parte = clampi(parte, 0, 2)
	_internet = _parte == 2
	for i in 3:
		_abas[i].set_pressed_no_signal(i == _parte)
	for c in _so_arquivos:
		c.visible = _parte == 0
	for c in _so_radio:
		c.visible = _parte == 1
	for c in _so_internet:
		c.visible = _internet
	# Uma coisa de cada vez: ao passar para a internet, o que tocava aqui para.
	if _internet:
		radio.desligar_radio()
		if radio.tocando():
			radio.pausar()
	radio.olhar_fora = visible and _internet
	_mostrar()
	reset_size.call_deferred()
	if guardar:
		_guardar({"parte": _parte, "internet": _internet})


## As que vêm com o programa e as que a pessoa guardou.
func _radios() -> Array:
	return Radio.ESTACOES + Array(_pref("radios", []))


func guardar_radio(url: String) -> bool:
	if not Radio.endereco_bom(url):
		radio.aviso = "O endereço da rádio precisa começar com http."
		_mostrar()
		return false
	var minhas := Array(_pref("radios", [])).duplicate()
	if not _radios().any(func(r: Array) -> bool: return r[1] == url):
		minhas.append([url.get_slice("//", 1).get_slice("/", 0), url])
		await _guardar({"radios": minhas.slice(-8)})
	radio.sintonizar(url)
	_mostrar()
	return true


func _sortear() -> void:
	radio.embaralhar(not radio.aleatorio)
	_guardar({"aleatorio": radio.aleatorio})


func _repetir() -> void:
	radio.repetir = {"lista": "uma", "uma": "nada", "nada": "lista"}.get(radio.repetir, "lista")
	_guardar({"repetir": radio.repetir})
	_mostrar()


func _play() -> void:
	if _internet:
		radio.mandar("PlayPause")
	elif _parte == 1:
		if radio.no_ar:
			radio.desligar_radio()
		else:
			var i := _estacoes.get_selected_items()
			radio.sintonizar(_radios()[i[0] if i else 0][1])
	else:
		radio.alternar()


func _pular(quanto: int) -> void:
	if _internet:
		radio.mandar("Next" if quanto > 0 else "Previous")
	elif _parte == 1:
		var urls: Array = _radios().map(func(r: Array) -> String: return r[1])
		radio.sintonizar(urls[posmod(urls.find(radio.no_ar) + quanto, urls.size())])
	else:
		radio.pular(quanto)


func _andar(segundos: float) -> void:
	if _internet:
		radio.mandar("Seek", segundos)
	elif _parte == 0:
		radio.andar(segundos)


func _escolher_pasta() -> void:
	var f := FileDialog.new()
	f.use_native_dialog = true
	f.access = FileDialog.ACCESS_FILESYSTEM
	f.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	f.title = "Pasta das músicas"
	f.current_dir = str(_pref("pasta", OS.get_system_dir(OS.SYSTEM_DIR_MUSIC)))
	f.dir_selected.connect(func(d: String) -> void:
		usar_pasta(d)
		f.queue_free())
	f.canceled.connect(f.queue_free)
	add_child(f)
	f.popup_centered(Vector2i(800, 600))


func usar_pasta(d: String) -> void:
	radio.abrir_pasta(d)
	_guardar({"pasta": d})


func _encher() -> void:
	var agora := hash([radio.musicas, _radios()])
	if agora != _lista_antes:
		_lista_antes = agora
		_lista.clear()
		for m in radio.musicas:
			_lista.add_item(m.get_file().get_basename(), null, true)
		_estacoes.clear()
		for r: Array in _radios():
			_estacoes.add_item(r[0])
	if radio.atual >= 0 and radio.atual < _lista.item_count:
		if not _lista.is_selected(radio.atual):
			_lista.select(radio.atual)
			_lista.ensure_current_is_visible()
	var urls: Array = _radios().map(func(r: Array) -> String: return r[1])
	if radio.no_ar and urls.has(radio.no_ar):
		_estacoes.select(urls.find(radio.no_ar))
	_modos[0].text = "🔀 Aleatório: %s" % ("sim" if radio.aleatorio else "não")
	_modos[1].text = "🔁 Repetir: %s" % {"lista": "todas", "uma": "esta", "nada": "não"}[radio.repetir if radio.repetir in ["lista", "uma", "nada"] else "lista"]


func _mostrar() -> void:
	_encher()
	if _parte == 1:
		var no_ar := ""
		for r: Array in _radios():
			if r[1] == radio.no_ar:
				no_ar = r[0]
		_titulo.text = no_ar if no_ar else "Escolha uma rádio"
		_tempo.text = radio.aviso if radio.aviso else ("Ao vivo" if radio.no_ar else "")
		_tocar.text = "⏸" if radio.no_ar else "▶"
	elif _internet:
		var f := radio.fora
		_titulo.text = str(f.get("titulo", "")) if f.get("titulo") else ("Nada tocando no Chrome" if f.is_empty() else "Sem título")
		_tempo.text = radio.aviso if radio.aviso else str(f.get("artista", ""))
		_tocar.text = "⏸" if f.get("tocando", false) else "▶"
	else:
		_titulo.text = radio.nome() if radio.atual >= 0 else "Abra uma pasta de músicas"
		_tocar.text = "⏸" if radio.tocando() else "▶"
	_barra.visible = _parte == 0


static func _relogio(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]


func _process(d: float) -> void:
	if not visible:
		return
	# Encolhe de volta depois que os textos se ajeitam.
	if size.y > get_combined_minimum_size().y + 1:
		reset_size()
	if _parte == 0:
		var t := radio.duracao()
		_barra.value = radio.posicao() / t if t > 0 else 0.0
		_tempo.text = radio.aviso if radio.aviso else ("%s / %s   ·   %d de %d" % [_relogio(radio.posicao()), _relogio(t), radio.atual + 1, radio.musicas.size()] if radio.atual >= 0 else "")
	var gira: bool = radio.fora.get("tocando", false) if _internet else (radio.no_ar != "" if _parte == 1 else radio.tocando())
	if gira:
		_giro += d * 2.5
		_fitas.queue_redraw()


## Os dois carretéis da fita.
func _desenhar_fitas() -> void:
	var meio := _fitas.size / 2
	_fitas.draw_rect(Rect2(meio.x - 92, meio.y - 26, 184, 52), Color("f5e6c8"), false, 2)
	for lado: float in [-1.0, 1.0]:
		var c := meio + Vector2(48 * lado, 0)
		_fitas.draw_circle(c, 19, Color("3a2a22"))
		_fitas.draw_arc(c, 19, 0, TAU, 32, _LATAO, 2, true)
		for k in 3:
			var v := Vector2.from_angle(_giro + k * TAU / 3)
			_fitas.draw_line(c + v * 4, c + v * 15, _LETRA, 3, true)
		_fitas.draw_circle(c, 5, _LATAO)
	_fitas.draw_line(meio + Vector2(-48, 19), meio + Vector2(48, 19), Color("3a2a22"), 3)


## Com o tocador à vista e ninguém escrevendo: setas avançam e voltam, espaço pausa.
func _unhandled_key_input(ev: InputEvent) -> void:
	if not visible or not ev.pressed or ev.ctrl_pressed or ev.alt_pressed:
		return
	if ev.keycode == KEY_LEFT:
		_andar(-5.0)
	elif ev.keycode == KEY_RIGHT:
		_andar(5.0)
	elif ev.keycode == KEY_SPACE and not ev.echo:
		_play()
	else:
		return
	get_viewport().set_input_as_handled()
