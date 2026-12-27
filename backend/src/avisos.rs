//! Avisos do sistema, para quando a janela não está na frente.

use rustix::process::{Pid, Signal, kill_process};
use std::{
    collections::HashMap,
    path::PathBuf,
    process::Stdio,
    sync::{Arc, Mutex, MutexGuard, PoisonError},
    time::Duration,
};
use tokio::{
    process::Command,
    sync::{Semaphore, watch},
};

/// Depois disso, o aviso continua na lista do sistema, mas o clique não age mais.
const ESPERA_CLIQUE: Duration = Duration::from_secs(30 * 60);
const ESPERANDO_MAXIMO: usize = 8;
const LETRAS_MAXIMO: usize = 180;

#[derive(Default)]
struct Situacao {
    proxima: u64,
    /// Cada janela ligada e se ela está na frente.
    janelas: HashMap<u64, bool>,
    /// Pedidos de permissão mostrados: fecham quando são respondidos.
    pedidos: HashMap<i64, watch::Sender<bool>>,
}

pub struct Avisos {
    situacao: Mutex<Situacao>,
    vagas: Arc<Semaphore>,
}

impl Default for Avisos {
    fn default() -> Self {
        Self {
            situacao: Mutex::default(),
            vagas: Arc::new(Semaphore::new(ESPERANDO_MAXIMO)),
        }
    }
}

impl Avisos {
    fn situacao(&self) -> MutexGuard<'_, Situacao> {
        self.situacao.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// Uma janela nova vale como na frente até dizer o contrário.
    pub fn entrou(&self) -> u64 {
        let mut s = self.situacao();
        s.proxima += 1;
        let id = s.proxima;
        s.janelas.insert(id, true);
        id
    }

    pub fn foco(&self, janela: u64, na_frente: bool) {
        self.situacao().janelas.insert(janela, na_frente);
    }

    /// Diz se era a última.
    pub fn saiu(&self, janela: u64) -> bool {
        let mut s = self.situacao();
        s.janelas.remove(&janela);
        s.janelas.is_empty()
    }

    pub fn precisa(&self) -> bool {
        !self.situacao().janelas.values().any(|f| *f)
    }

    pub fn fechar_pedido(&self, id: i64) {
        if let Some(f) = self.situacao().pedidos.remove(&id) {
            f.send_replace(true);
        }
    }

    /// Mostra e espera. Devolve o que a pessoa clicou: "default" (o aviso) ou um dos `botoes`.
    pub async fn mostrar(
        &self,
        titulo: &str,
        texto: &str,
        pedido: Option<i64>,
        botoes: &[(&str, &str)],
    ) -> Option<String> {
        let (fechar, mut fechado) = watch::channel(false);
        if let Some(id) = pedido {
            self.situacao().pedidos.insert(id, fechar.clone());
        }
        let vaga = self.vagas.clone().try_acquire_owned().ok();
        let programa =
            std::env::var_os("EQUIPE_CLAUDIO_AVISAR").unwrap_or_else(|| "notify-send".into());
        let mut c = Command::new(programa);
        c.args(["--app-name=Pocket Team", "--category=im.received"]);
        if let Some(i) = icone() {
            c.arg(format!("--icon={}", i.display()));
        }
        if vaga.is_some() {
            c.arg("--action=default=Abrir");
            for (nome, rotulo) in botoes {
                c.arg(format!("--action={nome}={rotulo}"));
            }
        }
        // Depois de `--`, nada que o agente escreveu vira opção do programa.
        c.args(["--", titulo, &limpo(texto)])
            .stdin(Stdio::null())
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .kill_on_drop(true);
        let filho = match c.spawn() {
            Ok(f) => f,
            Err(e) => {
                tracing::warn!("aviso não mostrado: {e}");
                return None;
            }
        };
        let pid = filho.id().and_then(|n| Pid::from_raw(n as i32));
        let saida = filho.wait_with_output();
        tokio::pin!(saida);
        let clicou = tokio::select! {
            s = &mut saida => s.ok().and_then(|s| {
                let clique = String::from_utf8_lossy(s.stdout.trim_ascii()).into_owned();
                (clique == "default" || botoes.iter().any(|(n, _)| *n == clique)).then_some(clique)
            }),
            _ = tokio::time::sleep(ESPERA_CLIQUE) => None,
            // Dentro de um bloco, para a trava do canal não ficar presa na espera.
            _ = async { drop(fechado.wait_for(|f| *f).await) } => {
                // Com SIGINT, o notify-send tira o aviso da tela antes de sair.
                if let Some(p) = pid {
                    let _ = kill_process(p, Signal::INT);
                }
                let _ = tokio::time::timeout(Duration::from_secs(2), &mut saida).await;
                None
            }
        };
        if let Some(id) = pedido {
            self.situacao().pedidos.remove(&id);
        }
        clicou
    }
}

/// O desenho do aplicativo, quando roda da pasta do projeto.
fn icone() -> Option<PathBuf> {
    let p = std::env::current_exe().ok()?;
    p.ancestors()
        .map(|a| a.join("godot/arte/icone.svg"))
        .find(|i| i.is_file())
}

/// Uma linha curta, sem nada que o sistema leia como formatação.
/// Se o aviso mostra o texto como ele é, sem cortar nem juntar linhas.
pub fn cabe(texto: &str) -> bool {
    texto.chars().count() <= LETRAS_MAXIMO
        && texto.split_whitespace().collect::<Vec<_>>().join(" ") == texto
}

fn limpo(texto: &str) -> String {
    let linha = texto.split_whitespace().collect::<Vec<_>>().join(" ");
    let mut curto: String = linha.chars().take(LETRAS_MAXIMO).collect();
    if curto.len() < linha.len() {
        curto.push('…');
    }
    curto
        .replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn texto_nao_vira_formatacao() {
        assert_eq!(limpo("<b>a</b>\n & b"), "&lt;b&gt;a&lt;/b&gt; &amp; b");
        assert_eq!(limpo(&"á".repeat(500)).chars().count(), LETRAS_MAXIMO + 1);
    }

    #[test]
    fn so_avisa_sem_janela_na_frente() {
        let a = Avisos::default();
        assert!(a.precisa());
        let j = a.entrou();
        assert!(!a.precisa());
        a.foco(j, false);
        assert!(a.precisa());
        a.foco(j, true);
        assert!(a.saiu(j) && a.precisa());
    }
}
