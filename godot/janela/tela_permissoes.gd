class_name TelaPermissoes
extends Dialogo
## Tudo o que a pessoa marcou como "Sempre", em todas as salas, com um botão para desfazer.

const _GRUPOS := [["comando", "Rodar sem perguntar"], ["editar", "Editar sem perguntar"], ["site", "Abrir e ler sem perguntar"],
	["interagir", "Clicar e digitar sem perguntar"], ["busca", "Pesquisar sem perguntar"]]
var e: Estado
var _lista := Ui.coluna([], 16)
var _agora := Ui.coluna([], 3)


func _init(estado: Estado) -> void:
	super("Permissões", 680)
	e = estado
	corpo.add_child(BotaoAcesso.new(e))
	corpo.add_child(_agora)
	corpo.add_child(Ui.paragrafo("O que você liberou com \"Sempre\". Ao desfazer, os agentes voltam a perguntar.", 14, Ui.SUAVE))
	corpo.add_child(_lista)
	pe.add_child(Ui.botao("Fechar", fechar))
	_carregar()


## Em português simples, o que vale agora para a sala aberta.
static func resumo_do_acesso(sala: Dictionary, tudo: bool) -> PackedStringArray:
	var l := PackedStringArray()
	if tudo:
		l.append("Ligado o acesso a tudo: os agentes do Claude mudam arquivos e rodam comandos em qualquer pasta, sem perguntar.")
	else:
		var pasta := str(sala.get("pasta")) if sala.get("pasta") else "uma área própria, criada pelo programa"
		l.append("Arquivos: a pasta desta sala é %s. Antes de mudar alguma coisa ou rodar um comando, o agente pergunta, a não ser no que você marcou como \"Sempre\"." % pasta)
	l.append("Sala privada: nada dela vai para modelos gratuitos nem para outras IAs." if sala.get("privado", true) else "Sala aberta: o que for escrito aqui pode ir para modelos gratuitos e outras IAs que você ligou.")
	l.append("Internet: os agentes podem pesquisar e ler sites; clicar e digitar em páginas pede a sua permissão.")
	l.append("Senhas e logins é sempre você que digita.")
	return l


func _carregar() -> void:
	if _agora.get_child_count() == 0 and not e.projeto.is_empty():
		_agora.add_child(Ui.rotulo("O que os agentes podem acessar na sala %s" % e.projeto.nome, 16, 800))
		for t in resumo_do_acesso(e.projeto, e.ajustes.get("acesso_total", false)):
			_agora.add_child(Ui.paragrafo("• " + t, 14))
		e.mudou.connect(_refazer_resumo)
	var r := await e.programa.pedir("GET", "/v1/permissoes")
	falhar(r.erro)
	if not r.certo() or not is_inside_tree():
		return
	Ui.limpar(_lista)
	if r.dados.is_empty():
		_lista.add_child(Ui.paragrafo("Nada liberado. Os agentes perguntam antes de cada ação que muda alguma coisa."))
	for s: Dictionary in r.dados:
		var c := Ui.coluna([Ui.rotulo(s.sala, 17, 800)], 6)
		for g: Array in _GRUPOS:
			var regras: Array = s.regras.filter(func(x: Dictionary) -> bool: return x.acao == g[0])
			if regras.is_empty():
				continue
			c.add_child(Ui.rotulo(g[1], 13, 650, Ui.SUAVE))
			for x: Dictionary in regras:
				var texto := str(x.alvo)
				if x.alvo == "*":
					texto = "Arquivos das pastas desta sala" if x.acao == "editar" else "Qualquer busca na internet"
				c.add_child(_linha(texto, "Desde " + Ui.quando(x.criada_em), x.acao == "comando", "/v1/regras/%d" % x.id))
		if not s.pastas.is_empty():
			c.add_child(Ui.rotulo("Pastas extras liberadas", 13, 650, Ui.SUAVE))
			for x: Dictionary in s.pastas:
				c.add_child(_linha(x.caminho, "Desfazer vale a partir do próximo pedido", true, "/v1/pastas/%d" % x.id))
		_lista.add_child(c)


func _linha(texto: String, embaixo: String, codigo: bool, caminho: String) -> Control:
	var b := Ui.botao("Desfazer", func() -> void: pass, "Perigo")
	b.pressed.connect(func() -> void:
		b.disabled = true
		var r := await e.programa.pedir("DELETE", caminho)
		if r.certo():
			_carregar()
		else:
			b.disabled = false
			falhar(r.erro))
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.caixa(Ui.LILAS, 12, Vector2(13, 7)))
	p.add_child(Ui.linha([Ui.esticar(Ui.coluna([Ui.texto_livre(texto, 14, Ui.TINTA, 0 if codigo else 650), Ui.paragrafo(embaixo, 12, Ui.SUAVE)], 0)), b]))
	return p


var _era := ""


func _refazer_resumo() -> void:
	var tudo := "%s%s" % [e.ajustes.get("acesso_total", false), e.projeto.get("privado")]
	if tudo == _era or _agora.get_child_count() == 0:
		return
	_era = tudo
	Ui.limpar(_agora)
	_agora.add_child(Ui.rotulo("O que os agentes podem acessar na sala %s" % e.projeto.get("nome", ""), 16, 800))
	for t in resumo_do_acesso(e.projeto, e.ajustes.get("acesso_total", false)):
		_agora.add_child(Ui.paragrafo("• " + t, 14))
