class_name Escritorio
extends Node3D
## A sala em 3D: móveis, luz e os personagens.

## Da parede da esquerda à da direita. A ala do pebolim e do debate começa em x = 8,5.
const ESQUERDA := -8.5
const DIREITA := 13.5
const LARGURA := DIREITA - ESQUERDA
const CENTRO := (DIREITA + ESQUERDA) / 2
const PEBOLIM_X := 11.1
const DEBATE_X := 10.7
const SOCORROS_X := 9.35
const GELADEIRA_X := 7.5
const PAREDES: Array[Color] = [Color("4f9fc4"), Color("6bb58f"), Color("e58f6b"), Color("d98ba9"), Color("8c82cf"), Color("e8c36a"), Color("5d6785"),
	Color("e06a6a"), Color("3f8f83"), Color("b8c4a0"), Color("f0b7a0"), Color("7ec8d8"), Color("a86fb8"), Color("efe6d8")]
const PISOS: Array[Color] = [Color("efc08a"), Color("b9794a"), Color("d9d3e0"), Color("8fb4c9"), Color("9cc79a"), Color("6a5a74"), Color("f3dcc0"), Color("8a4f35"), Color("c96f6f"), Color("5f7f9c")]
const FUNDOS: Array[Color] = [Color("8e6bb0"), Color("4c6fa5"), Color("3f8f83"), Color("d9825b"), Color("3a3354")]
const TEMAS := ["Escritório", "Marketing", "Aplicativos", "Loja", "Cozinha", "Cafeteria", "Biblioteca", "Laboratório", "Praia"]
const _ARMARIO_X := -7.25
## O quadro de gráficos e a TV ficam juntos, no vão entre as mesas, embaixo do mural.
const USO_X := -1.75
const TV_X := -3.85
const BUSCA_X := 4.95
const BOTAO_DEBATE_X := 9.4
## Livre em todos os temas, entre a mesa redonda e as peças do tema.
const BOTAO_SKILLS_X := -0.1
## O quadro branco grande fica entre os dois botões.
const IDEIAS_X := (BUSCA_X + BOTAO_DEBATE_X) / 2
## De uma fileira de mesas à outra.
const PASSO_DAS_MESAS := 3.5
## Longe da parede do fundo, para se ver e chegar ao que está encostado nela.
const PRIMEIRA_MESA := 4.3
## Quantas fileiras a mais a sala tem, além da folga que toda sala já tem.
const TAMANHOS := ["Normal", "Grande", "Enorme"]
## Para onde a câmera olha.
const ALVO := Vector3((ESQUERDA + Varanda.FIM) / 2, 0.4, 0.75)
const _NOITE := Color("2b2340")
const _CLARO := Color("fff6e9")

var fundo: float
var mapa: Mapa
## A obra desta sala; nada, ela é a de sempre.
var planta: Planta
var casca: Casca
## Os móveis não deixam chegar a um pedaço que foi somado.
var tapado := false
## Quanto a parede da direita, e a varanda com ela, andou para fora.
var recuo := 0.0
## Para onde a câmera olha, os cantos que ela tem de mostrar e a distância dela.
var alvo := ALVO
var distancia := 40.0
## A mesma, contando a rodinha.
var longe := 40.0
var _cantos: Array[Vector3] = []
var _fundura: float
var pessoas: Array[Personagem] = []
var aparencia: Dictionary
var armario: MeshInstance3D
var abrir_armario := false
var camera := Camera3D.new()
var filmadora: Filmadora
var _portas: Array[MeshInstance3D] = []
var _abertura := 1.0
var _lugares: Array[Mapa.Lugar] = []
## Bancos da mesa redonda, na ordem em que a reunião os ocupa.
var cadeiras: Array[Mapa.Lugar] = []
## Ao lado de cada mesa, na ordem de `pessoas`: onde fica quem traz um recado.
var visitas: Array[Mapa.Lugar] = []
var reuniao := false
var mural := Mural.new()
var quadro_uso := QuadroUso.new()
var tv := TvDaSala.new()
var botao_busca := BotaoBusca.new()
var botao_debate := BotaoBusca.new("Debate", Color("23a45a"))
var botao_skills := BotaoBusca.new("Skills", Color("8b35d6"))
var quadro_ideias: QuadroIdeias
var geladeira: Geladeira
var pebolim: Pebolim
var socorros: Socorros
var bancada: Bancada
var relogio := RelogioDeParede.new()
var trofeu := Trofeu.new()
var varanda: Varanda
var detetive: Detetive
var bicho: Bicho
var quadro_negro: QuadroNegro
var _chovendo := false
## Vagas da decoração e o que está em cada uma.
var vagas: Array[Decoracao.Vaga] = []
var postas := {}
var _pecas := {}
var _pebolim: Array[Mapa.Lugar] = []
var _na_geladeira: Mapa.Lugar
var _convite := 0.0
var _so := 0.0
var _mat: ShaderMaterial
var _lampadas: Array[OmniLight3D] = []
var _fachos: Array[MeshInstance3D] = []
var _tvs: Array[MeshInstance3D] = []
var _telas: Array[ShaderMaterial] = []
var _brilhos: Array[float] = []
## O que está em cima de cada mesa, na ordem de `pessoas`.
var objetos: Array[ObjetoDaMesa] = []
## O que se arrasta em "Editar sala": {id, nos: Array[Node3D] (o primeiro é a peça), meio: Vector2, alto}.
var arrastaveis: Array[Dictionary] = []
## Bolas e coisas que balançam, só no Ultra.
var fisica: Fisica
## O segundo andar e o chão dele para quem anda; nulos se a pessoa o desligou.
var andar_de_cima: AndarDeCima
var mapa_cima: Mapa
var _anel: MeshInstance3D
var _escolhido: Personagem
var _fogo: Node3D
var _janelas: Array[MeshInstance3D] = []
var _relogio := 0.0


static func tema_do_nome(nome: String) -> int:
	var n := nome.to_lower()
	var tem := func(l: Array) -> bool: return l.any(func(p: String) -> bool: return n.contains(p))
	if tem.call(["marketing", "anúncio", "propaganda", "conteúdo", "social"]):
		return 1
	if tem.call(["app", "aplicativo", "celular", "desenvolv", "jogo", "program"]):
		return 2
	if tem.call(["loja", "venda", "estoque", "produto"]):
		return 3
	if tem.call(["cozinha", "restaurante", "comida", "receita", "lanche"]):
		return 4
	return 0


## A aparência que a pessoa escolheu, com o tema tirado do nome se ela não escolheu nenhum.
static func aparencia_de(projeto: Dictionary) -> Dictionary:
	var a := {"tema": tema_do_nome(str(projeto.get("nome", "")))}
	if projeto.get("aparencia") is Dictionary:
		a.merge(projeto.aparencia, true)
	return a


