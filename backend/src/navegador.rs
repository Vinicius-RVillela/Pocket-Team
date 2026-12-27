//! Firefox controlado pelos agentes, por meio do geckodriver.
//!
//! Usa um perfil só dele: os logins, o histórico e as senhas do Firefox do
//! usuário não aparecem aqui. Cada execução tem a própria aba.

use base64::Engine;
use reqwest::{Client, Method, Url};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{
    collections::{HashMap, HashSet},
    fs::DirBuilder,
    os::unix::fs::DirBuilderExt,
    path::{Path, PathBuf},
    process::Stdio,
    time::Duration,
};
use tokio::{
    io::{AsyncBufReadExt, BufReader},
    process::{Child, Command},
    sync::Mutex,
    time::{sleep, timeout},
};

type Res<T> = Result<T, String>;

/// Numera o que dá para usar na página e devolve o texto visível.
const FOTO: &str = r##"
const visivel = e => { const r = e.getBoundingClientRect(), s = getComputedStyle(e);
  return r.width > 0 && r.height > 0 && s.visibility !== "hidden" && s.display !== "none"; };
document.querySelectorAll("[data-equipe-n]").forEach(e => e.removeAttribute("data-equipe-n"));
const lista = [];
for (const e of document.querySelectorAll("a[href],button,input,select,textarea,[role=button],[contenteditable=true]")) {
  if (lista.length >= 200) break;
  if (e.type === "hidden" || !visivel(e)) continue;
  const texto = (e.innerText || e.getAttribute("aria-label") || e.placeholder || e.title || e.name || "")
    .trim().replace(/\s+/g, " ").slice(0, 120);
  if (!texto && e.tagName === "A") continue;
  e.setAttribute("data-equipe-n", lista.length + 1);
  lista.push(`[${lista.length + 1}] ${e.tagName.toLowerCase()}${e.type ? ":" + e.type : ""} ${texto}`);
}
return { titulo: document.title, url: location.href,
  texto: (document.body?.innerText || "").replace(/\n{3,}/g, "\n\n").slice(0, 15000), elementos: lista };
"##;

const DESCREVER: &str = r##"
const e = document.querySelector(`[data-equipe-n="${arguments[0]}"]`);
if (!e) return null;
const dica = (e.autocomplete || "") + " " + (e.name || "") + " " + (e.id || "");
return { tipo: e.tagName.toLowerCase(),
  texto: (e.innerText || e.value || e.getAttribute("aria-label") || e.placeholder || e.title || e.name || "").trim().slice(0, 300),
  link: e.tagName === "A" && /^https?:/.test(e.href) && !e.getAttribute("href").startsWith("#") ? e.href : null,
  secreto: e.type === "password" || /password|senha|cc-|card|cart[aã]o|cvv|cvc|one-time-code|cpf/i.test(dica),
  conversa: e.tagName === "TEXTAREA" || e.isContentEditable };
"##;

#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct Elemento {
    pub tipo: String,
    pub texto: String,
    pub link: Option<String>,
    pub secreto: bool,
    pub conversa: bool,
}

struct Aba {
    janela: String,
    /// Sites permitidos só para esta execução.
    sites: HashSet<String>,
}

struct Sessao {
    _processo: Child,
    url: String,
    abas: HashMap<i64, Aba>,
}

/// O instalado no sistema ou o que o usuário pôs na pasta dele.
fn chromedriver() -> Option<PathBuf> {
    if let Some(p) = std::env::var_os("EQUIPE_CLAUDIO_CHROMEDRIVER") {
        return Some(p.into());
    }
    let caminhos = std::env::var_os("PATH").unwrap_or_default();
    let meu = std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".local/bin"));
    std::env::split_paths(&caminhos)
        .chain(meu)
        .map(|p| p.join("chromedriver"))
        .find(|p| p.is_file())
}

pub struct Navegador {
    perfil: PathBuf,
    oculto: bool,
    /// A página não usa rede nenhuma: só os arquivos do computador.
    sem_rede: bool,
    /// Chrome pelo chromedriver, no lugar do Firefox.
    chrome: bool,
    cliente: Client,
    sessao: Mutex<Option<Sessao>>,
}

