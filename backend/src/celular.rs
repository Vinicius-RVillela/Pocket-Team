//! A porta do aplicativo de celular. É um servidor à parte, desligado de fábrica, com certificado
//! próprio, uma chave por aparelho (dada no pareamento) e uma lista fechada do que dá para pedir.
//! O que não está na lista não existe para o celular: contas, cofres, senhas, permissões,
//! "acesso a tudo", atualização e backup ficam só no computador.

use crate::{
    camera::{Espectador, Filme},
    erro::{Erro, Resultado},
    materiais::{self, NovoMaterial},
    motor::Motor,
    token::Token,
};
use axum::{
    Json, Router,
    body::{Body, Bytes, to_bytes},
    extract::{Path as Caminho, Query, Request, State},
    http::{Method, StatusCode, header},
    response::{IntoResponse, Response},
    routing::{get, post},
};
use base64::Engine;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use std::{
    fs,
    io::Write,
    net::SocketAddr,
    os::unix::fs::OpenOptionsExt,
    path::{Path, PathBuf},
    sync::{Arc, Mutex, OnceLock},
    time::{Duration, Instant, SystemTime, UNIX_EPOCH},
};
use tokio::{
    net::{TcpListener, TcpSocket},
    sync::{Semaphore, mpsc},
    task::AbortHandle,
    time::timeout,
};
use tokio_rustls::{
    TlsAcceptor,
    rustls::{
        ServerConfig,
        crypto::ring,
        pki_types::{CertificateDer, PrivateKeyDer, pem::PemObject},
    },
};
use tower::ServiceExt;

pub const PORTA: u16 = 47800;
const VALE_O_CODIGO: Duration = Duration::from_secs(180);
const ERROS_MAXIMO: u32 = 5;
const APARELHOS_MAXIMO: usize = 8;
/// Quanto um celular pode ficar sem receber antes de deixar de contar.
const PARADO_NO_MAXIMO: Duration = Duration::from_secs(5);
const ANEXO_MAXIMO: usize = 25 * 1024 * 1024;
const CORPO_MAXIMO: usize = 1024 * 1024;
/// Sem 0, O, 1 e I, que se confundem ao digitar.
const LETRAS: &[u8] = b"ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

#[derive(Serialize, Deserialize, Clone)]
struct Aparelho {
    id: u64,
    nome: String,
    /// Só o resumo da chave fica guardado.
    resumo: String,
    criado: u64,
    visto: u64,
}

#[derive(Serialize, Deserialize, Default)]
struct Guardado {
    ligado: bool,
    porta: u16,
    proximo: u64,
    aparelhos: Vec<Aparelho>,
}

struct Codigo {
    texto: String,
    vence: Instant,
    erros: u32,
}

#[derive(Default)]
struct Interno {
    guardado: Guardado,
    codigo: Option<Codigo>,
    servidor: Option<AbortHandle>,
    porta_aberta: u16,
}

pub struct Celular {
    motor: Arc<Motor>,
    pasta: PathBuf,
    interno: Mutex<Interno>,
    rotas: OnceLock<Router>,
    pub filme: Arc<Filme>,
}

fn agora() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_secs())
}

