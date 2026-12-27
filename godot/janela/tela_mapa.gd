class_name TelaMapa
extends TelaDaSala
## O mapa da memória: o que a equipe sabe e o que liga uma coisa à outra.

const NOMES := {"sala": "Sala", "geral": "Cofre geral", "assunto": "Assunto", "memoria": "Anotação", "nota": "Nota do cofre", "entrega": "Entrega"}
const _VARIAS := {"assunto": "Assuntos", "memoria": "Anotações", "nota": "Notas dos cofres", "entrega": "Entregas"}
const _LADO := 320.0
var desenho := DesenhoMapa.new()
var _nos := {}
var _legenda := Ui.fluxo([], 6)
var _busca: LineEdit
var _lado := Ui.coluna([], 10)
var _rola_lado: Rolagem
var _escolhido := ""
var _antes := 0
var _fora := 0
var _lendo := false
## Algo mudou no meio de uma leitura: ler outra vez.
var _de_novo := false


func _init(estado: Estado) -> void:
	super(estado, "Mapa da memória", 4000)
	_busca = Ui.campo("", "Procurar no mapa")
	_busca.custom_minimum_size.x = 220
	_busca.text_changed.connect(func(_t: String) -> void: _procurar())
	_busca.text_submitted.connect(func(_t: String) -> void: _ir_ao_primeiro())
	var alto := Ui.linha([_busca,
		Ui.botao("Ver tudo", desenho.ver_tudo, "Leve", "Enquadrar o mapa inteiro"),
		Ui.botao("Anotar", func() -> void: _anotar({}, _assunto_de(_escolhido)), "", "Anotar na memória desta sala"),
		Ui.botao("Nota para todas as salas", _nota_geral, "Verde", "Escrever no cofre geral, que todas as salas leem")], 8)
	var fundo := PanelContainer.new()
	fundo.add_theme_stylebox_override("panel", Ui.caixa(Color("fdfcff"), 14, Vector2(4, 4), 3, Color("cfc6e2")))
	fundo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fundo.add_child(desenho)
	_rola_lado = Rolagem.new(_lado, 400)
	_rola_lado.custom_minimum_size.x = _LADO
	_rola_lado.size_flags_horizontal = Control.SIZE_FILL
	var meio := Ui.linha([fundo, _rola_lado], 14)
	meio.size_flags_vertical = Control.SIZE_EXPAND_FILL
	corpo.add_child(alto)
	corpo.add_child(_legenda)
	corpo.add_child(meio)
	pe.visible = false
	desenho.escolheu.connect(ver)
	e.mudou.connect(_talvez)
	_talvez()
	# A sala não traz as anotações ao abrir; sem elas não dá para corrigir nem apagar.
	e.carregar_memorias()


func _medir() -> void:
	super()
	_rola.limitar(maxf(size.y - 150, 200))
	corpo.custom_minimum_size.y = maxf(size.y - 162, 190)
	_rola_lado.limitar(maxf(size.y - 296, 140))


func _talvez() -> void:
	var agora := hash([e.memorias, e.cofres, e.missao.get("id"), e.missao.get("estado")])
	if agora != _antes and e.projeto.get("id") == _sala:
		_antes = agora
		_ler.call_deferred()


func _ler() -> void:
	if not is_inside_tree():
		return
	if _lendo:
		_de_novo = true
		return
	_lendo = true
	var r := await pedir("GET", "mapa")
	_lendo = false
	if _de_novo:
		_de_novo = false
		_ler.call_deferred()
	if r == null or not r.certo():
		return
	_nos.clear()
	for n: Dictionary in r.dados.nos:
		_nos[n.id] = n
	_fora = int(r.dados.fora)
	desenho.mostrar(r.dados.nos, r.dados.ligacoes)
	_fazer_legenda()
	ver(_escolhido if _nos.has(_escolhido) else "")
	_procurar()


func _fazer_legenda() -> void:
	Ui.limpar(_legenda)
	for tipo: String in _VARIAS:
		var n := _nos.values().filter(func(x: Dictionary) -> bool: return x.tipo == tipo).size()
		if n == 0:
			continue
		var c := Ui.botao("%s %d" % [_VARIAS[tipo], n], func() -> void: pass, "Leve", "Mostrar ou esconder: " + _VARIAS[tipo])
		c.icon = _bola(DesenhoMapa.CORES[tipo])
		c.toggle_mode = true
		c.button_pressed = not desenho.escondidos.has(tipo)
		c.modulate.a = 1.0 if c.button_pressed else 0.45
		c.toggled.connect(func(v: bool) -> void:
			desenho.esconder(tipo, not v)
			c.modulate.a = 1.0 if v else 0.45)
		_legenda.add_child(c)


static func _bola(cor: Color) -> Texture2D:
	var i := Image.new()
	i.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="14" height="14"><circle cx="7" cy="7" r="6" fill="#%s"/></svg>' % cor.to_html(false))
	return ImageTexture.create_from_image(i)