impl Navegador {
    pub fn novo(perfil: PathBuf) -> Self {
        // Só fala com o geckodriver local: um proxy do sistema atrapalharia.
        let cliente = Client::builder()
            .no_proxy()
            .timeout(Duration::from_secs(60))
            .build()
            .expect("cliente HTTP");
        Self {
            perfil,
            oculto: std::env::var_os("EQUIPE_CLAUDIO_FIREFOX_OCULTO").is_some(),
            sem_rede: false,
            chrome: false,
            cliente,
            sessao: Mutex::new(None),
        }
    }

    pub fn disponivel() -> bool {
        let caminhos = std::env::var_os("PATH").unwrap_or_default();
        let tem = |n: &str| std::env::split_paths(&caminhos).any(|p| p.join(n).is_file());
        tem("geckodriver") && tem("firefox")
    }

    /// Outra janela, com perfil próprio, que os agentes não alcançam.
    pub fn a_parte(perfil: PathBuf, chrome: bool) -> Self {
        Self {
            chrome,
            ..Self::novo(perfil)
        }
    }

    /// O que falta instalar, se faltar.
    pub fn falta(chrome: bool) -> Option<&'static str> {
        if chrome {
            chromedriver().is_none().then_some(
                "Para usar o Chrome falta o chromedriver, da mesma versão do seu Chrome.",
            )
        } else {
            (!Self::disponivel()).then_some("Faltam o Firefox e o geckodriver.")
        }
    }

    pub async fn fixar(&self, url: &str) -> Res<()> {
        self.abrir(0, url).await
    }

    /// Roda na aba aberta. Se a janela foi fechada, não abre outra.
    pub async fn avaliar(&self, codigo: &str, args: Value) -> Res<Value> {
        let s = self.sessao.lock().await;
        let s = s.as_ref().ok_or("A janela não está aberta.")?;
        self.script(&s.url, codigo, args).await
    }

    pub async fn fechar(&self) {
        if let Some(s) = self.sessao.lock().await.take() {
            let _ = self.chamar(Method::DELETE, s.url.clone(), None).await;
        }
    }

    async fn chamar(&self, metodo: Method, url: String, corpo: Option<Value>) -> Res<Value> {
        let mut pedido = self.cliente.request(metodo, url);
        if let Some(c) = corpo {
            pedido = pedido.json(&c);
        }
        let resposta = pedido
            .send()
            .await
            .map_err(|e| format!("Firefox não respondeu: {e}"))?;
        let mut v: Value = resposta
            .json()
            .await
            .map_err(|e| format!("Resposta inválida: {e}"))?;
        let valor = v["value"].take();
        match valor["error"].as_str() {
            Some(e) => Err(format!(
                "{e}: {}",
                valor["message"].as_str().unwrap_or_default()
            )),
            None => Ok(valor),
        }
    }

    async fn iniciar(&self) -> Res<Sessao> {
        DirBuilder::new()
            .recursive(true)
            .mode(0o700)
            .create(&self.perfil)
            .map_err(|e| format!("Perfil do Firefox: {e}"))?;
        let (programa, porta_livre, antes_da_porta) = if self.chrome {
            let p = chromedriver().ok_or("Falta o chromedriver.")?;
            (p, "--port=0".to_owned(), "successfully on port ")
        } else {
            (
                PathBuf::from("geckodriver"),
                "--port=0".to_owned(),
                "Listening on 127.0.0.1:",
            )
        };
        let mut processo = Command::new("setpriv")
            .args(["--pdeathsig", "TERM", "--"])
            .arg(programa)
            .arg(porta_livre)
            .stdin(Stdio::null())
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .kill_on_drop(true)
            .spawn()
            .map_err(|e| format!("Não foi possível abrir o geckodriver: {e}"))?;
        let mut linhas =
            BufReader::new(processo.stdout.take().expect("stdout configurado")).lines();
        let porta = timeout(Duration::from_secs(10), async {
            while let Ok(Some(l)) = linhas.next_line().await {
                if let Some((_, p)) = l.split_once(antes_da_porta) {
                    return p.trim().trim_end_matches('.').parse::<u16>().ok();
                }
            }
            None
        })
        .await
        .ok()
        .flatten()
        .ok_or("O geckodriver não iniciou.")?;
        // Continua lendo, para o geckodriver não travar com a saída cheia.
        tokio::spawn(async move { while let Ok(Some(_)) = linhas.next_line().await {} });

        let mut args = vec!["-profile".to_owned(), self.perfil.display().to_string()];
        if self.oculto {
            args.push("-headless".into());
        }
        let base = format!("http://127.0.0.1:{porta}/session");
        let mut prefs = json!({});
        if self.sem_rede {
            // Um proxy que não existe: todo pedido de rede falha, sem passar direto.
            prefs = json!({
                "network.proxy.type": 1,
                "network.proxy.http": "127.0.0.1",
                "network.proxy.http_port": 9,
                "network.proxy.ssl": "127.0.0.1",
                "network.proxy.ssl_port": 9,
                "network.proxy.socks": "127.0.0.1",
                "network.proxy.socks_port": 9,
                "network.proxy.socks_remote_dns": true,
                "network.proxy.no_proxies_on": "",
                "network.proxy.allow_hijacking_localhost": true,
                "network.proxy.failover_direct": false,
                "network.dns.disablePrefetch": true,
                "media.peerconnection.enabled": false
            });
        }
        let capacidades = json!({"capabilities": {"alwaysMatch": {
            "unhandledPromptBehavior": "dismiss",
            "timeouts": {"pageLoad": 30_000, "script": 10_000},
            "moz:firefoxOptions": {"args": args, "prefs": prefs}
        }}});
        let capacidades = if self.chrome {
            let mut args = vec![
                format!("--user-data-dir={}", self.perfil.display()),
                "--no-first-run".to_owned(),
                "--no-default-browser-check".to_owned(),
            ];
            if self.oculto {
                args.push("--headless=new".into());
            }
            json!({"capabilities": {"alwaysMatch": {
                "timeouts": {"pageLoad": 30_000, "script": 10_000},
                "goog:chromeOptions": {"args": args}
            }}})
        } else {
            capacidades
        };
        let nova = self
            .chamar(Method::POST, base.clone(), Some(capacidades))
            .await?;
        let id = nova["sessionId"].as_str().ok_or("O Firefox não abriu.")?;
        Ok(Sessao {
            _processo: processo,
            url: format!("{base}/{id}"),
            abas: HashMap::new(),
        })
    }

    /// Deixa a aba da execução na frente e devolve o endereço base da sessão.
    /// Se o usuário fechou a aba ou o Firefox, abre de novo.
    async fn preparar(&self, s: &mut Option<Sessao>, execucao: i64) -> Res<String> {
        if let Some(atual) = s
            && self
                .chamar(Method::GET, format!("{}/window/handles", atual.url), None)
                .await
                .is_err()
        {
            *s = None;
        }
        if s.is_none() {
            *s = Some(self.iniciar().await?);
        }
        let s = s.as_mut().expect("iniciada acima");
        let trocar = |janela: &str| {
            let corpo = json!({"handle": janela});
            self.chamar(Method::POST, format!("{}/window", s.url), Some(corpo))
        };
        if let Some(a) = s.abas.get(&execucao)
            && trocar(&a.janela).await.is_ok()
        {
            return Ok(s.url.clone());
        }
        let janelas = self
            .chamar(Method::GET, format!("{}/window/handles", s.url), None)
            .await?;
        let livre = janelas
            .as_array()
            .into_iter()
            .flatten()
            .filter_map(Value::as_str);
        // A aba inicial do Firefox serve para a primeira execução.
        let inicial = livre
            .map(str::to_owned)
            .next()
            .filter(|_| s.abas.is_empty());
        let janela = match inicial {
            Some(j) => j,
            None => {
                // `window/new` precisa de uma janela atual que exista.
                if let Some(j) = janelas[0].as_str() {
                    trocar(j).await?;
                }
                let corpo = json!({"type": "tab"});
                let nova = self.chamar(Method::POST, format!("{}/window/new", s.url), Some(corpo));
                nova.await?["handle"]
                    .as_str()
                    .ok_or("A aba não abriu.")?
                    .to_owned()
            }
        };
        trocar(&janela).await?;
        let sites = s
            .abas
            .remove(&execucao)
            .map(|a| a.sites)
            .unwrap_or_default();
        s.abas.insert(execucao, Aba { janela, sites });
        Ok(s.url.clone())
    }

    async fn script(&self, base: &str, codigo: &str, args: Value) -> Res<Value> {
        let corpo = json!({"script": codigo, "args": args});
        self.chamar(Method::POST, format!("{base}/execute/sync"), Some(corpo))
            .await
    }

    pub async fn liberado(&self, execucao: i64, site: &str) -> bool {
        let s = self.sessao.lock().await;
        let aba = s.as_ref().and_then(|s| s.abas.get(&execucao));
        aba.is_some_and(|a| {
            a.sites
                .iter()
                .any(|l| l == site || site.ends_with(&format!(".{l}")))
        })
    }

    pub async fn liberar(&self, execucao: i64, site: String) -> Res<()> {
        let mut s = self.sessao.lock().await;
        self.preparar(&mut s, execucao).await?;
        let aba = s.as_mut().and_then(|s| s.abas.get_mut(&execucao));
        aba.expect("preparada acima").sites.insert(site);
        Ok(())
    }

    pub async fn abrir(&self, execucao: i64, url: &str) -> Res<()> {
        let mut s = self.sessao.lock().await;
        let base = self.preparar(&mut s, execucao).await?;
        match self
            .chamar(
                Method::POST,
                format!("{base}/url"),
                Some(json!({"url": url})),
            )
            .await
        {
            // Página pesada: o que já carregou costuma bastar.
            Err(e) if e.starts_with("timeout") => {}
            r => {
                r?;
            }
        }
        self.assentar(&base).await;
        Ok(())
    }

    /// Dá tempo para a página montar o conteúdo: espera o texto parar de crescer.
    async fn assentar(&self, base: &str) {
        let mut antes = Value::Null;
        for _ in 0..10 {
            sleep(Duration::from_millis(400)).await;
            let codigo = "return [document.readyState, document.body?.innerText.length ?? 0]";
            let agora = self
                .script(base, codigo, json!([]))
                .await
                .unwrap_or_default();
            if agora == antes && agora[0] == "complete" && agora[1] != 0 {
                return;
            }
            antes = agora;
        }
    }

    pub async fn endereco(&self, execucao: i64) -> Res<String> {
        let mut s = self.sessao.lock().await;
        let base = self.preparar(&mut s, execucao).await?;
        let url = self
            .chamar(Method::GET, format!("{base}/url"), None)
            .await?;
        Ok(url.as_str().unwrap_or_default().to_owned())
    }

    pub async fn foto(&self, execucao: i64) -> Res<Value> {
        let mut s = self.sessao.lock().await;
        let base = self.preparar(&mut s, execucao).await?;
        self.script(&base, FOTO, json!([])).await
    }

    pub async fn descrever(&self, execucao: i64, numero: u32) -> Res<Elemento> {
        let mut s = self.sessao.lock().await;
        let base = self.preparar(&mut s, execucao).await?;
        self.descrever_em(&base, numero).await
    }

    async fn descrever_em(&self, base: &str, numero: u32) -> Res<Elemento> {
        let v = self.script(base, DESCREVER, json!([numero])).await?;
        serde_json::from_value(v)
            .map_err(|_| format!("Não há elemento {numero}. Leia a página de novo."))
    }

    /// Age no elemento só se ele ainda for o que o usuário viu ao aprovar.
    pub async fn agir(
        &self,
        execucao: i64,
        numero: u32,
        esperado: &Elemento,
        texto: Option<(&str, bool)>,
    ) -> Res<()> {
        let mut s = self.sessao.lock().await;
        let base = self.preparar(&mut s, execucao).await?;
        if self.descrever_em(&base, numero).await? != *esperado {
            return Err("A página mudou enquanto esperava. Leia de novo.".into());
        }
        let busca =
            json!({"using": "css selector", "value": format!("[data-equipe-n=\"{numero}\"]")});
        let achado = self
            .chamar(Method::POST, format!("{base}/element"), Some(busca))
            .await?;
        let id = achado
            .as_object()
            .and_then(|o| o.values().next())
            .and_then(Value::as_str);
        let elemento = format!("{base}/element/{}", id.ok_or("Elemento não encontrado.")?);
        match texto {
            None => {
                self.chamar(Method::POST, format!("{elemento}/click"), Some(json!({})))
                    .await?;
            }
            Some((t, enter)) => {
                // Campos editáveis que não são de formulário não aceitam `clear`.
                let _ = self
                    .chamar(Method::POST, format!("{elemento}/clear"), Some(json!({})))
                    .await;
                // U+E007 é a tecla Enter; teclas especiais no texto são retiradas.
                let mut t: String = t
                    .chars()
                    .filter(|c| !('\u{E000}'..='\u{F8FF}').contains(c))
                    .collect();
                if enter {
                    t.push('\u{E007}');
                }
                let corpo = json!({"text": t});
                self.chamar(Method::POST, format!("{elemento}/value"), Some(corpo))
                    .await?;
            }
        }
        self.assentar(&base).await;
        Ok(())
    }

    pub async fn rolar(&self, execucao: i64) -> Res<()> {
        let mut s = self.sessao.lock().await;
        let base = self.preparar(&mut s, execucao).await?;
        self.script(&base, "window.scrollBy(0, innerHeight * 2)", json!([]))
            .await?;
        self.assentar(&base).await;
        Ok(())
    }

    /// Fecha a aba da execução; sem nenhuma aba em uso, fecha o Firefox.
    pub async fn terminar(&self, execucao: i64) {
        let mut guarda = self.sessao.lock().await;
        let Some(s) = guarda.as_mut() else { return };
        let Some(aba) = s.abas.remove(&execucao) else {
            return;
        };
        if s.abas.is_empty() {
            let _ = self.chamar(Method::DELETE, s.url.clone(), None).await;
            *guarda = None;
        } else {
            let corpo = json!({"handle": aba.janela});
            if self
                .chamar(Method::POST, format!("{}/window", s.url), Some(corpo))
                .await
                .is_ok()
            {
                let _ = self
                    .chamar(Method::DELETE, format!("{}/window", s.url), None)
                    .await;
            }
        }
    }
}

