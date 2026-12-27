class_name Personagem
extends MeshInstance3D
## Um agente: bonequinho redondo que anda, senta, digita e levanta a mão.

enum Humor { LIVRE, ESPERANDO, TRABALHANDO, CHAMANDO }

const VELOCIDADE := 1.9
const ESCALA := 1.2
## Altura do quadril: é de onde o tronco balança.
const QUADRIL := 0.33
const FESTA := 3.0
## A que altura do chão o fantasma do Muse flutua.
const _FLUTUA := 0.24
const _OSSOS := 16
const _ESCONDIDO := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0, 0.6, 0))

var id: int
var visual: Visual
var mesa: Mapa.Lugar
var destino: Mapa.Lugar
var humor := Humor.LIVRE
var onde: Vector2
## No provador a câmera fica de frente, e não de cima.
var frontal := false
var no_ar := false
## Falando com a pessoa: fica onde está, de frente.
var prosa := false
## Lugar marcado (reunião ou mesa de um colega): vale mais que o humor.
var posto: Mapa.Lugar
## Falando para os colegas, com gestos.
var discursa := false
## Leva uma folha na mão.
var folha := false
## O que está comendo ou bebendo: a peça e quanto ainda resta.
var lanche := ""
var resta := 0.0
## Onde as mãos precisam estar, no mundo (nas hastes do pebolim, por exemplo). Vazio: livres.
var maos: Array[Vector3] = []
## Quanto a rede está inclinada agora.
var balanco := 0.0
## Quanto a mão entra no que está à frente, como a geladeira.
var alcance := 0.0
## Um passinho para o lado, sem sair do lugar.
var passo_lado := 0.0
## O segundo andar, se a sala tem um, e em que andar este está.
var escada: AndarDeCima
var nivel := 0
## O computador de cima que é dele enquanto trabalha com a porta fechada.
var outra_mesa: Mapa.Lugar
## Para onde vai no outro andar: a escada é só o caminho.
var quer: Mapa.Lugar
## Atravessando a escada: os pontos do caminho, no mundo.
var trilha: Array[Vector3] = []
var _indice := 0
## A altura do chão que pisa.
var chao := 0.0
## Usando algo que não se larga no meio (a geladeira, uma partida).
var preso := false
var _papel: MeshInstance3D
var _cracha: Node3D
var _na_mao: MeshInstance3D
var _peca_na_mao := ""
var _sair_em := -1.0
var _mordida := 0.0
var _acaso := RandomNumberGenerator.new()
var _esqueleto: RID
var _alvos: Array[Vector3] = [Vector3(-0.36, 0.42, 0.06), Vector3(0.36, 0.42, 0.06)]
var _direcao := 0.0
var _tempo := 0.0
var _pausa := 0.0
var _altura := 0.0
var _festa := 0.0
var _rota := PackedVector2Array()
## O que o rosto mostra: "", "cansado", "confuso" ou "concentrado". Vem do que o agente vive de verdade.
var expressao := ""
var _sobrancelhas: Array[MeshInstance3D] = []
static var _pelo: StandardMaterial3D
## Velocidade de agora e a mola do corpo.
var _vel := 0.0
var _mola := Vector2.ZERO
var _mola_v := Vector2.ZERO
var _dir_antes := 0.0


func _init(numero: int, jeito: Visual, lugar: Mapa.Lugar, inicio: Vector2) -> void:
	id = numero
	mesa = lugar
	onde = inicio
	_acaso.seed = id * 7919
	_pausa = _acaso.randf() * 3
	_tempo = _acaso.randf() * 5
	_esqueleto = RenderingServer.skeleton_create()
	RenderingServer.skeleton_allocate_data(_esqueleto, _OSSOS)
	custom_aabb = AABB(Vector3(-1, -0.2, -1), Vector3(2, 2.4, 2))
	vestir(jeito)


func _ready() -> void:
	# Ao entrar na cena, o Godot solta o esqueleto.
	RenderingServer.instance_attach_skeleton(get_instance(), _esqueleto)


func _notification(o_que: int) -> void:
	if o_que == NOTIFICATION_PREDELETE:
		RenderingServer.free_rid(_esqueleto)