## `onde` guarda a posição de quem já estava na sala, para continuar de onde parou.
func _init(agentes: Array, jeito: Dictionary, onde := {}) -> void:
	aparencia = jeito
	var n := agentes.size()
	var colunas := 2 if n <= 4 else (3 if n <= 6 else 4)
	var linhas := clampi(ceili(float(n) / colunas), 2, 3)
	var fileiras := mini(linhas + 1 + clampi(int(jeito.get("tamanho", 0)), 0, TAMANHOS.size() - 1), 5)
	fundo = 5.2 + fileiras * 3.0
	planta = Planta.new(jeito.get("planta"), fundo)
	if planta.vazia():
		planta = null
	else:
		fundo = planta.prof
		recuo = planta.direita
	mapa = Mapa.new(Varanda.FIM + recuo - ESQUERDA, fundo, (Varanda.FIM + recuo + ESQUERDA) / 2, planta)
	_medir_camera()
	_moveis(fileiras)
	_lugar_comum()
	_decorar(-fundo / 2 + PRIMEIRA_MESA + (linhas - 1) * PASSO_DAS_MESAS)
	var no_corredor := Vector2(4.4, -fundo / 2 + 3.6)
	quadro_negro = QuadroNegro.new(_posto("negro", no_corredor if not planta else mapa.mais_perto(no_corredor)))
	add_child(quadro_negro)
	_arrastavel("negro", [quadro_negro], Vector2(QuadroNegro.LARGO / 2, 0.35), 1.7)
	mapa.ocupar(quadro_negro.position.x, quadro_negro.position.z, QuadroNegro.LARGO, 0.7)
	if planta:
		casca.sombrear(mapa.moveis())
	detetive = Detetive.new(varanda, mapa, fundo, onde.get(Detetive.NUMERO, Vector2.INF))
	add_child(detetive)
	bicho = Bicho.new(mapa, onde.get(Bicho.NUMERO, Vector2(2.0, fundo / 2 - 2.4)), int(aparencia.get("bicho", 0)), str(aparencia.get("bicho_nome", "")))
	add_child(bicho)
	var tela_vazia := Visual.CORES[0]
	for i in maxi(n, 1):
		var x: float = -2.4 + (i % colunas - (colunas - 1) / 2.0) * {2: 4.6, 3: 3.4, 4: 2.8}[colunas]
		@warning_ignore("integer_division")
		var z := -fundo / 2 + PRIMEIRA_MESA + (i / colunas) * PASSO_DAS_MESAS
		var visual: Visual = agentes[i][1] if i < n else null
		var onde_mesa := _posto("mesa%d" % i, Vector2(x, z))
		x = onde_mesa.x
		z = onde_mesa.y
		_mesa(x, z, visual.cor() if visual else tela_vazia, i)
		if not visual:
			continue
		var id: int = agentes[i][0]
		@warning_ignore("integer_division")
		var inicio: Vector2 = onde.get(id, Vector2(6.7 - i % 3, fundo / 2 - 1.95 - (i / 3) * 0.6))
		if not mapa.dentro(inicio):
			# Estava num pedaço da sala que saiu.
			inicio = mapa.mais_perto(inicio)
		var p := Personagem.new(id, visual, Mapa.Lugar.new(Vector2(x, z - 0.82), 0, "", true), inicio)
		p.escada = andar_de_cima
		if andar_de_cima and id in onde.get("cima", []):
			p.nivel = 1
			p.chao = AndarDeCima.ALTO
			p.onde = mapa_cima.mais_perto(onde[id])
		pessoas.append(p)
		visitas.append(Mapa.Lugar.new(Vector2(x + 0.78, z - 1.3), atan2(-0.78, 0.48)))
		add_child(p)
	if andar_de_cima:
		var mesas := andar_de_cima.lugares_das_mesas(AndarDeCima.quantos(aparencia))
		for i in mesas.size():
			var id := "c_mesa%d" % i
			var em := _posto(id, mesas[i])
			var mesa := andar_de_cima.computador(em, Visual.CORES[(i + 3) % Visual.CORES.size()])
			add_child(mesa)
			_arrastavel(id, [mesa], Vector2(1.05, 0.55), 0.95, AndarDeCima.ALTO)
			mapa_cima.ocupar(em.x, em.y, 2.1, 0.95)
	if planta:
		_acertar_leitor()
		_passear()
	# No canto da frente, à esquerda, da sala original (que nunca encolhe): de lá se vê o rosto de
	# quem está à mesa, e o que a obra soma fica por fora, sem parede na frente das mesas.
	filmadora = Filmadora.new(Vector3(ESQUERDA + 0.9, 0, fundo / 2 - 0.5), Vector3(ESQUERDA + 7.4, 0, -0.9))
	add_child(filmadora)
	mapa.ocupar(filmadora.position.x, filmadora.position.z, 0.5, 0.5)
	_anel = MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.52
	t.outer_radius = 0.62
	t.ring_segments = 8
	t.rings = 40
	_anel.mesh = t
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_anel.material_override = m
	_anel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_anel.visible = false
	add_child(_anel)
	camera.fov = 30
	camera.near = 2
	camera.far = 90
	add_child(camera)


func _cor(campo: String, cores: Array[Color], padrao := 0) -> Color:
	var v = aparencia.get(campo)
	return cores[absi(int(v) if v is float or v is int else padrao) % cores.size()]


