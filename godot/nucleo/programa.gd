class_name Programa
extends Node
## Conversa com o back-end em Rust (`equipe-claudiod`), que roda neste computador.

signal evento(dados: Dictionary)
signal caiu

const _CAIU := "O programa que cuida dos agentes não respondeu."
var _base := ""
var _token := ""
var _versao := ""
var _iniciado := 0
var _livres: Array[HTTPRequest] = []
var _ws: WebSocketPeer


class Resposta:
	var erro := ""
	## O tipo do erro, para quando a tela precisa tratar um caso à parte.
	var codigo := ""
	var dados: Variant

	func certo() -> bool:
		return erro.is_empty()


## O comando para instalar, conforme a distribuição: os pacotes mudam de nome.
static func instalar(arch: String, debian: String) -> String:
	if FileAccess.file_exists("/etc/debian_version"):
		return "sudo apt install " + debian
	return "sudo pacman -S " + arch


static func _pasta() -> String:
	var p := OS.get_environment("EQUIPE_CLAUDIO_RUNTIME_DIR")
	return p if p else OS.get_environment("XDG_RUNTIME_DIR") + "/equipe-claudio"


func _ler() -> bool:
	var d = JSON.parse_string(FileAccess.get_file_as_string(_pasta() + "/conexao.json")) if FileAccess.file_exists(_pasta() + "/conexao.json") else null
	if not d is Dictionary:
		return false
	_base = d.url
	_token = d.token
	_versao = str(d.get("versao", ""))
	return (await pedir("GET", "/v1/saude")).certo()


static func _daemon() -> String:
	var c := OS.get_environment("EQUIPE_CLAUDIO_DAEMON")
	return c if c else ProjectSettings.globalize_path("res://").path_join("../backend/target/final/release/equipe-claudiod").simplify_path()


## Usa o back-end aberto ou abre um. Devolve o erro, se houver.
func conectar() -> String:
	if await _ler():
		var minha := OS.get_environment("EQUIPE_CLAUDIO_VERSAO")
		if minha and _versao != minha:
			return "A versão %s ainda está aberta. Feche a outra janela do programa." % _versao
		return ""
	var caminho := _daemon()
	if not FileAccess.file_exists(caminho):
		return "O programa que cuida dos agentes não foi encontrado em %s." % caminho
	_iniciado = OS.create_process(caminho, [])
	for i in 100:
		if _iniciado <= 0 or not OS.is_process_running(_iniciado):
			break
		await get_tree().create_timer(0.1).timeout
		if await _ler():
			return ""
	return "O programa que cuida dos agentes não abriu."


## Foi esta janela que abriu o back-end, então ela pode fechá-lo.
func e_daqui() -> bool:
	return _iniciado > 0 and OS.is_process_running(_iniciado)


## Fecha o back-end só se foi esta janela que o abriu, dando tempo de ele salvar tudo.
func encerrar() -> void:
	if _ws:
		_ws.close()
		_ws = null
	if _iniciado <= 0 or not OS.is_process_running(_iniciado):
		return
	OS.execute("kill", ["-TERM", str(_iniciado)])
	for i in 80:
		if not OS.is_process_running(_iniciado):
			return
		await get_tree().create_timer(0.1).timeout


## `prazo` em segundos: a ajuda de um modelo gratuito pode demorar.
func pedir(metodo: String, caminho: String, corpo: Variant = null, prazo := 30.0) -> Resposta:
	var r := Resposta.new()
	var h: HTTPRequest = _livres.pop_back()
	if not h:
		h = HTTPRequest.new()
		h.download_chunk_size = 1 << 20
		add_child(h)
	h.timeout = prazo
	var verbo: HTTPClient.Method = {"GET": HTTPClient.METHOD_GET, "POST": HTTPClient.METHOD_POST,
		"PATCH": HTTPClient.METHOD_PATCH, "PUT": HTTPClient.METHOD_PUT, "DELETE": HTTPClient.METHOD_DELETE}[metodo]
	var cab := PackedStringArray(["Authorization: Bearer " + _token])
	if corpo != null:
		cab.append("Content-Type: application/json")
	if h.request(_base + caminho, cab, verbo, JSON.stringify(corpo) if corpo != null else "") != OK:
		_livres.append(h)
		r.erro = _CAIU
		return r
	var volta: Array = await h.request_completed
	_livres.append(h)
	if volta[0] != HTTPRequest.RESULT_SUCCESS:
		r.erro = _CAIU
		return r
	var texto: String = volta[3].get_string_from_utf8()
	r.dados = _inteiros(JSON.parse_string(texto)) if texto else null
	if volta[1] >= 400:
		var e = r.dados.get("erro") if r.dados is Dictionary else null
		r.codigo = str(e.codigo) if e is Dictionary and e.has("codigo") else ""
		r.erro = str(e.mensagem) if e is Dictionary and e.has("mensagem") else (e if e is String else "Erro %d." % volta[1])
	return r


## O JSON do Godot lê todo número como quebrado; os identificadores precisam ser inteiros.
static func _inteiros(v: Variant) -> Variant:
	if v is float and v == floorf(v) and absf(v) < 9e15:
		return int(v)
	if v is Dictionary:
		for k in v:
			v[k] = _inteiros(v[k])
	elif v is Array:
		for i in v.size():
			v[i] = _inteiros(v[i])
	return v


## Uma ligação contínua com o back-end; quem pede é que a acompanha. Nulo se nem começou.
func canal(caminho: String) -> WebSocketPeer:
	var s := WebSocketPeer.new()
	s.handshake_headers = PackedStringArray(["Authorization: Bearer " + _token])
	s.outbound_buffer_size = 1 << 22
	s.heartbeat_interval = 20
	return s if s.connect_to_url(_base.replace("http://", "ws://") + caminho) == OK else null


## Liga os eventos ao vivo. Devolve falso se não conectou.
func ouvir() -> bool:
	var s := WebSocketPeer.new()
	s.handshake_headers = PackedStringArray(["Authorization: Bearer " + _token])
	s.inbound_buffer_size = 1 << 24
	s.max_queued_packets = 1 << 14
	s.heartbeat_interval = 20
	if s.connect_to_url(_base.replace("http://", "ws://") + "/v1/eventos") != OK:
		return false
	for i in 250:
		s.poll()
		match s.get_ready_state():
			WebSocketPeer.STATE_OPEN:
				_ws = s
				return true
			WebSocketPeer.STATE_CLOSED:
				return false
		await get_tree().process_frame
	return false


## Conta se a janela está na frente: sem ela, quem avisa é o sistema.
func dizer_foco(sim: bool) -> void:
	if _ws and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(JSON.stringify({"foco": sim}))


func ouvindo() -> bool:
	return _ws != null


func _process(_dt: float) -> void:
	if not _ws:
		return
	_ws.poll()
	while _ws and _ws.get_available_packet_count() > 0:
		var d = JSON.parse_string(_ws.get_packet().get_string_from_utf8())
		if d is Dictionary:
			evento.emit(_inteiros(d))
	if _ws and _ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_ws = null
		caiu.emit()
