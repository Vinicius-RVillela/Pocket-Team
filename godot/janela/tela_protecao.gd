class_name TelaProtecao
extends Dialogo
## A segurança do próprio programa: o que está certo e o que falta.

var _comandos := {
	# No Debian e no Mint a atualização da lista de vírus já vem ligada.
	"antivirus": Programa.instalar("clamav && sudo freshclam && sudo systemctl enable --now clamav-freshclam", "clamav clamav-freshclam"),
	"isolamento": Programa.instalar("bubblewrap", "bubblewrap"),
}
var e: Estado
var _lista := Ui.coluna([], 10)
var _arrumar: Button


func _init(estado: Estado) -> void:
	super("Proteção do programa", 700)
	e = estado
	corpo.add_child(Ui.paragrafo("O que protege você dos arquivos, dos sites e dos próprios agentes. A conferência é feita neste computador e não gasta IA.", 14, Ui.SUAVE))
	corpo.add_child(_lista)
	_lista.add_child(Ui.paragrafo("Conferindo…"))
	_arrumar = Ui.botao("Arrumar o que dá", _ler.bind("POST"), "Verde", "O programa corrige sozinho os pontos marcados")
	_arrumar.visible = false
	pe.add_child(_arrumar)
	pe.add_child(Ui.botao("Conferir de novo", _ler.bind("GET"), "Leve"))
	pe.add_child(Ui.botao("Fechar", fechar))
	ready.connect(_ler.bind("GET"))


func _ler(metodo: String) -> void:
	var r := await e.programa.pedir(metodo, "/v1/protecao")
	if not is_inside_tree():
		return
	falhar(r.erro)
	if not r.certo():
		return
	Ui.limpar(_lista)
	_arrumar.visible = r.dados.any(func(p: Dictionary) -> bool: return p.arruma)
	for p: Dictionary in r.dados:
		var cor: Color = {"certo": Ui.VERDE, "atencao": Color("8a5a00")}.get(p.estado, Ui.TOMATE)
		var c := Ui.coluna([Ui.linha([Ui.bolinha(cor, 6), Ui.paragrafo(p.titulo, 15, Ui.TINTA, 750), Ui.rotulo({"certo": "Certo", "atencao": "Pode melhorar"}.get(p.estado, "Precisa de você"), 14, 700, cor)], 9),
			Ui.paragrafo(p.detalhe, 14, Ui.SUAVE)], 3)
		if p.estado != "certo" and _comandos.has(p.chave):
			var comando: String = _comandos[p.chave]
			c.add_child(Ui.linha([Ui.texto_livre(comando, 13, Ui.TINTA, 0), Ui.botao("Copiar", func() -> void: DisplayServer.clipboard_set(comando), "Leve", "Copiar o comando, para você rodar no terminal")]))
		_lista.add_child(TelaDaSala.quadradinho(c, Ui.LILAS if p.estado == "certo" else Color("fdeeb8")))