/// Imprime uma página local em PDF, com um Firefox oculto e um perfil descartável.
pub async fn imprimir(pagina: &Path, perfil: PathBuf) -> Res<Vec<u8>> {
    let url = Url::from_file_path(pagina).map_err(|()| "Página inválida.")?;
    let mut n = Navegador::novo(perfil);
    n.oculto = true;
    let s = n.iniciar().await?;
    let r = async {
        let corpo = json!({"url": url.as_str()});
        n.chamar(Method::POST, format!("{}/url", s.url), Some(corpo))
            .await?;
        let margem = json!({"top": 1.8, "bottom": 1.8, "left": 1.8, "right": 1.8});
        let corpo =
            json!({"page": {"width": 21.0, "height": 29.7}, "margin": margem, "background": true});
        n.chamar(Method::POST, format!("{}/print", s.url), Some(corpo))
            .await
    }
    .await;
    // Fecha o Firefox antes de o perfil ser apagado.
    let _ = n.chamar(Method::DELETE, s.url.clone(), None).await;
    let pdf = r?;
    base64::engine::general_purpose::STANDARD
        .decode(pdf.as_str().unwrap_or_default())
        .ok()
        .filter(|p| p.starts_with(b"%PDF"))
        .ok_or_else(|| "O Firefox não devolveu um PDF.".into())
}