func _moveis(linhas: int) -> void:
	var parede := _cor("parede", PAREDES)
	var piso := _cor("piso", PISOS)
	var sofa := _cor("sofa", Visual.CORES, 4)
	var mat := Pecas.material({
		"parede": parede, "piso1": piso.lerp(Color.WHITE, 0.1), "piso2": piso, "piso3": piso.lerp(Color.BLACK, 0.07),
		"fresta": piso.lerp(Color.BLACK, 0.35), "sofa": sofa, "sofa_escuro": sofa.lerp(_NOITE, 0.2),
		"tapete": sofa.lerp(_CLARO, 0.72), "tapete_borda": sofa.lerp(_NOITE, 0.2),
		"tapete2": parede.lerp(_CLARO, 0.6), "tapete2_borda": parede.lerp(_NOITE, 0.3), "base": Color("6c4a8c"), "roupa": Color("9b5de5"),
	})
	_mat = mat
	var tema := absi(int(aparencia.get("tema", 0))) % TEMAS.size()
	for item: Array in [["casco_%d" % linhas, 0.0], ["chao_%d" % linhas, 0.0], ["sala_fundo", -fundo / 2], ["sala_meio", 0.0], ["sala_frente", fundo / 2], ["tema_%d" % tema if tema < Temas.PRIMEIRO else "", fundo / 2]]:
		if item[0] == "":
			continue
		if Pecas.existe(item[0]) and not (planta and str(item[0]).begins_with("c")):
			var o := Pecas.objeto(item[0], mat)
			o.position.z = item[1]
			# A camada 2 não entra no reflexo do piso.
			if str(item[0]).begins_with("chao"):
				o.layers = 2
			add_child(o)
	if aparencia.get("jardim", true):
		var cima := AndarDeCima.area_de(aparencia)
		var terraco := Rect2(Varanda.FIM + recuo, fundo / 2 + cima.position.y - 0.7, cima.end.x + 1.2, cima.size.y + 3.0) if aparencia.get("andar", true) else Rect2()
		add_child(Efeitos.jardim(fundo, mat, planta, str(aparencia.get("estacao", "verao")), terraco))
	if planta:
		casca = Casca.new(planta, mat, parede, piso)
		add_child(casca)
	mural.position = Vector3(-2.4, 1.78, -fundo / 2 + 0.14)
	add_child(mural)
	var em_uso := _posto("uso", Vector2(USO_X, -fundo / 2 + 0.55))
	quadro_uso.position = Vector3(em_uso.x, 0, em_uso.y)
	add_child(quadro_uso)
	_arrastavel("uso", [quadro_uso], Vector2(QuadroUso.LARGO / 2, 0.3), 1.4)
	var em_tv := _posto("tv", Vector2(TV_X, -fundo / 2 + 0.55))
	tv.position = Vector3(em_tv.x, 0, em_tv.y)
	add_child(tv)
	_arrastavel("tv", [tv], Vector2(TvDaSala.LARGO / 2, 0.3), 1.5)
	var em_busca := _posto("busca", Vector2(BUSCA_X, fundo / 2 - 0.85))
	botao_busca.position = Vector3(em_busca.x, 0, em_busca.y)
	add_child(botao_busca)
	_arrastavel("busca", [botao_busca], Vector2(0.5, 0.45), 1.3)
	var em_debate := _posto("debate", Vector2(BOTAO_DEBATE_X, fundo / 2 - 0.85))
	botao_debate.position = Vector3(em_debate.x, 0, em_debate.y)
	add_child(botao_debate)
	_arrastavel("debate", [botao_debate], Vector2(0.5, 0.45), 1.3)
	var em_skills := _posto("skills", Vector2(BOTAO_SKILLS_X, fundo / 2 - 0.85))
	botao_skills.position = Vector3(em_skills.x, 0, em_skills.y)
	add_child(botao_skills)
	_arrastavel("skills", [botao_skills], Vector2(0.5, 0.45), 1.3)
	quadro_ideias = QuadroIdeias.new(_posto("ideias", Vector2(IDEIAS_X, fundo / 2 - 0.86)))
	add_child(quadro_ideias)
	_arrastavel("ideias", [quadro_ideias], Vector2(QuadroIdeias.LARGO / 2, 0.45), 1.5)
	for x in [1.35, 11.6]:
		_janelas.append(Efeitos.janela(x, -fundo / 2))
		add_child(_janelas[-1])
		_fachos.append(Efeitos.facho(x, -fundo / 2))
		add_child(_fachos[-1])
		for c in Efeitos.cortinas(x, -fundo / 2):
			_cortinas.append(c)
			add_child(c)
	geladeira = Geladeira.new(mat)
	geladeira.position = Vector3(GELADEIRA_X, 0, -fundo / 2 + 0.02)
	add_child(geladeira)
	pebolim = Pebolim.new(mat)
	pebolim.position = Vector3(PEBOLIM_X, 0, pebolim_z(fundo))
	add_child(pebolim)
	socorros = Socorros.new(mat)
	socorros.position = Vector3(SOCORROS_X, 1.45, -fundo / 2 + 0.01)
	add_child(socorros)
	bancada = Bancada.new(mat, Vector2(DEBATE_X, fundo / 2 - 2.1))
	add_child(bancada)
	relogio.position = Vector3(SOCORROS_X, 2.45, -fundo / 2 + 0.05)
	add_child(relogio)
	trofeu.position = Vector3(-8.03, 1.93, 0.35)
	trofeu.rotation.y = 0.75
	add_child(trofeu)
	varanda = Varanda.new(mat, fundo / 2, recuo, aparencia.get("andar", true))
	if aparencia.get("andar", true):
		andar_de_cima = AndarDeCima.new(mat, aparencia)
		andar_de_cima.position = Vector3(Varanda.FIM + recuo, 0, fundo / 2)
		add_child(andar_de_cima)
		var escada := andar_de_cima.position + Vector3(AndarDeCima.ESCADA.x, 0, AndarDeCima.ESCADA.y)
		mapa.ocupar(escada.x - 0.05, escada.z, 2.2, 1.0)
		mapa_cima = andar_de_cima.mapa()
		var a := andar_de_cima.no_mundo()
		# Para haver o que fazer lá em cima mesmo sem móveis.
		for i in 2:
			_lugar(a.end.x - 0.6, a.get_center().y + (i * 2 - 1) * 1.1, PI / 2, "olhando a vista lá de cima").nivel = 1
	add_child(varanda)
	_lampada(Vector3(15.7 + recuo, 2.5, fundo / 2 - 5.2), 8.0, 1.5)
	for x in [-4.6, 2.5, 10.4]:
		_lampada(Vector3(x, 3.4, 0.4), 10.5, 1.7)
	if planta:
		_lampadas_da_obra()
	_fogo = Efeitos.fogo(Vector3(5.32, 1.40, -fundo / 2 + 1.42))
	add_child(_fogo)
	armario = Pecas.objeto("armario", mat)
	armario.position = Vector3(_ARMARIO_X, 0, -fundo / 2 + 0.55)
	armario.scale = Vector3.ONE * 1.05
	add_child(armario)
	for i in 2:
		var p := Pecas.objeto("porta", mat)
		p.position = Vector3(i * 2 - 1.0, 0, 0.5)
		armario.add_child(p)
		_portas.append(p)
	if tema >= Temas.PRIMEIRO:
		var enfeites := Temas.new(tema, _mat)
		enfeites.position.z = fundo / 2
		add_child(enfeites)
	_tema(tema)


func _mesa(x: float, z: float, cor: Color, qual: int) -> void:
	var mat := Pecas.material({"roupa": cor, "luz": cor})
	var m := Pecas.objeto("mesa", mat)
	m.position = Vector3(x, 0, z)
	add_child(m)
	_telas.append(mat)
	var o := ObjetoDaMesa.new()
	o.position = Vector3(x + 0.72, 0.845, z + 0.02)
	o.scale = Vector3.ONE * 1.5
	o.visible = false
	add_child(o)
	objetos.append(o)
	_arrastavel("mesa%d" % qual, [m, o], Vector2(1.05, 0.55), 0.95)
	_brilhos.append(-1.0)
	mapa.ocupar(x, z, 2.1, 0.95)
	mapa.ocupar(x, z - 1.2, 0.5, 0.1)


func _lampada(onde: Vector3, alcance: float, forca: float) -> void:
	var l := OmniLight3D.new()
	l.position = onde
	l.omni_range = alcance
	l.light_color = Color("ffd49a")
	l.set_meta("forca", forca)
	l.light_energy = 0
	l.visible = false
	add_child(l)
	_lampadas.append(l)


