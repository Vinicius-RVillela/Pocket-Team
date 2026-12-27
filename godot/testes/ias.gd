extends "res://testes/novas.gd"
## ChatGPT, Gemini, Grok e Muse como agentes, e os dois bonecos do Muse. Tudo com programas de mentira.


func instalar(programa: String) -> void:
	OS.execute("cp", ["-p", _pasta + "/ia-falsa", _pasta + "/ias/" + programa])


func ia(id: String) -> Dictionary:
	for i: Dictionary in e.ias:
		if i.id == id:
			return i
	return {}


func escolher(o: OptionButton, texto: String) -> bool:
	for i in o.item_count:
		if o.get_item_text(i) == texto and not o.is_item_disabled(i):
			o.select(i)
			o.item_selected.emit(i)
			return true
	return false


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4 and p.sala.pessoas.size() == 4)
	await conferir("o Claude é o único do lado livre", Estado.do_claude("auto") and Estado.do_claude("us.anthropic.claude-x:0") and not ["openrouter:a/claude:free", "codex:padrao", "muse:claude", "outra:x"].any(Estado.do_claude))
	await contas()
	await na_equipe()
	await fantasma()
	await menina()


func contas() -> void:
	p.abrir(TelaConfiguracoes.new(e, p.sons))
	await passar(200)
	await clicar("Contas de IA")
	await esperar("mostra as quatro", func() -> bool: return ["ChatGPT", "Gemini", "Grok", "Muse"].all(func(n: String) -> bool: return achar(n, "Label") != null), 5)
	await conferir("diz que falta instalar", achar("Falta instalar", "Label") != null)
	await conferir("fala da Conta Meta e do Instagram", achar("A sua Conta Meta, a mesma que reúne Instagram", "Label", true) != null)
	await foto("ia1-contas")
	await clicar("Copiar o comando do Muse")
	await conferir("o comando é o oficial", DisplayServer.clipboard_get() == "curl -fsSL https://dev.meta.ai/install.sh | bash")
	await clicar("Abrir a página do Muse")
	await esperar("abre a página oficial", func() -> bool: return FileAccess.get_file_as_string(_pasta + "/abertos.log").contains("https://dev.meta.ai/"), 5)
	for x in ["codex", "muse"]:
		instalar(x)
	await clicar("Conferir de novo")
	await esperar("vê o que foi instalado", func() -> bool: return achar("Entrar no Muse pela página oficial") != null and achar("Entrar no Grok pela página oficial") == null, 5)
	gravar("ias/recusa", "")
	await clicar("Entrar no Muse pela página oficial")
	await esperar("se a pessoa desiste, explica", func() -> bool: return e.erro_da_ia.has("muse") and e.entrando_na_ia.is_empty(), 10)
	await conferir("e não liga", not ia("muse").ligada)
	await foto("ia2-desistiu")
	DirAccess.remove_absolute(_pasta + "/ias/recusa")
	for x in ["Muse", "ChatGPT"]:
		await clicar("Entrar no %s pela página oficial" % x)
		await esperar(x + " conectado", func() -> bool: return achar("Já dá para escolher %s ao criar ou editar um agente." % x, "Label") != null, 10)
	await foto("ia3-ligadas")
	await clicar("Fechar")