fn hexa(bytes: &[u8]) -> String {
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

fn resumo(dados: &[u8]) -> String {
    hexa(&Sha256::digest(dados))
}

fn falhou(o_que: &str) -> Erro {
    Erro::conflito(format!("Não consegui {o_que}."))
}

/// Grava de uma vez, legível só pelo dono.
fn gravar(destino: &Path, dados: &[u8]) -> std::io::Result<()> {
    let temporario = destino.with_extension("tmp");
    let _ = fs::remove_file(&temporario);
    fs::OpenOptions::new()
        .create_new(true)
        .write(true)
        .mode(0o600)
        .open(&temporario)?
        .write_all(dados)?;
    fs::rename(temporario, destino)
}

/// Endereços deste computador na rede de casa (ou do trabalho).
fn enderecos() -> Vec<String> {
    let saida = std::process::Command::new("ip")
        .args(["-j", "-4", "addr", "show", "up", "scope", "global"])
        .output();
    let lista: Value = saida
        .ok()
        .and_then(|s| serde_json::from_slice(&s.stdout).ok())
        .unwrap_or_default();
    let mut r = Vec::new();
    for i in lista.as_array().into_iter().flatten() {
        let nome = i["ifname"].as_str().unwrap_or_default();
        if ["docker", "br-", "veth", "virbr", "tun", "wg", "tailscale"]
            .iter()
            .any(|p| nome.starts_with(p))
        {
            continue;
        }
        for a in i["addr_info"].as_array().into_iter().flatten() {
            r.extend(a["local"].as_str().map(str::to_owned));
        }
    }
    r
}

impl Celular {
    pub fn novo(motor: Arc<Motor>) -> Arc<Self> {
        let pasta = motor.pasta_dos_dados().join("celular");
        let mut guardado: Guardado = fs::read(pasta.join("aparelhos.json"))
            .ok()
            .and_then(|b| serde_json::from_slice(&b).ok())
            .unwrap_or_default();
        if guardado.porta == 0 {
            guardado.porta = PORTA;
        }
        Arc::new(Self {
            motor,
            pasta,
            interno: Mutex::new(Interno {
                guardado,
                ..Interno::default()
            }),
            rotas: OnceLock::new(),
            filme: Filme::novo(),
        })
    }

    fn interno(&self) -> std::sync::MutexGuard<'_, Interno> {
        self.interno.lock().unwrap_or_else(|e| e.into_inner())
    }

    fn salvar(&self, g: &Guardado) -> Resultado<()> {
        fs::create_dir_all(&self.pasta).map_err(|_| falhou("criar a pasta do celular"))?;
        let dados = serde_json::to_vec_pretty(g).map_err(|_| falhou("guardar o celular"))?;
        gravar(&self.pasta.join("aparelhos.json"), &dados).map_err(|_| falhou("guardar o celular"))
    }

    /// Recebe as rotas do programa e, se a porta estava ligada, abre.
    pub fn preparar(self: &Arc<Self>, rotas: Router) {
        let _ = self.rotas.set(rotas);
        if self.interno().guardado.ligado {
            let eu = self.clone();
            tokio::spawn(async move {
                if let Err(e) = eu.abrir().await {
                    tracing::warn!("porta do celular: {}", e.mensagem);
                }
            });
        }
    }

    /// O certificado é feito uma vez e vale para sempre: o celular confere o resumo dele.
    fn certificado(&self) -> Resultado<(CertificateDer<'static>, PrivateKeyDer<'static>)> {
        let (cert, chave) = (self.pasta.join("cert.pem"), self.pasta.join("chave.pem"));
        if !cert.is_file() || !chave.is_file() {
            fs::create_dir_all(&self.pasta).map_err(|_| falhou("criar a pasta do celular"))?;
            let novo = rcgen::generate_simple_self_signed(vec!["pocketteam".to_owned()])
                .map_err(|_| falhou("criar o certificado"))?;
            gravar(&chave, novo.signing_key.serialize_pem().as_bytes())
                .and_then(|()| gravar(&cert, novo.cert.pem().as_bytes()))
                .map_err(|_| falhou("guardar o certificado"))?;
        }
        Ok((
            CertificateDer::from_pem_file(cert).map_err(|_| falhou("ler o certificado"))?,
            PrivateKeyDer::from_pem_file(chave).map_err(|_| falhou("ler o certificado"))?,
        ))
    }

    async fn abrir(self: &Arc<Self>) -> Resultado<()> {
        self.fechar();
        let (cert, chave) = self.certificado()?;
        // Sem a troca de chaves pós-quântica: é a rede de casa, e o `ring` dispensa o cmake.
        #[allow(deprecated)]
        let config = ServerConfig::builder_with_provider(Arc::new(ring::default_provider()))
            .with_safe_default_protocol_versions()
            .and_then(|b| b.with_no_client_auth().with_single_cert(vec![cert], chave))
            .map_err(|_| falhou("preparar a ligação segura"))?;
        let porta = self.interno().guardado.porta;
        let ouvinte = escutar(porta).map_err(|_| {
            Erro::conflito(format!("A porta {porta} está ocupada por outro programa."))
        })?;
        let aberta = ouvinte.local_addr().map_or(porta, |a| a.port());
        let tls = TlsAcceptor::from(Arc::new(config));
        let rotas = Router::new()
            .route("/c/parear", post(parear))
            .route("/c/anexo/{sala}", post(anexo))
            .route("/c/camera", get(camera))
            .fallback(porteiro)
            .with_state(self.clone());
        let vagas = Arc::new(Semaphore::new(24));
        let tarefa = tokio::spawn(async move {
            loop {
                let Ok((conexao, _)) = ouvinte.accept().await else {
                    tokio::time::sleep(Duration::from_millis(200)).await;
                    continue;
                };
                let Ok(vaga) = vagas.clone().try_acquire_owned() else {
                    continue;
                };
                let (tls, rotas) = (tls.clone(), rotas.clone());
                tokio::spawn(async move {
                    let _vaga = vaga;
                    let Ok(Ok(segura)) =
                        timeout(Duration::from_secs(10), tls.accept(conexao)).await
                    else {
                        return;
                    };
                    let servico = hyper_util::service::TowerToHyperService::new(rotas);
                    // Uma conexão não fica presa para sempre.
                    let _ = timeout(
                        Duration::from_secs(600),
                        hyper::server::conn::http1::Builder::new()
                            .serve_connection(hyper_util::rt::TokioIo::new(segura), servico),
                    )
                    .await;
                });
            }
        });
        let mut i = self.interno();
        i.servidor = Some(tarefa.abort_handle());
        i.porta_aberta = aberta;
        Ok(())
    }

    fn fechar(&self) {
        let mut i = self.interno();
        if let Some(s) = i.servidor.take() {
            s.abort();
        }
        i.porta_aberta = 0;
    }

    // O que a janela faz.

    pub fn ver(&self) -> Value {
        let digital = fs::read(self.pasta.join("cert.pem"))
            .ok()
            .and_then(|p| CertificateDer::from_pem_slice(&p).ok())
            .map(|c| resumo(&c));
        let i = self.interno();
        let aparelhos: Vec<Value> = i
            .guardado
            .aparelhos
            .iter()
            .map(|a| json!({"id": a.id, "nome": a.nome, "criado": a.criado, "visto": a.visto}))
            .collect();
        json!({
            "ligado": i.guardado.ligado,
            "aberto": i.servidor.is_some(),
            "porta": if i.porta_aberta == 0 { i.guardado.porta } else { i.porta_aberta },
            "enderecos": enderecos(),
            "digital": digital,
            "aparelhos": aparelhos,
        })
    }

    pub async fn ligar(self: &Arc<Self>, ligado: bool, porta: Option<u16>) -> Resultado<Value> {
        {
            let mut i = self.interno();
            if let Some(p) = porta {
                i.guardado.porta = p;
            }
            i.guardado.ligado = ligado;
            i.codigo = None;
            self.salvar(&i.guardado)?;
        }
        if ligado {
            if let Err(e) = self.abrir().await {
                let mut i = self.interno();
                i.guardado.ligado = false;
                self.salvar(&i.guardado)?;
                return Err(e);
            }
        } else {
            self.fechar();
        }
        Ok(self.ver())
    }

    /// Um código novo para parear um celular. Vale três minutos e uma vez só.
    pub fn codigo(&self) -> Resultado<Value> {
        let sorte = Token::gerar().map_err(|_| falhou("sortear o código"))?;
        // 32 letras: cada byte vale 5 bits, sem favorecer nenhuma.
        let texto: String = (0..8)
            .map(|i| {
                let b = u8::from_str_radix(&sorte.expor()[i * 2..i * 2 + 2], 16).unwrap_or(0);
                char::from(LETRAS[usize::from(b) % LETRAS.len()])
            })
            .collect();
        {
            let mut i = self.interno();
            if i.servidor.is_none() {
                return Err(Erro::conflito("Ligue o acesso pelo celular primeiro."));
            }
            i.codigo = Some(Codigo {
                texto: texto.clone(),
                vence: Instant::now() + VALE_O_CODIGO,
                erros: 0,
            });
        }
        let v = self.ver();
        let ips: Vec<&str> = v["enderecos"]
            .as_array()
            .into_iter()
            .flatten()
            .filter_map(Value::as_str)
            .collect();
        let link = format!(
            "pocketteam://parear?h={}&p={}&c={texto}&f={}",
            ips.join(","),
            v["porta"],
            v["digital"].as_str().unwrap_or_default()
        );
        // O desenho do QR é um extra: sem o `qrencode`, dá para digitar.
        let qr = std::process::Command::new("qrencode")
            .args(["-t", "PNG", "-s", "6", "-m", "2", "-o", "-", "--", &link])
            .output()
            .ok()
            .filter(|s| s.status.success())
            .map(|s| base64::engine::general_purpose::STANDARD.encode(s.stdout));
        Ok(
            json!({"codigo": texto, "segundos": VALE_O_CODIGO.as_secs(), "link": link,
                  "qr": qr, "enderecos": ips, "porta": v["porta"], "digital": v["digital"]}),
        )
    }

    pub fn revogar(&self, id: u64) -> Resultado<Value> {
        {
            let mut i = self.interno();
            i.guardado.aparelhos.retain(|a| a.id != id);
            self.salvar(&i.guardado)?;
        }
        Ok(self.ver())
    }

    // O que o celular pede.

    fn trocar_codigo(&self, codigo: &str, nome: &str) -> Resultado<String> {
        let chave = Token::gerar().map_err(|_| falhou("criar a chave"))?;
        let recusado = || Erro::invalido("Código errado ou vencido. Peça outro no computador.");
        let mut i = self.interno();
        if !i.guardado.ligado {
            return Err(recusado());
        }
        let Some(c) = i.codigo.as_mut() else {
            return Err(recusado());
        };
        if Instant::now() > c.vence {
            i.codigo = None;
            return Err(recusado());
        }
        if !c.texto.eq_ignore_ascii_case(codigo.trim()) {
            c.erros += 1;
            if c.erros >= ERROS_MAXIMO {
                i.codigo = None;
            }
            return Err(recusado());
        }
        i.codigo = None;
        if i.guardado.aparelhos.len() >= APARELHOS_MAXIMO {
            return Err(Erro::conflito(
                "Já há muitos celulares. Tire um no computador.",
            ));
        }
        i.guardado.proximo += 1;
        let nome: String = nome.chars().filter(|c| !c.is_control()).take(40).collect();
        let aparelho = Aparelho {
            id: i.guardado.proximo,
            nome: if nome.trim().is_empty() {
                "Celular".to_owned()
            } else {
                nome
            },
            resumo: resumo(chave.expor().as_bytes()),
            criado: agora(),
            visto: agora(),
        };
        i.guardado.aparelhos.push(aparelho);
        self.salvar(&i.guardado)?;
        Ok(chave.expor().to_owned())
    }

    /// A chave é de um celular pareado, e a porta está ligada?
    fn conhecido(&self, pedido: &Request) -> bool {
        // Um navegador manda `Origin`: o aplicativo não.
        if pedido.headers().contains_key(header::ORIGIN) {
            return false;
        }
        let Some(chave) = pedido
            .headers()
            .get(header::AUTHORIZATION)
            .and_then(|v| v.to_str().ok())
            .and_then(|v| v.strip_prefix("Bearer "))
        else {
            return false;
        };
        let procurado = resumo(chave.as_bytes());
        let mut i = self.interno();
        if !i.guardado.ligado {
            return false;
        }
        let Some(a) = i
            .guardado
            .aparelhos
            .iter_mut()
            .find(|a| a.resumo == procurado)
        else {
            return false;
        };
        a.visto = agora();
        true
    }

    /// A chave ainda vale? O vídeo é um pedido que não acaba, e precisa conferir no meio dele.
    fn vale(&self, procurado: &str) -> bool {
        let i = self.interno();
        i.guardado.ligado && i.guardado.aparelhos.iter().any(|a| a.resumo == procurado)
    }
}

