class_name TelaWhatsapp
extends Dialogo
## Mandar pedidos pelo WhatsApp Web, numa janela só dele do Firefox ou do Chrome.

const ESTADOS := {
	"desligado": "Desligado.",
	"abrindo": "Abrindo o navegador…",
	"qr": "Leia o código QR da janela que abriu, com o celular.",
	"abra": "Na janela que abriu, entre na conversa com você mesmo.",
	"outra": "Essa não é a conversa com você mesmo. Nada dela é obedecido.",
	"ligado": "Ligado. Escreva no WhatsApp: equipe: e o seu pedido.",
}

var e: Estado
var _situacao := Ui.paragrafo("Vendo…", 15, Ui.TINTA, 700)
var _botoes: Array[Button] = []
var _desligar: Button
var _relogio := Timer.new()


func _init(estado: Estado) -> void:
	super("Pedidos pelo WhatsApp", 580)
	e = estado
	corpo.add_child(Ui.paragrafo("O programa abre uma janela própria do navegador, separada da que os agentes usam. Você lê o QR uma vez e deixa aberta a conversa com você mesmo (\"Mensagem para você\"). Só essa conversa é lida, e só o que começa com equipe: vira missão. O computador precisa ficar ligado, com o programa aberto.", 14))
	corpo.add_child(Ui.paragrafo("Atenção: o WhatsApp não aprova programas mexendo no WhatsApp Web, e o número pode ser bloqueado. O resultado das missões passa pelo WhatsApp. Sala privada não participa.", 13, Ui.SUAVE))
	corpo.add_child(_situacao)
	var linha := Ui.linha([], 10)
	for q: Array in [["firefox", "Conectar no Firefox"], ["chrome", "Conectar no Chrome"]]:
		var b := Ui.botao(q[1], _ligar.bind(q[0]))
		_botoes.append(b)
		linha.add_child(b)
	_desligar = Ui.botao("Desligar", _parar, "Leve")
	linha.add_child(_desligar)
	corpo.add_child(linha)
	pe.add_child(Ui.esticar(Control.new()))
	pe.add_child(Ui.botao("Fechar", fechar, "Leve"))
	_relogio.wait_time = 2.0
	_relogio.autostart = true
	_relogio.timeout.connect(_ler)
	add_child(_relogio)


func _ready() -> void:
	super()
	_ler()


func _ler() -> void:
	var r := await e.programa.pedir("GET", "/v1/whatsapp")
	if not r.certo() or not is_inside_tree():
		return
	var s: Dictionary = r.dados
	var texto: String = ESTADOS.get(s.estado, s.estado)
	if s.get("aviso"):
		texto += " " + str(s.aviso)
	_situacao.text = texto
	_desligar.disabled = s.estado == "desligado"
	for b in _botoes:
		b.disabled = s.estado != "desligado" or e.projeto.is_empty()


## A sala aberta agora é a que recebe os pedidos.
func _ligar(navegador: String) -> void:
	falhar("")
	var r := await e.programa.pedir("POST", "/v1/whatsapp", {"navegador": navegador, "projeto_id": e.projeto.id})
	if not r.certo():
		falhar(r.erro)
	_ler()


func _parar() -> void:
	await e.programa.pedir("DELETE", "/v1/whatsapp")
	_ler()
