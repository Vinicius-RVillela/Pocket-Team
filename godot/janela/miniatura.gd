class_name Miniatura
extends TextureRect
## Uma peça da decoração em tamanho pequeno. Cada uma é desenhada uma vez só.

const TAMANHO := Vector2i(168, 132)
static var _prontas := {}


func _init(peca: String) -> void:
	custom_minimum_size = Vector2(112, 88)
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _prontas.has(peca):
		texture = _prontas[peca]
	else:
		_desenhar(peca)


func _desenhar(peca: String) -> void:
	var s := SubViewport.new()
	s.size = TAMANHO
	s.own_world_3d = true
	s.transparent_bg = true
	s.msaa_3d = Viewport.MSAA_4X
	s.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(s)
	var m := Mundo.new()
	m.ambiente.background_mode = Environment.BG_CLEAR_COLOR
	m.sol.shadow_enabled = false
	s.add_child(m)
	var o := Pecas.objeto("m_" + peca, Pecas.material({"sofa": Visual.CORES[4], "sofa_escuro": Color("5b3a94"), "tapete": Color("e0c8f5"), "tapete_borda": Color("7c4fc4"), "tapete2": Color("b9d6e6"), "tapete2_borda": Color("3f7da0")}))
	s.add_child(o)
	var c := Camera3D.new()
	c.projection = Camera3D.PROJECTION_ORTHOGONAL
	var caixa := o.mesh.get_aabb()
	c.size = maxf(caixa.size.y * 0.9 + caixa.size.z * 0.5, (caixa.size.x + caixa.size.z * 0.5) * 0.78) * 1.12
	var alvo := caixa.get_center()
	c.look_at_from_position(alvo + Vector3(3.5, 4.5, 7), alvo)
	s.add_child(c)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_instance_valid(s) or not is_instance_valid(self):
		return
	_prontas[peca] = ImageTexture.create_from_image(s.get_texture().get_image())
	texture = _prontas[peca]
	s.queue_free()
