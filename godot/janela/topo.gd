class_name Topo
extends HFlowContainer
## As salas, o quadro de tarefas e o uso do plano.

signal quer_menu
signal quer_quadro
signal quer_decorar
signal quer_debate
signal quer_reserva
signal quer_sala
signal quer_salas
signal quer_reuniao
signal quer_estante
signal quer_mudancas
signal quer_testes
signal quer_rotinas
signal quer_resumo
signal quer_personalizar
signal quer_uso
signal quer_teto
signal quer_refazer
signal quer_plano
signal quer_responder
signal quer_detetive
signal quer_ferramentas
signal quer_versao
signal quer_entrar
signal quer_noite
signal quer_ajuda
signal quer_jogos

var e: Estado
var _cartoes := {}
## Abaixo disto, os botões menos usados vão para um menu.
const _ESTREITO := 730.0
var _estreito := false
## Quanto cabe na tela. As salas encolhem para o cartão delas nunca passar disso.
var largura := 2000.0:
	set(v):
		v = snappedf(v, 20)
		if v != largura:
			largura = v
			atualizar.call_deferred()
var _mais := PopupMenu.new()
## A versão que a pessoa deixou para depois.
var _adiada := ""


func _init(estado: Estado) -> void:
	e = estado
	Ui.atravessa(self)
	add_theme_constant_override("h_separation", 10)
	add_theme_constant_override("v_separation", 10)
	resized.connect(func() -> void:
		if _estreito != (size.x < _ESTREITO):
			_estreito = not _estreito
			atualizar.call_deferred())
	add_child(_mais, false, Node.INTERNAL_MODE_BACK)
	_mais.id_pressed.connect(func(i: int) -> void: _outros()[i][1].emit())


## Nome, sinal e explicação dos botões que cabem num menu.
func _outros() -> Array:
	# No modo simples ficam só os de todo dia.
	if e.pref("simples", false):
		return [["Resumo", quer_resumo, "O que cada um fez no dia"], ["Jogos", quer_jogos, "Jogos contra o computador"]]
	return [["Mudanças", quer_mudancas, "Arquivos que os agentes mudaram, com desfazer"], ["Testes", quer_testes, "Provar que o projeto funciona"],
		["Ferramentas", quer_ferramentas, "Duas soluções, versões, rodar o projeto, segurança, pesquisa, planilhas, seu estilo e modo noturno"], ["Rotinas", quer_rotinas, "Pedidos com hora marcada"], ["Resumo", quer_resumo, "O que cada um fez no dia"], ["Jogos", quer_jogos, "Jogos contra o computador"]]


## Refaz só o cartão que mudou: um clique no meio da atualização dos outros não se perde.
func _cartao(nome: String, mostra: bool, jeito: Variant, montar: Callable) -> void:
	var agora := hash(jeito) if mostra else 0
	# Guarda o lugar de quem ainda não apareceu: a ordem não pode depender de quem veio primeiro.
	var antes: Array = _cartoes.get_or_add(nome, [0, null])
	if antes[0] == agora:
		return
	var lugar := _cartoes.keys().find(nome)
	if antes[1]:
		antes[1].queue_free()
		remove_child(antes[1])
	var novo: Control = null
	if mostra:
		novo = montar.call()
		novo.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		add_child(novo)
	_cartoes[nome] = [agora, novo]
	var k := 0
	for n: String in _cartoes:
		if _cartoes[n][1]:
			if _cartoes.keys().find(n) >= lugar:
				move_child(_cartoes[n][1], k)
			k += 1