func vestir(jeito: Visual) -> void:
	visual = jeito
	mesh = Pecas.juntas(jeito.partes())
	material_override = Pecas.material(jeito.tintas())
	RenderingServer.instance_attach_skeleton(get_instance(), _esqueleto)
	_posar(0)
	if jeito.estagiario != (_cracha != null):
		if _cracha:
			_cracha.queue_free()
			_cracha = null
		else:
			_cracha = _novo_cracha()
			add_child(_cracha)


## "ESTAGIÁRIO" escrito no uniforme, na frente e nas costas.
static func _novo_cracha() -> Node3D:
	var no := Node3D.new()
	for lado in [1.0, -1.0]:
		var t := Label3D.new()
		t.text = "ESTAGIÁRIO"
		t.font_size = 48
		t.pixel_size = 0.0016
		t.outline_size = 12
		t.modulate = Color.WHITE
		t.outline_modulate = Color("14532d")
		t.position = Vector3(0, 0.56, 0.27 * lado)
		t.rotation.y = 0.0 if lado > 0 else PI
		no.add_child(t)
	return no


func andando() -> bool:
	return not _rota.is_empty()


func topo() -> Vector3:
	if visual.fantasma():
		return Vector3(onde.x, 2.3 + _FLUTUA + _altura + chao, onde.y)
	return Vector3(onde.x, (2.5 if visual.v.chapeu > 1 else 2.2) + _altura + chao, onde.y)


func meio() -> Vector3:
	return Vector3(onde.x, 0.85 + _altura + chao, onde.y)


func em_festa() -> bool:
	return _festa > 0


## Reação à roupa nova: pula, dá uma volta e abre um sorriso.
func reagir(segundos := FESTA) -> void:
	_festa = segundos


## Larga o lugar onde está e procura outro.
func sair() -> void:
	destino = null
	_pausa = 0


## Larga o lugar daqui a pouco, depois de comemorar.
func sair_depois(segundos: float) -> void:
	_sair_em = segundos


## Vai para este lugar agora, se estiver à toa.
func convidar(l: Mapa.Lugar, mapa: Mapa) -> void:
	_pausa = 30
	_ir(l, mapa)


## À toa, sem conversar nem comer: dá para chamar para uma partida.
func a_toa() -> bool:
	return trilha.is_empty() and humor == Humor.LIVRE and not posto and not prosa and not no_ar and lanche.is_empty() and _festa <= 0


## Parado no lugar, o que está fazendo com o corpo.
func acao() -> String:
	if humor != Humor.LIVRE or posto or no_ar or not _rota.is_empty() or not destino or not lanche.is_empty():
		return ""
	return destino.acao


func pegar_lanche(peca: String) -> void:
	lanche = peca
	resta = 1.0
	_mordida = 0.0


## O que se lê no balão de quem está livre.
func o_que_faz() -> String:
	if not trilha.is_empty():
		return "descendo a escada" if nivel == 1 else "subindo a escada"
	if not lanche.is_empty():
		return Geladeira.LANCHES[lanche][0]
	if andando() or not destino:
		return "no andar de cima" if nivel == 1 and not andando() else ""
	return destino.fazendo


## Pendurado no ponteiro do usuário.
func carregar(p: Vector2, andar_do_ponteiro := 0) -> void:
	trilha = []
	quer = null
	nivel = andar_do_ponteiro
	chao = AndarDeCima.ALTO * nivel
	no_ar = true
	onde = p
	_rota.clear()
	destino = null


func soltar(mapa: Mapa) -> void:
	no_ar = false
	onde = mapa.mais_perto(onde)
	_pausa = 3


## Parado em pose, para o provador.
func posar(dt: float, direcao: float) -> void:
	_tempo += dt
	_direcao = direcao
	_posar(dt)


func _ir(l: Mapa.Lugar, mapa: Mapa) -> void:
	if l.nivel != nivel:
		if not escada or not escada.aberta:
			quer = null
			return
		quer = l
		l = escada.entrada(nivel)
	else:
		quer = null
	if l != destino:
		destino = l
		_rota = mapa.caminho(onde, l.onde)


## Trancado em cima: a porta está fechada e ele está lá.
func trancado() -> bool:
	return nivel == 1 and escada != null and not escada.aberta


func _trabalho() -> Mapa.Lugar:
	return outra_mesa if trancado() and outra_mesa else mesa


