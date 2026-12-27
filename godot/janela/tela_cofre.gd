class_name TelaCofre
extends Dialogo
## Cofres do Obsidian: um por sala, com nome e senha que só a pessoa sabe.

const MINIMO := 8
const AVISO := "Guarde bem esta senha: sem ela, ninguém abre o cofre, nem o programa. Ela protege as notas do cofre. As conversas da sala ficam no programa, fora dele."
var e: Estado
var _lista := Ui.coluna([], 10)
var _antes := 0


func _init(estado: Estado) -> void:
	super("Cofres do Obsidian", 720)
	e = estado
	corpo.add_child(Ui.paragrafo("Cada sala pode ter um cofre com a memória, as entregas e as suas notas, em arquivos que o Obsidian abre. Trancado, tudo vira arquivo cifrado. Os cofres trancam quando o programa fecha.", 14, Ui.SUAVE))
	corpo.add_child(_lista)
	pe.add_child(Ui.botao("Fechar", fechar))
	e.mudou.connect(_atualizar)
	_atualizar()


func _certo(foi: bool) -> bool:
	if is_inside_tree():
		falhar("" if foi else e.aviso)
	if not foi:
		e.aviso = ""
	return foi


func _atualizar() -> void:
	var agora := hash([e.cofres, e.projetos.map(func(p: Dictionary) -> Array: return [p.id, p.nome])])
	if agora == _antes:
		return
	_antes = agora
	Ui.limpar(_lista)
	if e.cofre_geral().is_empty():
		_lista.add_child(TelaDaSala.quadradinho(Ui.linha([Ui.esticar(Ui.coluna([Ui.paragrafo("Cofre geral", 15, Ui.TINTA, 700), Ui.paragrafo("Notas que todas as salas leem: a sua marca, seus preços, seu jeito de trabalhar.", 13, Ui.SUAVE)], 0)),
			Ui.botao("Criar cofre", func() -> void: get_parent().add_child(novo(e, {})), "Verde", "Criar o cofre geral")])))
	for c: Dictionary in e.cofres:
		_lista.add_child(_cartao(c))
	for p: Dictionary in e.projetos:
		if e.cofre_da_sala(p.id).is_empty():
			_lista.add_child(TelaDaSala.quadradinho(Ui.linha([Ui.esticar(Ui.coluna([Ui.paragrafo(p.nome, 15, Ui.TINTA, 700), Ui.paragrafo("Sem cofre", 13, Ui.SUAVE)], 0)),
				Ui.botao("Criar cofre", func() -> void: get_parent().add_child(novo(e, p)), "", "Criar o cofre da sala " + p.nome)])))


func _cartao(c: Dictionary) -> Control:
	var aberto: bool = c.aberto
	var de := "Todas as salas leem" if c.get("geral") else "Sala " + str(c.sala) if c.get("sala") else "A sala foi excluída"
	var l := Ui.fluxo([])
	if aberto:
		l.add_child(Ui.botao("Abrir no Obsidian", func() -> void: _certo(await e.mexer_no_cofre(c.id, "obsidian")), "", "Abrir o cofre %s no Obsidian" % c.nome))
		l.add_child(Ui.botao("Trancar", func() -> void: _certo(await e.mexer_no_cofre(c.id, "trancar")), "Leve", "Trancar o cofre " + c.nome))
	else:
		l.add_child(Ui.botao("Destrancar", _destrancar.bind(c), "Verde", "Destrancar o cofre " + c.nome))
	l.add_child(Ui.botao("Trocar senha", _senha.bind(c), "Leve", "Trocar a senha do cofre " + c.nome))
	l.add_child(Ui.botao("Apagar", _apagar.bind(c), "Perigo", "Apagar o cofre " + c.nome))
	var sozinho := Control.new()
	sozinho.visible = false
	if c.get("lembrada"):
		sozinho = Ui.chave("Abrir junto com o programa", "Usa a senha guardada neste computador. Enquanto o programa está aberto, as notas ficam legíveis aqui.",
			c.abre_sozinho, func(v: bool) -> bool: return _certo(await e.mexer_no_cofre(c.id, "sozinho", {"ligado": v})))
	return TelaDaSala.quadradinho(Ui.coluna([Ui.linha([Ui.bolinha(Ui.VERDE if aberto else Ui.SUAVE, 7), Ui.esticar(Ui.coluna([Ui.paragrafo(c.nome, 16, Ui.TINTA, 800),
		Ui.paragrafo("%s. %s" % [de, "Aberto em " + str(c.pasta) if aberto else "Trancado"], 13, Ui.SUAVE)], 0))], 10), sozinho, l], 8), Color("dff5e7") if aberto else Ui.LILAS)


static func segredo(dica: String) -> LineEdit:
	var s: LineEdit = Ui.campo("", dica)
	s.secret = true
	return s


## Vazio se as duas servem; senão, o que está errado.
static func conferir(uma: String, outra: String) -> String:
	if uma.length() < MINIMO:
		return "A senha do cofre precisa de pelo menos %d letras ou números." % MINIMO
	return "" if uma == outra else "As duas senhas não são iguais."