func _procurar() -> void:
	desenho.acender(_achados().map(func(n: Dictionary) -> String: return n.id) if _busca.text.strip_edges() else [])


func _achados() -> Array:
	var t := Chamar.dobrar(_busca.text.strip_edges())
	return _nos.values().filter(func(n: Dictionary) -> bool: return Chamar.dobrar("%s %s %s" % [n.titulo, n.texto, n.quem]).contains(t))


func _ir_ao_primeiro() -> void:
	var l := _achados() if _busca.text.strip_edges() else []
	falhar("" if l or not _busca.text.strip_edges() else "Nada no mapa com \"%s\"." % _busca.text.strip_edges())
	if l:
		ver(l[0].id, true)


func _assunto_de(id: String) -> String:
	return str(_nos[id].titulo) if _nos.has(id) and _nos[id].tipo == "assunto" else ""


## Mostra ao lado o que está escrito ali e a que se liga.
func ver(id: String, levar := false) -> void:
	_escolhido = id
	desenho.escolher(id, levar)
	Ui.limpar(_lado)
	if not _nos.has(id):
		_resumo()
		return
	var n: Dictionary = _nos[id]
	var geral: bool = n.tipo == "nota" and n.cofre_id == e.cofre_geral().get("id")
	var cabeca := Ui.linha([Ui.bolinha(DesenhoMapa.CORES[n.tipo], 7), Ui.paragrafo("Vale para todas as salas" if geral else "Anotação sua" if n.quem == "usuário" else NOMES[n.tipo] + (", de " + n.quem if n.quem else ""), 13, Ui.SUAVE, 650)], 8)
	_lado.add_child(cabeca)
	if n.tipo != "memoria":
		_lado.add_child(Ui.paragrafo(n.titulo, 18, Ui.TINTA, 800))
	var texto := Ui.texto_livre(n.texto, 14)
	if n.texto:
		_lado.add_child(texto)
	var botoes := Ui.fluxo([], 6)
	match n.tipo:
		"memoria":
			var m := _memoria(id)
			if m:
				botoes.add_child(Ui.botao("Corrigir", _anotar.bind(m, ""), "Leve", "Mudar o texto ou o assunto"))
				botoes.add_child(Ui.botao("Apagar", _esquecer.bind(m), "Perigo", "Apagar da memória"))
		"assunto":
			botoes.add_child(Ui.botao("Anotar neste assunto", _anotar.bind({}, n.titulo), "Leve"))
		"nota":
			if geral:
				botoes.add_child(Ui.botao("Mudar", _mudar_nota.bind(n), "Leve", "Mudar esta nota do cofre geral"))
			botoes.add_child(Ui.botao("Abrir no Obsidian", func() -> void: _certo(await e.mexer_no_cofre(n.cofre_id, "obsidian")), "Leve"))
	if botoes.get_child_count():
		_lado.add_child(botoes)
	else:
		botoes.queue_free()
	_vizinhas(id)
	if n.tipo == "nota":
		var r := await pedir("GET", _endereco(n))
		if r and r.certo() and is_instance_valid(texto) and _escolhido == id:
			texto.text = str(r.dados.texto)


static func _endereco(n: Dictionary) -> String:
	return "/v1/cofres/%d/nota?caminho=%s" % [n.cofre_id, str(n.caminho).uri_encode()]


func _vizinhas(id: String) -> void:
	var i := desenho.qual(id)
	if i < 0 or desenho.bolas[i].vizinhas.is_empty():
		return
	_lado.add_child(Ui.paragrafo("Ligada a", 13, Ui.SUAVE, 650))
	for v in desenho.bolas[i].vizinhas:
		var b := desenho.bolas[v]
		var x := Ui.botao(b.titulo, ver.bind(b.id, true), "Leve", "Ir para: " + b.titulo)
		x.icon = _bola(DesenhoMapa.CORES[b.tipo])
		x.alignment = HORIZONTAL_ALIGNMENT_LEFT
		x.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		x.custom_minimum_size.x = _LADO - 24
		_lado.add_child(x)


func _resumo() -> void:
	_lado.add_child(Ui.paragrafo("O que a equipe sabe", 18, Ui.TINTA, 800))
	if _nos.size() <= 1:
		_lado.add_child(Ui.paragrafo("Ainda não há nada aqui. A equipe anota enquanto trabalha, e você também pode anotar.", 14, Ui.SUAVE))
	else:
		_lado.add_child(Ui.paragrafo("Clique em uma bolinha para ler. Arraste para mover e use a roda do mouse para aproximar.", 14, Ui.SUAVE))
	if _fora:
		_lado.add_child(Ui.paragrafo("%d notas não couberam no mapa. Elas continuam no cofre e a equipe as encontra." % _fora, 13, Ui.SUAVE))
	var g := e.cofre_geral()
	var texto := "Você ainda não tem um cofre geral. O que ficar nele vale para todas as salas."
	if g:
		texto = "Cofre geral \"%s\": %s" % [g.nome, "aberto. Todas as salas leem as notas dele." if g.aberto else "trancado. Destranque para as salas lerem as notas."]
	_lado.add_child(quadradinho(Ui.coluna([Ui.paragrafo(texto, 14), Ui.botao("Cofres do Obsidian", func() -> void: get_parent().add_child(TelaCofre.new(e)), "Leve")], 6)))


