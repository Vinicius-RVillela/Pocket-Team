class_name FotoDeAgente
extends Button
## A mini foto de um agente: dá para arrastar até uma skill, ou clicar para escolher.

const LADO := 128
static var _feitas := {}
static var _fila: Array[Callable] = []
static var _revelando := false
var a: Agente


func _init(agente: Agente, tamanho := 60.0) -> void:
	a = agente
	theme_type_variation = "Peca"
	toggle_mode = true
	custom_minimum_size = Vector2(tamanho + 34, tamanho + 32)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var nome := Ui.rotulo(a.nome, 13, 650)
	nome.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nome.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nome.custom_minimum_size.x = tamanho + 26
	var c := Ui.coluna([retrato(a, tamanho), nome], 0)
	c.alignment = BoxContainer.ALIGNMENT_CENTER
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(Ui.atravessa(c))
	if Estado.do_claude(a.modelo):
		tooltip_text = "%s: arraste até uma skill, ou clique e escolha onde colocar" % a.nome
	else:
		tooltip_text = "%s usa %s, e só agentes do Claude usam skills" % [a.nome, Estado.nome_do_modelo(a.modelo)]
		disabled = true
		c.modulate = Color(1, 1, 1, 0.4)


func _get_drag_data(_onde: Vector2) -> Variant:
	if disabled:
		return null
	var p := Control.new()
	var f := retrato(a, 72)
	f.position = Vector2(-36, -36)
	f.size = Vector2(72, 72)
	p.add_child(f)
	set_drag_preview(p)
	return {"agente": a.id}


## Só a foto, redonda. A mesma imagem serve para todos os lugares em que ele aparece.
static func retrato(agente: Agente, tamanho: float) -> Control:
	var fundo := Panel.new()
	var v := Visual.de(agente.dados)
	var s := Ui.caixa(v.cor().lightened(0.62), int(tamanho / 2), Vector2.ZERO, 2, v.cor())
	fundo.add_theme_stylebox_override("panel", s)
	fundo.custom_minimum_size = Vector2.ONE * tamanho
	fundo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	fundo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fundo.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var t := TextureRect.new()
	t.texture = _foto(v)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fundo.add_child(Ui.atravessa(t))
	return Ui.atravessa(fundo)


## Um boneco em 3D para cada foto pesaria: cada um é desenhado uma vez e vira imagem.
static func _foto(v: Visual) -> ImageTexture:
	var chave := str(v.chave())
	if _feitas.has(chave):
		return _feitas[chave]
	if _feitas.size() > 60:
		_feitas.clear()
	var t := ImageTexture.create_from_image(Image.create_empty(LADO, LADO, false, Image.FORMAT_RGBA8))
	_feitas[chave] = t
	_fila.append(_desenhar.bind(v, t, chave))
	if not _revelando:
		_revelar()
	return t


static func _revelar() -> void:
	_revelando = true
	while not _fila.is_empty():
		await _fila.pop_front().call()
	_revelando = false


static func _desenhar(v: Visual, t: ImageTexture, chave: String) -> void:
	var arvore := Engine.get_main_loop() as SceneTree
	var s := SubViewport.new()
	s.size = Vector2i(LADO, LADO)
	s.own_world_3d = true
	s.transparent_bg = true
	s.msaa_3d = Viewport.MSAA_4X
	var m := Mundo.new()
	m.ambiente.background_mode = Environment.BG_CLEAR_COLOR
	m.sol.shadow_enabled = false
	s.add_child(m)
	var p := Personagem.new(3, v, Mapa.Lugar.new(Vector2.ZERO, 0), Vector2.ZERO)
	p.frontal = true
	s.add_child(p)
	var c := Camera3D.new()
	c.fov = 13
	c.look_at_from_position(Vector3(0, 1.75, 6.6), Vector3(0, 1.6, 0))
	s.add_child(c)
	arvore.root.add_child.call_deferred(s)
	await arvore.process_frame
	p.posar(0.1, 0.2)
	s.render_target_update_mode = SubViewport.UPDATE_ONCE
	for i in 2:
		await RenderingServer.frame_post_draw
	var i := s.get_texture().get_image()
	if i and not i.is_empty():
		i.convert(Image.FORMAT_RGBA8)
		t.update(i)
	else:
		_feitas.erase(chave)
	s.queue_free()
