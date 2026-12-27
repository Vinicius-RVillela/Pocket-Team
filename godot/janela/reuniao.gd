class_name TelaReuniao
extends Dialogo
## Marcar uma reunião e acompanhar a conversa até a decisão.

const _DICA := "Ex.: Vale a pena vender kits com três canecas?"
var e: Estado
var _antes := 0
var _nova := false
var _assunto: TextEdit
var _quem: Array = []
var _voltas := 2
var _custo: Label
var _chamar: Button
var _pessoas: Array[Button] = []


func _init(estado: Estado) -> void:
	super(_titulo(), 680)
	e = estado
	_nova = e.reuniao.is_empty() or (_comeca_nova() and not e.em_reuniao())
	e.mudou.connect(_atualizar)
	_atualizar()


func _titulo() -> String:
	return "Reunião"


## A última conversa guardada não é deste tipo.
func _comeca_nova() -> bool:
	return e.reuniao.get("debate", false)


func _pedir() -> bool:
	return await e.chamar_reuniao(_assunto.text.strip_edges(), _quem, _voltas)


func _atualizar() -> void:
	if _nova and not e.em_reuniao():
		if _assunto:
			_contar()
		else:
			_formulario()
		return
	_nova = false
	if hash(e.reuniao) != _antes:
		_antes = hash(e.reuniao)
		_conversa()


func _limpar() -> void:
	_assunto = null
	_pessoas.clear()
	falhar("")
	Ui.limpar(corpo)
	Ui.limpar(pe)


func _formulario() -> void:
	_limpar()
	_assunto = Ui.campo("", _DICA, 3)
	_assunto.text_changed.connect(_contar)
	var fila := Ui.fluxo([])
	_quem = _quem.filter(func(id: int) -> bool: return e._agente(id) != null)
	for a in e.agentes:
		var b := Ui.botao(a.nome, func() -> void: pass, "Chip")
		b.toggle_mode = true
		b.set_pressed_no_signal(a.id in _quem)
		b.set_meta("id", a.id)
		b.toggled.connect(func(v: bool) -> void:
			if v:
				_quem.append(a.id)
			else:
				_quem.erase(a.id)
			_contar())
		_pessoas.append(b)
		fila.add_child(b)
	var ritmo := Ui.fluxo([])
	for par: Array in [["Com debate", 2], ["Rápida", 1]]:
		ritmo.add_child(Ui.chip(par[0], _voltas == par[1], func() -> void:
			_voltas = par[1]
			for o: Button in ritmo.get_children():
				o.set_pressed_no_signal(o.text == par[0])
			_contar()))
	_custo = Ui.paragrafo("", 14, Ui.SUAVE)
	corpo.add_child(Ui.com_nome("Assunto", _assunto))
	corpo.add_child(Ui.com_nome("Quem participa (2 ou 3)", fila))
	corpo.add_child(Ui.com_nome("Ritmo", ritmo))
	corpo.add_child(_custo)
	pe.add_child(Ui.botao("Cancelar", fechar, "Leve"))
	_chamar = Ui.botao("Começar", _comecar)
	pe.add_child(_chamar)
	_contar()


func _contar() -> void:
	for b in _pessoas:
		b.disabled = _quem.size() >= 3 and not b.button_pressed
	var pode := _quem.size() in [2, 3]
	var gratis: bool = e.projeto.get("ajuda_gratuita", false) and not e.projeto.get("privado", true)
	if e.em_missao():
		_custo.text = "A equipe está numa missão. Espere ela terminar."
	elif not pode:
		_custo.text = "Escolha pelo menos dois agentes."
	else:
		var n := _quem.size() * _voltas + 1
		_custo.text = "%s, %s. " % ["Cada um opina e depois responde aos colegas" if _voltas == 2 else "Cada um opina uma vez", "e no fim sai uma decisão com prós e contras"] \
			+ ("Usa %d pedidos gratuitos." % n if gratis else "Gasta %d mensagens do seu plano." % n)
	_chamar.disabled = not pode or e.em_missao() or _assunto.text.strip_edges().is_empty()


func _comecar() -> void:
	_chamar.disabled = true
	if await _pedir():
		_nova = false
		_atualizar()
		return
	falhar(e.aviso)
	e.aviso = ""
	_contar()


func _acao(foi: bool) -> void:
	falhar("" if foi else e.aviso)
	if not foi:
		e.aviso = ""


func _conversa() -> void:
	_limpar()
	var r := e.reuniao
	corpo.add_child(Ui.texto_livre(str(r.pedido), 16, Ui.TINTA, 700))
	if r.get("resultado"):
		var c := PanelContainer.new()
		c.add_theme_stylebox_override("panel", Ui.caixa(Color("bdebcf"), 14, Vector2(16, 13)))
		c.add_child(Ui.texto_livre(str(r.resultado)))
		corpo.add_child(c)
		corpo.add_child(Ui.rotulo("O que cada um disse", 17, 800))
	for t: Dictionary in r.tarefas:
		var final: bool = t.titulo in ["Decisão", "Veredito"]
		if final and r.get("resultado"):
			continue
		var a := e._agente(t.agente_id)
		var nome: String = t.agente if t.get("agente") else "Ex-colega"
		if r.get("debate", false):
			nome += ", " + str(t.titulo).to_lower()
		var texto := ""
		match t.estado:
			"entregue": texto = str(t.resultado)
			"falhou": texto = "Não conseguiu falar: " + str(t.resultado)
			"fazendo": texto = "Fechando a decisão…" if final else "Falando…"
		if texto and (t.estado != "fazendo" or r.estado == "ativa"):
			corpo.add_child(Ui.linha([Ui.bolinha(Visual.de(a.dados).cor() if a else Ui.LILAS, 9),
				Ui.esticar(Ui.coluna([Ui.paragrafo(nome, 14, Ui.TINTA, 700), Ui.texto_livre(texto, 14)], 1))], 10))
	if e.em_reuniao():
		pe.add_child(Ui.botao("Parar debate" if r.get("debate", false) else "Parar reunião", func() -> void: _acao(await e.parar_reuniao()), "Perigo"))
	else:
		if r.estado != "concluida":
			corpo.add_child(Ui.paragrafo("Parou antes da decisão.", 14, Ui.SUAVE))
			pe.add_child(Ui.botao("Continuar debate" if r.get("debate", false) else "Continuar reunião", func() -> void: _acao(await e.continuar_reuniao()), "Leve"))
		pe.add_child(Ui.botao("Novo debate" if self is TelaDebate else "Nova reunião", func() -> void:
			_nova = true
			_antes = 0
			_formulario(), "Leve"))
	pe.add_child(Ui.botao("Fechar", fechar))
