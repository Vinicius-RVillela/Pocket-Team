class_name Radio
extends Node
## A música por trás do tocador. Os arquivos do computador tocam aqui dentro. O YouTube e o
## Spotify tocam no Chrome da pessoa (o login fica lá, e o programa não lê senha nem cookie);
## daqui só vão os comandos de mídia do sistema (MPRIS), por `busctl`.

signal mudou

## O Godot toca estes direto; os outros o ffmpeg converte antes.
const DIRETOS := ["mp3", "ogg", "wav"]
const CONVERTE := ["flac", "m4a", "aac", "opus", "wma"]
const SITES := {"YouTube Music": "https://music.youtube.com", "YouTube": "https://www.youtube.com", "Spotify": "https://open.spotify.com"}
const _PLAYER := "org.mpris.MediaPlayer2"

## Rádios gratuitas na internet: nome e endereço do som.
const ESTACOES := [["SomaFM Groove Salad (calma)", "https://ice1.somafm.com/groovesalad-128-mp3"],
	["SomaFM Drone Zone (para focar)", "https://ice1.somafm.com/dronezone-128-mp3"],
	["SomaFM Deep Space One", "https://ice1.somafm.com/deepspaceone-128-mp3"],
	["SomaFM Beat Blender (batida leve)", "https://ice1.somafm.com/beatblender-128-mp3"],
	["SomaFM Secret Agent (jazz e cinema)", "https://ice1.somafm.com/secretagent-128-mp3"],
	["Radio Paradise (variada)", "https://stream.radioparadise.com/mp3-128"]]
const _TAXA := 44100

## O endereço da rádio no ar, ou vazio.
var no_ar := ""
var aleatorio := false
## "lista", "uma" ou "nada".
var repetir := "lista"
var _ordem: Array[int] = []
var _antena := AudioStreamPlayer.new()
var _ffmpeg := -1
var _ouvido: Thread
var _trava := Mutex.new()
var _sons_na_fila := PackedVector2Array()
var _desligar := false
var _sem_som := 0.0

var musicas := PackedStringArray()
var atual := -1
var pausado := true
var aviso := ""
## O que o Chrome (ou outro programa de música) está tocando: {nome, titulo, artista, tocando}.
var fora := {}
## Só pergunta ao sistema quando o tocador está na tela e na parte da internet.
var olhar_fora := false

var _toca := AudioStreamPlayer.new()
var _onde := 0.0
var _convertendo := -1
var _convertido := ""
var _linha: Thread
var _espera := 0.0
var _mic := false
var _voz := false
var _volume := 0.7


func _ready() -> void:
	# O microfone avisa o grupo "sons": a música para junto.
	add_to_group("sons")
	add_child(_toca)
	_toca.finished.connect(acabou)
	var g := AudioStreamGenerator.new()
	g.mix_rate = _TAXA
	g.buffer_length = 0.5
	_antena.stream = g
	add_child(_antena)
	volume(_volume)


static func busctl() -> String:
	var c := OS.get_environment("EQUIPE_CLAUDIO_BUSCTL")
	return c if c else "busctl"


# Os arquivos do computador

static func na_pasta(pasta: String, fundo := 2) -> PackedStringArray:
	var l := PackedStringArray()
	for f in DirAccess.get_files_at(pasta):
		if f.get_extension().to_lower() in DIRETOS + CONVERTE:
			l.append(pasta.path_join(f))
	l.sort()
	if fundo > 0:
		var dentro := DirAccess.get_directories_at(pasta)
		dentro.sort()
		for d in dentro:
			if l.size() < 500:
				l.append_array(na_pasta(pasta.path_join(d), fundo - 1))
	return l.slice(0, 500)


## Chegou ao fim de uma faixa.
func acabou() -> void:
	if repetir == "uma":
		_onde = 0.0
		_toca.play()
	elif repetir == "nada" and _ultima():
		parar()
	else:
		pular(1)


func _ultima() -> bool:
	return (_ordem.find(atual) if aleatorio else atual) == musicas.size() - 1