func _pela_trilha(dt: float) -> void:
	var com_pressa := humor != Humor.LIVRE or posto != null
	var alvo := trilha[_indice]
	var aqui := Vector3(onde.x, chao, onde.y)
	var degrau := _no_degrau()
	var passo := (0.95 if degrau else VELOCIDADE * 0.8) * (1.8 if com_pressa else 1.0) * dt
	var novo := aqui.move_toward(alvo, passo)
	if Vector2(alvo.x - aqui.x, alvo.z - aqui.z).length() > 0.01:
		_virar(atan2(alvo.x - aqui.x, alvo.z - aqui.z), dt)
	onde = Vector2(novo.x, novo.z)
	chao = novo.y
	_vel = passo / maxf(dt, 0.001)
	if novo.is_equal_approx(alvo):
		_indice += 1
		if _indice >= trilha.size():
			trilha = []
			nivel = 1 - nivel
			chao = AndarDeCima.ALTO * nivel
			destino = null
			_pausa = 0.0
	_posar(dt)


## No trecho inclinado da trilha.
func _no_degrau() -> bool:
	return trilha.size() > _indice and _indice > 0 and not is_equal_approx(trilha[_indice - 1].y, trilha[_indice].y)


## `lugares` já vem sem os que outros estão usando.
func andar(dt: float, mapa: Mapa, lugares: Callable) -> void:
	_tempo += dt
	if _sair_em >= 0:
		_sair_em -= dt
		if _sair_em < 0:
			sair()
	if not lanche.is_empty():
		_comer(dt)
	if no_ar or _festa > 0 or (prosa and humor == Humor.LIVRE and not posto):
		# Parou no meio do caminho: depois precisa procurar a rota de novo.
		if not _rota.is_empty():
			_rota.clear()
			destino = null
		_virar(0, dt)
		_vel = 0.0
		_posar(dt)
		return
	if not trilha.is_empty():
		_pela_trilha(dt)
		return
	# Chegou à escada querendo o outro andar: atravessa, se a porta deixar.
	if quer and escada and destino == escada.entrada(nivel) and _rota.is_empty():
		if escada.aberta:
			trilha = escada.trilha(nivel)
			_indice = 1
			_posar(dt)
			return
		quer = null
		destino = null
	if posto and posto.nivel == nivel or posto and escada and escada.aberta:
		_ir(posto, mapa)
	elif humor != Humor.LIVRE:
		_ir(_trabalho(), mapa)
	elif quer:
		# À toa, mas a caminho do outro andar.
		_ir(quer, mapa)
	elif _rota.is_empty() and not (preso and destino):
		_pausa -= dt
		if _pausa <= 0:
			var opcoes: Array = lugares.call()
			if not lanche.is_empty():
				# Com comida na mão, vai comer num canto em que não precise das mãos.
				opcoes = opcoes.filter(func(l: Mapa.Lugar) -> bool: return l.acao in ["", "tv"])
			# De vez em quando volta para a própria mesa.
			var mesmo := opcoes.is_empty() or _acaso.randi() % 4 == 0
			if mesmo and trancado():
				opcoes = opcoes if not opcoes.is_empty() else [escada.entrada(1)]
				mesmo = false
			_ir(mesa if mesmo else opcoes[_acaso.randi() % opcoes.size()], mapa)
			_pausa = 6 + _acaso.randf() * 10
	if not _rota.is_empty():
		# Quem tem trabalho corre para a mesa.
		var maxima := VELOCIDADE * (1.0 if humor == Humor.LIVRE and not posto else 1.8)
		# Arranca aos poucos e freia chegando no último ponto.
		var perto := onde.distance_to(_rota[_rota.size() - 1])
		_vel = move_toward(_vel, maxima * clampf(perto / 0.6, 0.35, 1.0), maxima * 3.5 * dt)
		var falta := _vel * dt
		while not _rota.is_empty() and falta > 0:
			var alvo := _rota[0]
			var d := onde.distance_to(alvo)
			if d > 0.001:
				_virar(atan2(alvo.x - onde.x, alvo.y - onde.y), dt)
			if d <= falta:
				onde = alvo
				_rota.remove_at(0)
			else:
				onde += (alvo - onde) * (falta / d)
			falta -= d
	elif destino:
		_virar(destino.direcao, dt)
	if _rota.is_empty():
		_vel = 0.0
	_posar(dt)


