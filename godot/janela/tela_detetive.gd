class_name TelaDetetive
extends Dialogo
## Os casos do detetive: o que chegou, o que ele achou e o que fazer. O exame é feito neste computador, sem IA.

const _VEREDITOS := {"limpo": ["Limpo", Color("1e8553")], "suspeito": ["Suspeito", Color("8a5a00")], "perigoso": ["Perigoso", Color("d93f1a")],
	"sem_exame": ["Não deu para examinar", Color("6b6183")], "examinando": ["Examinando…", Color("5b3fc4")]}
var e: Estado
var _estado := Ui.paragrafo("", 14, Ui.SUAVE)
var _casos := Ui.coluna([], 10)
var _botoes: Array[Button] = []
var _sozinho := CheckButton.new()
var _limpar: Button
var _antes := 0
## Agente de cada sala precisa ser do Claude: o arquivo não sai para fora.
var _tem_claude := false


func _init(estado: Estado) -> void:
	super("Detetive", 760)
	e = estado
	_tem_claude = e.agentes.any(func(a: Agente) -> bool: return Estado.do_claude(a.modelo))
	corpo.add_child(TelaLixeira.area_de_soltar("Solte aqui o que é para examinar", "Ele abre cada arquivo num lugar isolado, passa o antivírus e procura golpes. Não gasta IA, e nada sai deste computador.", self, receber, _botoes))
	corpo.add_child(_estado)
	_sozinho.text = "Jogar fora sozinho o que for perigoso"
	_sozinho.add_theme_font_override("font", Ui.letra(700))
	_sozinho.toggled.connect(func(v: bool) -> void:
		if not _certo(await e.programa.pedir("PUT", "/v1/detetive/modo", {"sozinho": v})):
			_sozinho.set_pressed_no_signal(not v)
		e.ler_detetive())
	corpo.add_child(Ui.coluna([_sozinho, Ui.paragrafo("Vai para a lixeira do sistema, e você é avisado. O que for só suspeito sempre espera a sua decisão.", 13, Ui.SUAVE)], 3))
	corpo.add_child(_casos)
	pe.add_child(Ui.botao("Proteção do programa", func() -> void: get_parent().add_child(TelaProtecao.new(e)), "Leve", "Conferir a segurança do próprio programa"))
	pe.add_child(Ui.botao("Lixeira", func() -> void: get_parent().add_child(TelaLixeira.new(e)), "Leve", "Ver o que foi jogado fora"))
	_limpar = Ui.botao("Limpar a lista", func() -> void:
		if _certo(await e.programa.pedir("POST", "/v1/detetive/limpar")):
			e.ler_detetive(), "Leve", "Tira da lista o que já está resolvido. Nenhum arquivo é mexido")
	pe.add_child(_limpar)
	pe.add_child(Ui.botao("Fechar", fechar))
	e.mudou.connect(_atualizar)
	_atualizar()
	e.ler_detetive()


## Um nome que não quebra linha, com o endereço inteiro na dica.
static func uma_linha(texto: String, dica: String) -> Label:
	var nome := Ui.paragrafo(texto, 15, Ui.TINTA, 700)
	nome.autowrap_mode = TextServer.AUTOWRAP_OFF
	nome.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nome.tooltip_text = dica
	nome.mouse_filter = Control.MOUSE_FILTER_STOP
	return nome


func _certo(r: Programa.Resposta) -> bool:
	if is_inside_tree():
		falhar(r.erro)
	return r.certo()


func receber(caminhos: PackedStringArray) -> void:
	if _certo(await e.examinar(caminhos)):
		e.ler_detetive()


func _decidir(c: Dictionary, acao: String) -> void:
	_certo(await e.programa.pedir("POST", "/v1/detetive/%d" % c.id, {"acao": acao}))
	e.ler_detetive()


func _parecer(c: Dictionary) -> void:
	_certo(await e.programa.pedir("POST", "/v1/detetive/%d/parecer/%d" % [c.id, e.projeto.id]))
	e.ler_detetive()


static func espera(c: Dictionary) -> bool:
	return c.veredito in ["suspeito", "perigoso"] and str(c.destino).is_empty()


func _atualizar() -> void:
	var d := e.detetive
	if d.is_empty() or hash(d) == _antes:
		return
	_antes = hash(d)
	_sozinho.set_pressed_no_signal(d.sozinho)
	var av: Dictionary = d.antivirus
	_estado.text = "Antivírus pronto." if av.tem and av.get("dias") != null and av.dias <= 7 else ("O antivírus está instalado, mas a lista de vírus está velha. Veja em Proteção do programa." if av.tem else "Sem o antivírus instalado, ele usa só as regras próprias. Veja em Proteção do programa.")
	Ui.limpar(_casos)
	var lista: Array = d.casos.duplicate()
	# O que espera você vem primeiro.
	lista.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return [int(espera(b)), a.id] > [int(espera(a)), b.id] if espera(a) == espera(b) else espera(a))
	_limpar.disabled = lista.all(func(c: Dictionary) -> bool: return espera(c) or c.veredito == "examinando")
	for c: Dictionary in lista:
		_casos.add_child(_caso(c))
	if lista.is_empty():
		_casos.add_child(Ui.paragrafo("Nenhum caso ainda. O que você põe como material também passa por ele antes de a equipe ler.", 14, Ui.SUAVE))


func _caso(c: Dictionary) -> Control:
	var v: Array = _VEREDITOS.get(c.veredito, ["?", Ui.SUAVE])
	var fim: String = {"lixeira": "está na lixeira", "liberado": "você liberou", "descartado": "não está mais no lugar"}.get(c.destino, "")
	var selo := Ui.rotulo(v[0] + (", " + fim if fim else ""), 14, 750, v[1])
	var dentro := Ui.coluna([Ui.linha([Ui.bolinha(v[1], 6), Ui.esticar(uma_linha(str(c.nome), str(c.caminho))), selo], 9)], 5)
	if c.ameaca:
		dentro.add_child(Ui.paragrafo("Nome da ameaça: " + str(c.ameaca), 14, Ui.TINTA, 600))
	for m: Variant in c.motivos:
		dentro.add_child(Ui.paragrafo(str(m), 14, Ui.SUAVE))
	var parecer: Variant = c.get("parecer")
	if parecer is Dictionary:
		var t := "A IA está lendo…" if parecer.estado == "fazendo" else ("Opinião da IA: " + str(parecer.texto) if parecer.texto else "A IA não conseguiu opinar.")
		dentro.add_child(Ui.texto_livre(t, 14))
	var l := Ui.fluxo([])
	if espera(c):
		l.add_child(Ui.botao("Jogar fora", _decidir.bind(c, "lixeira"), "Tomate", "Mandar para a lixeira: " + str(c.nome)))
		l.add_child(Ui.botao("Confio neste arquivo", _decidir.bind(c, "liberar"), "Leve", "Liberar: " + str(c.nome)))
	if c.veredito != "examinando" and c.destino != "lixeira" and c.veredito != "limpo" and not parecer is Dictionary and _tem_claude:
		l.add_child(Ui.botao("Pedir opinião da IA", _parecer.bind(c), "Leve", "Um agente do Claude lê um trecho e explica. Gasta uma mensagem do seu plano e não muda o veredito"))
	if l.get_child_count():
		dentro.add_child(l)
	return TelaDaSala.quadradinho(dentro, Color("fdeeb8") if espera(c) else Ui.LILAS)