func embaralhar(sim: bool) -> void:
	aleatorio = sim
	_ordem.assign(range(musicas.size()))
	if sim:
		_ordem.shuffle()
		# A que está tocando abre a fila nova.
		if atual >= 0:
			_ordem.erase(atual)
			_ordem.push_front(atual)
	mudou.emit()


func abrir_pasta(pasta: String) -> void:
	parar()
	musicas = na_pasta(pasta)
	atual = 0 if not musicas.is_empty() else -1
	embaralhar(aleatorio)
	if aleatorio and atual >= 0:
		atual = _ordem[0]
	aviso = "" if atual >= 0 else "Não achei músicas nessa pasta."
	mudou.emit()


func nome() -> String:
	return musicas[atual].get_file().get_basename() if atual >= 0 else ""


func tocando() -> bool:
	return atual >= 0 and not pausado


func duracao() -> float:
	return _toca.stream.get_length() if _toca.stream else 0.0


func posicao() -> float:
	return _toca.get_playback_position() if _toca.playing else _onde


func tocar(qual := -1) -> void:
	if musicas.is_empty():
		return
	desligar_radio()
	if qual >= 0 and qual != atual:
		parar()
		atual = qual
	pausado = false
	if not _toca.stream:
		_carregar()
	_seguir()
	mudou.emit()


func pausar() -> void:
	if _toca.playing:
		_onde = _toca.get_playback_position()
		_toca.stop()
	pausado = true
	mudou.emit()


func alternar() -> void:
	if pausado:
		tocar()
	else:
		pausar()


func parar() -> void:
	_matar_conversao()
	_toca.stop()
	_toca.stream = null
	_onde = 0.0
	pausado = true
	mudou.emit()


func pular(quanto: int) -> void:
	if musicas.is_empty():
		return
	var era := pausado
	parar()
	if aleatorio and _ordem.size() == musicas.size():
		atual = _ordem[posmod(_ordem.find(atual) + quanto, musicas.size())]
	else:
		atual = posmod(atual + quanto, musicas.size())
	# Pausado, só troca de faixa; tocando (ou no fim de uma), segue tocando.
	if not era:
		tocar()
	mudou.emit()


## Avança (ou volta) alguns segundos.
func andar(segundos: float) -> void:
	if not _toca.stream:
		return
	_onde = clampf(posicao() + segundos, 0.0, maxf(duracao() - 0.2, 0.0))
	if _toca.playing:
		_toca.play(_onde)
	mudou.emit()


func volume(v: float) -> void:
	_volume = clampf(v, 0.0, 1.0)
	_toca.volume_db = linear_to_db(maxf(pow(_volume, 1.6), 0.0001))
	_antena.volume_db = _toca.volume_db


func _carregar() -> void:
	var c := musicas[atual]
	var e := c.get_extension().to_lower()
	if e in CONVERTE:
		var base := Programa._pasta()
		DirAccess.make_dir_recursive_absolute(base)
		_convertido = base + "/musica.ogg"
		DirAccess.remove_absolute(_convertido)
		_convertendo = OS.create_process("ffmpeg", ["-nostdin", "-loglevel", "error", "-y", "-i", c, "-vn", "-c:a", "libvorbis", "-q:a", "6", _convertido])
		if _convertendo < 0:
			_nao_deu("Para este formato falta o ffmpeg.")
		return
	_usar(c, e)


func _usar(caminho: String, tipo: String) -> void:
	var s: AudioStream
	if tipo == "mp3":
		s = AudioStreamMP3.load_from_file(caminho)
	elif tipo == "ogg":
		s = AudioStreamOggVorbis.load_from_file(caminho)
	else:
		s = AudioStreamWAV.load_from_file(caminho)
	if not s:
		_nao_deu("Não consegui tocar " + nome() + ".")
		return
	_toca.stream = s


func _nao_deu(texto: String) -> void:
	aviso = texto
	pausado = true
	mudou.emit()


## Toca, se nada estiver mandando ficar quieto.
func _seguir() -> void:
	if not pausado and _toca.stream and not _mic and not _voz and not _toca.playing:
		aviso = ""
		_toca.play(_onde)