## Sem sala, é o cofre geral.
static func novo(e: Estado, sala: Dictionary) -> Dialogo:
	var d := Dialogo.new("Cofre da sala " + str(sala.nome) if sala else "Cofre geral", 560)
	var nome: LineEdit = Ui.campo(str(sala.nome) if sala else "Geral", "Nome do cofre")
	var uma := segredo("Senha")
	var outra := segredo("A mesma senha de novo")
	var lembrar := CheckButton.new()
	lembrar.text = "Lembrar a senha neste computador"
	var sozinho := CheckButton.new()
	sozinho.text = "Abrir junto com o programa"
	sozinho.visible = false
	lembrar.toggled.connect(func(v: bool) -> void:
		sozinho.visible = v
		sozinho.button_pressed = sozinho.button_pressed and v)
	if sala.is_empty():
		d.corpo.add_child(Ui.paragrafo("As notas daqui valem para todas as salas. As equipes leem, e só você escreve.", 14, Ui.SUAVE))
	d.corpo.add_child(Ui.com_nome("Nome do cofre", nome))
	d.corpo.add_child(Ui.com_nome("Senha", uma))
	d.corpo.add_child(Ui.com_nome("Repita a senha", outra))
	d.corpo.add_child(lembrar)
	d.corpo.add_child(sozinho)
	d.corpo.add_child(Ui.paragrafo(AVISO, 13, Ui.SUAVE))
	var criar := Ui.botao("Criar cofre", func() -> void: pass)
	criar.pressed.connect(func() -> void:
		var ruim := conferir(uma.text, outra.text)
		d.falhar(ruim)
		if ruim:
			return
		criar.disabled = true
		var foi := await e.criar_cofre(sala.id if sala else 0, nome.text.strip_edges(), uma.text, lembrar.button_pressed, sozinho.button_pressed)
		if not is_instance_valid(d):
			return
		criar.disabled = false
		if foi:
			d.fechar()
		else:
			d.falhar(e.aviso)
			e.aviso = "")
	d.pe.add_child(Ui.botao("Cancelar", d.fechar, "Leve"))
	d.pe.add_child(criar)
	return d


func _destrancar(c: Dictionary) -> void:
	if c.lembrada and _certo(await e.mexer_no_cofre(c.id, "abrir", {"lembrar": true})):
		return
	falhar("")
	get_parent().add_child(pedir_senha(e, c))


static func pedir_senha(e: Estado, c: Dictionary) -> Dialogo:
	var d := Dialogo.new("Destrancar o cofre " + str(c.nome), 480)
	var senha := segredo("Senha do cofre")
	var lembrar := CheckButton.new()
	lembrar.text = "Lembrar a senha neste computador"
	lembrar.set_pressed_no_signal(c.lembrada)
	var abrir := Ui.botao("Destrancar", func() -> void: pass, "Verde", "Destrancar agora")
	var tentar := func() -> void:
		abrir.disabled = true
		var foi := await e.mexer_no_cofre(c.id, "abrir", {"senha": senha.text, "lembrar": lembrar.button_pressed, "sozinho": lembrar.button_pressed and c.get("abre_sozinho", false)})
		if not is_instance_valid(d):
			return
		abrir.disabled = false
		if foi:
			d.fechar()
		else:
			d.falhar(e.aviso)
			e.aviso = ""
			senha.text = ""
			senha.grab_focus()
	abrir.pressed.connect(tentar)
	senha.text_submitted.connect(func(_t: String) -> void: tentar.call())
	d.corpo.add_child(senha)
	d.corpo.add_child(lembrar)
	d.pe.add_child(Ui.botao("Cancelar", d.fechar, "Leve"))
	d.pe.add_child(abrir)
	d.ready.connect(senha.grab_focus)
	return d


func _senha(c: Dictionary) -> void:
	var d := Dialogo.new("Trocar a senha de " + str(c.nome), 520)
	var antiga := segredo("Senha de agora")
	var uma := segredo("Senha nova")
	var outra := segredo("Senha nova de novo")
	for x in [antiga, uma, outra]:
		d.corpo.add_child(x)
	d.corpo.add_child(Ui.paragrafo(AVISO, 13, Ui.SUAVE))
	d.pe.add_child(Ui.botao("Cancelar", d.fechar, "Leve"))
	d.pe.add_child(Ui.botao("Trocar", func() -> void:
		var ruim := conferir(uma.text, outra.text)
		d.falhar(ruim)
		if ruim:
			return
		var foi := await e.mexer_no_cofre(c.id, "senha", {"antiga": antiga.text, "nova": uma.text})
		if not is_instance_valid(d):
			return
		if foi:
			d.fechar()
		else:
			d.falhar(e.aviso)
			e.aviso = ""))
	get_parent().add_child(d)


func _apagar(c: Dictionary) -> void:
	var nome := await Dialogo.perguntar(get_parent(), "Apagar o cofre \"%s\" de vez?" % c.nome, "Escreva o nome do cofre para confirmar", 1, "", "Apagar o cofre")
	if nome:
		_certo(await e.mexer_no_cofre(c.id, "apagar", {"nome": nome}))