## Os móveis tirados do lugar de fábrica que ficaram em cima de outro ou tampando uma cadeira.
func atrapalhados() -> Array[String]:
	var todas: Variant = aparencia.get("posicoes")
	var r: Array[String] = []
	if not todas is Dictionary or todas.is_empty():
		return r
	var alcance := mapa.alcance(Vector2(5.2, fundo / 2 - 2.4))
	var tampou := false
	for i in mini(pessoas.size(), visitas.size()):
		var c: Vector2 = pessoas[i].mesa.onde
		tampou = tampou or not mapa.chega(alcance, mapa.mais_perto(c)) or mapa.mais_perto(c).distance_to(c) > 0.9
	for x in arrastaveis:
		if not todas.has(x.id) or x.alto < 0.5:
			continue
		if x.chao > 0:
			# Lá em cima só vale não ficar um dentro do outro.
			if arrastaveis.any(func(y: Dictionary) -> bool: return y != x and y.chao == x.chao and y.alto >= 0.5 and _area(x).intersects(_area(y))):
				r.append(x.id)
			continue
		var bate := tampou
		for y in arrastaveis:
			bate = bate or (y != x and y.chao == x.chao and y.alto >= 0.5 and _area(x).intersects(_area(y)))
		if bate:
			r.append(x.id)
	return r


func _area(x: Dictionary) -> Rect2:
	var p: Vector3 = x.nos[0].position
	return Rect2(Vector2(p.x, p.z) - x.meio, x.meio * 2).grow(-0.08)


func _arrastavel(id: String, nos: Array, meio: Vector2, alto: float, chao := 0.0) -> void:
	arrastaveis.append({"id": id, "nos": nos, "meio": meio, "alto": alto, "chao": chao})


## O mapa do andar em que este está.
func mapa_de(p: Personagem) -> Mapa:
	return mapa_cima if p.nivel == 1 and mapa_cima else mapa


## Onde a pessoa deixou esta peça; sem isso, o lugar de fábrica.
func _posto(id: String, padrao: Vector2) -> Vector2:
	var todas: Variant = aparencia.get("posicoes")
	var p: Variant = todas.get(id) if todas is Dictionary else null
	if not (p is Array and p.size() == 2 and (p[0] is float or p[0] is int) and (p[1] is float or p[1] is int)):
		return padrao
	if id.begins_with("c_"):
		return dentro_de_cima(Vector2(p[0], p[1]))
	return dentro_da_sala(Vector2(p[0], p[1]))


## Um ponto puxado para dentro do piso de cima.
func dentro_de_cima(p: Vector2) -> Vector2:
	if not andar_de_cima:
		return p
	var a := andar_de_cima.no_mundo().grow(-0.5)
	return p.clamp(a.position, a.end)


func dentro_da_sala(p: Vector2) -> Vector2:
	if planta:
		var area := planta.limites().position
		p = Vector2(maxf(p.x, ESQUERDA + area.x + 0.5), minf(p.y, fundo / 2 - area.y - 0.5))
	return Vector2(clampf(p.x, ESQUERDA + 0.5, Varanda.FIM + recuo - 0.5), clampf(p.y, -fundo / 2 + 0.4, fundo / 2 - 0.4))


## `noite` vai de 0 a 1; `dia`, de -1 (meia-noite) a 1 (meio-dia).
func iluminar(noite: float, dia: float, tempo := {}) -> void:
	var tipo := str(tempo.get("tipo", ""))
	var cinza: float = Mundo.CINZA.get(tipo, 0.0)
	for l in _lampadas:
		# No Ultra, as lâmpadas são mais fortes.
		var ultra := Qualidade.nivel == "ultra"
		l.light_energy = noite * float(l.get_meta("forca")) * (1.2 if ultra else 1.0)
		l.visible = noite > 0.02
	quadro_ideias.acender(noite)
	varanda.molhada = tipo in ["chuva", "tempestade", "neve"]
	_chovendo = tipo in ["chuva", "tempestade"]
	for j in _janelas:
		(j.material_override as ShaderMaterial).set_shader_parameter("dia", dia)
		for v: Array in [["cinza", cinza], ["neblina", 1.0 if tipo == "neblina" else 0.0], ["chuva", 1.0 if tipo in ["chuva", "tempestade"] else 0.0],
				["neve", 1.0 if tipo == "neve" else 0.0], ["raio", 1.0 if tipo == "tempestade" else 0.0], ["frio", clampf((13.0 - float(tempo.get("graus", 20))) / 8.0, 0, 1)]]:
			(j.material_override as ShaderMaterial).set_shader_parameter(v[0], v[1])
	for f in _fachos:
		f.visible = _reflete and dia > 0.05
		(f.material_override as ShaderMaterial).set_shader_parameter("forca", clampf(dia * 2.0, 0, 1) * (1 - cinza))
		(f.material_override as ShaderMaterial).set_shader_parameter("cor", Color("ffb877").lerp(Color("fff0d0"), clampf(dia * 1.6, 0, 1)))
	_rebote(noite)


var _reflete := false
## Liga ou desliga a física do Ultra.
func brincar(sim: bool) -> void:
	if not sim:
		if fisica:
			for m in fisica.molas:
				if is_instance_valid(m.no):
					m.no.rotation.x = 0
					m.no.rotation.z = 0
			fisica.queue_free()
			fisica = null
		return
	if fisica:
		return
	var balanca := []
	for v in vagas:
		var peca: String = Decoracao.postas(aparencia).get(v.id, "")
		if peca.begins_with("planta") or peca.begins_with("abajur") or peca in ["cacto", "cabideiro", "urso"]:
			if _pecas.has(v.id):
				balanca.append(_pecas[v.id])
	fisica = Fisica.new(mapa, [Vector2(5.2, fundo / 2 - 2.4), Vector2(1.6, 1.2), Vector2(8.6, -1.0)], balanca)
	add_child(fisica)


## O piso passa a refletir `imagem`; nada, volta a ser fosco.
func refletir(imagem: Texture2D) -> void:
	_reflete = imagem != null
	_mat.set_shader_parameter("espelho", imagem)
	var ultra := Qualidade.nivel == "ultra"
	var forca := (0.6 if ultra else 0.46) if imagem else 0.0
	_mat.set_shader_parameter("reflexo", forca)
	_mat.set_shader_parameter("fino", ultra)
	if casca:
		casca.piso.set_shader_parameter("espelho", imagem)
		casca.piso.set_shader_parameter("reflexo", forca)
		casca.piso.set_shader_parameter("fino", ultra)


## A cor do piso volta para os móveis e para as pessoas.
func _rebote(noite: float) -> void:
	var c := (_cor("piso", PISOS) * lerpf(0.42, 0.2, noite)) if _reflete else Color.BLACK
	var todos: Array[ShaderMaterial] = [_mat]
	todos.append_array(_telas)
	for p in pessoas:
		todos.append(p.material_override)
	todos.append(detetive.material_override)
	for m in todos:
		m.set_shader_parameter("rebote", c)


static func pebolim_z(f: float) -> float:
	return -f / 2 + 4.7


