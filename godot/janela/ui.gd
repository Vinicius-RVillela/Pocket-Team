class_name Ui
## Cores, letras e peças básicas da interface.

const TINTA := Color("2b2340")
const PAPEL := Color("ffffff")
const SUAVE := Color("6b6183")
const LILAS := Color("f1ecf8")
const TOMATE := Color("d93f1a")
const VERDE := Color("1e8553")
const AMARELO := Color("f9c22e")
const ROXO := Color("5b3fc4")

static var _letras := {}


static func letra(peso := 400) -> Font:
	if not _letras.has(peso):
		var f := SystemFont.new()
		f.font_names = ["JetBrains Mono", "monospace"] if peso == 0 else ["Inter", "Noto Sans", "sans-serif"]
		f.font_weight = peso if peso else 400
		f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		_letras[peso] = f
	return _letras[peso]


static func caixa(cor: Color, raio := 12, margem := Vector2(14, 8), borda := 0, cor_da_borda := TINTA) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = cor
	s.set_corner_radius_all(raio)
	s.content_margin_left = margem.x
	s.content_margin_right = margem.x
	s.content_margin_top = margem.y
	s.content_margin_bottom = margem.y
	s.set_border_width_all(borda)
	s.border_color = cor_da_borda
	s.anti_aliasing_size = 0.7
	return s


static func _botao(t: Theme, tipo: String, fundo: Color, sobre: Color, texto: Color, margem := Vector2(16, 9)) -> void:
	if tipo != "Button":
		t.set_type_variation(tipo, "Button")
	var foco := caixa(Color.TRANSPARENT, 12, margem, 2, Color("7a5cff"))
	foco.draw_center = false
	for par: Array in [["normal", fundo], ["hover", sobre], ["pressed", sobre.darkened(0.12) if sobre.a > 0.5 else Color(TINTA, 0.16)],
			["hover_pressed", sobre], ["disabled", Color(fundo, fundo.a * 0.45)]]:
		t.set_stylebox(par[0], tipo, caixa(par[1], 12, margem))
	t.set_stylebox("focus", tipo, foco)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(c, tipo, texto)
	t.set_color("font_disabled_color", tipo, Color(texto, 0.5))


## Desenha a caixinha (ou a chave) de ligar.
static func _marca(ligada: bool, chave: bool) -> Texture2D:
	var cor := "#1e8553" if ligada else "#8d86a3"
	var svg := ""
	if chave:
		svg = '<svg xmlns="http://www.w3.org/2000/svg" width="44" height="26"><rect x="1" y="1" width="42" height="24" rx="12" fill="%s"/><circle cx="%d" cy="13" r="9" fill="#fff"/></svg>' % [cor, 31 if ligada else 13]
	else:
		svg = '<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22"><rect x="2" y="2" width="18" height="18" rx="5" fill="%s" stroke="%s" stroke-width="2.5"/>%s</svg>' % [cor if ligada else "#fff", cor,
			'<path d="M6.5 11.5l3 3 6-7" fill="none" stroke="#fff" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>' if ligada else ""]
	var i := Image.new()
	i.load_svg_from_string(svg)
	return ImageTexture.create_from_image(i)


static func microfone(cor: Color) -> Texture2D:
	var i := Image.new()
	i.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="20" height="22"><rect x="6.5" y="1.5" width="7" height="12" rx="3.5" fill="#{0}"/><path d="M3 10v1a7 7 0 0 0 14 0v-1M10 18v2.6M6.5 20.6h7" fill="none" stroke="#{0}" stroke-width="2" stroke-linecap="round"/></svg>'.format([cor.to_html(false)]))
	return ImageTexture.create_from_image(i)


