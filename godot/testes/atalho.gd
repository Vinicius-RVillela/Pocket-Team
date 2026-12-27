extends "res://testes/novas.gd"
## O atalho de qualquer tela (abrir.sh --falar) e o gato da sala.


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4 and p.sala.pessoas.size() == 4)
	await passar(500)
	await atalho()
	await gato()
	await recado()
	await previsao()
	await anexo()
	await foco()
	await whatsapp()
	await acesso()
	await salvar()
	await quadro_negro()


## O que o atalho do KDE roda, de verdade.
func chamar() -> int:
	return OS.execute(ProjectSettings.globalize_path("res://abrir.sh"), ["--falar"])


func campo() -> Control:
	return p.falar.escrita.campo


func atalho() -> void:
	var numero := Programa._pasta() + "/janela.pid"
	var bilhete := Programa._pasta() + "/falar"
	await esperar("a janela anota o próprio número", func() -> bool: return FileAccess.get_file_as_string(numero) == str(OS.get_process_id()), 3)
	campo().release_focus()
	await conferir("com a janela aberta, o comando só avisa e sai", chamar() == 0)
	await esperar("o cursor vai para a caixa de falar", func() -> bool: return campo().has_focus(), 3)
	await conferir("e o bilhete é jogado fora", not FileAccess.file_exists(bilhete))
	campo().release_focus()
	gravar("falar", "")
	OS.execute("touch", ["-d", "-5 minutes", bilhete])
	await passar(800)
	await conferir("bilhete velho não vale", not campo().has_focus() and not FileAccess.file_exists(bilhete))
	p.abrir_menu()
	await passar(300)
	chamar()
	await esperar("fecha o menu e foca", func() -> bool: return p.menu == null and campo().has_focus(), 3)
	await clicar("Duas soluções, versões", "Button", true)
	await passar(200)
	campo().release_focus()
	chamar()
	await passar(800)
	await conferir("com um cartão aberto, não descarta nada", p._com_dialogo() and not campo().has_focus())
	tecla(KEY_ESCAPE)
	await passar(300)


func gato() -> void:
	var b: Bicho = p.sala.bicho
	var antes := b.onde
	b._pausa = 0.0
	await esperar("o gato passeia", func() -> bool: return b.onde.distance_to(antes) > 0.5, 30)
	await conferir("sem atravessar móveis", p.sala.mapa.livre(b.onde))
	await foto("g1-gato")
	var lugar := b.onde
	var velho := b.get_instance_id()
	p._jeito = 0
	e.avisar()
	await esperar("a sala é remontada", func() -> bool: return is_instance_valid(p.sala) and p.sala.bicho.get_instance_id() != velho, 3)
	b = p.sala.bicho
	await conferir("e ele continua onde estava", b.onde.distance_to(lugar) < 0.3)
	await e.morar_em({"cidade": "Vila Teste", "lat": -10.1, "lon": -20.9})
	await esperar("com chuva ele dorme", func() -> bool: return b.dormindo, 4)
	lugar = b.onde
	await passar(1500)
	await conferir("dormindo, não sai do lugar", b.onde == lugar)
	await foto("g2-dormindo")
	await escrever("O que a equipe deve fazer?", "Um texto")
	tecla(KEY_ENTER)
	gravar("libera", "")
	await esperar("a entrega o faz pular", func() -> bool: return b.position.y > 0.1, 30)
	await foto("g3-pulo")
	await esperar("e depois volta a dormir", func() -> bool: return b.dormindo and b.position.y == 0, 6)


## O agente gratuito para na cota do dia e o quadro negro avisa.
func quadro_negro() -> void:
	await conferir("sem aviso, o quadro mostra o recado", p.sala.quadro_negro.escrito() == "Ligar para o fornecedor")
	await e.morar_em({"cidade": ""})
	gravar("cota", "")
	await e.editar_sala({"privado": false})
	var a: Agente = agente("Revisor")
	await e.programa.pedir("PATCH", "/v1/agentes/%d" % a.id, {"modelo": "openrouter:a:free"})
	var s := await e.programa.pedir("POST", "/v1/projetos/%d/sessoes" % e.projeto.id, {"titulo": "g", "agente_id": a.id})
	await e.programa.pedir("POST", "/v1/sessoes/%d/mensagens" % int(s.dados.id), {"texto": "Diga oi"})
	await esperar("o aviso vai para o quadro", func() -> bool: return "Volto sozinho" in p.sala.quadro_negro.escrito(), 30)
	await passar(400)
	await esperar("e mostra quantos pedidos restam", func() -> bool: return p.sala.quadro_negro.rodape() == "Grátis hoje: 37 de 50", 10)
	await foto("g4-quadro-negro")
	DirAccess.remove_absolute(_pasta + "/cota")


## Clicar no quadro abre o recado, que fica escrito e guardado.
func recado() -> void:
	var q := p.sala.quadro_negro
	await clicar_em(p.sala.camera.unproject_position(q.position + Vector3(0, 1.3, 0)))
	await passar(300)
	await conferir("clicar no quadro abre o recado", achar("Recado no quadro negro", "Label") != null)
	await escrever("Ex.: Entregar a loja até sexta", "Ligar para o fornecedor")
	await clicar("Escrever no quadro")
	await esperar("o recado vai para o quadro", func() -> bool: return p.sala.quadro_negro.escrito() == "Ligar para o fornecedor", 5)
	await conferir("e fica guardado", e.recado() == "Ligar para o fornecedor")
	await foto("g5-recado")


