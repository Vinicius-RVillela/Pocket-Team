//! Pedidos pelo WhatsApp Web, numa janela só dele do Firefox ou do Chrome.
//!
//! A pessoa lê o código QR uma vez e deixa aberta a conversa com ela mesma. Só essa
//! conversa é lida, só o que começa com "equipe:" vira pedido, e sala privada nunca.

use std::{
    collections::VecDeque,
    sync::{Arc, Mutex, PoisonError},
    time::{Duration, SystemTime, UNIX_EPOCH},
};

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use tokio::{sync::watch, task::JoinHandle, time::sleep};

use crate::{banco, erro::Erro, erro::Resultado, motor::Motor, navegador::Navegador, quadro};

const SCRIPT: &str = include_str!("whatsapp.js");
const COMANDO: &str = "equipe:";
/// Marca o que o programa escreve. Nunca começa como um comando, então não há laço.
const ROBO: &str = "🤖 ";
/// Um cumprimento diferente a cada vez: o de uma conexão antiga não pode marcar
/// o ponto de partida, senão os pedidos já atendidos seriam feitos de novo.
fn cumprimento() -> String {
    let agora = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default();
    format!(
        "{ROBO}Conectado. Escreva equipe: e o seu pedido. (#{:x})",
        agora.as_millis()
    )
}

#[derive(Clone, Copy, Deserialize, Serialize, PartialEq)]
#[serde(rename_all = "lowercase")]
pub enum Qual {
    Firefox,
    Chrome,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Ligar {
    pub navegador: Qual,
    pub projeto_id: i64,
}

#[derive(Clone, Default, Serialize)]
pub struct Situacao {
    /// "desligado", "abrindo", "qr", "abra", "outra" ou "ligado".
    pub estado: &'static str,
    pub navegador: Option<Qual>,
    pub projeto_id: Option<i64>,
    /// Por que desligou sozinho.
    pub aviso: Option<String>,
}

struct Ligada {
    parar: watch::Sender<bool>,
    tarefa: JoinHandle<()>,
}

#[derive(Default)]
pub struct Ponte {
    situacao: Arc<Mutex<Situacao>>,
    ligada: tokio::sync::Mutex<Option<Ligada>>,
}

fn travar(s: &Mutex<Situacao>) -> std::sync::MutexGuard<'_, Situacao> {
    s.lock().unwrap_or_else(PoisonError::into_inner)
}

impl Ponte {
    pub fn situacao(&self) -> Situacao {
        let mut s = travar(&self.situacao).clone();
        if s.estado.is_empty() {
            s.estado = "desligado";
        }
        s
    }

    pub async fn desligar(&self) {
        if let Some(l) = self.ligada.lock().await.take() {
            l.parar.send_replace(true);
            let _ = l.tarefa.await;
        }
        *travar(&self.situacao) = Situacao::default();
    }
}

impl Motor {
    pub async fn ligar_whatsapp(self: &Arc<Self>, l: Ligar) -> Resultado<()> {
        self.sala_para_o_whatsapp(l.projeto_id).await?;
        let chrome = l.navegador == Qual::Chrome;
        if let Some(falta) = Navegador::falta(chrome) {
            return Err(Erro::invalido(falta));
        }
        self.whatsapp.desligar().await;
        let pasta = if chrome {
            "whatsapp-chrome"
        } else {
            "whatsapp-firefox"
        };
        let janela = Navegador::a_parte(self.dados().join(pasta), chrome);
        let (parar, ouvir) = watch::channel(false);
        let mut ligada = self.whatsapp.ligada.lock().await;
        *travar(&self.whatsapp.situacao) = Situacao {
            estado: "abrindo",
            navegador: Some(l.navegador),
            projeto_id: Some(l.projeto_id),
            aviso: None,
        };
        let motor = self.clone();
        let tarefa = tokio::spawn(async move {
            let mut ouvir = ouvir;
            let fim = tokio::select! {
                r = motor.conversar_no_whatsapp(&janela, l.projeto_id) => r.err(),
                _ = ouvir.changed() => None,
            };
            janela.fechar().await;
            if let Some(motivo) = fim {
                let mut s = travar(&motor.whatsapp.situacao);
                s.estado = "desligado";
                s.aviso = Some(motivo);
            }
        });
        *ligada = Some(Ligada { parar, tarefa });
        Ok(())
    }

    /// O que passa pelo WhatsApp sai do computador: sala privada fica de fora.
    async fn sala_para_o_whatsapp(&self, projeto: i64) -> Resultado<()> {
        if self.banco.usar(move |c| banco::privado(c, projeto)).await? {
            return Err(Erro::invalido(
                "Sala privada não conversa pelo WhatsApp. Escolha uma sala aberta.",
            ));
        }
        Ok(())
    }

