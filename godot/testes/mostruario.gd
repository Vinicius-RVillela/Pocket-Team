extends Node3D
## Folha com todas as peças que começam por um texto. Uso: -- foto.png m_ [colunas] [passo]

var _t := 0.0


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	add_child(Mundo.new())
	Pecas.existe("mesa")
	var l := Pecas._onde.keys().filter(func(n: String) -> bool: return Array(a[1].split(",")).any(func(q: String) -> bool: return n.begins_with(q)))
	var colunas := int(a[2]) if a.size() > 2 else 7
	var passo := float(a[3]) if a.size() > 3 else 3.2
	var mat := Pecas.material({"sofa": Visual.CORES[4], "sofa_escuro": Color("5b3a94"), "tapete": Color("e0c8f5"), "tapete_borda": Color("7c4fc4"), "tapete2": Color("b9d6e6"), "tapete2_borda": Color("3f7da0"), "roupa": Visual.CORES[1]})
	for i in l.size():
		var o := Pecas.objeto(l[i], mat)
		@warning_ignore("integer_division")
		o.position = Vector3((i % colunas - (colunas - 1) / 2.0) * passo, 0, (i / colunas) * passo)
		add_child(o)
		var r := Mural._letreiro(l[i], passo * 0.12, passo, Color.WHITE, o.position + Vector3(0, 0.02, passo * 0.42))
		r.rotation.x = -PI / 2
		add_child(r)
	var c := Camera3D.new()
	c.fov = 26
	add_child(c)
	var linhas := ceilf(float(l.size()) / colunas)
	var alvo := Vector3(0, 0, (linhas - 1) * passo / 2)
	c.look_at_from_position(alvo + Vector3(0, 0.85, 0.75) * maxf(colunas * passo * 1.15, linhas * passo * 1.9), alvo)


func _process(dt: float) -> void:
	_t += dt
	if _t > 0.8:
		get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
		get_tree().quit()