const _ICONES := {
	"musica": '<circle cx="7" cy="17.5" r="2.8"/><circle cx="17" cy="15.5" r="2.8"/><path d="M9.8 17.5V6l10-2v11.5"/>',
	"escudo": '<path d="M12 2.5l8 3v6c0 5-3.4 8.6-8 10-4.6-1.4-8-5-8-10v-6z"/><path d="M8.3 12l2.6 2.7 4.8-5.2"/>',
	"fechar": '<path d="M6 6l12 12M18 6L6 18"/>',
	"play": '<path d="M7 4.5v15l12-7.500z"/>',
	"mais": '<rect x="3.500" y="3.500" width="17" height="17" rx="4"/><path d="M12 8v8M8 12h8"/>',
	"casa": '<path d="M3.500 11.500L12 4l8.500 7.500"/><path d="M6 10v9.500h12V10"/><path d="M10 19.500v-5h4v5"/>',
	"grade": '<rect x="3.500" y="4" width="7.500" height="7" rx="1.500"/><rect x="13.500" y="4" width="7.500" height="7" rx="1.500"/><rect x="3.500" y="13.500" width="7.500" height="7" rx="1.500"/><rect x="13.500" y="13.500" width="7.500" height="7" rx="1.500"/>',
	"trofeu": '<path d="M7.500 4h9v5.500a4.500 4.500 0 0 1-9 0zM7.500 5.500H4c0 3.500 1.500 5 4 5M16.500 5.500H20c0 3.500-1.500 5-4 5M12 14v4M8 20h8"/>',
	"nuvens": '<path d="M7 18.500a4 4 0 0 1-.500-8 5.500 5.500 0 0 1 10.500-1.500 4.800 4.800 0 0 1 .500 9.500z" fill="COR"/>',
	"neblina": '<path d="M4 8h13M7 12h13M4 16h11"/>',
	"chuva": '<path d="M7 14a3.600 3.600 0 0 1-.500-7 5 5 0 0 1 9.700-1.300A4.200 4.200 0 0 1 17 14z" fill="COR"/><path d="M8 17l-1 3M12.500 17l-1 3M17 17l-1 3"/>',
	"tempestade": '<path d="M7 13a3.600 3.600 0 0 1-.500-7 5 5 0 0 1 9.700-1.300A4.200 4.200 0 0 1 17 13z" fill="COR"/><path d="M13 14.500L10.500 18h3L11 21.500"/>',
	"neve": '<path d="M12 3v18M4.200 7.500l15.600 9M19.800 7.500l-15.600 9M9.500 4.500L12 7l2.500-2.500M9.500 19.500L12 17l2.500 2.500"/>',
	"cofre": '<rect x="3.500" y="4" width="17" height="15" rx="3"/><circle cx="12" cy="11.500" r="3.500"/><path d="M12 8v2M7 19v2M17 19v2"/>',
	"lixeira": '<path d="M4 6.500h16M9 6.500V4h6v2.500M6 6.500l1 14h10l1-14M10 10.500v6M14 10.500v6"/>',
	"sair": '<path d="M10 4H5v16h5"/><path d="M14 8l4 4-4 4M18 12H9"/>',
	"menu": '<path d="M4 6.500h16M4 12h16M4 17.500h16"/>',
	"pincel": '<path d="M14 5l5 5-7.500 7.500-5-5z"/><path d="M6.500 12.500C4 14 5 18 3 20c3 1 7 .5 8.500-2.500"/>',
	"quadro": '<rect x="3" y="4" width="18" height="13" rx="2"/><path d="M8 8v5M12 8v3M16 8v6M12 17v4"/>',
	"pessoas": '<circle cx="8.500" cy="8" r="3.200"/><path d="M2.500 19c0-4 2.500-6 6-6s6 2 6 6"/><circle cx="17" cy="9" r="2.500"/><path d="M16 13.500c3.500 0 5.500 2 5.500 5"/>',
	"estante": '<path d="M4 3.500v17M20 3.500v17M4 9h16M4 15h16M4 20h16"/><path d="M8 5v4M12 5v4M9 11v4M15 11v4"/>',
	"sol": '<circle cx="12" cy="12" r="4.500" fill="COR"/><path d="M12 2.500v2.500M12 19v2.500M2.500 12H5M19 12h2.500M5.300 5.300L7 7M17 17l1.700 1.700M5.300 18.700L7 17M17 7l1.700-1.700"/>',
	"estrela": '<path d="M12 3l2.700 5.800 6.300.800-4.600 4.300 1.200 6.200L12 17l-5.600 3.100 1.200-6.200L3 9.600l6.300-.800z" fill="COR"/>',
	"estrela_vazia": '<path d="M12 3l2.700 5.800 6.300.800-4.600 4.300 1.200 6.200L12 17l-5.600 3.100 1.200-6.200L3 9.600l6.300-.800z"/>',
	"lua": '<path d="M19.500 14.500A8 8 0 0 1 9.500 4.500a8 8 0 1 0 10 10z" fill="COR"/>',
}


## O xis do canto dos cartões.
static func fechar(acao: Callable, dica: String) -> Button:
	var b := botao("", acao, "Leve", dica)
	b.icon = icone("fechar", TINTA, 20)
	b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return b