/// Com o envio curto, o vídeo não se acumula no caminho quando a rede engasga.
fn escutar(porta: u16) -> std::io::Result<TcpListener> {
    let soquete = TcpSocket::new_v4()?;
    soquete.set_reuseaddr(true)?;
    soquete.set_send_buffer_size(192 * 1024)?;
    soquete.bind(SocketAddr::from(([0, 0, 0, 0], porta)))?;
    soquete.listen(64)
}

fn numero(s: &str) -> bool {
    !s.is_empty() && s.bytes().all(|b| b.is_ascii_digit())
}

/// A lista do que o celular pode pedir. `Some` traz os campos aceitos no corpo
/// (vazio: sem corpo); `None` é recusado. `#` é um número.
fn permitido(metodo: &Method, caminho: &str) -> Option<&'static [&'static str]> {
    const LISTA: &[(&str, &str, &[&str])] = &[
        ("GET", "/v1/saude", &[]),
        ("GET", "/v1/projetos", &[]),
        ("GET", "/v1/projetos/#", &[]),
        ("GET", "/v1/projetos/#/agentes", &[]),
        ("GET", "/v1/projetos/#/sessoes", &[]),
        ("GET", "/v1/projetos/#/missoes", &[]),
        ("GET", "/v1/projetos/#/mudancas", &[]),
        ("GET", "/v1/projetos/#/acoes", &[]),
        ("GET", "/v1/projetos/#/consumo", &[]),
        ("GET", "/v1/projetos/#/resumo", &[]),
        ("GET", "/v1/projetos/#/materiais", &[]),
        ("GET", "/v1/sessoes/#/mensagens", &[]),
        ("GET", "/v1/sessoes/#/execucoes", &[]),
        ("GET", "/v1/mudancas/#", &[]),
        ("GET", "/v1/uso", &[]),
        ("GET", "/v1/modelos", &[]),
        ("GET", "/v1/fila", &[]),
        ("GET", "/v1/ajustes", &[]),
        ("GET", "/v1/aprovacoes", &[]),
        ("POST", "/v1/projetos/#/sessoes", &["titulo", "agente_id"]),
        ("POST", "/v1/sessoes/#/mensagens", &["texto"]),
        ("POST", "/v1/projetos/#/missoes", &["pedido", "entrevista"]),
        ("POST", "/v1/execucoes/#/parar", &[]),
        ("POST", "/v1/missoes/#/parar", &[]),
        ("POST", "/v1/fila/parar", &[]),
        (
            "PATCH",
            "/v1/agentes/#",
            &["nome", "papel", "modelo", "esforco"],
        ),
        (
            "PATCH",
            "/v1/ajustes",
            &[
                "paralelos",
                "simultaneos",
                "turnos_max",
                "economico",
                "economico_em",
                "plano_b",
                "avisos",
                "noite_de",
                "noite_ate",
            ],
        ),
    ];
    let partes: Vec<&str> = caminho.split('/').collect();
    LISTA
        .iter()
        .find(|(m, modelo, _)| {
            let m_partes: Vec<&str> = modelo.split('/').collect();
            *m == metodo.as_str()
                && m_partes.len() == partes.len()
                && m_partes
                    .iter()
                    .zip(&partes)
                    .all(|(a, b)| if *a == "#" { numero(b) } else { a == b })
        })
        .map(|(_, _, campos)| *campos)
}