func _calado() -> void:
	# A rádio é ao vivo: enquanto alguém fala, só fica muda.
	_antena.stream_paused = _mic or _voz
	if _mic or _voz:
		if _toca.playing:
			_onde = _toca.get_playback_position()
			_toca.stop()
	else:
		_seguir()


## Enquanto o microfone grava.
func calar(sim: bool) -> void:
	_mic = sim
	_calado()


## Enquanto uma resposta é lida em voz alta.
func abafar(sim: bool) -> void:
	_voz = sim
	_calado()


func _matar_conversao() -> void:
	if _convertendo >= 0 and OS.is_process_running(_convertendo):
		OS.kill(_convertendo)
	_convertendo = -1


func _process(d: float) -> void:
	_tocar_antena(d)
	if _convertendo >= 0 and not OS.is_process_running(_convertendo):
		_convertendo = -1
		if FileAccess.file_exists(_convertido):
			_usar(_convertido, "ogg")
			_seguir()
		else:
			_nao_deu("Não consegui converter " + nome() + ".")
		mudou.emit()
	if _linha and not _linha.is_alive():
		var achou: Dictionary = _linha.wait_to_finish()
		_linha = null
		if achou != fora:
			fora = achou
			mudou.emit()
	_espera -= d
	if olhar_fora and _espera <= 0 and not _linha:
		_espera = 1.5
		_linha = Thread.new()
		_linha.start(_ler_fora.bind(str(fora.get("nome", ""))))


# Rádios da internet: o ffmpeg baixa e entrega o som cru; aqui só toca.

static func endereco_bom(url: String) -> bool:
	return (url.begins_with("http://") or url.begins_with("https://")) and not " " in url and url.length() < 200


func sintonizar(url: String) -> bool:
	desligar_radio()
	if not endereco_bom(url):
		aviso = "O endereço da rádio precisa começar com http."
		mudou.emit()
		return false
	pausar()
	var r := OS.execute_with_pipe("ffmpeg", ["-nostdin", "-loglevel", "quiet", "-protocol_whitelist", "http,https,tcp,tls,crypto",
		"-rw_timeout", "15000000", "-i", url, "-vn", "-f", "s16le", "-ac", "2", "-ar", str(_TAXA), "pipe:1"])
	if r.is_empty():
		_nao_deu("Para as rádios falta o ffmpeg.")
		return false
	_ffmpeg = r.pid
	no_ar = url
	aviso = "Sintonizando…"
	_sem_som = 0.0
	_desligar = false
	_sons_na_fila = PackedVector2Array()
	_antena.play()
	_antena.stream_paused = _mic or _voz
	_ouvido = Thread.new()
	_ouvido.start(_ouvir.bind(r.stdio, _ffmpeg))
	mudou.emit()
	return true


func _ouvir(cano: FileAccess, pid: int) -> void:
	while not _desligar:
		var b := cano.get_buffer(8192)
		if b.is_empty():
			# Vazio com o ffmpeg vivo é só o som que ainda não chegou.
			if not OS.is_process_running(pid):
				break
			OS.delay_msec(20)
			continue
		var som := PackedVector2Array()
		som.resize(b.size() / 4)
		for i in som.size():
			som[i] = Vector2(b.decode_s16(i * 4), b.decode_s16(i * 4 + 2)) / 32768.0
		_trava.lock()
		_sons_na_fila.append_array(som)
		var cheio := _sons_na_fila.size() > _TAXA * 3
		_trava.unlock()
		# Três segundos guardados bastam; o resto espera no cano.
		while cheio and not _desligar:
			OS.delay_msec(100)
			_trava.lock()
			cheio = _sons_na_fila.size() > _TAXA * 2
			_trava.unlock()


func desligar_radio() -> void:
	if no_ar.is_empty() and not _ouvido:
		return
	_desligar = true
	# Matar primeiro: a leitura do cano só então termina.
	if _ffmpeg > 0 and OS.is_process_running(_ffmpeg):
		OS.kill(_ffmpeg)
	_ffmpeg = -1
	if _ouvido:
		_ouvido.wait_to_finish()
		_ouvido = null
	_antena.stop()
	no_ar = ""
	aviso = ""
	mudou.emit()


