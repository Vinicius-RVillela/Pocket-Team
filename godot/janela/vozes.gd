class_name Vozes
extends Node
## Lê as respostas em voz alta, neste computador, com uma voz para cada agente.
## Usa o Piper, se `vozes.sh` o instalou, ou o espeak-ng do sistema.

## Começou ou parou de falar; `id` é a mensagem, ou -1.
signal mudou(id: int)

var _toca := AudioStreamPlayer.new()
var _pid := -1
var _id := -1
var _wav := ""


func _ready() -> void:
	add_to_group("vozes")
	add_child(_toca)
	_toca.finished.connect(calar)
	set_process(false)


static func pasta() -> String:
	var p := OS.get_environment("POCKET_VOZES")
	if p:
		return p
	var d := OS.get_environment("XDG_DATA_HOME")
	return (d if d else OS.get_environment("HOME") + "/.local/share") + "/pocket-team-vozes"


## Os modelos do Piper que falam a língua pedida.
static func modelos(lingua: String) -> PackedStringArray:
	var l := PackedStringArray()
	for f in DirAccess.get_files_at(pasta()):
		if f.begins_with(lingua + "_") and f.ends_with(".onnx"):
			l.append(pasta() + "/" + f)
	l.sort()
	return l


static func _espeak() -> String:
	for c in OS.get_environment("PATH").split(":", false):
		if FileAccess.file_exists(c + "/espeak-ng"):
			return c + "/espeak-ng"
	return ""


static func tem() -> bool:
	return (FileAccess.file_exists(pasta() + "/bin/piper") and not modelos("pt").is_empty()) or not _espeak().is_empty()


## "en" ou "pt", pelas palavras mais comuns.
static func lingua(texto: String) -> String:
	var t := " " + texto.to_lower().replace("\n", " ") + " "
	var en := 0
	var pt := 0
	for p in ["the", "and", "is", "you", "of", "to", "it", "this"]:
		en += t.count(" %s " % p)
	for p in ["de", "que", "não", "para", "um", "uma", "o", "é"]:
		pt += t.count(" %s " % p)
	return "en" if en > pt else "pt"


## Tira o que não se lê: blocos de código, marcas e endereços compridos.
static func limpar(texto: String) -> String:
	var r := RegEx.create_from_string("(?s)```.*?(```|$)")
	var t := r.sub(texto, " (código) ", true)
	r.compile("https?://\\S+")
	t = r.sub(t, " (link) ", true)
	r.compile("[*_#`|>]+")
	return r.sub(t, " ", true).strip_edges().left(4000)


func falando() -> int:
	return _id


## `vez` é a posição do agente na sala: cada um fica com uma voz e um tom.
func ler(id: int, texto: String, vez: int) -> void:
	var outra := _id != id
	calar()
	var t := limpar(texto)
	if not outra or t.is_empty():
		return
	var l := lingua(t)
	var base := Programa._pasta()
	DirAccess.make_dir_recursive_absolute(base)
	var entrada := base + "/fala.txt"
	_wav = base + "/fala.wav"
	DirAccess.remove_absolute(_wav)
	var f := FileAccess.open(entrada, FileAccess.WRITE)
	if not f:
		return
	f.store_string(t.replace("\n", " "))
	f.close()
	var piper := pasta() + "/bin/piper"
	var m := modelos(l)
	if FileAccess.file_exists(piper) and not m.is_empty():
		_pid = OS.create_process(piper, ["--model", m[vez % m.size()], "--input-file", entrada, "--output-file", _wav])
	elif _espeak():
		var tom := ["+m3", "+f3", "+m1", "+f4", "+m5", "+f2", "+m7", "+f5"]
		_pid = OS.create_process(_espeak(), ["-v", ("en-us" if l == "en" else "pt-br") + tom[vez % tom.size()], "-s", "165", "-f", entrada, "-w", _wav])
	if _pid < 0:
		return
	# Com poucas vozes, o tom separa quem repete a mesma.
	_toca.pitch_scale = [1.0, 0.94, 1.06, 0.9, 1.1, 0.97, 1.03][vez % 7]
	_id = id
	set_process(true)
	mudou.emit(_id)


func _process(_d: float) -> void:
	if _pid < 0 or OS.is_process_running(_pid):
		return
	_pid = -1
	set_process(false)
	var s: AudioStreamWAV = AudioStreamWAV.load_from_file(_wav) if FileAccess.file_exists(_wav) else null
	if not s:
		calar()
		return
	_toca.stream = s
	_toca.play()


func calar() -> void:
	if _pid >= 0 and OS.is_process_running(_pid):
		OS.kill(_pid)
	_pid = -1
	set_process(false)
	_toca.stop()
	if _id >= 0:
		_id = -1
		mudou.emit(-1)


func _exit_tree() -> void:
	calar()
