class_name TelaTv
extends TelaDaSala
## A TV em tela grande, em três páginas passadas pelas setas: o que os agentes mexeram, o que
## cada um faz agora e o que ainda vão precisar mexer.

const PAGINAS := ["O que os agentes mexeram", "Ao vivo: o que cada um está fazendo", "O que ainda falta mexer"]
const _VERBOS := {"Read": "leu", "Write": "criou", "Edit": "mudou", "NotebookEdit": "mudou", "Bash": "rodou", "WebFetch": "abriu o site",
	"WebSearch": "pesquisou", "abrir_site": "abriu no Firefox", "clicar": "clicou na página", "digitar": "digitou na página", "consultar_planilha": "consultou a planilha", "ler_material": "leu o material"}
var pagina := 0
var _nome := Ui.paragrafo("", 17, Ui.TINTA, 800)
var _tudo := Ui.coluna([], 10)
var _acoes: Array = []
var _cores := {}
var _lendo := false
var _velho := 0.0
var _antes := 0


func _init(estado: Estado, cores := {}) -> void:
	super(estado, "TV da equipe", 820)
	_cores = cores
	_nome.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	corpo.add_child(Ui.linha([Ui.botao("◀", virar.bind(-1), "Leve", "Página anterior"), Ui.esticar(_nome), Ui.botao("▶", virar.bind(1), "Leve", "Próxima página")], 8))
	_tudo.custom_minimum_size.y = 380
	corpo.add_child(_tudo)
	pe.add_child(Ui.botao("Ver as mudanças em arquivos", func() -> void: get_parent().add_child(TelaMudancas.new(e)), "Leve", "O que mudou na pasta da sala, com desfazer"))
	pe.add_child(Ui.botao("Fechar", fechar))
	e.mudou.connect(_mostrar)
	_ler()


func virar(quanto: int) -> void:
	pagina = posmod(pagina + quanto, PAGINAS.size())
	_antes = 0
	_mostrar()
	if pagina == 0:
		_ler()


func _ler() -> void:
	if _lendo:
		return
	_lendo = true
	var r := await pedir("GET", "acoes")
	_lendo = false
	if r and r.certo():
		_acoes = r.dados
		_antes = 0
		_mostrar()


## Ao vivo, a tela se refaz sozinha.
func _process(d: float) -> void:
	_velho += d
	if _velho < 1.0:
		return
	_velho = 0.0
	if pagina == 0 and e.agentes.any(func(a: Agente) -> bool: return a.rodando()):
		_ler()
	elif pagina == 1:
		_mostrar()


func _mostrar() -> void:
	_nome.text = "%s   (%d de %d)" % [PAGINAS[pagina], pagina + 1, PAGINAS.size()]
	var jeito := hash([pagina, _acoes, e.missao.get("tarefas", []), e.agentes.map(func(a: Agente) -> Array: return [a.id, a.agora, a.rodando(), a.feitos.slice(0, 1)])])
	if jeito == _antes:
		return
	_antes = jeito
	Ui.limpar(_tudo)
	match pagina:
		0: _mexeram()
		1: _ao_vivo()
		2: _falta()


func _vazio(texto: String) -> void:
	_tudo.add_child(Ui.paragrafo(texto, 15, Ui.SUAVE))


func _cor(nome: String) -> Color:
	for a: Agente in e.agentes:
		if a.nome == nome:
			return _cores.get(a.id, Ui.ROXO)
	return Ui.ROXO


func _mexeram() -> void:
	if _acoes.is_empty():
		_vazio("Ainda não há nada anotado. Quando um agente ler, criar, mudar ou rodar alguma coisa, aparece aqui.")
		return
	# O gráfico: quantas coisas cada um fez.
	var conta := {}
	for x: Dictionary in _acoes:
		conta[x.agente] = conta.get(x.agente, 0) + 1
	var maximo: int = conta.values().max()
	for nome: String in conta:
		var barra := ColorRect.new()
		barra.color = _cor(nome)
		barra.custom_minimum_size = Vector2(maxf(6.0, 420.0 * conta[nome] / maximo), 16)
		barra.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var quem := Ui.rotulo(Estado.curto(nome, 18), 14, 700)
		quem.custom_minimum_size.x = 160
		_tudo.add_child(Ui.linha([quem, barra, Ui.rotulo(str(conta[nome]), 14, 600, Ui.SUAVE)], 10))
	_tudo.add_child(Ui.rotulo("Do mais novo para o mais antigo", 15, 800))
	for x: Dictionary in _acoes.slice(0, 60):
		var hora := Time.get_datetime_string_from_unix_time(int(x.quando) + Time.get_time_zone_from_system().bias * 60, true)
		_tudo.add_child(Ui.paragrafo("%s  %s %s %s" % [hora.substr(8, 2) + "/" + hora.substr(5, 2) + " " + hora.substr(11, 5), x.agente, _VERBOS.get(x.ferramenta, x.ferramenta), x.alvo], 13))