## Desenho simples de um traço, na cor pedida.
static func icone(qual: String, cor := TINTA, tamanho := 24) -> Texture2D:
	var miolo: String = _ICONES.get(qual, "")
	if qual == "engrenagem":
		miolo = '<circle cx="12" cy="12" r="3.2"/><circle cx="12" cy="12" r="7.2"/>'
		for i in 8:
			var d := Vector2.from_angle(i * TAU / 8)
			miolo += '<path d="M%.2f %.2fL%.2f %.2f" stroke-width="3.6"/>' % [12 + d.x * 7.4, 12 + d.y * 7.4, 12 + d.x * 10.6, 12 + d.y * 10.6]
	var i := Image.new()
	i.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24"><g fill="none" stroke="#%s" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round">%s</g></svg>' % [cor.to_html(false), miolo.replace("COR", "#" + cor.to_html(false))], tamanho / 24.0)
	return ImageTexture.create_from_image(i)


static func tema() -> Theme:
	var t := Theme.new()
	t.default_font = letra()
	t.default_font_size = 15
	for tipo in ["Label", "RichTextLabel", "LineEdit", "TextEdit", "CheckBox", "CheckButton", "OptionButton", "PopupMenu"]:
		for c in ["font_color", "default_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			t.set_color(c, tipo, TINTA)
	t.set_font("font", "Button", letra(650))
	_botao(t, "Button", ROXO, ROXO.lightened(0.14), PAPEL)
	_botao(t, "Leve", Color.TRANSPARENT, Color(TINTA, 0.09), TINTA, Vector2(12, 8))
	_botao(t, "Perigo", Color.TRANSPARENT, Color(TOMATE, 0.12), TOMATE, Vector2(12, 8))
	_botao(t, "Verde", VERDE, VERDE.lightened(0.12), PAPEL)
	_botao(t, "Tomate", TOMATE, TOMATE.lightened(0.12), PAPEL)
	_botao(t, "Chip", LILAS, Color("e2d9f2"), TINTA, Vector2(12, 6))
	t.set_stylebox("pressed", "Chip", caixa(ROXO, 12, Vector2(12, 6)))
	t.set_stylebox("hover_pressed", "Chip", caixa(ROXO, 12, Vector2(12, 6)))
	t.set_color("font_pressed_color", "Chip", PAPEL)
	t.set_color("font_hover_pressed_color", "Chip", PAPEL)
	# Botões grandes do menu, que aparecem sobre a sala.
	_botao(t, "Menu", Color(1, 1, 1, 0.13), Color("7a4ff0"), PAPEL, Vector2(18, 12))
	t.set_stylebox("focus", "Menu", caixa(Color.TRANSPARENT, 12, Vector2(18, 12), 3, AMARELO))
	t.set_constant("h_separation", "Menu", 14)
	# As peças da decoração, com desenho.
	_botao(t, "Peca", LILAS, Color("e2d9f2"), TINTA, Vector2(4, 4))
	for e in ["pressed", "hover_pressed"]:
		t.set_stylebox(e, "Peca", caixa(Color("dff5e7"), 12, Vector2(4, 4), 3, VERDE))
	t.set_stylebox("background", "ProgressBar", caixa(LILAS, 7, Vector2.ZERO))
	t.set_stylebox("fill", "ProgressBar", caixa(ROXO, 7, Vector2.ZERO))
	# Caixas de marcar não são botões escuros.
	for tipo in ["CheckBox", "CheckButton"]:
		for e in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			t.set_stylebox(e, tipo, caixa(Color(TINTA, 0.06 if "hover" in e else 0.0), 10, Vector2(8, 6)))
		t.set_constant("h_separation", tipo, 9)
		t.set_icon("unchecked", tipo, _marca(false, tipo == "CheckButton"))
		t.set_icon("checked", tipo, _marca(true, tipo == "CheckButton"))
	for tipo in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", tipo, caixa(LILAS, 12, Vector2(13, 10)))
		t.set_stylebox("focus", tipo, caixa(Color.TRANSPARENT, 12, Vector2(13, 10), 2, Color("7a5cff")))
		t.set_stylebox("read_only", tipo, caixa(Color(LILAS, 0.6), 12, Vector2(13, 10)))
		t.set_color("font_placeholder_color", tipo, SUAVE)
		t.set_color("caret_color", tipo, TINTA)
		t.set_color("selection_color", tipo, Color("c9b8ff"))
	t.set_color("selection_color", "RichTextLabel", Color("c9b8ff"))
	for e in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		t.set_stylebox(e, "OptionButton", caixa(LILAS if e != "hover" else Color("e2d9f2"), 12, Vector2(13, 9)))
	t.set_stylebox("panel", "PopupMenu", caixa(PAPEL, 12, Vector2(8, 8), 2))
	t.set_stylebox("hover", "PopupMenu", caixa(LILAS, 8, Vector2(8, 4)))
	t.set_color("font_disabled_color", "PopupMenu", Color(SUAVE, 0.6))
	t.set_color("font_separator_color", "PopupMenu", SUAVE)
	t.set_constant("v_separation", "PopupMenu", 8)
	t.set_stylebox("panel", "TooltipPanel", caixa(TINTA, 8, Vector2(10, 6)))
	t.set_color("font_color", "TooltipLabel", PAPEL)
	for tipo in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", tipo, caixa(Color.TRANSPARENT, 4, Vector2(3, 3)))
		for e in ["grabber", "grabber_highlight", "grabber_pressed"]:
			t.set_stylebox(e, tipo, caixa(Color(TINTA, 0.28 if e == "grabber" else 0.5), 4, Vector2(3, 3)))
	t.set_stylebox("panel", "PanelContainer", cartao_estilo())
	t.set_stylebox("slider", "HSlider", caixa(Color("d9cfea"), 4, Vector2(4, 4)))
	for e in ["grabber_area", "grabber_area_highlight"]:
		t.set_stylebox(e, "HSlider", caixa(Color("7a5cff"), 4, Vector2(4, 4)))
	for e in ["grabber", "grabber_highlight", "grabber_disabled"]:
		var i := Image.new()
		i.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22"><circle cx="11" cy="11" r="%s" fill="#%s"/></svg>' % ["9.5" if e == "grabber_highlight" else "8.5", TINTA.to_html(false)])
		t.set_icon(e, "HSlider", ImageTexture.create_from_image(i))
	t.set_constant("separation", "VBoxContainer", 8)
	t.set_constant("separation", "HBoxContainer", 8)
	return t


## O cartão branco com contorno escuro que aparece em toda parte.
static func cartao_estilo(cor := PAPEL, margem := Vector2(14, 12), raio := 16) -> StyleBoxFlat:
	var s := caixa(cor, raio, margem, 2, Color(TINTA, 0.85))
	s.shadow_color = Color(TINTA, 0.28)
	s.shadow_size = 9
	s.shadow_offset = Vector2(0, 5)
	return s


static func cartao(filho: Control = null, cor := PAPEL, margem := Vector2(14, 12)) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", cartao_estilo(cor, margem))
	if filho:
		p.add_child(filho)
	return p


static func botao(texto: String, acao: Callable, jeito := "", dica := "") -> Button:
	var b := Button.new()
	b.text = texto
	b.theme_type_variation = jeito
	b.tooltip_text = dica
	b.pressed.connect(acao)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b


static func chip(texto: String, ligado: bool, acao: Callable) -> Button:
	var b := botao(texto, acao, "Chip")
	b.toggle_mode = true
	b.set_pressed_no_signal(ligado)
	# Clicar no que já está escolhido não o desmarca.
	b.pressed.connect(func() -> void: b.set_pressed_no_signal(true))
	b.add_theme_font_size_override("font_size", 14)
	return b


## Chave de ligar com uma explicação embaixo. `mudou` recebe o novo valor e diz se deu certo.
static func chave(nome: String, dica: String, ligada: bool, mudou: Callable) -> VBoxContainer:
	var c := CheckButton.new()
	c.text = nome
	c.add_theme_font_override("font", letra(700))
	c.set_pressed_no_signal(ligada)
	c.toggled.connect(func(v: bool) -> void:
		if not await mudou.call(v):
			c.set_pressed_no_signal(not v))
	return coluna([c, paragrafo(dica, 13, SUAVE)], 4)


## Data do programa (UTC) no horário daqui: "25/12 14:30".
static func quando(iso: Variant) -> String:
	if not iso is String or iso.is_empty():
		return ""
	var s := Time.get_unix_time_from_datetime_string(iso.left(19)) + int(Time.get_time_zone_from_system().bias) * 60
	var d := Time.get_datetime_dict_from_unix_time(s)
	return "%02d/%02d %02d:%02d" % [d.day, d.month, d.hour, d.minute]


## Hora daqui de um instante em segundos: "às 14:30", com o dia se não for hoje.
static func hora(segundos: float) -> String:
	var fuso := int(Time.get_time_zone_from_system().bias) * 60
	var d := Time.get_datetime_dict_from_unix_time(int(segundos) + fuso)
	var hoje := Time.get_datetime_dict_from_unix_time(int(Time.get_unix_time_from_system()) + fuso)
	var h := "às %02d:%02d" % [d.hour, d.minute]
	return h if d.day == hoje.day and d.month == hoje.month else "em %02d/%02d %s" % [d.day, d.month, h]


static func rotulo(texto: String, tamanho := 15, peso := 400, cor := TINTA) -> Label:
	var l := Label.new()
	l.text = texto
	l.add_theme_font_size_override("font_size", tamanho)
	l.add_theme_font_override("font", letra(peso))
	l.add_theme_color_override("font_color", cor)
	return l


## Rótulo que quebra linha.
static func paragrafo(texto: String, tamanho := 15, cor := TINTA, peso := 400) -> Label:
	var l := rotulo(texto, tamanho, peso, cor)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## Texto vindo de fora: dá para selecionar e nunca é interpretado como marcação.
static func texto_livre(texto: String, tamanho := 15, cor := TINTA, peso := 400) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = false
	r.fit_content = true
	r.selection_enabled = true
	r.context_menu_enabled = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.mouse_filter = Control.MOUSE_FILTER_PASS
	r.add_theme_font_size_override("normal_font_size", tamanho)
	r.add_theme_font_override("normal_font", letra(peso))
	r.add_theme_color_override("default_color", cor)
	r.add_theme_constant_override("line_separation", 3)
	r.text = texto
	return r


static func coluna(filhos: Array, espaco := 8) -> VBoxContainer:
	var c := VBoxContainer.new()
	c.add_theme_constant_override("separation", espaco)
	for f: Control in filhos:
		c.add_child(f)
	return c


static func linha(filhos: Array, espaco := 8) -> HBoxContainer:
	var c := HBoxContainer.new()
	c.add_theme_constant_override("separation", espaco)
	for f: Control in filhos:
		c.add_child(f)
	return c


static func fluxo(filhos: Array, espaco := 6) -> HFlowContainer:
	var c := HFlowContainer.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.add_theme_constant_override("h_separation", espaco)
	c.add_theme_constant_override("v_separation", espaco)
	for f: Control in filhos:
		c.add_child(f)
	return c


static func esticar(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func campo(valor: String, dica: String, linhas := 1) -> Control:
	if linhas == 1:
		var l := LineEdit.new()
		l.text = valor
		l.placeholder_text = dica
		l.custom_minimum_size.y = 42
		return esticar(l)
	var t := TextEdit.new()
	t.text = valor
	t.placeholder_text = dica
	t.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	t.custom_minimum_size.y = 24 * linhas + 20
	return esticar(t)


static func com_nome(nome: String, c: Control) -> VBoxContainer:
	return coluna([rotulo(nome, 14, 650), c], 4)


static func bolinha(cor: Color, raio := 8.0) -> Panel:
	var p := Panel.new()
	p.custom_minimum_size = Vector2.ONE * raio * 2
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_theme_stylebox_override("panel", caixa(cor, int(raio), Vector2.ZERO, 2))
	return p


## Fileira de cores para escolher. `mudou` recebe a posição.
static func amostras(nome: String, cores: Array[Color], escolhida: int, mudou: Callable, tamanho := 32) -> HBoxContainer:
	var f := fluxo([], 6)
	var grupo := ButtonGroup.new()
	for i in cores.size():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grupo
		b.custom_minimum_size = Vector2.ONE * tamanho
		b.tooltip_text = "%s, cor %d" % [nome, i + 1]
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for e in ["normal", "hover", "pressed", "hover_pressed"]:
			var forte: bool = "pressed" in e
			@warning_ignore("integer_division")
			b.add_theme_stylebox_override(e, caixa(cores[i], tamanho / 2, Vector2.ZERO, 4 if forte else 2, TINTA if forte or e == "hover" else Color(TINTA, 0.25)))
		b.set_pressed_no_signal(i == escolhida)
		b.pressed.connect(mudou.bind(i))
		f.add_child(b)
	var r := rotulo(nome, 15, 600)
	r.custom_minimum_size.x = 72
	return linha([r, f])


static func limpar(c: Node) -> void:
	for f in c.get_children():
		c.remove_child(f)
		f.queue_free()


## Deixa o mouse atravessar os espaços vazios até a sala.
static func atravessa(c: Control) -> Control:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c