## Com histórico, a caixa de falar diz quanto a missão costuma gastar.
func previsao() -> void:
	e.previsao = {"por_cento": 8.2, "missoes": 3}
	p.falar.atualizar()
	await conferir("mostra a previsão", achar("Costuma gastar uns 8% do limite.", "Label", true) != null)
	await foto("g6-previsao")


## Arrastar um arquivo para a caixa de falar e mandar junto com o pedido.
func anexo() -> void:
	gravar("lista.txt", "pão, café")
	await e.editar_sala({"revisao": false})
	campo().grab_focus()
	p._largaram(PackedStringArray([_pasta + "/lista.txt"]))
	await passar(200)
	await conferir("o arquivo solto na caixa vira etiqueta", p.falar.anexos.size() == 1 and achar("lista.txt  ×") != null)
	await foto("g7-anexo")
	gravar("libera", "")
	await escrever("O que a equipe deve fazer?", "Leia a lista")
	tecla(KEY_ENTER)
	await esperar("vai para os materiais da sala", func() -> bool: return e.materiais.any(func(m: Dictionary) -> bool: return str(m.get("titulo")).contains("lista")), 8)
	await esperar("e o pedido diz o nome", func() -> bool: return "Anexei aos materiais da sala: lista.txt" in str(e.missao.get("pedido")), 8)
	await conferir("a etiqueta some", p.falar.anexos.is_empty())
	# Planilha, PDF e imagem soltos na conversa de um agente.
	gravar("contas.csv", "item;valor\ncafé;12\n")
	OS.execute("ffmpeg", ["-loglevel", "error", "-y", "-f", "lavfi", "-i", "color=c=red:s=64x64", "-frames:v", "1", _pasta + "/capa.png"])
	var pagina := "BT /F1 18 Tf 20 100 Td (Boleto vence dia dez) Tj ET"
	gravar("a.pdf", "%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 200]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>>>endobj\n4 0 obj<</Length %d>>stream\n%s\nendstream endobj\n5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj\ntrailer<</Root 1 0 R>>\n%%%%EOF\n" % [pagina.length(), pagina])
	var vao := PackedStringArray([_pasta + "/contas.csv", _pasta + "/capa.png"])
	vao.append(_pasta + "/a.pdf")
	await e.abrir(e.agentes[0])
	await passar(300)
	p.painel._escrita.campo.grab_focus()
	p._largaram(vao)
	await passar(200)
	await conferir("na conversa, os arquivos viram etiquetas", p.painel.anexos.size() == vao.size())
	await conferir("e a mensagem segue depois da leitura", await p.painel._falar("O que tem aqui?"))
	await conferir("todos foram lidos", vao.size() == e.materiais.filter(func(m: Dictionary) -> bool: return str(m.get("origem")) in vao and str(m.get("estado")) == "pronto").size())
	await conferir("as etiquetas somem", p.painel.anexos.is_empty())
	e.abrir(null)


## Só a conversa: sem desenhar a sala.
func foco() -> void:
	await clicar("Modo foco", "Button", true)
	await esperar("o modo foco desliga o desenho 3D", func() -> bool: return get_viewport().disable_3d and not p.sala.visible, 4)
	await passar(400)
	await conferir("e abre a conversa do coordenador", e.aberto != null and e.aberto.coordena)
	print("desenhos no foco: ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	await foto("g8-foco")
	await clicar("Modo foco", "Button", true)
	await esperar("e a sala volta", func() -> bool: return not get_viewport().disable_3d and p.sala.visible, 4)


## A tela que liga o WhatsApp. A conversa em si é testada no motor.
func whatsapp() -> void:
	p.abrir(TelaWhatsapp.new(e))
	await passar(800)
	await conferir("a tela do WhatsApp avisa do risco e começa desligada", achar("Conectar no Firefox") != null and e.aviso.is_empty())
	await foto("g9-whatsapp")
	await clicar("Fechar", "Button")
	await passar(300)


## O botão laranja: só liga depois de ler o aviso, e desliga na hora.
func acesso() -> void:
	await conferir("o botão laranja começa desligado", achar("Acesso a tudo", "Button", true) != null and not e.ajustes.get("acesso_total", true))
	await clicar("Acesso a tudo", "Button", true)
	await passar(400)
	await foto("g10-aviso")
	await conferir("antes de ligar, mostra o que muda", achar("Entendi, liberar") != null and not e.ajustes.get("acesso_total"))
	await clicar("Entendi, liberar", "Button")
	await esperar("e liga", func() -> bool: return e.ajustes.get("acesso_total", false), 4)
	await passar(300)
	await foto("g11-ligado")
	await clicar("LIGADO", "Button", true)
	await esperar("um clique desliga", func() -> bool: return not e.ajustes.get("acesso_total", true), 4)


## Guardar o trabalho e voltar a ele escrevendo "voltei". O fechar não entra aqui: levaria o teste junto.
func salvar() -> void:
	p.abrir(TelaConfiguracoes.new(e, p.sons))
	await passar(600)
	await conferir("Configurações tem o Salvar e sair", achar("Salvar e sair", "Button") != null)
	await foto("g12-salvar")
	await clicar("Concluir", "Button")
	await passar(300)
	await conferir("guardar funciona", await e.salvar_trabalho())
	await escrever("O que a equipe deve fazer?", "Voltei!")
	tecla(KEY_ENTER)
	await esperar("voltei responde", func() -> bool: return "voltou" in e.aviso or "Não havia trabalho" in e.aviso, 6)
	await conferir("e não vira uma missão nova", str(e.missao.get("pedido")) != "Voltei!")