func _tocar_antena(d: float) -> void:
	if no_ar.is_empty() or _antena.stream_paused:
		return
	var saida := _antena.get_stream_playback() as AudioStreamGeneratorPlayback
	var cabe := saida.get_frames_available()
	_trava.lock()
	var n := mini(cabe, _sons_na_fila.size())
	var pedaco := _sons_na_fila.slice(0, n)
	if n:
		_sons_na_fila = _sons_na_fila.slice(n)
	_trava.unlock()
	if n:
		saida.push_buffer(pedaco)
		_sem_som = 0.0
		if aviso:
			aviso = ""
			mudou.emit()
		return
	_sem_som += d
	if _sem_som > 20 or (_ouvido and not _ouvido.is_alive() and _sem_som > 2):
		desligar_radio()
		aviso = "A rádio não respondeu. Tente outra."
		mudou.emit()


# O que toca fora, no Chrome

static func _sistema(argumentos: Array) -> String:
	var saida := []
	if OS.execute(busctl(), PackedStringArray(argumentos), saida) != 0:
		return ""
	return "\n".join(PackedStringArray(saida))


static func _ler_fora(antes: String) -> Dictionary:
	var nomes: Array[String] = []
	for l in _sistema(["--user", "--no-pager", "--no-legend", "list"]).split("\n", false):
		var n := l.get_slice(" ", 0)
		if n.begins_with(_PLAYER + "."):
			nomes.append(n)
	if nomes.is_empty():
		return {}
	# Primeiro o que já estava; depois o que estiver tocando; depois o navegador.
	nomes.sort_custom(func(a: String, b: String) -> bool: return ("chrom" in a) and not ("chrom" in b))
	var escolhido := {}
	for n in nomes:
		var x := _um(n)
		if x.tocando or (n == antes and not escolhido.get("tocando", false)):
			escolhido = x
			if x.tocando:
				break
		elif escolhido.is_empty():
			escolhido = x
	return escolhido


static func _propriedade(n: String, qual: String) -> Variant:
	var t := _sistema(["--user", "--json=short", "get-property", n, "/org/mpris/MediaPlayer2", _PLAYER + ".Player", qual])
	var d: Variant = JSON.parse_string(t) if t else null
	return d.get("data") if d is Dictionary else null


static func _um(n: String) -> Dictionary:
	var meta: Variant = _propriedade(n, "Metadata")
	var titulo := ""
	var artista := ""
	if meta is Dictionary:
		titulo = str((meta.get("xesam:title", {}) as Dictionary).get("data", ""))
		var a: Variant = (meta.get("xesam:artist", {}) as Dictionary).get("data", [])
		if a is Array:
			artista = ", ".join(PackedStringArray(a))
	return {"nome": n, "titulo": titulo, "artista": artista, "tocando": str(_propriedade(n, "PlaybackStatus")) == "Playing"}


## "PlayPause", "Next", "Previous"; ou "Seek" com os segundos.
func mandar(metodo: String, segundos := 0.0) -> bool:
	var n := str(fora.get("nome", ""))
	if not n.begins_with(_PLAYER + "."):
		return false
	var a := ["--user", "call", "--", n, "/org/mpris/MediaPlayer2", _PLAYER + ".Player", metodo]
	if metodo == "Seek":
		a.append_array(["x", str(int(segundos * 1000000))])
	_espera = 0.3
	return OS.execute(busctl(), PackedStringArray(a)) == 0


static func abrir_site(url: String) -> bool:
	var meu := OS.get_environment("EQUIPE_CLAUDIO_CHROME")
	for c: String in ([meu] if meu else ["google-chrome-stable", "google-chrome", "chromium"]):
		for p in OS.get_environment("PATH").split(":", false) + PackedStringArray([""]):
			var cheio := p.path_join(c) if p else c
			if FileAccess.file_exists(cheio):
				return OS.create_process(cheio, [url]) > 0
	return false


func _exit_tree() -> void:
	desligar_radio()
	_matar_conversao()
	if _linha:
		_linha.wait_to_finish()
		_linha = null