func atualizar() -> void:
	var uso = e.limite()
	var tarefas: Array = e.missao.get("tarefas", [])
	var prontas := tarefas.filter(func(t: Dictionary) -> bool: return t.estado == "entregue").size()
	var ocupados := e.agentes.any(func(a: Agente) -> bool: return not a.execucoes.is_empty())
	var texto := "Quadro: dividindo o trabalho" if e.missao.get("estado") == "ativa" and tarefas.is_empty() else "Quadro: %d de %d prontas" % [prontas, tarefas.size()]
	if tarefas.is_empty() and e.missao.get("estado") == "concluida":
		texto = "Quadro: missão pronta"
	if e.em_missao() and e.missao.get("testes", []).any(func(t: Dictionary) -> bool: return t.estado == "rodando"):
		texto = "Quadro: testando o projeto"
	if e.plano_esperando():
		texto = "Quadro: plano para aprovar"
	if e.em_missao() and e.missao.get("entrevista") in ["fazendo", "esperando"]:
		texto = "Quadro: esperando você" if e.entrevista_esperando() else "Quadro: preparando perguntas"
	var chamando := e.panorama.filter(func(s: Dictionary) -> bool: return s.chamando > 0 and s.id != e.projeto.get("id")).map(func(s: Dictionary) -> int: return s.id)
	var salas := [e.projetos.map(func(p: Dictionary) -> Array: return [p.id, p.nome, p.guardada]), e.projeto.get("id"), chamando, _larguras()]
	_cartao("salas", e.pronto, salas, _salas.bind(chamando))
	_cartao("quadro", e.pronto and not e.missao.is_empty(), texto, func() -> Control:
		return Ui.cartao(Ui.botao(texto, func() -> void: quer_quadro.emit(), "Leve"), Ui.PAPEL, Vector2(5, 5)))
	_cartao("juntos", e.pronto and not e.agentes.is_empty(), [e.em_reuniao(), e.em_debate(), e.agentes.size() > 1, _estreito, e.pref("simples", false)], func() -> Control:
		var l := Ui.linha([], 2)
		if e.agentes.size() > 1:
			l.add_child(Ui.botao("Debate em andamento" if e.em_debate() else "Reunião em andamento" if e.em_reuniao() else "Reunião", func() -> void: (quer_debate if e.em_debate() else quer_reuniao).emit(), "Leve", "Dois ou três agentes discutem um assunto"))
		l.add_child(Ui.botao("Estante", func() -> void: quer_estante.emit(), "Leve", "Tudo o que a equipe entregou"))
		if _estreito:
			var b := Ui.botao("Mais  ▾", func() -> void: pass, "Leve", "Mudanças, testes, ferramentas, rotinas e resumo")
			b.pressed.connect(func() -> void:
				_mais.clear()
				for o: Array in _outros():
					_mais.add_item(o[0])
				_mais.reset_size()
				_mais.popup(Rect2i(b.get_screen_position() + Vector2(0, b.size.y + 4), Vector2i.ZERO)))
			l.add_child(b)
		else:
			for o: Array in _outros():
				l.add_child(Ui.botao(o[0], o[1].emit, "Leve", o[2]))
		return Ui.cartao(l, Ui.PAPEL, Vector2(5, 5)))
	_cartao("uso", e.pronto and uso != null, uso, func() -> Control:
		return Ui.cartao(Ui.botao("Limite de 5 horas: %d%% usado" % roundi(uso * 100), func() -> void: quer_uso.emit(), "Leve", "Ver o quadro de uso"), Ui.PAPEL, Vector2(5, 5)))
	_cartao("nota", e.pronto and e.a_avaliar > 0, e.a_avaliar, func() -> Control:
		return Ui.cartao(Ui.linha([Ui.rotulo("Missão pronta!", 15, 700), Ui.botao("Gostei", func() -> void: e.dar_nota(e.a_avaliar, true), "Verde", "A equipe guarda o seu gosto"),
			Ui.botao("Refaça", func() -> void: quer_refazer.emit(), "Perigo", "Diga o que mudar e a equipe refaz")]), Ui.AMARELO, Vector2(14, 5)))
	_cartao("entrar", e.pronto and e.falta_entrar(), true, func() -> Control:
		return Ui.cartao(Ui.linha([Ui.rotulo("Entre de novo no Claude", 15, 700), Ui.botao("Entrar", quer_entrar.emit, "Verde", "A equipe espera você entrar")]), Ui.AMARELO, Vector2(14, 5)))
	_cartao("ajuda", e.pronto, true, func() -> Control:
		return Ui.cartao(Ui.botao("?", quer_ajuda.emit, "Leve", "Como usar a sala"), Ui.PAPEL, Vector2(5, 5)))
	var prontas_de_noite := int(e.noite.get("novas", 0))
	var ruins := int(e.noite.get("com_problema", 0))
	_cartao("noite", e.pronto and prontas_de_noite > 0, [prontas_de_noite, ruins], func() -> Control:
		var t := "Trabalho da noite: " + ", ".join([] + (["%d pronta%s" % [prontas_de_noite - ruins, "" if prontas_de_noite - ruins == 1 else "s"]] if prontas_de_noite > ruins else []) + (["%d com problema" % ruins] if ruins else []))
		return Ui.cartao(Ui.linha([Ui.rotulo(t, 15, 700), Ui.botao("Ver", quer_noite.emit, "Verde", "Ver o que a equipe fez de noite")]), Ui.AMARELO, Vector2(14, 5)))
	var nova := str(e.versao_nova().get("versao", ""))
	_cartao("versao", e.pronto and nova != "" and nova != _adiada, nova, func() -> Control:
		return Ui.cartao(Ui.linha([Ui.rotulo("Versão %s disponível" % nova, 15, 700), Ui.botao("Ver", quer_versao.emit, "Verde", "Ver o que mudou e atualizar"),
			Ui.botao("Depois", func() -> void:
				_adiada = nova
				atualizar(), "Leve", "Lembrar na próxima vez que abrir")]), Ui.AMARELO, Vector2(14, 5)))
	var casos := int(e.detetive.get("esperando", 0))
	_cartao("detetive", e.pronto and casos > 0, casos, func() -> Control:
		return Ui.cartao(Ui.linha([Ui.rotulo("O detetive espera a sua decisão", 15, 700), Ui.botao("Ver o caso" if casos == 1 else "Ver %d casos" % casos, quer_detetive.emit, "Verde", "Decidir o que fazer com o arquivo")]), Ui.AMARELO, Vector2(14, 5)))
	_cartao("plano", e.pronto and e.plano_esperando(), e.missao.get("id"), func() -> Control:
		return Ui.cartao(Ui.linha([Ui.rotulo("O plano está pronto", 15, 700), Ui.botao("Ver o plano", quer_plano.emit, "Verde", "Aprovar ou mudar antes de a equipe começar")]), Ui.AMARELO, Vector2(14, 5)))
	_cartao("entrevista", e.pronto and e.entrevista_esperando(), e.missao.get("id"), func() -> Control:
		return Ui.cartao(Ui.linha([Ui.rotulo("O coordenador tem perguntas", 15, 700), Ui.botao("Responder", quer_responder.emit, "Verde", "Responder ou pular; depois a equipe começa")]), Ui.AMARELO, Vector2(14, 5)))
	_cartao("teto", e.pronto and e.projeto.get("id") in e.no_teto, true, func() -> Control:
		return Ui.cartao(Ui.linha([Ui.rotulo("Sala no limite de gasto", 15, 650), Ui.botao("Mudar o teto", func() -> void: quer_teto.emit(), "Leve")]), Ui.AMARELO, Vector2(14, 5)))
	_cartao("reserva", e.pronto and not e.reserva.is_empty() and e.pausa.is_empty(), e.reserva, func() -> Control:
		var qual := "da semana" if e.reserva.get("qual") == "semana" else "de 5 horas"
		var c := Ui.coluna([Ui.paragrafo("Reserva guardada: os últimos %d%% do limite %s são seus." % [int(e.reserva.get("guardado", 0)), qual], 15, Ui.TINTA, 700),
			Ui.paragrafo("A equipe já usou %d%% e espera%s. Os gratuitos continuam." % [roundi(float(e.reserva.get("usado", 0)) * 100), " renovar " + Ui.hora(e.reserva.volta_em) if e.reserva.get("volta_em") else " renovar"], 14)], 0)
		c.custom_minimum_size.x = 400
		return Ui.cartao(Ui.linha([c, Ui.botao("Usar a reserva", quer_reserva.emit, "Verde", "Deixar a equipe usar o que estava guardado, só até renovar")]), Ui.AMARELO, Vector2(14, 7)))
	var plano_b: bool = e.ajustes.get("plano_b", true)
	_cartao("limite", e.pronto and e.sem_limite(), [e.pausa, plano_b, e.projeto.get("privado")], _sem_limite.bind(plano_b))
	_cartao("pausa", e.pronto and not e.pausa.is_empty() and not e.sem_limite() and e.pausa.get("motivo") not in ["login", "atualizacao"], e.pausa, func() -> Control:
		var m := Ui.paragrafo(str(e.pausa.get("mensagem", "Fila pausada")))
		m.custom_minimum_size.x = 300
		return Ui.cartao(Ui.linha([m, Ui.botao("Continuar", e.retomar_fila, "Leve")]), Ui.AMARELO, Vector2(14, 5)))
	_cartao("parar", e.pronto and ocupados and e.pausa.is_empty(), true, func() -> Control:
		return Ui.cartao(Ui.botao("Parar tudo", e.parar_tudo, "Perigo", "Para todos os agentes de todas as salas (Ctrl+ponto)"), Ui.PAPEL, Vector2(5, 5)))


