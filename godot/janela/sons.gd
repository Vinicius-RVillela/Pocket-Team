class_name Sons
extends Node
## Os sons do escritório. Poucos tocadores, um por tipo de som; o volume vem das preferências.

## [chave, nome, explicação, volume de fábrica]
const TIPOS := [["chamado", "Alguém chama", "Quando um agente precisa da sua permissão.", 0.9],
	["pronta", "Missão pronta", "A musiquinha da comemoração.", 0.8],
	["mensagem", "Mensagem nova", "Quando um agente responde.", 0.5],
	["teclado", "Teclado", "Enquanto alguém trabalha na mesa.", 0.4],
	["passos", "Passos", "Quem anda pela sala.", 0.3],
	["papel", "Papel no quadro", "Quando uma tarefa muda de coluna.", 0.4],
	["menu", "Menu", "Ao passar e escolher no menu do programa.", 0.6],
	["bola", "Pebolim", "A bola batendo, quando os agentes jogam.", 0.25],
	["clique", "Botões", "Um toque leve em cada botão.", 0.0],
	["ambiente", "Lá fora", "Vento leve e passarinhos, o tempo todo.", 0.0]]
const TOQUES := {"sino": "Sino", "marimba": "Marimba", "suave": "Suave"}
const GERAL := 0.6

var e: Estado
## Quantas vezes cada tipo tocou.
var tocados := {}
var _tocadores := {}
var _ouvindo := false
var _teclas := 0.0
var _passos := {}
var _acaso := RandomNumberGenerator.new()


func _init(estado: Estado) -> void:
	e = estado
	add_to_group("sons")
	for t: Array in TIPOS:
		var p := AudioStreamPlayer.new()
		p.max_polyphony = 4 if t[0] in ["teclado", "passos"] else 1
		_tocadores[t[0]] = p
		add_child(p)
	_tocadores.teclado.stream = _varios("tecla", 4)
	_tocadores.passos.stream = _varios("passo", 3)
	_tocadores.bola.stream = _varios("tecla", 4)
	_tocadores.menu.stream = _ler("menu_escolhe")
	for n in ["mensagem", "papel", "clique"]:
		_tocadores[n].stream = _ler(n)
	var a: AudioStreamWAV = _ler("ambiente").duplicate()
	a.loop_mode = AudioStreamWAV.LOOP_FORWARD
	a.loop_end = int(a.get_length() * a.mix_rate)
	_tocadores.ambiente.stream = a


func _ready() -> void:
	e.tocou.connect(tocar)
	e.mudou.connect(_ajustar)
	# Todo botão da janela ganha o toque, também os que nascerem depois.
	get_tree().node_added.connect(func(n: Node) -> void:
		if n is BaseButton and not n.has_meta("menu"):
			n.pressed.connect(tocar.bind("clique")))


static func _ler(nome: String) -> AudioStream:
	return load("res://arte/sons/%s.wav" % nome)


static func _varios(nome: String, quantos: int) -> AudioStream:
	var r := AudioStreamRandomizer.new()
	r.random_pitch = 1.12
	r.random_volume_offset_db = 2.5
	for i in quantos:
		r.add_stream(-1, _ler(nome + str(i)))
	return r


func volume(tipo: String) -> float:
	for t: Array in TIPOS:
		if t[0] == tipo:
			return clampf(float(Estado._dic(e.pref("volumes", {})).get(tipo, t[3])), 0, 1)
	return 0.0


## Se este tipo pode soar agora, e a que altura.
func _forca(tipo: String) -> float:
	if _ouvindo or not e.pref("som", true) or e.silencio():
		return 0.0
	if not e.na_frente:
		var atras := str(e.pref("som_atras", "chamados"))
		if atras == "nada" or (atras == "chamados" and tipo not in ["chamado", "pronta"]):
			return 0.0
	# O ouvido percebe o volume em curva.
	return pow(clampf(float(e.pref("volume", GERAL)), 0, 1) * volume(tipo), 1.6)


func tocar(tipo: String, forca := 1.0) -> void:
	var v := _forca(tipo) * forca
	if v <= 0.0005:
		return
	_soar(tipo, v)


## Os sons do menu: "passa", "escolhe" ou "abre".
func menu(qual: String) -> void:
	_tocadores.menu.stream = _ler("menu_" + qual)
	tocar("menu", 0.5 if qual == "passa" else 1.0)


func _soar(tipo: String, v: float) -> void:
	var p: AudioStreamPlayer = _tocadores[tipo]
	if tipo in ["chamado", "pronta"]:
		var toque := str(e.pref("toque", "sino"))
		p.stream = _ler("%s_%s" % [tipo, toque if TOQUES.has(toque) else "sino"])
	p.volume_db = linear_to_db(v)
	p.play()
	tocados[tipo] = tocados.get(tipo, 0) + 1


## Para ouvir nas Configurações, mesmo com o som desligado.
func provar(tipo: String) -> void:
	if tipo == "ambiente":
		_ajustar()
		return
	_soar(tipo, maxf(pow(float(e.pref("volume", GERAL)) * volume(tipo), 1.6), 0.001))


## Enquanto o microfone grava, a sala fica quieta.
func calar(sim: bool) -> void:
	_ouvindo = sim
	if sim:
		for p: AudioStreamPlayer in _tocadores.values():
			p.stop()
	else:
		_ajustar()


func _ajustar() -> void:
	var p: AudioStreamPlayer = _tocadores.ambiente
	var v := _forca("ambiente") if e.pronto else 0.0
	if v > 0.0005:
		p.volume_db = linear_to_db(v)
		if not p.playing:
			p.play()
	elif p.playing:
		p.stop()


## Teclado e passos de quem está na sala. De perto, soam um pouco mais.
func andar(dt: float, pessoas: Array[Personagem], perto: float) -> void:
	var digitando := 0
	for p in pessoas:
		if p.andando():
			var falta: float = _passos.get(p.id, 0.0) - dt
			if falta <= 0:
				falta = 0.31 if p.humor == Personagem.Humor.LIVRE else 0.21
				tocar("passos", perto)
			_passos[p.id] = falta
		elif p.humor == Personagem.Humor.TRABALHANDO and not p.posto:
			digitando += 1
	if digitando:
		_teclas -= dt
		if _teclas <= 0:
			# Em rajadas, como quem pensa entre uma frase e outra.
			_teclas = _acaso.randf_range(0.5, 1.3) if _acaso.randi() % 11 == 0 else _acaso.randf_range(0.07, 0.19) / minf(digitando, 2)
			tocar("teclado", perto)