func _lugar(x: float, z: float, direcao: float, fazendo: String, sentado := false, acao := "") -> Mapa.Lugar:
	var l := Mapa.Lugar.new(Vector2(x, z), direcao, fazendo, sentado)
	l.acao = acao
	_lugares.append(l)
	return l


## Põe as peças escolhidas nas vagas, com o lugar de quem vai usar cada uma.
func _decorar(ate: float) -> void:
	vagas = Decoracao.vagas(fundo, ate, recuo)
	if andar_de_cima:
		vagas.append_array(andar_de_cima.vagas())
	if absi(int(aparencia.get("tema", 0))) % TEMAS.size() == 4:
		# Na cozinha, este canto já tem o forno.
		vagas = vagas.filter(func(v: Decoracao.Vaga) -> bool: return v.id != "p4")
	postas = Decoracao.postas(aparencia)
	for v in vagas:
		var peca := str(postas.get(v.id, ""))
		if peca.is_empty() or Decoracao.PECAS[peca][2] != v.tipo:
			continue
		var d: Array = Decoracao.PECAS[peca]
		var frente := Vector2(sin(v.giro), cos(v.giro))
		var lado := Vector2(frente.y, -frente.x)
		# Encostada atrás, seja qual for a profundidade.
		var onde := v.onde
		if v.tipo != Decoracao.Tipo.TAPETE:
			onde += frente * (d[4] / 2 - (0.6 if v.tipo == Decoracao.Tipo.SOFA else 0.42))
		onde = _posto(v.id, onde)
		# Os quartos de volta que a pessoa deu.
		var giros: Variant = aparencia.get("giros")
		var giro: float = v.giro + (Reacoes._numero(giros, v.id) % 4) * PI / 2 if giros is Dictionary else v.giro
		frente = Vector2(sin(giro), cos(giro))
		lado = Vector2(frente.y, -frente.x)
		var o := Pecas.objeto("m_" + peca, _mat)
		var base := AndarDeCima.ALTO * v.nivel
		var chao_dela := mapa_cima if v.nivel == 1 else mapa
		var antes := _lugares.size()
		o.position = Vector3(onde.x, base + (0.008 if v.tipo == Decoracao.Tipo.TAPETE else 0.0), onde.y)
		o.rotation.y = giro
		add_child(o)
		_pecas[v.id] = o
		var de_lado := absf(frente.x) > 0.5
		_arrastavel(v.id, [o], Vector2(d[4] if de_lado else d[3], d[3] if de_lado else d[4]) / 2, 0.1 if v.tipo == Decoracao.Tipo.TAPETE else 1.2, base)
		if v.tipo == Decoracao.Tipo.TAPETE:
			continue
		var deitado := absf(frente.x) > 0.5
		chao_dela.ocupar(onde.x, onde.y, d[4] if deitado else d[3], d[3] if deitado else d[4])
		if v.tipo == Decoracao.Tipo.SOFA:
			for l in [-1.0, 1.0]:
				var s: Vector2 = onde + lado * float(l) * 0.62 + frente * 0.15
				_lugar(s.x, s.y, giro, "descansando", true, "" if l < 0 else "celular").nivel = v.nivel
			continue
		if peca in Decoracao.LUZES:
			_lampada(Vector3(onde.x, base + 1.75, onde.y), 4.2, 1.5)
		if peca.begins_with("tv_"):
			_tvs.append(_tela_da_tv(o, peca))
		var uso: Array = d[5]
		if not uso.is_empty():
			var p: Vector2 = onde + frente * uso[3]
			if uso[1] == "cochilar":
				p = onde + frente * 0.35
			_lugar(p.x, p.y, giro if uso[2] or uso[1] == "dancar" else giro + PI, uso[0], uso[2], uso[1])
		for i in range(antes, _lugares.size()):
			_lugares[i].nivel = v.nivel


func _tela_da_tv(o: Node3D, peca: String) -> MeshInstance3D:
	var q := QuadMesh.new()
	var moderna := peca == "tv_moderna"
	q.size = Vector2(1.38, 0.8) if moderna else Vector2(0.52, 0.42)
	var m := MeshInstance3D.new()
	m.mesh = q
	m.material_override = Efeitos.material("tv", {"ruido": Efeitos.ruido()})
	m.position = Vector3(0, 1.26, 0.16) if moderna else Vector3(-0.12, 0.8, 0.345)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	o.add_child(m)
	return m


## A peça posta numa vaga, para os agentes olharem para ela.
func onde_esta(vaga: String) -> Vector2:
	for v in vagas:
		if v.id == vaga:
			return v.onde
	return Vector2(CENTRO, 0)


func _lugar_comum() -> void:
	var zf := -fundo / 2
	var fr := fundo / 2
	Varanda.ocupar(mapa, fundo, recuo)
	_lugares.append_array(varanda.lugares)
	mapa.ocupar(4.88, zf + 0.9, 3.56, 1.9)
	mapa.ocupar(GELADEIRA_X, zf + 0.55, 1.6, 1.0)
	mapa.ocupar(5.55, 0.35, 0.9, 0.9)
	mapa.ocupar(-8.1, 0, 0.6, 1.9)
	mapa.ocupar(-2.4, fr - 2.15, 2.2, 1.5)
	mapa.ocupar(12.9, fr - 0.75, 0.6, 0.6)
	mapa.ocupar(-7.95, fr - 0.75, 0.6, 0.6)
	mapa.ocupar(_ARMARIO_X, zf + 0.55, 2.2, 1.0)
	mapa.ocupar(quadro_uso.position.x, quadro_uso.position.z - 0.05, QuadroUso.LARGO, 0.8)
	mapa.ocupar(tv.position.x, tv.position.z - 0.05, TvDaSala.LARGO, 0.8)
	mapa.ocupar(botao_busca.position.x, botao_busca.position.z, 1.0, 0.9)
	mapa.ocupar(botao_debate.position.x, botao_debate.position.z, 1.0, 0.9)
	mapa.ocupar(botao_skills.position.x, botao_skills.position.z, 1.0, 0.9)
	mapa.ocupar(quadro_ideias.position.x, quadro_ideias.position.z, QuadroIdeias.LARGO, 1.0)
	mapa.ocupar(PEBOLIM_X, pebolim_z(fundo), 1.6, 2.1)
	mapa.ocupar(DEBATE_X, fr - 2.1, 2.5, 1.3)
	_lugar(-2.4, zf + 1.0, PI, "olhando o quadro", false, "quadro")
	_lugar(quadro_uso.position.x, quadro_uso.position.z + 0.75, PI, "olhando o gráfico")
	_lugar(5.72, zf + 2.25, PI, "cozinhando algo", false, "cozinhar")
	_lugar(4.0, zf + 2.25, PI, "lavando a caneca", false, "lavar")
	_na_geladeira = _lugar(GELADEIRA_X, zf + 1.72, PI, "escolhendo algo na geladeira", false, "geladeira")
	_lugar(-7.1, 0.1, -PI / 2, "lendo um livro", false, "ler")
	_lugar(12.95, fr - 1.6, 0, "regando a planta", false, "regar")
	for l in [-1.0, 1.0]:
		_pebolim.append(_lugar(PEBOLIM_X + l * 1.58, pebolim_z(fundo), -l * PI / 2, "jogando pebolim", false, "pebolim"))
	socorros.lugar = Mapa.Lugar.new(Vector2(SOCORROS_X, zf + 0.95), PI, "vendo a saúde do notebook")
	socorros.lugar.acao = "socorros"
	_lugar(5.2, fr - 2.4, 0, "pensando na vida")
	# Os bancos da frente ficam livres, para ninguém dar as costas à câmera.
	for dx in [-1.0, 1.0]:
		cadeiras.append(_lugar(-2.4 + dx, fr - 3.2, dx * -0.5, "na mesa redonda", true))
	cadeiras.append(Mapa.Lugar.new(Vector2(-1.4, fr - 1.1), -2.39, "", true))
	_lugar(_ARMARIO_X, zf + 1.95, PI, "escolhendo uma roupa", false, "mexer")