/// Fotografa uma página local, com um Firefox oculto e um perfil descartável.
pub async fn fotografar(pagina: &Path, perfil: PathBuf, largura: u32) -> Res<String> {
    let url = Url::from_file_path(pagina).map_err(|()| "Página inválida.")?;
    let mut n = Navegador::novo(perfil);
    n.oculto = true;
    n.sem_rede = true;
    let s = n.iniciar().await?;
    let r = async {
        let corpo = json!({"width": largura, "height": 900});
        n.chamar(Method::POST, format!("{}/window/rect", s.url), Some(corpo))
            .await?;
        let corpo = json!({"url": url.as_str()});
        n.chamar(Method::POST, format!("{}/url", s.url), Some(corpo))
            .await?;
        n.chamar(Method::GET, format!("{}/screenshot", s.url), None)
            .await
    }
    .await;
    let _ = n.chamar(Method::DELETE, s.url.clone(), None).await;
    r?.as_str()
        .map(str::to_owned)
        .ok_or_else(|| "O Firefox não devolveu a foto.".into())
}

/// Palavras que indicam compra, envio, publicação ou exclusão. Nelas o usuário
/// decide sempre, mesmo tendo liberado o site.
pub fn delicado(texto: &str) -> bool {
    const PALAVRAS: &[&str] = &[
        "compr",
        "pagar",
        "pagamento",
        "pedido",
        "finalizar",
        "assinar",
        "inscrev",
        "enviar",
        "envie",
        "public",
        "postar",
        "coment",
        "exclu",
        "apag",
        "delet",
        "remov",
        "confirm",
        "aceit",
        "concord",
        "transfer",
        "sair",
        "buy",
        "pay",
        "order",
        "checkout",
        "purchase",
        "subscribe",
        "send",
        "submit",
        "post",
        "publish",
        "comment",
        "remove",
        "accept",
        "agree",
        "logout",
        "sign out",
        "log out",
    ];
    let t = texto.to_lowercase();
    PALAVRAS.iter().any(|p| t.contains(p))
}