fn recusar(codigo: StatusCode, mensagem: &str) -> Response {
    (codigo, Json(json!({"erro": {"mensagem": mensagem}}))).into_response()
}

/// Tudo o que não é pareamento nem anexo passa aqui: chave, lista e campos, e só então o programa.
async fn porteiro(State(c): State<Arc<Celular>>, pedido: Request) -> Response {
    if !c.conhecido(&pedido) {
        return recusar(
            StatusCode::UNAUTHORIZED,
            "Este celular não está pareado. Pareie de novo no computador.",
        );
    }
    let Some(campos) = permitido(pedido.method(), pedido.uri().path()) else {
        return recusar(
            StatusCode::FORBIDDEN,
            "Isso só dá para fazer no computador.",
        );
    };
    let (partes, corpo) = pedido.into_parts();
    let Ok(corpo) = to_bytes(corpo, CORPO_MAXIMO).await else {
        return recusar(StatusCode::PAYLOAD_TOO_LARGE, "O pedido é grande demais.");
    };
    if !corpo.is_empty() {
        let so_o_permitido = serde_json::from_slice::<serde_json::Map<String, Value>>(&corpo)
            .is_ok_and(|m| m.keys().all(|k| campos.contains(&k.as_str())));
        if !so_o_permitido {
            return recusar(
                StatusCode::FORBIDDEN,
                "Isso só dá para mudar no computador.",
            );
        }
    }
    let Some(rotas) = c.rotas.get().cloned() else {
        return recusar(StatusCode::SERVICE_UNAVAILABLE, "O programa está abrindo.");
    };
    match rotas
        .oneshot(Request::from_parts(partes, Body::from(corpo)))
        .await
    {
        Ok(r) => r,
        Err(nunca) => match nunca {},
    }
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Pareamento {
    codigo: String,
    #[serde(default)]
    nome: String,
}

async fn parear(State(c): State<Arc<Celular>>, Json(p): Json<Pareamento>) -> Response {
    match c.trocar_codigo(&p.codigo, &p.nome) {
        Ok(chave) => Json(json!({"chave": chave})).into_response(),
        Err(e) => {
            // Adivinhar fica lento.
            tokio::time::sleep(Duration::from_millis(600)).await;
            e.into_response()
        }
    }
}

/// O vídeo da mini câmera, num corpo que não acaba: cada pacote é o tamanho (4 bytes) e o quadro.
/// Sem quadro novo em um segundo, vai um pacote vazio, para o celular saber que está ligado.
async fn camera(State(c): State<Arc<Celular>>, pedido: Request) -> Response {
    if !c.conhecido(&pedido) {
        return recusar(StatusCode::UNAUTHORIZED, "Este celular não está pareado.");
    }
    let chave = pedido
        .headers()
        .get(header::AUTHORIZATION)
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.strip_prefix("Bearer "))
        .map(|v| resumo(v.as_bytes()))
        .unwrap_or_default();
    let Some(quem) = c.filme.assistir() else {
        return recusar(
            StatusCode::TOO_MANY_REQUESTS,
            "Já há celulares demais assistindo.",
        );
    };
    let (envio, chegada) = mpsc::channel(1);
    tokio::spawn(transmitir(quem, c, chave, envio));
    let pacotes = futures_util::stream::unfold(chegada, |mut chegada| async {
        let pacote = chegada.recv().await?;
        Some((Ok::<_, std::convert::Infallible>(pacote), chegada))
    });
    (
        [(header::CONTENT_TYPE, "application/octet-stream")],
        Body::from_stream(pacotes),
    )
        .into_response()
}

