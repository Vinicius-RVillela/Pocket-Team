class_name TelaNoite
extends Dialogo
## O que a equipe fez de noite, o que falta fazer e o horário.

const SEGURA := {
	"pausa": "A equipe está parada e precisa de você. Veja o aviso no alto da sala.",
	"tomada": "O notebook está na bateria. Ligue na tomada para a equipe trabalhar de noite.",
	"semana": "O limite da semana está quase no fim. As missões da noite esperam ele renovar%s.",
	"limite": "Mais da metade do limite de 5 horas já foi usada. As missões começam quando ele renovar%s.",
}
const ESTADOS := {"concluida": "Pronta", "ativa": "Fazendo", "erro": "Parou com um problema", "parada": "Você parou", "interrompida": "O programa fechou no meio"}

var e: Estado
var _tudo := Ui.coluna([], 12)
var _de: LineEdit
var _ate: LineEdit
var _antes := 0


func _init(estado: Estado) -> void:
	super("Modo noturno", 700)
	e = estado
	_de = Ui.campo(str(e.ajustes.get("noite_de", "23:00")), "Começo da noite")
	_ate = Ui.campo(str(e.ajustes.get("noite_ate", "07:00")), "Fim da noite")
	for c in [_de, _ate]:
		c.custom_minimum_size.x = 84
		c.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		c.text_submitted.connect(func(_t: String) -> void: _horario())
	corpo.add_child(_tudo)
	corpo.add_child(Ui.linha([Ui.rotulo("Trabalhar das", 15, 650), _de, Ui.rotulo("às", 15, 650), _ate, Ui.botao("Salvar horário", _horario, "Leve")], 8))
	corpo.add_child(Ui.paragrafo("Deixe o programa aberto, o notebook na tomada e a tampa aberta. Enquanto houver missão marcada, ele não suspende sozinho. Se alguém pedir permissão de noite, o pedido espera 25 minutos e a equipe segue sem ela: nada é aprovado por você.", 13, Ui.SUAVE))
	pe.add_child(Ui.botao("Fechar", fechar, "Leve"))
	pe.add_child(Ui.botao("Marcar missões", _fila, "", "Abrir a fila e escolher o que fica para a noite"))
	e.mudou.connect(_mostrar)
	_mostrar()


func _fila() -> void:
	var onde := get_parent()
	fechar()
	onde.add_child(TelaFila.new(e))


func fechar() -> void:
	if e.noite.get("novas", 0) > 0:
		e.vi_a_noite()
	super()


func _horario() -> void:
	var certo := await e.mudar_ajustes({"noite_de": _de.text.strip_edges(), "noite_ate": _ate.text.strip_edges()})
	falhar("" if certo else e.aviso)
	if certo:
		await e.ler_noite()
	else:
		e.aviso = ""


func _mostrar() -> void:
	var n := e.noite
	if n.is_empty() or hash(n) == _antes:
		return
	_antes = hash(n)
	Ui.limpar(_tudo)
	_tudo.add_child(Ui.paragrafo(e.frase_da_noite(), 16, Ui.TINTA, 700))
	if n.esperando > 0 and SEGURA.has(n.motivo) and (n.agora or n.motivo in ["tomada", "pausa"]):
		var t: String = SEGURA[n.motivo]
		if t.contains("%s"):
			t = t % (" " + Ui.hora(n.volta_em) if n.get("volta_em") else "")
		_tudo.add_child(TelaDaSala.quadradinho(Ui.paragrafo(t, 14, Ui.TINTA, 600), Color("fdeeb8")))
	for x: Dictionary in n.presas:
		var t := "Sala %s: %s não %s. %s " % [x.sala, "1 missão marcada" if x.missoes == 1 else "%d missões marcadas" % x.missoes, "vai começar" if x.missoes == 1 else "vão começar", x.motivo]
		if "teto" in str(x.motivo):
			t += "O teto do dia zera à meia-noite, e aí ela pode começar." if x.solta_sozinha else "Aumente o teto da sala para liberar."
		else:
			t += "Abra a fila dessa sala e toque em Continuar a fila."
		_tudo.add_child(TelaDaSala.quadradinho(Ui.paragrafo(t, 14, Ui.TINTA, 600), Color("fdeeb8")))
	if n.feitas.is_empty():
		_tudo.add_child(Ui.paragrafo("Nada feito na última noite.", 14, Ui.SUAVE))
	for f: Dictionary in n.feitas:
		var ruim: bool = f.estado not in ["concluida", "ativa"]
		var quando := " " + Ui.quando(f.terminada_em) if f.get("terminada_em") else ""
		var ver := Ui.botao("Ver", _ver.bind(f), "Leve", "Ver a missão: " + Estado.curto(f.pedido, 60))
		_tudo.add_child(TelaDaSala.quadradinho(Ui.linha([Ui.bolinha(Ui.TOMATE if ruim else Ui.VERDE if f.estado == "concluida" else Ui.AMARELO, 7),
			Ui.esticar(Ui.coluna([Ui.paragrafo(Estado.curto(f.pedido, 140), 15, Ui.TINTA, 650), Ui.paragrafo("%s%s, sala %s" % [ESTADOS.get(f.estado, f.estado), quando, f.sala], 13, Ui.SUAVE)], 1)), ver], 10)))


func _ver(f: Dictionary) -> void:
	if await e.ver_missao_antiga(f.missao_id):
		get_parent().add_child(Cartoes.quadro(e, true))
	else:
		falhar(e.aviso)
		e.aviso = ""