func _tema(tema: int) -> void:
	var z := fundo / 2 - 2.0
	var faz: Array = [["olhando os números", "organizando as caixas"], ["ensaiando no megafone", "preparando a foto"],
		["testando o aplicativo", "jogando fliperama"], ["conferindo as caixas", "arrumando o carrinho"],
		["conferindo o forno", "beliscando um lanche"], ["passando um café", "conferindo o cardápio"],
		["escolhendo um livro", "lendo na poltrona"], ["misturando os vidros", "olhando no microscópio"],
		["ajeitando o guarda-sol", "tomando sol"]][tema]
	if tema == 4:
		mapa.ocupar(2.6, z + 0.1, 1.9, 1.9)
		mapa.ocupar(-7.2, z - 1.6, 1.6, 1.7)
		mapa.ocupar(-6.3, z + 0.1, 2.3, 1.9)
		_lugar(-5.6, z - 1.5, -PI / 2, faz[0])
		_lugar(2.6, z - 1.5, 0, faz[1])
		return
	mapa.ocupar(-6.7, z, 1.3, 0.9)
	mapa.ocupar(1.75, z + 0.2, 1.2, 0.8)
	if tema != 2:
		mapa.ocupar(3.65, z + 0.6, 1.3, 1.0)
	if tema == 3 or tema == 0:
		mapa.ocupar(-5.4, z + 1.1, 1.0, 0.9)
	_lugar(-5.45, z + 0.0, -PI / 2 + 0.4, faz[0])
	_lugar(1.75, z + 1.25, PI, faz[1])


## Verdadeiro se `p` está perto o bastante do armário para trocar de roupa.
func no_armario(p: Vector2) -> bool:
	return p.distance_to(Vector2(_ARMARIO_X, -fundo / 2 + 1.1)) < 2.0


## Põe cada um no lugar que o trabalho pede: na reunião ou na mesa de um colega.
func postar(p: Personagem, cadeira: int, visita: int, debate := false, ideia := -1) -> void:
	p.posto = null
	p.folha = false
	if ideia >= 0 and ideia < quadro_ideias.lugares.size():
		p.posto = quadro_ideias.lugares[ideia]
	elif debate and cadeira >= 0 and cadeira < bancada.lugares.size():
		p.posto = bancada.lugares[cadeira]
	elif cadeira >= 0 and cadeira < cadeiras.size():
		p.posto = cadeiras[cadeira]
	elif visita >= 0:
		for i in pessoas.size():
			if pessoas[i].id == visita:
				p.posto = visitas[i]
				p.folha = true


func pessoa(id: int) -> Personagem:
	for p in pessoas:
		if p.id == id:
			return p
	return null


## Um ponto livre de onde se vê a peça da vaga, de frente para ela.
func para_ver(vaga: String, qual := 0) -> Mapa.Lugar:
	for v in vagas:
		if v.id == vaga:
			var frente := Vector2(sin(v.giro), cos(v.giro))
			var lado: Vector2 = Vector2(frente.y, -frente.x) * float([0.0, 0.8, -0.8, 1.5][qual % 4])
			var ponto := (mapa_cima if v.nivel == 1 else mapa).mais_perto(v.onde + frente * 1.35 + lado)
			var olhar := v.onde - ponto
			var l := Mapa.Lugar.new(ponto, atan2(olhar.x, olhar.y), "olhando a novidade")
			l.nivel = v.nivel
			return l
	return null


var _marca: MeshInstance3D
## Marca no chão o lugar que a pessoa está decorando. Vazio tira a marca.
func marcar(vaga: String) -> void:
	if not _marca:
		_marca = MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = 0.92
		t.outer_radius = 1.0
		t.ring_segments = 8
		t.rings = 48
		_marca.mesh = t
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color("f9c22e")
		m.no_depth_test = true
		_marca.material_override = m
		_marca.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_marca)
	_marca.visible = false
	for v in vagas:
		if v.id == vaga:
			_marca.visible = true
			var p: Vector2 = _posto(v.id, v.onde)
			_marca.position = Vector3(p.x, 0.06 + AndarDeCima.ALTO * v.nivel, p.y)
			_marca.scale = Vector3.ONE * {Decoracao.Tipo.SOFA: 1.5, Decoracao.Tipo.GRANDE: 1.2, Decoracao.Tipo.PEQUENA: 0.75, Decoracao.Tipo.TAPETE: 1.7}[v.tipo]


## Chama quem está à toa mais perto da geladeira. Falso se não há ninguém livre.
func chamar_para_comer() -> bool:
	return chamar_para(_na_geladeira)


## Chama quem está à toa mais perto de um lugar.
func chamar_para(l: Mapa.Lugar) -> bool:
	if pessoas.any(func(p: Personagem) -> bool: return p.destino == l):
		return true
	var livres := pessoas.filter(func(p: Personagem) -> bool: return p.a_toa() and p.nivel == l.nivel and p.acao() != "pebolim")
	livres.sort_custom(func(a: Personagem, b: Personagem) -> bool: return a.onde.distance_to(l.onde) < b.onde.distance_to(l.onde))
	if livres.is_empty():
		return false
	(livres[0] as Personagem).convidar(l, mapa_de(livres[0]))
	return true


## Manda alguém à toa para o andar de cima. Falso se ninguém pode ir.
func chamar_para_cima() -> bool:
	var livres := pessoas.filter(func(p: Personagem) -> bool: return p.a_toa() and p.nivel == 0 and p.quer == null and p.acao() != "pebolim")
	if livres.is_empty() or not andar_de_cima or not andar_de_cima.aberta:
		return false
	var escada := andar_de_cima.entrada(0)
	livres.sort_custom(func(a: Personagem, b: Personagem) -> bool: return a.onde.distance_to(escada.onde) < b.onde.distance_to(escada.onde))
	var la := _lugares.filter(func(l: Mapa.Lugar) -> bool: return l.nivel == 1 and not _tomado(l))
	if la.is_empty():
		return false
	(livres[0] as Personagem).convidar(la[randi() % la.size()], mapa)
	return true


