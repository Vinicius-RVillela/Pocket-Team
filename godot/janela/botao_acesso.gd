class_name BotaoAcesso
extends Button
## O botão laranja: os agentes do Claude criam e mudam qualquer coisa sem perguntar.

const TEXTO := "Acesso a tudo da máquina e permitido criar e modificar tudo"
const LARANJA := Color("f77f00")
const AVISO := "Os agentes do Claude vão criar, mudar e rodar comandos em qualquer pasta deste computador, sem perguntar. Um engano, ou um texto malicioso de um site, pode estragar arquivos.

Vale para todas as salas, inclusive rotinas, missões da noite e pedidos pelo WhatsApp.

Senhas e logins é você que digita. O bloqueio das pastas de senhas ajuda, mas sem a sua conferência não é garantido. Os comandos de apagar sem volta que o programa reconhece ainda perguntam."

var e: Estado


func _init(estado: Estado) -> void:
	e = estado
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "Os agentes criam, mudam e rodam comandos sem perguntar. Senhas e logins é você que digita."
	for n in ["normal", "hover", "pressed", "focus"]:
		add_theme_stylebox_override(n, Ui.caixa(LARANJA.lightened(0.12) if n == "hover" else LARANJA, 12, Vector2(16, 8), 2))
	for n in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		add_theme_color_override(n, Ui.TINTA)
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	custom_minimum_size.x = 420
	pressed.connect(_alternar)
	e.mudou.connect(_mostrar)
	_mostrar()


func ligado() -> bool:
	return e.ajustes.get("acesso_total", false)


func _mostrar() -> void:
	text = "LIGADO: " + TEXTO + " (clique para desligar)" if ligado() else TEXTO + " (desligado)"


func _alternar() -> void:
	# Desligar vale na hora; ligar pede que a pessoa leia o que muda.
	if not ligado() and not await Dialogo.confirmar(get_tree().get_first_node_in_group("principal").tela, "Liberar o acesso a tudo?", AVISO, "Entendi, liberar"):
		return
	await e.mudar_ajustes({"acesso_total": not ligado()})