func _certo(foi: bool) -> bool:
	if is_inside_tree():
		falhar("" if foi else e.aviso)
	if not foi:
		e.aviso = ""
	return foi


func _memoria(id: String) -> Dictionary:
	for m: Dictionary in e.memorias:
		if "memoria:%d" % m.id == id:
			return m
	return {}


func _anotar(m: Dictionary, assunto: String) -> void:
	get_parent().add_child(anotacao(e, m, assunto))


func _esquecer(m: Dictionary) -> void:
	if await Dialogo.confirmar(get_parent(), "Apagar esta anotação?", Estado.curto(m.texto, 200), "Apagar"):
		_certo(await e.tirar_memoria(m))


func _nota_geral() -> void:
	var g := e.cofre_geral()
	if g.is_empty():
		get_parent().add_child(TelaCofre.novo(e, {}))
	elif not g.aberto:
		get_parent().add_child(TelaCofre.pedir_senha(e, g))
	else:
		_escrever_nota({}, "")


func _mudar_nota(n: Dictionary) -> void:
	var r := await pedir("GET", _endereco(n))
	if r and r.certo():
		_escrever_nota(n, str(r.dados.texto))


func _escrever_nota(n: Dictionary, antes: String) -> void:
	var d := Dialogo.new("Mudar a nota" if n else "Nota para todas as salas", 620)
	var titulo: LineEdit = Ui.campo("", "Título. Ex.: Cores da marca")
	var texto: TextEdit = Ui.campo(antes, "O que todas as equipes precisam saber", 7)
	if n:
		d.corpo.add_child(Ui.paragrafo(n.titulo, 16, Ui.TINTA, 750))
	else:
		d.corpo.add_child(titulo)
	d.corpo.add_child(texto)
	d.corpo.add_child(Ui.paragrafo("Para ligar a outra nota, escreva o nome dela entre [[ e ]].", 13, Ui.SUAVE))
	d.pe.add_child(Ui.botao("Cancelar", d.fechar, "Leve"))
	d.pe.add_child(Ui.botao("Salvar", func() -> void:
		var dados := {"titulo": titulo.text.strip_edges(), "texto": texto.text}
		if n:
			dados.merge({"caminho": n.caminho, "antes": antes})
		var r := await e.programa.pedir("POST", "/v1/cofres/geral/notas", dados)
		if not is_instance_valid(d):
			return
		d.falhar(r.erro)
		if r.certo():
			d.fechar()
			if is_inside_tree():
				_escolhido = "nota:%d:%s" % [e.cofre_geral().get("id", 0), r.dados.caminho]
				_ler(), "", "Salvar a nota"))
	get_parent().add_child(d)
	(texto if n else titulo).grab_focus()


## Escrever ou corrigir uma anotação da sala, com o assunto dela.
static func anotacao(e: Estado, m: Dictionary, assunto := "") -> Dialogo:
	var d := Dialogo.new("Corrigir a anotação" if m else "Anotar na memória", 560)
	var texto: TextEdit = Ui.campo(str(m.get("texto", "")), "Escreva como deve ficar" if m else "Ex.: O cliente prefere tom divertido", 3)
	var qual: LineEdit = Ui.campo(str(m.get("assunto", assunto)), "Ex.: Cliente")
	d.corpo.add_child(texto)
	d.corpo.add_child(Ui.com_nome("Assunto (junta o que é parecido)", qual))
	var usados := {}
	for x: Dictionary in e.memorias:
		if x.get("assunto"):
			usados[x.assunto] = usados.get(x.assunto, 0) + 1
	var nomes := usados.keys()
	nomes.sort_custom(func(a: String, b: String) -> bool: return usados[a] > usados[b])
	var chips := Ui.fluxo([], 6)
	for a: String in nomes.slice(0, 8):
		chips.add_child(Ui.botao(a, func() -> void: qual.text = a, "Chip", "Usar o assunto " + a))
	d.corpo.add_child(chips)
	d.pe.add_child(Ui.botao("Cancelar", d.fechar, "Leve"))
	var salvar := Ui.botao("Salvar" if m else "Anotar", func() -> void: pass)
	salvar.pressed.connect(func() -> void:
		if not texto.text.strip_edges():
			d.falhar("Escreva a anotação.")
			return
		salvar.disabled = true
		var foi := await e.salvar_memoria(m, texto.text.strip_edges(), qual.text.strip_edges())
		if not is_instance_valid(d):
			return
		salvar.disabled = false
		if foi:
			d.fechar()
		else:
			d.falhar(e.aviso)
			e.aviso = "")
	d.pe.add_child(salvar)
	d.ready.connect(texto.grab_focus)
	return d