## Uma mordida ou um gole por vez, parado; andando, só leva.
func _comer(dt: float) -> void:
	if humor != Humor.LIVRE or posto:
		# Chamaram para trabalhar: o lanche fica para depois.
		lanche = ""
		return
	if not _rota.is_empty() or (destino and destino.acao == "geladeira"):
		return
	_mordida += dt
	if _mordida > 1.7:
		_mordida = 0.0
		resta -= 0.17
		if resta <= 0.05:
			lanche = ""
			reagir(0.5)


func _virar(para: float, dt: float) -> void:
	_direcao += angle_difference(_direcao, para) * minf(1, dt * 11)


## As sobrancelhas fazem a expressão. Sem nada a dizer, não aparecem.
func _franzir(cabeca: Transform3D, alegre: bool) -> void:
	var jeito := "feliz" if alegre and humor != Humor.CHAMANDO else expressao
	if jeito.is_empty() and _sobrancelhas.is_empty():
		return
	if _sobrancelhas.is_empty():
		if not _pelo:
			_pelo = StandardMaterial3D.new()
			_pelo.albedo_color = Color("3a2a33")
			_pelo.roughness = 0.9
		var malha := CapsuleMesh.new()
		malha.radius = 0.016
		malha.height = 0.13
		malha.radial_segments = 8
		malha.rings = 2
		for i in 2:
			var o := MeshInstance3D.new()
			o.mesh = malha
			o.material_override = _pelo
			o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(o)
			_sobrancelhas.append(o)
	for i in 2:
		var lado := i * 2 - 1.0
		var alto := 0.16
		# Positivo levanta a ponta de dentro.
		var giro := 0.0
		match jeito:
			"cansado":
				giro = 0.3
				alto = 0.135
			"concentrado":
				giro = -0.35
				alto = 0.14
			"confuso":
				giro = 0.1 if i else -0.25
				alto = 0.195 if i else 0.14
			"feliz":
				alto = 0.19
		_sobrancelhas[i].visible = not jeito.is_empty()
		_sobrancelhas[i].transform = cabeca * Transform3D(Basis(Vector3.BACK, PI / 2 - lado * giro), Vector3(0.152 * lado, alto, 0.405))


## Mola amortecida: o tronco inclina para a frente ao andar e para dentro nas curvas,
## passa um pouco do ponto ao parar e assenta. A cabeça vai atrás, mais mole.
func _balancar(dt: float) -> void:
	if dt <= 0:
		return
	var passo := minf(dt, 0.04)
	var giro := clampf(angle_difference(_dir_antes, _direcao) / dt, -5.0, 5.0)
	_dir_antes = _direcao
	var alvo := Vector2(_vel * 0.09, -giro * _vel * 0.035)
	_mola_v += ((alvo - _mola) * 90.0 - _mola_v * 9.0) * passo
	_mola += _mola_v * passo


## Estica um tubo de `a` até `b`.
static func _ligar(a: Vector3, b: Vector3) -> Transform3D:
	var d := b - a
	var tam := maxf(d.length(), 0.001)
	return Transform3D(Basis(Quaternion(Vector3.UP, d / tam)) * Basis.from_scale(Vector3(1, tam, 1)), a)