func _ao_vivo() -> void:
	var rodando := e.agentes.filter(func(a: Agente) -> bool: return a.rodando())
	if rodando.is_empty():
		_vazio("Ninguém está trabalhando agora.")
		return
	for a: Agente in rodando:
		var linhas: Array = [Ui.linha([Ui.bolinha(_cores.get(a.id, Ui.ROXO), 7), Ui.esticar(Ui.paragrafo(a.nome, 16, Ui.TINTA, 800))], 8),
			Ui.paragrafo(a.agora if a.agora else "Pensando", 15, Ui.TINTA, 650)]
		if a.alvo:
			linhas.append(Ui.paragrafo("Mexendo em: " + a.alvo, 13, Ui.SUAVE))
		for f: Dictionary in a.feitos.slice(1, 6):
			linhas.append(Ui.paragrafo("%s  %s" % [f.hora, f.texto], 12, Ui.SUAVE))
		_tudo.add_child(quadradinho(Ui.coluna(linhas, 3)))


## Os arquivos que o texto da tarefa cita pelo nome. Nada é adivinhado.
static func arquivos_citados(texto: String) -> PackedStringArray:
	var r := RegEx.create_from_string("[\\w./~-]*\\w\\.(rs|gd|py|js|ts|tsx|jsx|html|css|json|toml|md|txt|csv|xlsx|pdf|png|jpg|svg|sh|sql|java|c|cpp|h|go|php|rb|yml|yaml)\\b|[\\w.-]+/[\\w./-]+")
	var l := PackedStringArray()
	# Endereços de site têm barras, mas não são arquivos.
	for m in r.search_all(RegEx.create_from_string("\\w+://\\S+").sub(texto, " ", true)):
		var a := m.get_string()
		if not a in l:
			l.append(a)
	return l.slice(0, 8)


func _falta() -> void:
	var abertas: Array = e.missao.get("tarefas", []).filter(func(t: Dictionary) -> bool: return t.estado in ["pendente", "fazendo"])
	if e.missao.is_empty() or abertas.is_empty():
		_vazio("Nenhuma tarefa esperando. Numa missão em equipe, aqui aparece o que o coordenador e o revisor mandaram cada um fazer.")
		return
	for t: Dictionary in abertas:
		var fase := "esperando a vez"
		if t.estado == "fazendo":
			fase = {"revisao": "em revisão", "correcao": "corrigindo o que o revisor pediu"}.get(str(t.get("fase")), "fazendo agora")
		var linhas: Array = [Ui.paragrafo("%s: %s" % [t.get("agente") if t.get("agente") else (t.get("sala") if t.get("sala") else "Sem dono"), t.titulo], 15, Ui.TINTA, 800),
			Ui.paragrafo(fase, 13, Ui.SUAVE, 650), Ui.paragrafo("Coordenador: " + str(t.descricao).left(400), 13)]
		var pareceres: Array = t.get("revisoes", []).filter(func(r: Dictionary) -> bool: return r.get("aprovado") == false)
		var revisor := str(pareceres[-1].motivo) if pareceres else ""
		if revisor:
			linhas.append(Ui.paragrafo("Revisor: " + revisor.left(400), 13, Ui.TOMATE))
		var citados := arquivos_citados(str(t.descricao) + "\n" + revisor)
		linhas.append(Ui.paragrafo("Vai mexer em: " + (", ".join(citados) if citados else "a instrução não cita arquivos"), 13, Ui.TINTA, 650))
		_tudo.add_child(quadradinho(Ui.coluna(linhas, 3)))