func _tomado(l: Mapa.Lugar) -> bool:
	return pessoas.any(func(o: Personagem) -> bool: return o.destino == l or o.quer == l or o.outra_mesa == l)


## Quem está trancado em cima e tem o que fazer ganha um computador de lá.
func _dividir_computadores() -> void:
	if not andar_de_cima:
		return
	for p in pessoas:
		if not p.trancado() or (p.humor == Personagem.Humor.LIVRE and not p.posto):
			p.outra_mesa = null
		elif not p.outra_mesa:
			for l in andar_de_cima.computadores:
				if not pessoas.any(func(o: Personagem) -> bool: return o.outra_mesa == l):
					p.outra_mesa = l
					break
	for i in andar_de_cima.computadores.size():
		var l := andar_de_cima.computadores[i]
		var usando := pessoas.any(func(o: Personagem) -> bool: return o.outra_mesa == l and o.destino == l and not o.andando())
		andar_de_cima.telas[i].set_shader_parameter("acesa", 1.0 if usando else 0.12)


func escolher(id: int) -> void:
	_escolhido = null
	for p in pessoas:
		if p.id == id:
			_escolhido = p
	_anel.visible = _escolhido != null


func andar(dt: float) -> void:
	# Depois de uma travada, ninguém atravessa a sala num quadro só.
	dt = minf(dt, 0.12)
	var abre := abrir_armario
	var cozinha := false
	_dividir_computadores()
	for i in pessoas.size():
		var p := pessoas[i]
		if reuniao and not p.posto and p.destino in cadeiras:
			p.sair()
		p.andar(dt, mapa_de(p), _livres.bind(p))
		abre = abre or (not p.andando() and p.destino != null and p.destino.fazendo == "escolhendo uma roupa")
		cozinha = cozinha or (not p.andando() and p.destino != null and p.destino.fazendo == "cozinhando algo")
		var brilho: float = {Personagem.Humor.TRABALHANDO: 1.0, Personagem.Humor.CHAMANDO: 0.7}.get(p.humor, 0.12)
		if _brilhos[i] != brilho:
			_brilhos[i] = brilho
			_telas[i].set_shader_parameter("acesa", brilho)
	if fisica:
		var andando: Array[Vector2] = []
		for p in pessoas:
			if p.nivel == 0:
				andando.append(p.onde)
		andando.append(detetive.onde)
		if bicho:
			andando.append(bicho.onde)
		fisica.andar(dt, andando)
	var alvo := 1.0 if abre else 0.0
	if absf(alvo - _abertura) > 0.001:
		_abertura = lerpf(_abertura, alvo, 1 - exp(-dt * 9))
		_portas[0].rotation.y = -1.9 * _abertura
		_portas[1].rotation.y = PI + 1.9 * _abertura
	detetive.trabalhar(dt, mapa, varanda)
	bicho.andar(dt, mapa, _chovendo)
	_fogo.visible = cozinha
	_usar(dt)
	_relogio += dt
	if _relogio > 0.5:
		_relogio = 0
		relogio.acertar()
	if _escolhido:
		_anel.position = Vector3(_escolhido.onde.x, 0.07 + _escolhido.chao, _escolhido.onde.y)


## Quem está parado neste lugar, à toa.
func _em(l: Mapa.Lugar) -> Personagem:
	for p in pessoas:
		if p.destino == l and not p.acao().is_empty():
			return p
	return null


## As coisas da sala que respondem a quem as usa.
func _usar(dt: float) -> void:
	var g := _em(_na_geladeira)
	geladeira.andar(dt, g)
	socorros.andar(dt)
	varanda.andar(dt, _em(varanda.na_rede), _em(varanda.na_churrasqueira))
	if varanda.molhada:
		for p in pessoas:
			if p.destino in varanda.lugares:
				p.sair()
	for p in pessoas:
		p.preso = p == g
	var dupla: Array[Personagem] = [_em(_pebolim[0]), _em(_pebolim[1])]
	var vindo := pessoas.filter(func(p: Personagem) -> bool: return p.destino in _pebolim).size()
	for lado in 2:
		pebolim.ocupar(lado, dupla[lado])
		if dupla[lado]:
			dupla[lado].preso = true
	pebolim.andar(dt)
	# Um só na mesa: chama alguém que esteja à toa. Se ninguém vier, treina um pouco e sai.
	if vindo == 1 and (dupla[0] or dupla[1]):
		_convite += dt
		_so += dt
		if _convite > 1.0:
			_convite = 0
			if chamar_para_jogar(1) == 0 and _so > 18:
				(dupla[0] if dupla[0] else dupla[1]).sair()
	else:
		_so = 0
	for t in _tvs:
		t.visible = false
	for p in pessoas:
		if p.acao() == "tv":
			var perto: MeshInstance3D = null
			for t in _tvs:
				if not perto or Vector2(t.global_position.x, t.global_position.z).distance_to(p.onde) < Vector2(perto.global_position.x, perto.global_position.z).distance_to(p.onde):
					perto = t
			if perto:
				perto.visible = true


## Leva até `quantos` agentes livres para o pebolim. Devolve quantos foram.
func chamar_para_jogar(quantos: int) -> int:
	var foram := 0
	for l in _pebolim:
		if foram >= quantos or pessoas.any(func(p: Personagem) -> bool: return p.destino == l):
			continue
		var livres := pessoas.filter(func(p: Personagem) -> bool: return p.a_toa() and p.nivel == 0 and p.acao() not in ["geladeira", "pebolim"] and p.destino not in _pebolim)
		livres.sort_custom(func(a: Personagem, b: Personagem) -> bool: return a.onde.distance_to(l.onde) < b.onde.distance_to(l.onde))
		if livres.is_empty():
			break
		(livres[0] as Personagem).convidar(l, mapa_de(livres[0]))
		foram += 1
	return foram


func _livres(quem: Personagem) -> Array:
	return _lugares.filter(func(l: Mapa.Lugar) -> bool:
		if l.nivel != quem.nivel and not (andar_de_cima and andar_de_cima.aberta):
			return false
		return not (reuniao and l in cadeiras) and not (varanda.molhada and l in varanda.lugares) and not _tomado(l))


## A câmera de uma sala com obra enquadra também o que foi somado.
func _medir_camera() -> void:
	var fr := fundo / 2
	_fundura = fundo
	# Com o segundo andar, a sala cresce para a direita: a câmera olha um pouco para lá.
	var borda := AndarDeCima.area_de(aparencia).end.x
	var ao_lado := borda / 2 if aparencia.get("andar", true) else 0.0
	alvo = ALVO + Vector3(ao_lado, 0, 0)
	var folga := 0.6 if ao_lado else 0.0
	_cantos = [Vector3(ESQUERDA - 0.4 - folga, 0, fr), Vector3(Varanda.FIM + recuo + (borda + 0.2 + folga if ao_lado else 0.35), 0, fr), Vector3(DIREITA + recuo + 0.4, 3.1, -fr)]
	if not planta:
		return
	var r := planta.limites()
	var frente := -r.position.y
	alvo = ALVO + Vector3((r.position.x + recuo) / 2 + ao_lado, 0, frente / 2.0)
	_fundura += frente
	_cantos[0].x += r.position.x
	_cantos[0].z += frente


