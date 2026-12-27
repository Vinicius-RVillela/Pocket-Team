class_name TelaPlano
extends TelaDaSala
## O plano do coordenador: a pessoa muda, tira ou aprova antes de a equipe gastar.

var _missao: int
var _linhas := {}
var _lista := Ui.coluna([], 10)
var _botoes: Array[Button] = []
var _antes := 0


func _init(estado: Estado) -> void:
	super(estado, "O plano da equipe", 760)
	_missao = e.missao.id
	corpo.add_child(Ui.texto_livre(str(e.missao.pedido), 14, Ui.SUAVE))
	corpo.add_child(_lista)
	_botoes = [Ui.botao("Cancelar a missão", _cancelar, "Perigo"), Ui.botao("Pedir mudança", _mudar, "Leve", "O coordenador refaz o plano do jeito que você disser"),
		Ui.botao("Aprovar", _aprovar, "Verde", "A equipe começa a trabalhar")]
	pe.add_child(_botoes[0])
	pe.add_child(Ui.esticar(Control.new()))
	pe.add_child(Ui.botao("Fechar", fechar, "Leve", "O plano continua esperando você"))
	pe.add_child(_botoes[1])
	pe.add_child(_botoes[2])
	e.mudou.connect(_atualizar)
	_atualizar()


func _atualizar() -> void:
	if e.missao.get("id") != _missao or not e.plano_esperando():
		# Aprovado por outro caminho, ou o coordenador está refazendo.
		if is_inside_tree():
			fechar()
		return
	var agora := hash(e.missao.tarefas.map(func(t: Dictionary) -> Array: return [t.id, t.titulo, t.descricao, t.agente_id]))
	if agora == _antes:
		return
	_antes = agora
	Ui.limpar(_lista)
	_linhas.clear()
	var nomes := {}
	for t: Dictionary in e.missao.tarefas:
		nomes[t.id] = t.titulo
		if t.estado == "pendente":
			_lista.add_child(_tarefa(t, nomes))
	_contar()


func _tarefa(t: Dictionary, nomes: Dictionary) -> Control:
	var titulo: LineEdit = Ui.campo(str(t.titulo), "O que fazer")
	titulo.add_theme_font_override("font", Ui.letra(700))
	var descricao: TextEdit = Ui.campo(str(t.descricao), "Explique o que precisa ficar pronto", 3)
	var quem := OptionButton.new()
	quem.fit_to_longest_item = false
	quem.custom_minimum_size = Vector2(170, 42)
	quem.clip_text = true
	for a in e.agentes:
		if a.id == e.missao.coordenador_id or t.get("sala_id"):
			continue
		quem.add_item(a.nome, a.id)
		if a.id == t.agente_id:
			quem.select(quem.item_count - 1)
	var tirar := Ui.botao("Tirar", func() -> void: pass, "Perigo", "Tirar do plano: " + str(t.titulo))
	var c := Ui.coluna([Ui.linha([titulo, quem, tirar]), descricao], 6)
	if t.get("sala_id"):
		# Quem faz é a outra sala: não há o que escolher.
		quem.visible = false
		c.add_child(Ui.paragrafo("Feita pela sala " + str(t.sala), 13, Ui.SUAVE))
	if not t.depende_de.is_empty():
		c.add_child(Ui.paragrafo("Começa depois de: " + ", ".join(t.depende_de.map(func(i: int) -> String: return str(nomes.get(i, "outra tarefa")))), 13, Ui.SUAVE))
	var p := quadradinho(c)
	# Fundo branco: os campos já são lilás.
	p.add_theme_stylebox_override("panel", Ui.caixa(Ui.PAPEL, 14, Vector2(11, 10), 2, Color("d9cfea")))
	_linhas[t.id] = {"titulo": titulo, "descricao": descricao, "quem": quem, "fica": true}
	tirar.pressed.connect(func() -> void:
		var fica: bool = not _linhas[t.id].fica
		_linhas[t.id].fica = fica
		tirar.text = "Tirar" if fica else "Pôr de volta"
		p.modulate.a = 1.0 if fica else 0.45
		_contar())
	return p


func _contar() -> void:
	var n := _linhas.values().filter(func(l: Dictionary) -> bool: return l.fica).size()
	_botoes[2].text = "Aprovar 1 tarefa" if n == 1 else "Aprovar %d tarefas" % n
	_botoes[2].disabled = n == 0


func _fazer(caminho: String, dados: Variant) -> void:
	for b in _botoes:
		b.disabled = true
	var r := await pedir("POST", "/v1/missoes/%d/%s" % [_missao, caminho], dados)
	if not r:
		return
	if r.certo():
		fechar()
		return
	for b in _botoes:
		b.disabled = false
	_contar()


func _aprovar() -> void:
	var l := []
	for id: int in _linhas:
		var x: Dictionary = _linhas[id]
		if x.fica:
			var d := {"id": id, "titulo": x.titulo.text.strip_edges(), "descricao": x.descricao.text.strip_edges()}
			if x.quem.visible and x.quem.selected >= 0:
				d.agente_id = x.quem.get_selected_id()
			l.append(d)
	_fazer("plano/aprovar", {"tarefas": l})


func _mudar() -> void:
	var t := await Dialogo.perguntar(get_parent(), "O que mudar no plano?", "Ex.: Tire a parte do vídeo e comece pelo texto.", 3, "", "Refazer o plano")
	if t and is_inside_tree():
		_fazer("plano/mudar", {"texto": t})


func _cancelar() -> void:
	if await Dialogo.confirmar(get_parent(), "Cancelar a missão?", "Ninguém começou ainda, então nada se perde além do plano.", "Cancelar a missão") and is_inside_tree():
		_fazer("parar", null)