/// Quem conta como espectador é esta tarefa, e não a ligação: um celular que sumiu da rede
/// deixa de ler, e em poucos segundos o notebook para de filmar para ele.
async fn transmitir(
    mut quem: Espectador,
    c: Arc<Celular>,
    chave: String,
    envio: mpsc::Sender<Bytes>,
) {
    loop {
        let novo = timeout(Duration::from_secs(1), quem.quadros.changed()).await;
        // Celular retirado ou porta desligada: o vídeo acaba na hora.
        if !c.vale(&chave) {
            break;
        }
        let quadro = match novo {
            Ok(Ok(())) => quem.quadros.borrow_and_update().clone(),
            Ok(Err(_)) => break,
            Err(_) => Bytes::new(),
        };
        let mut pacote = Vec::with_capacity(4 + quadro.len());
        pacote.extend_from_slice(&(quadro.len() as u32).to_le_bytes());
        pacote.extend_from_slice(&quadro);
        let foi = timeout(PARADO_NO_MAXIMO, envio.send(Bytes::from(pacote))).await;
        if !matches!(foi, Ok(Ok(()))) {
            break;
        }
    }
}

#[derive(Deserialize)]
struct Nome {
    nome: String,
}

/// Só o nome, sem pasta nenhuma: o arquivo vai sempre para a pasta do programa.
fn nome_limpo(nome: &str) -> String {
    let base = nome.rsplit(['/', '\\']).next().unwrap_or_default();
    let limpo: String = base
        .chars()
        .filter(|c| c.is_alphanumeric() || " ._-()".contains(*c))
        .collect();
    let limpo = limpo.trim().trim_start_matches('.');
    // Guarda o fim do nome, onde fica a extensão.
    let sobra = limpo.chars().count().saturating_sub(80);
    let limpo: String = limpo.chars().skip(sobra).collect();
    if limpo.is_empty() {
        "arquivo".to_owned()
    } else {
        limpo
    }
}