## Até onde a câmera pode andar para cada lado.
func passeio() -> Vector2:
	if not planta:
		return Vector2(13, 6)
	return Vector2(13 + (_cantos[1].x - _cantos[0].x - 27.55) / 2, 6 + maxf(_fundura - 11.2, 0) / 2)


## Uma luz para cada lado que cresceu bastante, para a noite não deixar o cômodo novo no escuro.
func _lampadas_da_obra() -> void:
	var soma := {"e": [Vector2.ZERO, 0], "f": [Vector2.ZERO, 0]}
	for c: Vector2i in planta.chao:
		var l: Array = soma["e" if c.x < 0 else "f"]
		l[0] += Vector2(c) + Vector2(0.5, 0.5)
		l[1] += 1
	for l: Array in soma.values():
		if l[1] >= 6:
			var o := planta.no_mundo(l[0] / l[1])
			_lampada(Vector3(o.x, 3.2, o.y), clampf(4.5 + sqrt(l[1]) * 0.6, 5, 10.5), 1.6)


## Nas profundidades novas, uma mesa pode ficar rente à estante: quem lê fica no trecho livre dela.
func _acertar_leitor() -> void:
	for l in _lugares:
		if l.fazendo == "lendo um livro" and is_equal_approx(l.onde.x, -7.1):
			for z: float in [0.1, 0.4, -0.2, 0.7, -0.5, 0.95, -0.8]:
				if mapa.livre(Vector2(-7.1, z)):
					l.onde.y = z
					return


## Lugares para os agentes conhecerem o que foi somado.
func _passear() -> void:
	var la := mapa.alcance(Vector2(5.2, fundo / 2 - 2.4))
	var postos: Array[Vector2] = []
	var cantos := planta.chao.keys()
	cantos.shuffle()
	for c: Vector2i in cantos:
		var o := planta.no_mundo(Vector2(c) + Vector2(0.5, 0.5))
		tapado = tapado or (mapa.livre(o) and not mapa.chega(la, o))
		if postos.size() < 6 and mapa.livre(o) and mapa.chega(la, o) and postos.all(func(q: Vector2) -> bool: return q.distance_to(o) > 2.4):
			_lugar(o.x, o.y, randf_range(-0.7, 0.7), "conhecendo o espaço novo" if postos.size() % 2 == 0 else "andando pela sala nova", false, "" if postos.size() % 3 else "celular")
			postos.append(o)


var _giro_visto := 0.0
var _cortinas: Array[MeshInstance3D] = []
var _filmando := false
var _estava_de_tras := false


## A mini câmera está ligada: o que some da tela ao girar continua no vídeo.
func filmar(sim: bool) -> void:
	if sim != _filmando:
		_filmando = sim
		_ajeitar_penduricalhos(_giro_visto)


func _ajeitar_penduricalhos(giro: float) -> void:
	var de_tras := cos(giro) < 0.15
	if not de_tras and not _estava_de_tras:
		return
	_estava_de_tras = de_tras
	for o: Node3D in [mural, geladeira, relogio, socorros] + _janelas + _cortinas:
		if not is_instance_valid(o):
			continue
		o.visible = _filmando or not de_tras
		var pecas := o.find_children("*", "VisualInstance3D", true, false)
		if o is VisualInstance3D:
			pecas.append(o)
		# Na camada da lente, só a mini câmera enxerga.
		for v: VisualInstance3D in pecas:
			if de_tras and _filmando:
				if not v.has_meta("camadas"):
					v.set_meta("camadas", v.layers)
				v.layers = Filmagem.LENTE
			elif v.has_meta("camadas"):
				v.layers = v.get_meta("camadas")
				v.remove_meta("camadas")

## Virando a câmera, a parede que ficaria na frente some, com o que está pendurado nela.
func _abrir_paredes(giro: float) -> void:
	var virado := absf(wrapf(giro, -PI, PI)) > 0.05
	var x0 := ESQUERDA
	var x1 := Varanda.FIM + recuo
	var z0 := -fundo / 2
	var z1 := fundo / 2
	if planta:
		var r := planta.limites()
		for q: Vector2 in [planta.no_mundo(Vector2(r.position)), planta.no_mundo(Vector2(r.end))]:
			x0 = minf(x0, q.x)
			x1 = maxf(x1, q.x)
			z0 = minf(z0, q.y)
			z1 = maxf(z1, q.y)
	RenderingServer.global_shader_parameter_set("corte_sala", Vector4(x0, z0, x1, z1))
	RenderingServer.global_shader_parameter_set("corte_vista", Vector2(sin(giro), cos(giro)) if virado else Vector2.ZERO)
	# Filmando de costas, repete: o mural ganha peças novas.
	if is_equal_approx(giro, _giro_visto) and not (_filmando and _estava_de_tras):
		return
	_giro_visto = giro
	_ajeitar_penduricalhos(giro)


## Câmera de cima, inclinada, que enquadra a sala inteira.
func enquadrar(proporcao: float, aproximar := 1.0, desvio := Vector3.ZERO, giro := 0.0, altura := 50.0) -> void:
	var t := tan(deg_to_rad(15))
	var inclinacao := deg_to_rad(altura)
	var tras := Vector3(0, sin(inclinacao), cos(inclinacao)).rotated(Vector3.UP, giro)
	var direita := Vector3(cos(giro), 0, -sin(giro))
	var largo := 0.0
	for canto in _cantos:
		largo = maxf(largo, absf(canto.x - alvo.x) * 2)
	# Virada de lado, o que era largura passa a ser fundura.
	var d := (_fundura * absf(cos(giro)) + largo * absf(sin(giro)) + 3.2) / 2 / t * 0.98
	# Longe o bastante para os quatro cantos caberem na largura.
	var cantos: Array = _cantos
	if absf(giro) > 0.01:
		# Virada, qualquer um dos quatro cantos pode ficar na beirada da tela.
		var x0: float = _cantos[0].x
		var x1: float = _cantos[1].x
		var z0: float = _cantos[2].z
		var z1: float = _cantos[0].z
		cantos = [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x0, 0, z1), Vector3(x1, 0, z1), Vector3(x0, 3.1, z0), Vector3(x1, 3.1, z0), Vector3(x0, 3.1, z1), Vector3(x1, 3.1, z1)]
	for canto: Vector3 in cantos:
		d = maxf(d, absf((canto - alvo).dot(direita)) / t / maxf(proporcao, 0.3) + (canto - alvo).dot(tras))
	distancia = d
	d *= aproximar
	camera.far = maxf(90, d * 1.3 + 40)
	longe = d
	var olha := alvo + desvio
	camera.look_at_from_position(olha + tras * d, olha)
	_abrir_paredes(giro)