## O limite acabou: diz quando volta e quem trabalha enquanto isso.
func _sem_limite(plano_b: bool) -> Control:
	var volta: Variant = e.pausa.get("volta_em")
	var texto := "Um agente gratuito cobre a equipe. O que mexe em arquivos ou roda comandos espera o Claude."
	if not plano_b:
		texto = "O plano B está desligado, então a equipe espera."
	elif e.projeto.get("privado"):
		texto = "Esta sala é privada, então nada vai para os gratuitos e a equipe espera."
	var c := Ui.coluna([Ui.paragrafo("O limite do Claude acabou. " + ("Volta %s e a equipe continua sozinha." % Ui.hora(volta) if volta else "A equipe tenta de novo sozinha a cada meia hora."), 15, Ui.TINTA, 700),
		Ui.paragrafo(texto, 14)], 1)
	c.custom_minimum_size.x = 430
	var l := Ui.linha([c])
	if not plano_b:
		l.add_child(Ui.botao("Ligar o plano B", func() -> void: e.mudar_ajustes({"plano_b": true}), "Verde"))
	l.add_child(Ui.botao("Tentar agora", e.retomar_fila, "Leve", "Se o limite já voltou, a equipe continua"))
	return Ui.cartao(l, Ui.AMARELO, Vector2(14, 7))