async fn anexo(
    State(c): State<Arc<Celular>>,
    Caminho(sala): Caminho<i64>,
    Query(q): Query<Nome>,
    pedido: Request,
) -> Response {
    if !c.conhecido(&pedido) {
        return recusar(StatusCode::UNAUTHORIZED, "Este celular não está pareado.");
    }
    let Ok(dados) = to_bytes(pedido.into_body(), ANEXO_MAXIMO).await else {
        return recusar(
            StatusCode::PAYLOAD_TOO_LARGE,
            "O arquivo passa de 25 MB. Mande pelo computador.",
        );
    };
    let pasta = c.pasta.join("anexos").join(agora().to_string());
    let destino = pasta.join(nome_limpo(&q.nome));
    let escrito = fs::create_dir_all(&pasta).and_then(|()| gravar(&destino, &dados));
    if escrito.is_err() {
        return falhou("guardar o arquivo").into_response();
    }
    let novo = NovoMaterial::de_arquivo(destino.to_string_lossy().into_owned());
    match materiais::adicionar(c.motor.clone(), sala, novo).await {
        Ok(m) => (StatusCode::CREATED, Json(m)).into_response(),
        Err(e) => {
            let _ = fs::remove_file(&destino);
            e.into_response()
        }
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn so_o_que_esta_na_lista() {
        let pode = |m: Method, c: &str| permitido(&m, c).is_some();
        assert!(pode(Method::GET, "/v1/projetos/3/mudancas"));
        assert!(!pode(Method::GET, "/v1/projetos/3x/mudancas"));
        assert!(!pode(Method::GET, "/v1/projetos/%33"));
        assert!(!pode(Method::GET, "/v1/cofres"));
        assert!(!pode(Method::POST, "/v1/aprovacoes/1"));
        assert!(!pode(Method::DELETE, "/v1/agentes/1"));
        assert!(!pode(Method::POST, "/mcp"));
        let ajustes = permitido(&Method::PATCH, "/v1/ajustes").unwrap_or_default();
        assert!(!ajustes.contains(&"acesso_total"));
    }

    #[test]
    fn nome_de_anexo_nao_sai_da_pasta() {
        assert_eq!(nome_limpo("../../.bashrc"), "bashrc");
        assert_eq!(nome_limpo("a/b\\foto 1.png"), "foto 1.png");
        assert_eq!(nome_limpo("..."), "arquivo");
    }
}
