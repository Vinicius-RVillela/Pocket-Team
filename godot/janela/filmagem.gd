class_name Filmagem
extends Node
## Filma a sala pela mini câmera, a 25 quadros por segundo, só enquanto alguém está vendo:
## um celular (os quadros vão para o back-end) ou a prévia aqui no computador.
## Só a sala 3D é filmada. Nada é gravado.

const TAMANHO := Vector2i(960, 540)
const QUADROS := 25
## Marca a lente nos desenhos (camada 19): para ela, não há parede cortada nem reflexo do piso.
const LENTE := 1 << 18
const _INTERVALO := 1000000 / QUADROS

signal mudou

var sala: Escritorio
var estado: Estado
## Quantos celulares estão assistindo.
var vendo := 0
var previa := false
## Quadros já enviados ou mostrados, para medir.
var feitos := 0
var _olho := SubViewport.new()
var _camera := Camera3D.new()
var _canal: WebSocketPeer
var _religar := 0.0
var _proximo := 0
var _em_voo := 0
var _numero := 0
var _enviado := 0
var _tarefas: Array[int] = []


func _init(do_estado: Estado) -> void:
	estado = do_estado
	_olho.size = TAMANHO
	_olho.msaa_3d = Viewport.MSAA_2X
	_olho.positional_shadow_atlas_size = 1024
	_olho.gui_disable_input = true
	_olho.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_camera.fov = 55
	_camera.near = 0.15
	_camera.far = 90
	_camera.cull_mask = 0xfffff & ~Filmadora.CAMADA
	_olho.add_child(_camera)
	add_child(_olho)


func ativa() -> bool:
	return vendo > 0 or previa


func imagem() -> Texture2D:
	return _olho.get_texture()


func fechar() -> void:
	for t in _tarefas:
		WorkerThreadPool.wait_for_task_completion(t)
	_tarefas.clear()
	if _canal:
		_canal.close()
		_canal = null


func _process(dt: float) -> void:
	_ouvir(dt)
	while not _tarefas.is_empty() and WorkerThreadPool.is_task_completed(_tarefas[0]):
		WorkerThreadPool.wait_for_task_completion(_tarefas.pop_front())
	if sala and is_instance_valid(sala):
		sala.filmadora.gravando(ativa())
		sala.filmar(ativa())
		# A sala de cima não filma a si mesma pela câmera principal.
		sala.camera.cull_mask = 0xfffff & ~LENTE
	if not ativa() or not sala or not is_instance_valid(sala) or not sala.is_visible_in_tree():
		return
	var agora := Time.get_ticks_usec()
	# Meio quadro de folga: a tela roda a 50, e a filmagem pega um sim, um não.
	if agora < _proximo - 10000:
		return
	_proximo = maxi(_proximo + _INTERVALO, agora + _INTERVALO / 2)
	_camera.global_transform = sala.filmadora.lente
	_olho.render_target_update_mode = SubViewport.UPDATE_ONCE
	if vendo == 0:
		feitos += 1
	elif _em_voo < 3:
		_capturar()


## Espera o quadro ser desenhado e o copia da placa de vídeo sem parar a tela.
func _capturar() -> void:
	_em_voo += 1
	_numero += 1
	var numero := _numero
	await RenderingServer.frame_post_draw
	var legenda := _legenda()
	var placa := RenderingServer.get_rendering_device()
	if placa:
		var textura := RenderingServer.texture_get_rd_texture(_olho.get_texture().get_rid())
		if placa.texture_get_data_async(textura, 0, _copiado.bind(numero, legenda)) != OK:
			_em_voo -= 1
	else:
		var foto := _olho.get_texture().get_image()
		foto.convert(Image.FORMAT_RGBA8)
		_copiado(foto.get_data(), numero, legenda)


func _copiado(dados: PackedByteArray, numero: int, legenda: Dictionary) -> void:
	if dados.size() != TAMANHO.x * TAMANHO.y * 4:
		_em_voo -= 1
		return
	_tarefas.append(WorkerThreadPool.add_task(_comprimir.bind(dados, numero, legenda)))


## Roda fora da linha principal: comprimir leva alguns milissegundos.
func _comprimir(dados: PackedByteArray, numero: int, legenda: Dictionary) -> void:
	var foto := Image.create_from_data(TAMANHO.x, TAMANHO.y, false, Image.FORMAT_RGBA8, dados)
	_enviar.call_deferred(numero, legenda, foto.save_jpg_to_buffer(0.72))


func _enviar(numero: int, legenda: Dictionary, jpg: PackedByteArray) -> void:
	_em_voo -= 1
	# Um quadro que demorou e perdeu a vez não volta no tempo do vídeo.
	if numero < _enviado:
		return
	_enviado = numero
	_mandar(legenda, jpg)


## O pacote: tamanho da legenda (4 bytes), a legenda em JSON e o quadro em JPEG.
func _mandar(legenda: Dictionary, jpg: PackedByteArray) -> void:
	if not _canal or _canal.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	# Back-end ocupado: melhor pular o quadro do que acumular atraso.
	if _canal.get_current_outbound_buffered_amount() > 400000:
		return
	var texto := JSON.stringify(legenda).to_utf8_buffer()
	var pacote := PackedByteArray()
	pacote.resize(4)
	pacote.encode_u32(0, texto.size())
	pacote.append_array(texto)
	pacote.append_array(jpg)
	if _canal.send(pacote) == OK:
		feitos += 1


## Quem está onde no quadro e fazendo o quê: o celular escreve os nomes por cima do vídeo.
func _legenda() -> Dictionary:
	var lista: Array[Dictionary] = []
	if sala and is_instance_valid(sala):
		for p in sala.pessoas:
			var a := estado._agente(p.id)
			if not a:
				continue
			var cabeca := p.topo()
			var ponto := _camera.unproject_position(cabeca) / Vector2(TAMANHO)
			lista.append({"id": a.id, "nome": a.nome, "cor": "#" + p.visual.cor().to_html(false),
				"rodando": a.rodando(), "fazendo": a.agora if a.rodando() else "",
				"alvo": a.alvo.get_file().left(40) if a.rodando() and a.alvo.begins_with("/") else (a.alvo.left(40) if a.rodando() else ""),
				"x": snappedf(ponto.x, 0.001), "y": snappedf(ponto.y, 0.001),
				"visivel": not _camera.is_position_behind(cabeca) and Rect2(0, 0, 1, 1).has_point(ponto)})
	return {"sala": estado.projeto.get("id", 0), "nome": estado.projeto.get("nome", ""),
		"largura": TAMANHO.x, "altura": TAMANHO.y, "agentes": lista}


## A sala sumiu da vista (provador): o celular fica sabendo por quê, em vez de ver a tela parada.
func avisar_escondida(motivo: String) -> void:
	if vendo > 0 and Time.get_ticks_usec() >= _proximo:
		_proximo = Time.get_ticks_usec() + 500000
		var legenda := _legenda()
		legenda.aviso = motivo
		_mandar(legenda, PackedByteArray())


func _ouvir(dt: float) -> void:
	if not _canal:
		_religar -= dt
		if _religar > 0 or not estado.pronto:
			return
		_religar = 2.0
		_canal = estado.programa.canal("/v1/camera")
		return
	_canal.poll()
	while _canal.get_available_packet_count() > 0:
		var d = JSON.parse_string(_canal.get_packet().get_string_from_utf8())
		if d is Dictionary and d.has("vendo"):
			vendo = int(d.vendo)
			mudou.emit()
	if _canal.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_canal = null
		if vendo:
			vendo = 0
			mudou.emit()