func _posar(dt: float) -> void:
	var trabalha := humor == Humor.TRABALHANDO and not posto
	var sentado := trilha.is_empty() and _rota.is_empty() and not no_ar and destino != null and destino.sentado and quer == null
	_altura = lerpf(_altura, 0.75 if no_ar else (0.05 if sentado else 0.0), 1 - exp(-dt * (14.0 if no_ar else 10.0)))
	var passo := _tempo * 10 * (1.0 if humor == Humor.LIVRE else 1.5)
	var pulo := 0.0
	var gira := 0.0
	var tomba := 0.0
	var volteio := 0.0
	var estica := 1.0
	var faz := acao()
	var deitado := faz in ["cochilar", "rede"]
	var na_mao := ""
	var gira_mao := Vector3.ZERO
	if faz != "pebolim":
		passo_lado = lerpf(passo_lado, 0, 0.1)
	var esq := Vector3(-0.37, 0.5, 0.06)
	var dir := Vector3(0.37, 0.5, 0.06)
	var pe_e := Vector3(-0.125, 0.095, 0)
	var pe_d := Vector3(0.125, 0.095, 0)
	if _festa > 0:
		_festa -= dt
		var onda := sin(_tempo * 9)
		pulo = absf(onda) * 0.2
		estica = 1 + (absf(onda) - 0.5) * 0.09
		# Uma volta completa no começo, para mostrar as costas.
		volteio = smoothstep(0, 0.9, FESTA - clampf(_festa, 0, FESTA)) * TAU
		esq = Vector3(-0.46, 1.12 + onda * 0.06, 0.1)
		dir = Vector3(0.46, 1.12 - onda * 0.06, 0.1)
		pe_e = Vector3(-0.14, 0.095 + pulo, 0)
		pe_d = Vector3(0.14, 0.095 + pulo, 0)
	elif no_ar:
		var s := sin(_tempo * 9)
		gira = s * 0.1
		esq = Vector3(-0.48, 0.98 + s * 0.07, 0.08)
		dir = Vector3(0.48, 0.98 - s * 0.07, 0.08)
		pe_e = Vector3(-0.12, 0.02, s * 0.16)
		pe_d = Vector3(0.12, 0.02, -s * 0.16)
	elif not _rota.is_empty() or not trilha.is_empty():
		var s := sin(passo)
		var c := cos(passo)
		pulo = absf(s) * 0.045
		estica = 1 + (absf(s) - 0.5) * 0.05
		gira = s * 0.12
		tomba = 0.08
		esq = Vector3(-0.36, 0.53 + maxf(0, s) * 0.06, 0.03 + s * 0.24)
		dir = Vector3(0.36, 0.53 + maxf(0, -s) * 0.06, 0.03 - s * 0.24)
		pe_e = Vector3(-0.125, 0.095 + maxf(0, -c) * 0.13, -s * 0.23)
		pe_d = Vector3(0.125, 0.095 + maxf(0, c) * 0.13, s * 0.23)
		if _no_degrau():
			# Na escada: levanta bem o pé a cada degrau e, subindo, inclina para a frente.
			passo_lado = 0.0
			pe_e.y += maxf(0, -c) * 0.14
			pe_d.y += maxf(0, c) * 0.14
			tomba = -0.02 if nivel == 1 else 0.2
	else:
		# Respira: estica um pouquinho para cima.
		estica = 1 + sin(_tempo * 2.2 + id) * 0.014
		if sentado:
			pe_e = Vector3(-0.135, 0.24, 0.4)
			pe_d = Vector3(0.135, 0.24, 0.4)
			esq = Vector3(-0.27, 0.48, 0.25)
			dir = Vector3(0.27, 0.48, 0.25)
		if trabalha:
			esq = Vector3(-0.15, 0.69 + absf(sin(_tempo * 17)) * 0.045, 0.44)
			dir = Vector3(0.15, 0.69 + absf(cos(_tempo * 15)) * 0.045, 0.44)
			tomba = 0.07
		elif posto and discursa:
			# Cada mão no seu ritmo, como quem explica.
			esq = Vector3(-0.36, 0.66 + sin(_tempo * 5.1) * 0.1, 0.34)
			dir = Vector3(0.36, 0.72 + sin(_tempo * 6.3 + 1) * 0.13, 0.34)
			gira = sin(_tempo * 1.7) * 0.1
		elif posto and folha:
			dir = Vector3(0.2, 0.74 + sin(_tempo * 3) * 0.02, 0.5)
		elif not lanche.is_empty() and humor == Humor.LIVRE:
			na_mao = lanche
			var bebe: bool = Geladeira.LANCHES[lanche][1]
			# Leva à boca, morde (ou vira o copo) e desce.
			var sobe := smoothstep(0.35, 0.75, _mordida) - smoothstep(1.2, 1.6, _mordida)
			dir = Vector3(0.3, 0.62, 0.3).lerp(Vector3(0.06, 1.0, 0.41), sobe)
			gira_mao.x = -0.9 * sobe if bebe else 0.0
			if sobe > 0.95 and not bebe:
				tomba = sin(_tempo * 22) * 0.02
		elif faz == "geladeira":
			dir = Vector3(0.3, 0.62, 0.26).lerp(Vector3(0.12, 0.98, 0.62), alcance)
			esq = Vector3(-0.42, 0.85, 0.36)
			tomba = 0.12 * alcance
		elif faz == "cozinhar":
			na_mao = "mao_colher"
			dir = Vector3(0.12 + cos(_tempo * 4.5) * 0.09, 0.92, 0.46 + sin(_tempo * 4.5) * 0.07)
			esq = Vector3(-0.26, 0.82, 0.42)
			tomba = 0.06
		elif faz == "churrasco":
			na_mao = "mao_espeto"
			dir = Vector3(0.16 + sin(_tempo * 1.6) * 0.1, 0.98, 0.5)
			esq = Vector3(-0.36, 0.7, 0.2)
			gira_mao = Vector3(1.35, 0, sin(_tempo * 2.4) * 0.9)
		elif faz == "lupa" or (posto and posto.acao == "lupa"):
			# Passa a lupa devagar, de um lado para o outro, e se inclina para ver.
			na_mao = "mao_lupa"
			dir = Vector3(0.1 + sin(_tempo * 1.1) * 0.2, 0.93 + sin(_tempo * 2.2) * 0.03, 0.5)
			esq = Vector3(-0.32, 0.6, 0.22)
			gira_mao = Vector3(0.35, 0, -0.35)
			tomba = 0.1
			gira = sin(_tempo * 1.1) * 0.12
		elif faz == "lavar":
			na_mao = "mao_caneca"
			dir = Vector3(0.08, 0.86, 0.44)
			esq = Vector3(-0.08 + sin(_tempo * 9) * 0.06, 0.9 + cos(_tempo * 9) * 0.03, 0.46)
			gira_mao.z = sin(_tempo * 3) * 0.4
		elif faz == "ler":
			na_mao = "mao_livro"
			dir = Vector3(0.13, 0.78, 0.42)
			esq = Vector3(-0.17, 0.78, 0.42)
			gira_mao.x = -0.75
		elif faz == "regar":
			na_mao = "mao_regador"
			dir = Vector3(0.12, 0.92 + sin(_tempo * 2) * 0.02, 0.46)
			gira_mao.x = 0.55 + sin(_tempo * 2) * 0.12
		elif faz == "cafe":
			na_mao = "mao_caneca"
			var gole := maxf(0, sin(_tempo * 1.4))
			dir = Vector3(0.28, 0.66, 0.34).lerp(Vector3(0.07, 0.99, 0.4), smoothstep(0.35, 0.8, gole))
			gira_mao.x = -0.8 * smoothstep(0.6, 0.95, gole)
		elif faz == "celular":
			na_mao = "mao_celular"
			dir = Vector3(0.1, 0.76, 0.42)
			esq = Vector3(-0.08, 0.7 + absf(sin(_tempo * 7)) * 0.03, 0.44)
			gira_mao.x = -0.7
		elif faz == "dancar":
			var b := sin(_tempo * 7.5)
			pulo = absf(b) * 0.1
			gira = b * 0.35
			estica = 1 + (absf(b) - 0.5) * 0.07
			esq = Vector3(-0.44, 0.9 + maxf(0, b) * 0.35, 0.16)
			dir = Vector3(0.44, 0.9 + maxf(0, -b) * 0.35, 0.16)
			pe_e = Vector3(-0.16, 0.095 + maxf(0, b) * 0.1, 0.04)
			pe_d = Vector3(0.16, 0.095 + maxf(0, -b) * 0.1, 0.04)
		elif faz == "abracar":
			esq = Vector3(-0.28, 0.72 + sin(_tempo * 2.4) * 0.02, 0.5)
			dir = Vector3(0.28, 0.72 + sin(_tempo * 2.4) * 0.02, 0.5)
			tomba = 0.16
			gira = sin(_tempo * 2.4) * 0.1
		elif faz == "mexer":
			esq = Vector3(-0.16, 0.95 + sin(_tempo * 3.1) * 0.12, 0.5)
			dir = Vector3(0.16, 0.95 + sin(_tempo * 2.3 + 2) * 0.14, 0.5)
		elif faz == "quadro":
			dir = Vector3(0.2 + sin(_tempo * 1.3) * 0.12, 1.15 + sin(_tempo * 2.1) * 0.1, 0.45)
		elif faz == "socorros" or (posto and posto.acao == "socorros"):
			dir = Vector3(0.18, 1.06 + sin(_tempo * 3.0) * 0.08, 0.48)
			esq = Vector3(-0.2, 0.86, 0.42)
		elif deitado:
			pe_e = Vector3(-0.13, 0.0, 0.02)
			pe_d = Vector3(0.13, 0.0, 0.02)
			esq = Vector3(-0.2, 0.62, 0.22)
			dir = Vector3(0.2, 0.62, 0.22)
			estica = 1 + sin(_tempo * 1.6) * 0.025
		elif humor == Humor.CHAMANDO:
			pulo += absf(sin(_tempo * 6)) * 0.07
			dir = Vector3(0.5 + sin(_tempo * 10) * 0.09, 1.4, 0.08)

	if na_mao.is_empty() and not lanche.is_empty() and not no_ar and _festa <= 0:
		# Andando com o lanche na mão.
		na_mao = lanche
		dir = Vector3(0.3, 0.66, 0.32)
	var fantasma := visual.fantasma()
	var flutua := 0.0
	if fantasma:
		# Sobe e desce devagar; andando, se inclina e desliza, sem passos.
		flutua = 0.05 if deitado else _FLUTUA + sin(_tempo * 1.9 + id) * 0.06
		if not _rota.is_empty():
			pulo = 0.0
			gira = sin(_tempo * 2.6) * 0.08
			tomba = 0.2
			estica = 1.02
			esq = Vector3(-0.4, 0.6, -0.12)
			dir = Vector3(0.4, 0.6, -0.12) if na_mao.is_empty() and not folha else dir
		elif na_mao.is_empty() and maos.is_empty() and dir == Vector3(0.37, 0.5, 0.06):
			# À toa, os bracinhos balançam no ar.
			esq = Vector3(-0.42, 0.66 + sin(_tempo * 2.3) * 0.05, 0.16)
			dir = Vector3(0.42, 0.66 + sin(_tempo * 2.3 + 1) * 0.05, 0.16)
		if trabalha or faz not in ["", "dancar", "cochilar", "rede"]:
			# O corpo flutua, mas as mãos continuam na altura das coisas.
			esq.y -= flutua / ESCALA
			dir.y -= flutua / ESCALA
	transform = Transform3D(Basis(Vector3.UP, _direcao + volteio) * ESCALA, Vector3(onde.x, _altura + flutua + chao, onde.y + passo_lado))
	if deitado:
		# De costas no colchão, com a cabeça no travesseiro.
		transform = Transform3D(Basis(Vector3.UP, _direcao) * Basis(Vector3.RIGHT, -PI / 2) * ESCALA, Vector3(onde.x, 0.62 + flutua, onde.y) + Basis(Vector3.UP, _direcao) * Vector3(0, 0, 0.55))
		if faz == "rede":
			# Um pouco mais alto que o colchão, e balançando em volta dos ganchos.
			transform.origin.y = 0.78 + flutua
			var gancho := Vector3(onde.x, Varanda.GANCHO, onde.y)
			transform = Transform3D(Basis(), gancho) * Transform3D(Basis(Vector3.BACK, balanco), Vector3.ZERO) * Transform3D(Basis(), -gancho) * transform
			esq = Vector3(-0.3, 1.18, -0.12)
			dir = Vector3(0.2, 0.66, 0.24)
	if faz == "pebolim" and maos.size() == 2:
		var volta_ao_corpo := transform.affine_inverse()
		esq = volta_ao_corpo * maos[0]
		dir = volta_ao_corpo * maos[1]
		tomba = 0.1
	_balancar(dt)
	if estica == 1.0 and not deitado:
		# Respira.
		estica = 1.0 + sin(_tempo * 1.9 + id) * 0.012
	var tronco := Transform3D(Basis(Vector3.UP, gira) * Basis(Vector3.RIGHT, tomba + _mola.x) * Basis(Vector3.BACK, _mola.y)
		* Basis.from_scale(Vector3(2 - estica, estica, 2 - estica)), Vector3(0, QUADRIL + pulo, 0))
	# Rosto erguido, para a câmera de cima ver; de vez em quando olha em volta.
	var ergue := -0.2 if trabalha else (-0.03 if frontal else -0.32)
	var volta := sin(_tempo * 0.6 + id * 2) * (0.1 if frontal else 0.28) if humor == Humor.LIVRE else 0.0
	var cabeca := tronco * Transform3D(Basis(Vector3.UP, volta - gira) * Basis(Vector3.RIGHT, ergue - tomba - _mola.x * 0.6 - _mola_v.x * 0.03) * Basis(Vector3.BACK, -_mola.y * 0.5), Vector3(0, 0.88, 0))
	if fantasma:
		# Corpo e cabeça são uma peça só: o rosto acompanha, e é o corpo todo que se ergue para a câmera.
		tronco = tronco * Transform3D(Basis(Vector3.UP, volta) * Basis(Vector3.RIGHT, (ergue - tomba) * 0.55), Vector3.ZERO)
		cabeca = tronco * Transform3D(Basis.IDENTITY, Vector3(0, 0.88, 0))
	var alegre := _festa > 0 or no_ar or humor == Humor.CHAMANDO or faz in ["dancar", "pebolim"] or (na_mao == lanche and na_mao != "" and _rota.is_empty() and dir.y > 0.9)
	var piscando := fmod(_tempo + id * 1.3, 3.7) < 0.13
	var olhos := 4 if _festa > 0 or faz in ["dancar", "abracar"] else (3 if piscando or deitado else 2)
	_osso(0, tronco)
	_osso(1, cabeca)
	var cansado := expressao == "cansado" and olhos == 2
	for i in [2, 3, 4]:
		# Cansado, as pálpebras pesam: o olho aberto fica pela metade.
		_osso(i, (cabeca * Transform3D(Basis.from_scale(Vector3(1, 0.55, 1)), Vector3(0, -0.012, 0)) if cansado else cabeca) if i == olhos else _ESCONDIDO)
	_franzir(cabeca, alegre)
	# As sobrancelhas de sempre dão lugar às de expressão.
	_osso(15, _ESCONDIDO if _sobrancelhas.size() and _sobrancelhas[0].visible else cabeca)
	_osso(5, _ESCONDIDO if alegre else cabeca)
	_osso(6, cabeca if alegre else _ESCONDIDO)
	# As mãos seguem o gesto com atraso, sem saltos entre uma pose e outra.
	var k := 1 - exp(-dt * (30.0 if faz == "pebolim" else 24.0 if trabalha or not _rota.is_empty() else 9.0))
	for i in 2:
		var l := i * 2 - 1.0
		_alvos[i] = _alvos[i].lerp((esq if i == 0 else dir) + Vector3(0, pulo, 0), k)
		var braco := _ligar(Vector3(l * 0.215, QUADRIL + 0.4 + pulo, 0), _alvos[i])
		_osso(7 + i, braco)
		# A mão continua a linha do braço.
		_osso(9 + i, Transform3D(braco.basis.orthonormalized() * Basis(Vector3.BACK, PI), _alvos[i]))
		var pe := pe_e if i == 0 else pe_d
		_osso(11 + i, _ligar(Vector3(l * 0.12, QUADRIL + 0.04 + pulo, 0), pe + Vector3(0, 0.07, -0.035)))
		_osso(13 + i, Transform3D(Basis.IDENTITY, pe))
	if not na_mao.is_empty() or not _peca_na_mao.is_empty():
		_segurar(na_mao, gira_mao)
	if folha and not _papel:
		_papel = MeshInstance3D.new()
		var c := BoxMesh.new()
		c.size = Vector3(0.26, 0.34, 0.012)
		_papel.mesh = c
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("fffaf0")
		_papel.material_override = m
		add_child(_papel)
	if _papel:
		_papel.visible = folha
		_papel.position = _alvos[1] + Vector3(-0.04, 0.12, 0.05)
		_papel.rotation = Vector3(-0.5, 0, 0)


## Põe na mão direita a peça certa, do tamanho que ainda resta.
func _segurar(peca: String, giro: Vector3) -> void:
	if peca != _peca_na_mao:
		_peca_na_mao = peca
		if peca.is_empty():
			_na_mao.visible = false
			return
		if not _na_mao:
			_na_mao = MeshInstance3D.new()
			_na_mao.material_override = Pecas.material({})
			add_child(_na_mao)
		_na_mao.mesh = Pecas.malha(peca)
		_na_mao.visible = true
	if peca.is_empty():
		return
	var t := 1.0
	if peca == lanche and not Geladeira.LANCHES[peca][1]:
		t = 0.45 + 0.55 * resta
	var meio_das_maos := (_alvos[0] + _alvos[1]) / 2 if peca == "mao_livro" else _alvos[1]
	_na_mao.transform = Transform3D(Basis.from_euler(giro) * Basis.from_scale(Vector3.ONE * t), meio_das_maos + Vector3(0, 0.06, 0.07))


func _osso(i: int, t: Transform3D) -> void:
	RenderingServer.skeleton_bone_set_transform(_esqueleto, i, t)
