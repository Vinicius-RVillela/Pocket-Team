class_name Atalhos
## Os atalhos do teclado que a pessoa pode trocar. Guardados na preferência "atalhos".

const ACOES := [
	["parar", "Parar tudo", "Ctrl+Period"],
	["buscar", "Busca geral", "Ctrl+F"],
	["copiado", "Usar o que foi copiado", "Ctrl+V"],
	["falar", "Escrever para a equipe", "Ctrl+L"],
	["salas", "Ver as salas", "Ctrl+R"],
	["musica", "Mostrar o toca-fitas", "Ctrl+M"],
	["camera", "Câmera de frente", "Ctrl+0"],
]
## Estes são de editar texto e ficam como estão.
const PRESOS := ["Ctrl+C", "Ctrl+X", "Ctrl+A", "Ctrl+Z"]


static func tecla(e: Estado, acao: String) -> String:
	var meus := Estado._dic(e.pref("atalhos", {}))
	for a: Array in ACOES:
		if a[0] == acao:
			return str(meus.get(acao, a[2]))
	return ""


static func escrita(ev: InputEventKey) -> String:
	return OS.get_keycode_string(ev.get_keycode_with_modifiers())


## A ação pedida por esta tecla, ou vazio.
static func de(e: Estado, ev: InputEventKey) -> String:
	var t := escrita(ev)
	for a: Array in ACOES:
		if tecla(e, a[0]) == t:
			return a[0]
	return ""


## Por que esta tecla não serve para a ação, ou vazio se serve.
static func recusa(e: Estado, acao: String, ev: InputEventKey) -> String:
	var t := escrita(ev)
	if not (ev.ctrl_pressed or ev.alt_pressed or ev.meta_pressed) and not (ev.keycode >= KEY_F1 and ev.keycode <= KEY_F12):
		return "Use junto com Ctrl ou Alt, ou uma tecla de F1 a F12."
	if t in PRESOS:
		return "%s é de editar texto." % t
	for a: Array in ACOES:
		if a[0] != acao and tecla(e, a[0]) == t:
			return "%s já é de \"%s\"." % [t, a[1]]
	return ""


## Para mostrar na tela.
static func bonito(t: String) -> String:
	return t.replace("Period", ".").replace("Comma", ",")
