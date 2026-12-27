extends "res://testes/reforcos.gd"
## Rodar o projeto, segurança, pesquisa com fontes e planilhas.


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4)
	await passar(400)
	await abrir("Rodar o projeto")
	await conferir("sem pasta, diz o que falta", achar("Esta sala ainda não tem uma pasta de trabalho.", "Label", true) != null)
	await clicar("O projeto continua ligado")
	DirAccess.make_dir_recursive_absolute(_pasta + "/projeto")
	gravar("projeto/app.py", "import http.server, sys\ns = http.server.HTTPServer(('127.0.0.1', 0), http.server.SimpleHTTPRequestHandler)\nprint('http://localhost:%d/' % s.server_port, flush=True)\ns.serve_forever()\n")
	await e.editar_sala({"pasta": _pasta + "/projeto", "revisao": false})
	await rodar()
	await seguranca()
	await pesquisa()
	await planilha()


func abrir(nome: String) -> void:
	await clicar("Duas soluções, versões", "Button", true)
	await clicar("Abrir: " + nome)
	await passar(150)


func rodar() -> void:
	await abrir("Rodar o projeto")
	await esperar("sugere o comando", func() -> bool: return p.tela.find_children("*", "LineEdit", true, false).any(func(c: LineEdit) -> bool: return c.is_visible_in_tree() and c.text == "python app.py"), 4)
	await clicar("Rodar")
	await esperar("ligou e mostra o endereço", func() -> bool: return achar("Ligado em http://localhost:", "Label", true) != null and achar("Abrir no navegador") != null, 8)
	await foto("p1-rodar")
	await clicar("Abrir no navegador")
	await esperar("abre no navegador", func() -> bool: return ler("abertos.log").contains("http://localhost:"), 3)
	await clicar("Parar")
	await esperar("desligou", func() -> bool: return achar("Desligado.", "Label") != null and achar("Rodar") != null, 6)
	await clicar("O projeto continua ligado")


func seguranca() -> void:
	gravar("projeto/app.py", "import hashlib\ndef entrar(db, nome, senha):\n    h = hashlib.md5(senha.encode()).hexdigest()\n    return db.execute(f\"SELECT * FROM usuarios WHERE nome = '{nome}' AND senha = '{h}'\")\n")
	await abrir("Segurança")
	await esperar("ainda não varrido", func() -> bool: return achar("Ainda não foi varrido.", "Label") != null, 3)
	await clicar("Varrer agora")
	await esperar("acha as falhas", func() -> bool: return achar("Marcar: ", "CheckBox", true) != null and achar("Varrer de novo") != null, 6)
	await foto("p2-seguranca")
	var n: int = p.tela.find_children("*", "CheckBox", true, false).size()
	await conferir("SQL e senha fraca", n >= 2)
	var b := achar("Ignorar: ", "Button", true)
	await clicar(b.tooltip_text)
	await esperar("ignorada sai da lista", func() -> bool: return achar("Ignorados: 1") != null, 4)
	await clicar("Pedir revisão")
	await esperar("o agente confere e dá o parecer", func() -> bool: return achar("Um agente conferiu e acha que é alarme falso", "RichTextLabel", true) != null and achar("Pedir revisão") != null, 10)
	await foto("p3-seguranca-revista")
	var m := achar("Marcar: ", "CheckBox", true)
	await clicar(m.tooltip_text, "CheckBox")
	await clicar("Consertar 1")
	await esperar("vira missão da equipe", func() -> bool: return dialogos() == 0 and str(e.missao.get("pedido", "")).contains("app.py"), 5)
	await esperar("e a missão termina", func() -> bool: return e.missao.get("estado") == "concluida", 15)


func pesquisa() -> void:
	await abrir("Pesquisa com fontes")
	await clicar("Pesquisar")
	await conferir("cobra a pergunta", achar("Escreva o que você quer saber.", "Label") != null)
	await escrever("Ex.: Quanto custa registrar uma marca no Brasil em 2026?", "Quanto custa?")
	await foto("p4-pesquisa")
	await clicar("Pesquisar")
	await esperar("resposta com fontes", func() -> bool: return achar("Fontes", "Label") != null and achar("Pesquisar outra coisa") != null, 12)
	await foto("p5-fontes")
	await conferir("avisa da fonte que não confere", achar("Atenção:", "RichTextLabel", true) != null)
	await conferir("não mostra o código da marcação", achar("## Fontes", "RichTextLabel", true) == null)
	await clicar("Abrir no navegador: https://a.com/p")
	await esperar("abre a fonte", func() -> bool: return ler("abertos.log").contains("https://a.com/p"), 3)
	await clicar("A pesquisa continua")
	await clicar("Quadro", "Button", true)
	await esperar("o quadro também lista as fontes", func() -> bool: return achar("Abrir no navegador: https://a.com/p") != null, 4)
	await foto("p6-quadro-fontes")
	tecla(KEY_ESCAPE)
	await passar(200)


func planilha() -> void:
	# Sem R$, os centavos também aparecem.
	await conferir("não esconde centavos", TelaPlanilha.numero(100000.5) == "100.000,50" and TelaPlanilha.numero(1234.01) == "1.234,01" and TelaPlanilha.numero(-1500.0) == "-1.500" and TelaPlanilha.numero(12.5, "%") == "12,50%")
	var linhas := "Data;Loja;Valor\n"
	for i in 60:
		linhas += "%02d/%02d/2026;%s;R$ %d,50\n" % [i % 28 + 1, i % 3 + 1, ["Centro", "Norte", "Sul"][i % 3], 1000 + i]
	gravar("vendas.csv", linhas + "10/03/2026;Sul;a combinar\n")
	await abrir("Planilhas")
	p.tela.find_children("*", "Dialogo", true, false).back().guardar(_pasta + "/vendas.csv")
	await esperar("a planilha entra na lista", func() -> bool: return achar("Abrir planilha: ", "Button", true) != null and not achar("Abrir planilha: ", "Button", true).disabled, 6)
	await clicar(achar("Abrir planilha: ", "Button", true).tooltip_text)
	await esperar("soma na hora", func() -> bool: return achar("R$ 61.800,00", "Label") != null, 5)
	await conferir("avisa do que ficou fora", achar("1 fora das contas, por não serem número", "Label", true) != null)
	await foto("p7-planilha")
	await opcao("Separar por", "Loja")
	await esperar("separa por loja", func() -> bool: return achar("Norte", "Label") != null and achar("R$ 20.600,00", "Label") != null, 4)
	await foto("p8-grupos")
	await opcao("Separar por", "Data")
	await esperar("separa por mês", func() -> bool: return achar("Período", "OptionButton") != null and achar("03/2026", "Label", true) != null, 4)
	await clicar("Contar só algumas linhas")
	await opcao("Coluna do filtro", "Loja")
	await escrever("Valor do filtro", "Sul")
	await opcao("Separar por", "Sem separar")
	await esperar("filtra", func() -> bool: return achar("de 21 linhas", "Label", true) != null, 4)
	await foto("p9-filtro")
	await clicar("Fechar")


func opcao(dica: String, texto: String) -> void:
	var o := achar(dica, "OptionButton") as OptionButton
	for i in o.item_count if o else 0:
		if o.get_item_text(i) == texto:
			o.select(i)
			o.item_selected.emit(i)
			await passar(100)
			return
	await conferir("opção %s em %s" % [texto, dica], false)
