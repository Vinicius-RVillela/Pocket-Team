extends Node
## Abre a janela com os dados de verdade, só para olhar: -- foto.png segundos [semfoco]

func _ready() -> void:
	var p: Principal = load("res://principal.tscn").instantiate()
	add_child(p)
	var a := OS.get_cmdline_user_args()
	if a.size() > 2:
		await get_tree().create_timer(1.5).timeout
		p.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await get_tree().create_timer(float(a[1])).timeout
	print("salas: ", p.e.projetos.map(func(x: Dictionary) -> String: return x.nome), " aberta: ", p.e.projeto.get("nome"), " aviso: ", p.e.aviso, " agentes: ", p.e.agentes.size())
	print("quadros por segundo: ", Engine.get_frames_per_second(), " limite ", Engine.max_fps)
	get_viewport().get_texture().get_image().save_png(a[0])
	await p.e.fechar()
	get_tree().quit()