## A largura de cada sala que cabe no topo. Só muda quando precisa: refazer o cartão à toa perderia um clique.
func _larguras() -> Dictionary:
	var salas := e.abertas()
	var cada := (largura - 392) / maxf(salas.size(), 1)
	if cada < 84:
		# Não cabem todas: fica só a de agora, e as outras estão no menu.
		salas = salas.filter(func(p: Dictionary) -> bool: return p.id == e.projeto.get("id"))
		cada = largura - 392
	var r := {}
	for p: Dictionary in salas:
		r[p.id] = minf(Ui.letra(650).get_string_size(p.nome, 0, -1, 14).x + 28, clampf(cada, 60, 180))
	return r


func _salas(chamando: Array) -> Control:
	var menu := Ui.botao("Menu", quer_menu.emit, "Leve", "Abrir o menu do programa (Esc)")
	menu.icon = Ui.icone("menu", Ui.TINTA, 20)
	var linha := Ui.linha([menu], 2)
	var larguras := _larguras()
	for p: Dictionary in e.abertas():
		if not larguras.has(p.id):
			continue
		var b := Ui.chip(p.nome, p.id == e.projeto.get("id"), func() -> void: e.trocar_projeto(p))
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.custom_minimum_size.x = larguras[p.id]
		b.tooltip_text = p.nome
		if p.id in chamando:
			# Alguém de outra sala espera uma resposta.
			b.add_theme_stylebox_override("normal", Ui.caixa(Ui.AMARELO, 12, Vector2(12, 6)))
			b.tooltip_text = p.nome + ": um pedido espera você"
		linha.add_child(b)
	if e.abertas().size() > 1:
		var todas := Ui.botao("", quer_salas.emit, "Leve", "Ver todas as salas ao mesmo tempo")
		todas.icon = Ui.icone("grade", Ui.TINTA, 20)
		linha.add_child(todas)
	linha.add_child(Ui.botao("+", func() -> void: quer_sala.emit(), "Leve", "Nova sala"))
	if not e.projeto.is_empty():
		var decorar := Ui.botao("", quer_decorar.emit, "Leve", "Decorar a sala: móveis, cores e tamanho")
		decorar.icon = Ui.icone("pincel", Ui.TINTA, 20)
		linha.add_child(decorar)
		linha.add_child(Ui.botao("Editar sala", func() -> void: quer_personalizar.emit(), "Leve", "Personalizar"))
	return Ui.cartao(linha, Ui.PAPEL, Vector2(6, 5))