pub fn ferramentas() -> Vec<Value> {
    let f = |nome: &str, descricao: &str, campos: Value, obrigatorios: &[&str]| {
        json!({"name": nome, "description": descricao, "inputSchema": {"type": "object",
            "properties": campos, "required": obrigatorios, "additionalProperties": false}})
    };
    let numero = json!({"type": "integer", "description": "Número do elemento em [ ] na página."});
    vec![
        f(
            "abrir_site",
            "Abre um endereço no Firefox e devolve o texto e os elementos numerados da página.",
            json!({"url": {"type": "string"}}),
            &["url"],
        ),
        f(
            "ler_pagina",
            "Lê de novo a página aberta no Firefox.",
            json!({}),
            &[],
        ),
        f(
            "rolar",
            "Desce a página para carregar mais conteúdo e lê de novo.",
            json!({}),
            &[],
        ),
        f(
            "clicar",
            "Clica em um elemento da página.",
            json!({"numero": numero}),
            &["numero"],
        ),
        f(
            "digitar",
            "Escreve em um campo da página. Senhas e pagamentos ficam com o usuário.",
            json!({"numero": numero, "texto": {"type": "string"},
                "enter": {"type": "boolean", "description": "Apertar Enter no final."}}),
            &["numero", "texto"],
        ),
    ]
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn acoes_delicadas_sempre_perguntam() {
        for t in [
            "Finalizar compra",
            "ENVIAR",
            "Excluir conta",
            "Subscribe",
            "Postar",
        ] {
            assert!(delicado(t), "{t}");
        }
        for t in ["Próxima página", "Pesquisar", "Mostrar mais"] {
            assert!(!delicado(t), "{t}");
        }
    }
}

#[cfg(test)]
mod foto {
    #[tokio::test]
    #[ignore = "abre um Firefox de verdade"]
    async fn fotografa_uma_pagina() {
        let d = std::env::temp_dir().join(format!("foto-{}", std::process::id()));
        std::fs::create_dir_all(&d).unwrap();
        std::fs::write(d.join("index.html"), "<h1>oi</h1>").unwrap();
        let f = super::fotografar(&d.join("index.html"), d.join("perfil"), 390).await;
        std::fs::remove_dir_all(&d).unwrap();
        assert!(f.unwrap().starts_with("iVBOR"));
    }
}