func na_equipe() -> void:
	var a := agente("Programador")
	p.abrir(EditarAgente.new(e, a))
	var d: EditarAgente = p.tela.get_child(-1)
	await esperar("lista as outras contas", func() -> bool: return d._modelos.item_count > 6, 6)
	await conferir("sala privada não deixa escolher", not escolher(d._modelos, "ChatGPT"))
	d.fechar()
	await e.editar_sala({"privado": false})
	p.abrir(EditarAgente.new(e, a))
	d = p.tela.get_child(-1)
	await esperar("a lista de novo", func() -> bool: return d._modelos.item_count > 6, 6)
	await conferir("a que não foi ligada fica de fora", not escolher(d._modelos, "Gemini (falta conectar)"))
	await conferir("escolhe o ChatGPT", escolher(d._modelos, "ChatGPT"))
	await conferir("explica o que ele pode", d._fora.is_visible_in_tree() and not d._nivel.visible and not d._skills.visible)
	await conferir("o boneco do Muse não aparece", not d._boneco_do_muse.visible)
	await clicar("Salvar")
	await esperar("o Programador é o ChatGPT", func() -> bool: return agente("Programador").modelo == "codex:padrao" and dialogos() == 0, 6)
	p.abrir(EditarAgente.new(e, agente("Revisor")))
	d = p.tela.get_child(-1)
	await esperar("a lista do Revisor", func() -> bool: return d._modelos.item_count > 6, 6)
	await conferir("escolhe o Muse", escolher(d._modelos, "Muse"))
	await conferir("começa como fantasma, sem pele nem cabelo", d.visual.fantasma() and not d._so_de_gente.visible and d._boneco_do_muse.is_visible_in_tree())
	await passar(500)
	await foto("ia4-editar-fantasma")
	await clicar("Salvar")
	await esperar("o Revisor vira o fantasma", func() -> bool: return agente("Revisor").modelo == "muse:padrao" and dialogos() == 0 and boneco(agente("Revisor")).visual.fantasma(), 6)


func fantasma() -> void:
	var b := boneco(agente("Revisor"))
	await passar(600)
	await conferir("flutua acima do chão", b.position.y > 0.15)
	await foto("ia5-fantasma")
	await e.abrir(agente("Revisor"))
	await passar(300)
	await escrever("Fale com Revisor", "Oi, tudo bem?")
	tecla(KEY_ENTER)
	await esperar("o Muse responde", func() -> bool: return achar("Aqui é muse", "Control", true) != null or agente("Revisor").fala.contains("Aqui é muse"), 25)
	await foto("ia6-respondeu")
	p.provar(agente("Revisor"))
	await passar(300)
	await conferir("o fantasma não entra no provador", p.provador == null and achar("O fantasma não veste roupas", "Label") != null)
	await foto("ia7-nao-veste")
	await clicar("Cancelar")
	await conferir("e continua fantasma", boneco(agente("Revisor")).visual.fantasma())


func menina() -> void:
	var antes: Dictionary = boneco(agente("Revisor")).visual.v
	p.provar(agente("Revisor"))
	await passar(300)
	await clicar("Trocar para a menina")
	await esperar("a menina entra no provador", func() -> bool: return p.provador != null, 6)
	var v: Provador = p.provador
	await conferir("de cabelo com mechas e olhos verdes", v.visual.tintas().iris == Visual.OLHOS_VERDES and v.visual.tintas().has("luzes") and v.visual.v.estilo == 4)
	await conferir("com a roupa que já tinha", v.visual.v.peca == antes.peca and v.visual.v.roupa == antes.roupa)
	await passar(400)
	v.usar(v.peca("chapeu", 6))
	v._comentar.button_pressed = false
	await passar(900)
	await foto("ia8-menina-no-provador")
	await clicar("Confirmar")
	await esperar("ela veste normalmente", func() -> bool: return p.provador == null and boneco(agente("Revisor")).visual.v.chapeu == 6 and not boneco(agente("Revisor")).visual.fantasma(), 6)
	await e.salvar_agente(agente("Revisor"), {"modelo": "sonnet"})
	await esperar("fora do Muse, volta a ser gente comum", func() -> bool: return boneco(agente("Revisor")) != null and not boneco(agente("Revisor")).visual.muse and not boneco(agente("Revisor")).visual.tintas().has("iris"), 6)
	await e.desligar_ia("codex")
	await esperar("dá para desligar uma conta", func() -> bool: return not ia("codex").ligada, 5)
	await conferir("sem sair da conta no programa oficial", not FileAccess.file_exists(_pasta + "/ias/logout.log"))