    /// Só volta se algo der errado; o motivo é mostrado na tela.
    async fn conversar_no_whatsapp(&self, janela: &Navegador, projeto: i64) -> Result<(), String> {
        let url = std::env::var("EQUIPE_CLAUDIO_WHATSAPP_URL")
            .unwrap_or_else(|_| "https://web.whatsapp.com/".into());
        janela.fixar(&url).await?;
        // O id da última mensagem já vista. Sem ele, espera o nosso "Conectado" aparecer:
        // o que veio antes é histórico e não é obedecido.
        let mut visto: Option<String> = None;
        let mut cumprimentou = false;
        let mut ola = cumprimento();
        let mut missoes: Vec<i64> = Vec::new();
        let mut respostas: VecDeque<String> = VecDeque::new();
        let mut falhas = 0;
        loop {
            sleep(Duration::from_secs(2)).await;
            let pagina = match janela.avaliar(SCRIPT, json!(["ler"])).await {
                Ok(p) => p,
                Err(e) => {
                    falhas += 1;
                    if falhas < 3 {
                        continue;
                    }
                    return Err(format!("A janela do WhatsApp não responde: {e}"));
                }
            };
            falhas = 0;
            let estado = match pagina["estado"].as_str() {
                Some("ok") => "ligado",
                Some("qr") => "qr",
                Some("outra") => "outra",
                _ => "abra",
            };
            travar(&self.whatsapp.situacao).estado = estado;
            self.sala_para_o_whatsapp(projeto)
                .await
                .map_err(|e| e.mensagem)?;
            self.missoes_prontas(&mut missoes, &mut respostas).await;
            if estado != "ligado" {
                continue;
            }
            let lista = pagina["mensagens"].as_array().cloned().unwrap_or_default();
            let campo = |m: &Value, c: &str| m[c].as_str().unwrap_or_default().to_owned();
            let desde = match &visto {
                Some(v) => lista.iter().position(|m| campo(m, "id") == *v),
                None => lista.iter().rposition(|m| campo(m, "texto") == ola),
            };
            match desde {
                Some(i) => {
                    for m in &lista[i + 1..] {
                        let texto = campo(m, "texto");
                        if let Some(pedido) = pedido(&texto) {
                            respostas.push_back(self.atender(projeto, pedido, &mut missoes).await);
                        }
                    }
                    visto = lista.last().map(|m| campo(m, "id"));
                }
                // Perdeu o fio (conversa recarregada): cumprimenta de novo e recomeça dali.
                None if visto.is_some() => {
                    visto = None;
                    cumprimentou = false;
                    ola = cumprimento();
                }
                None => {}
            }
            if visto.is_none() && !cumprimentou {
                cumprimentou = escrever(janela, &ola).await;
            } else if let Some(r) = respostas.front()
                && escrever(janela, r).await
            {
                respostas.pop_front();
            }
        }
    }

    async fn atender(&self, projeto: i64, pedido: String, missoes: &mut Vec<i64>) -> String {
        let mut n = quadro::NovaMissao::de(&pedido);
        // Não há ninguém na frente para aprovar plano nem responder perguntas.
        n.plano = Some(false);
        match self.criar_missao(projeto, n).await {
            Ok(d) => {
                missoes.push(d.id());
                format!("{ROBO}Recebi. A equipe começou. Permissão e senha, só no computador.")
            }
            Err(e) => format!("{ROBO}Não deu: {}", e.mensagem),
        }
    }

    async fn missoes_prontas(&self, missoes: &mut Vec<i64>, respostas: &mut VecDeque<String>) {
        for id in missoes.clone() {
            let Ok(m) = self.banco.usar(move |c| quadro::missao(c, id)).await else {
                missoes.retain(|x| *x != id);
                continue;
            };
            if m.estado == "ativa" {
                continue;
            }
            missoes.retain(|x| *x != id);
            respostas.push_back(match m.resultado {
                // Com algo de sala privada no meio, o resultado não sai daqui.
                Some(r) if !m.sigilo => {
                    let curto: String = r.chars().take(1500).collect();
                    format!("{ROBO}Pronto: {curto}")
                }
                _ => format!("{ROBO}A missão terminou. Veja no computador."),
            });
        }
    }
}

fn pedido(texto: &str) -> Option<String> {
    let t = texto.trim();
    let inicio = t.get(..COMANDO.len())?;
    if !inicio.eq_ignore_ascii_case(COMANDO) {
        return None;
    }
    let resto: String = t[COMANDO.len()..].trim().chars().take(4000).collect();
    (!resto.is_empty()).then_some(resto)
}

/// Escreve e envia. Falso se não deu agora; tenta de novo na próxima volta.
async fn escrever(janela: &Navegador, texto: &str) -> bool {
    let linha = texto.split_whitespace().collect::<Vec<_>>().join(" ");
    let ok = |v: Result<Value, String>| v.is_ok_and(|v| v["estado"] == "ok");
    if !ok(janela.avaliar(SCRIPT, json!(["escrever", linha])).await) {
        return false;
    }
    sleep(Duration::from_millis(400)).await;
    ok(janela.avaliar(SCRIPT, json!(["enviar"])).await)
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn so_o_que_comeca_com_o_comando_vira_pedido() {
        assert_eq!(
            pedido(" Equipe: faça a lista "),
            Some("faça a lista".into())
        );
        assert_eq!(pedido("equipe:"), None);
        assert_eq!(pedido("oi equipe: x"), None);
        assert_eq!(pedido("é"), None);
        assert_eq!(pedido(&cumprimento()), None);
    }
}
