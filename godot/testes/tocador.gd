extends "res://testes/novas.gd"
## O toca-fitas: arquivos do computador e o controle do que toca no Chrome (de mentira).


func roteiro() -> void:
	await esperar("conectar", func() -> bool: return e.pronto and p.sala != null)
	await e.montar_equipe("desenvolvimento")
	await esperar("equipe", func() -> bool: return e.agentes.size() == 4 and p.sala.pessoas.size() == 4)
	await passar(500)
	await arquivos()
	await lista_e_radio()
	await internet()


func arquivos() -> void:
	var t: Tocador = p.tocador
	var r: Radio = p.radio
	DirAccess.make_dir_recursive_absolute(_pasta + "/discos/mais")
	for par: Array in [["discos/a.mp3", 330], ["discos/b.flac", 440], ["discos/mais/c.wav", 550]]:
		OS.execute("ffmpeg", ["-loglevel", "error", "-y", "-f", "lavfi", "-i", "sine=frequency=%d:duration=20" % par[1], _pasta + "/" + par[0]])
	p.alternar_tocador()
	await passar(500)
	await conferir("o toca-fitas aparece", t.visible)
	t.usar_pasta(_pasta + "/discos")
	await conferir("acha as três músicas, com a subpasta", r.musicas.size() == 3 and r.nome() == "a")
	await clicar("▶")
	await esperar("o mp3 toca", func() -> bool: return r.tocando() and r.posicao() > 0.5, 8)
	await passar(300)
	await foto("t1-toca-fitas")
	var antes := r.posicao()
	tecla(KEY_RIGHT)
	await passar(400)
	await conferir("a seta para a direita avança", r.posicao() > antes + 4.0)
	await clicar("⏸")
	await passar(300)
	var parado := r.posicao()
	await passar(600)
	await conferir("pausa", not r.tocando() and absf(r.posicao() - parado) < 0.05)
	await clicar("⏭")
	await clicar("▶")
	await esperar("o flac é convertido e toca", func() -> bool: return r.nome() == "b" and r.tocando() and r.posicao() > 0.3, 15)
	p.get_tree().call_group("sons", "calar", true)
	var mudo := r.posicao()
	await passar(600)
	await conferir("gravando a voz, a música espera", absf(r.posicao() - mudo) < 0.2)
	p.get_tree().call_group("sons", "calar", false)
	await esperar("e depois continua", func() -> bool: return r.posicao() > mudo + 0.3, 5)
	await clicar("⏭")
	await esperar("o wav toca", func() -> bool: return r.nome() == "c" and r.posicao() > 0.2, 8)


## A lista, o sorteio, o repetir e uma rádio servida por este computador.
func lista_e_radio() -> void:
	var t: Tocador = p.tocador
	var r: Radio = p.radio
	await conferir("a lista mostra as três", t._lista.item_count == 3)
	r.tocar(0)
	await passar(200)
	await conferir("clicar numa faixa toca ela", r.nome() == "a" and r.tocando())
	t._repetir()
	await conferir("repetir esta", r.repetir == "uma")
	r.acabou()
	await conferir("no fim, repete a mesma", r.nome() == "a" and r.tocando())
	t._repetir()
	r.tocar(2)
	r.acabou()
	await conferir("sem repetir, para no fim", not r.tocando())
	t._repetir()
	t._sortear()
	var vistas := {}
	for i in 3:
		vistas[r.atual] = true
		r.pular(1)
	await conferir("no aleatório passa pelas três", vistas.size() == 3)
	t._sortear()
	OS.execute("ffmpeg", ["-loglevel", "error", "-y", "-f", "lavfi", "-i", "sine=frequency=500:duration=30", _pasta + "/radio.mp3"])
	var porta := str(randi_range(20000, 40000))
	var servidor := OS.create_process("python3", ["-m", "http.server", porta, "--bind", "127.0.0.1", "--directory", _pasta])
	await passar(1000)
	t._aba(1)
	await passar(500)
	await conferir("as rádios aparecem", t._estacoes.item_count == Radio.ESTACOES.size())
	await conferir("endereço sem http é recusado", not await t.guardar_radio("file:///etc/passwd"))
	await t.guardar_radio("http://127.0.0.1:%s/radio.mp3" % porta)
	await esperar("a rádio toca", func() -> bool: return r.no_ar != "" and r.aviso == "", 10)
	await conferir("e entra na lista", t._estacoes.item_count == Radio.ESTACOES.size() + 1)
	await passar(300)
	await foto("t3-radios")
	t._aba(0)
	r.tocar(0)
	await conferir("tocar um arquivo desliga a rádio", r.no_ar == "")
	r.pausar()
	OS.kill(servidor)


func internet() -> void:
	var t: Tocador = p.tocador
	var r: Radio = p.radio
	gravar("busctl", """#!/bin/sh
case "$*" in
*list*) echo "org.mpris.MediaPlayer2.chromium.instance7 123 chrome eu :1.9" ;;
*Metadata*) echo '{"type":"a{sv}","data":{"xesam:title":{"type":"s","data":"Canção de teste"},"xesam:artist":{"type":"as","data":["Banda"]}}}' ;;
*PlaybackStatus*) echo '{"type":"s","data":"Playing"}' ;;
*) echo "$*" >>"%s/comandos" ;;
esac
""" % _pasta)
	gravar("chrome", "#!/bin/sh\necho \"$1\" >>\"%s/sites\"\n" % _pasta)
	for f in ["busctl", "chrome"]:
		OS.execute("chmod", ["+x", _pasta + "/" + f])
	OS.set_environment("EQUIPE_CLAUDIO_BUSCTL", _pasta + "/busctl")
	OS.set_environment("EQUIPE_CLAUDIO_CHROME", _pasta + "/chrome")
	await clicar("Spotify e YouTube")
	await esperar("mostra o que toca no Chrome", func() -> bool: return r.fora.get("titulo") == "Canção de teste", 8)
	await conferir("e o arquivo para", not r.tocando())
	await passar(300)
	await foto("t2-internet")
	for b: String in ["⏸", "⏭", "⏮", "⏩"]:
		await clicar(b)
		await passar(200)
	var foi := FileAccess.get_file_as_string(_pasta + "/comandos")
	await conferir("os botões mandam os comandos de mídia", "PlayPause" in foi and "Next" in foi and "Previous" in foi and "Seek x 5000000" in foi)
	await clicar("Abrir Spotify")
	await passar(800)
	await conferir("abre o site no navegador", "open.spotify.com" in FileAccess.get_file_as_string(_pasta + "/sites"))
	await clicar("×")
	await conferir("esconde e lembra a aba e a pasta", not t.visible and bool(Estado._dic(e.pref("musica", {})).get("internet")) and str(Estado._dic(e.pref("musica", {})).get("pasta", "")).ends_with("/discos"))
