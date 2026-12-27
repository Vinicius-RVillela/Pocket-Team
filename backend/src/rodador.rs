//! Abre o site ou servidor que a equipe fez, para o usuário ver no navegador.
//!
//! O comando é do usuário, mas o código é dos agentes: roda no mesmo isolamento
//! dos testes, sem a pasta pessoal, só que com rede. Um por sala; nada sobra
//! quando a sala, o programa ou o próprio comando acaba.
use crate::{
    banco::{self, Banco},
    erro::{Erro, Resultado},
    eventos::Eventos,
    testador::{encerrar, fim_de, isolar, limpar},
};
use regex::Regex;
use serde_json::{Value, json};
use std::{
    collections::HashMap,
    path::Path,
    sync::{Arc, LazyLock, Mutex, MutexGuard},
    time::Duration,
};
use tokio::{
    io::{AsyncRead, AsyncReadExt},
    process::Child,
    sync::{mpsc, watch},
    time::{Instant, sleep, timeout},
};

const SAIDA_MAXIMA: usize = 30_000;
/// A janela não precisa redesenhar a cada linha.
const RITMO: Duration = Duration::from_millis(400);

static ENDERECO: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)\b(https?)://(localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1?\])(:\d{2,5})?(/[\w./-]*)?(?:[^\w.:-]|\.?(?:\s|$))",
    )
    .expect("válida")
});
static PORTA: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"(?i)\b(?:port|porta)\b\D{0,4}(\d{4,5})\b").expect("válida"));

#[derive(Clone, Default)]
struct Rodada {
    vez: u64,
    /// rodando, parado ou caiu.
    estado: &'static str,
    saida: Vec<u8>,
    url: Option<String>,
    codigo: Option<i32>,
}

#[derive(Default)]
struct Salas {
    vez: u64,
    rodadas: HashMap<i64, Rodada>,
    parar: HashMap<i64, watch::Sender<bool>>,
}

pub struct Rodador {
    banco: Banco,
    eventos: Arc<Eventos>,
    salas: Mutex<Salas>,
}

/// O endereço local que o programa disse, já em um formato que o navegador abre.
fn endereco(saida: &str) -> Option<String> {
    if let Some(c) = ENDERECO.captures(saida) {
        let porta = c.get(3).map_or("", |p| p.as_str());
        let caminho = c.get(4).map_or("/", |p| p.as_str());
        return Some(format!(
            "{}://localhost{porta}{caminho}",
            c[1].to_lowercase()
        ));
    }
    let porta: u16 = PORTA.captures(saida)?[1].parse().ok()?;
    Some(format!("http://localhost:{porta}/"))
}

pub fn sugestoes(pasta: &Path) -> Vec<String> {
    let texto = |n: &str| std::fs::read_to_string(pasta.join(n)).unwrap_or_default();
    let mut r = Vec::new();
    if let Ok(p) = serde_json::from_str::<Value>(&texto("package.json")) {
        for s in ["dev", "start", "serve", "preview"] {
            if p["scripts"][s].is_string() {
                r.push(format!("npm run {s}"));
            }
        }
    }
    if pasta.join("manage.py").is_file() {
        r.push("python3 manage.py runserver".into());
    }
    for n in ["app.py", "main.py", "server.py", "servidor.py"] {
        let t = texto(n);
        if t.contains("fastapi") || t.contains("FastAPI") {
            r.push(format!(
                "python3 -m uvicorn {}:app",
                n.trim_end_matches(".py")
            ));
        } else if [
            "flask",
            "Flask",
            "http.server",
            "socketserver",
            "aiohttp",
            "bottle",
        ]
        .iter()
        .any(|b| t.contains(b))
        {
            r.push(format!("python3 {n}"));
        }
    }
    if pasta.join("index.php").is_file() {
        r.push("php -S 127.0.0.1:8000".into());
    }
    let rust = texto("Cargo.toml");
    if ["axum", "actix-web", "rocket", "warp"]
        .iter()
        .any(|b| rust.contains(b))
    {
        r.push("cargo run".into());
    }
    for (n, c) in [
        ("index.html", "python3 -m http.server 8000 --bind 127.0.0.1"),
        (
            "public/index.html",
            "python3 -m http.server 8000 --bind 127.0.0.1 --directory public",
        ),
        (
            "dist/index.html",
            "python3 -m http.server 8000 --bind 127.0.0.1 --directory dist",
        ),
    ] {
        if pasta.join(n).is_file() {
            r.push(c.into());
        }
    }
    r
}

async fn escutar(mut de: impl AsyncRead + Unpin, para: mpsc::Sender<Vec<u8>>) {
    let mut bloco = [0; 8192];
    while let Ok(n @ 1..) = de.read(&mut bloco).await {
        if para.send(bloco[..n].to_vec()).await.is_err() {
            break;
        }
    }
}

impl Rodador {
    pub fn novo(banco: Banco, eventos: Arc<Eventos>) -> Self {
        Self {
            banco,
            eventos,
            salas: Mutex::default(),
        }
    }

    fn salas(&self) -> MutexGuard<'_, Salas> {
        self.salas.lock().unwrap_or_else(|e| e.into_inner())
    }

    fn avisar(&self, projeto: i64) {
        self.eventos
            .publicar(json!({"tipo": "rodar", "projeto_id": projeto}));
    }

    pub fn ha_algum(&self) -> bool {
        !self.salas().parar.is_empty()
    }

    pub async fn ver(&self, projeto: i64) -> Resultado<Value> {
        let (comando, pasta) = self
            .banco
            .usar(move |c| {
                Ok((
                    banco::rodar_comando(c, projeto)?,
                    banco::pasta_da_sala(c, projeto)?,
                ))
            })
            .await?;
        let ideias = match pasta {
            Some(p) => tokio::task::spawn_blocking(move || sugestoes(&p))
                .await
                .map_err(Erro::interno)?,
            None => Vec::new(),
        };
        let r = self
            .salas()
            .rodadas
            .get(&projeto)
            .cloned()
            .unwrap_or(Rodada {
                estado: "parado",
                ..Default::default()
            });
        Ok(
            json!({"comando": comando, "sugestoes": ideias, "estado": r.estado, "url": r.url,
            "codigo": r.codigo, "saida": fim_de(&limpar(&String::from_utf8_lossy(&r.saida)), SAIDA_MAXIMA)}),
        )
    }

    pub async fn comecar(self: &Arc<Self>, projeto: i64) -> Resultado<()> {
        let (comando, pasta) = self
            .banco
            .usar(move |c| {
                Ok((
                    banco::rodar_comando(c, projeto)?,
                    banco::pasta_da_sala(c, projeto)?,
                ))
            })
            .await?;
        let pasta =
            pasta.ok_or_else(|| Erro::conflito("Escolha a pasta da sala em Personalizar."))?;
        if comando.is_empty() {
            return Err(Erro::conflito("Diga antes qual comando abre este projeto."));
        }
        let (aviso, parar) = watch::channel(false);
        let vez = {
            let mut s = self.salas();
            if s.parar.contains_key(&projeto) {
                return Err(Erro::conflito("O projeto já está aberto."));
            }
            s.vez += 1;
            let vez = s.vez;
            s.parar.insert(projeto, aviso);
            s.rodadas.insert(
                projeto,
                Rodada {
                    vez,
                    estado: "rodando",
                    ..Default::default()
                },
            );
            vez
        };
        // A linha vazia do começo avisa que o isolamento está de pé.
        let filho = isolar(&pasta, &format!("exec 2>&1\necho\n{comando}"), true)
            .and_then(|mut c| c.spawn().map_err(Into::into));
        let filho = match filho {
            Ok(f) => f,
            Err(e) => {
                let mut s = self.salas();
                s.parar.remove(&projeto);
                s.rodadas.remove(&projeto);
                return Err(e);
            }
        };
        self.avisar(projeto);
        let eu = self.clone();
        tokio::spawn(async move { eu.acompanhar(projeto, vez, filho, parar).await });
        Ok(())
    }

    async fn acompanhar(
        &self,
        projeto: i64,
        vez: u64,
        mut filho: Child,
        mut parar: watch::Receiver<bool>,
    ) {
        let (envio, mut chegada) = mpsc::channel(16);
        if let Some(s) = filho.stdout.take() {
            tokio::spawn(escutar(s, envio.clone()));
        }
        if let Some(s) = filho.stderr.take() {
            tokio::spawn(escutar(s, envio));
        }
        let (mut visto, mut sujo) = (Instant::now(), false);
        let (mut comecou, mut fechou) = (false, false);
        let codigo = loop {
            tokio::select! {
                r = parar.changed() => {
                    if !comecou && r.is_ok() {
                        // Encerrado enquanto monta, o isolamento deixaria o de dentro para trás.
                        let _ = timeout(Duration::from_secs(5), chegada.recv()).await;
                    }
                    encerrar(&mut filho).await;
                    break None;
                }
                r = filho.wait() => break r.ok().and_then(|s| s.code()).or(Some(-1)),
                b = chegada.recv(), if !fechou => match b {
                    Some(b) => {
                        comecou = true;
                        self.anotar(projeto, &b);
                        sujo = true;
                    }
                    None => fechou = true,
                },
                () = sleep(RITMO.saturating_sub(visto.elapsed())), if sujo => {}
            }
            if sujo && visto.elapsed() >= RITMO {
                self.avisar(projeto);
                (visto, sujo) = (Instant::now(), false);
            }
        };
        // O fim da saída pode chegar depois do fim do programa.
        while let Ok(Some(b)) = timeout(Duration::from_millis(200), chegada.recv()).await {
            self.anotar(projeto, &b);
        }
        {
            let mut s = self.salas();
            s.parar.remove(&projeto);
            if let Some(r) = s.rodadas.get_mut(&projeto).filter(|r| r.vez == vez) {
                r.estado = if codigo.is_some() { "caiu" } else { "parado" };
                r.codigo = codigo;
                r.url = None;
            }
        }
        self.avisar(projeto);
    }

    fn anotar(&self, projeto: i64, bloco: &[u8]) {
        let mut s = self.salas();
        let Some(r) = s.rodadas.get_mut(&projeto) else {
            return;
        };
        r.saida.extend_from_slice(bloco);
        let excesso = r.saida.len().saturating_sub(2 * SAIDA_MAXIMA);
        r.saida.drain(..excesso);
        if r.url.is_none() {
            r.url = endereco(&limpar(&String::from_utf8_lossy(&r.saida)));
        }
    }

    /// Para e espera acabar mesmo.
    pub async fn parar(&self, projeto: i64) {
        if let Some(p) = self.salas().parar.get(&projeto) {
            p.send_replace(true);
        }
        let limite = Instant::now() + Duration::from_secs(8);
        while self.salas().parar.contains_key(&projeto) && Instant::now() < limite {
            sleep(Duration::from_millis(20)).await;
        }
    }

    pub async fn parar_todos(&self) {
        let abertos: Vec<i64> = self.salas().parar.keys().copied().collect();
        for p in &abertos {
            if let Some(a) = self.salas().parar.get(p) {
                a.send_replace(true);
            }
        }
        for p in abertos {
            self.parar(p).await;
        }
    }

    pub fn url(&self, projeto: i64) -> Resultado<String> {
        self.salas()
            .rodadas
            .get(&projeto)
            .and_then(|r| r.url.clone())
            .ok_or_else(|| Erro::conflito("O projeto ainda não disse em que endereço está."))
    }
}

#[cfg(test)]
mod testes {
    use super::endereco;

    #[test]
    fn acha_o_endereco_local() {
        for (saida, url) in [
            (
                "  ➜  Local:   http://localhost:5173/",
                Some("http://localhost:5173/"),
            ),
            (
                "Running on http://0.0.0.0:5000 (CTRL+C)",
                Some("http://localhost:5000/"),
            ),
            (
                "Serving HTTP on 127.0.0.1 port 8000 (http://127.0.0.1:8000/) ...",
                Some("http://localhost:8000/"),
            ),
            (
                "listening at http://[::]:3000/app",
                Some("http://localhost:3000/app"),
            ),
            (
                "Server listening on port 3000",
                Some("http://localhost:3000/"),
            ),
            ("veja https://exemplo.com:8080/x", None),
            ("http://localhost.mau.com/", None),
            ("importado 2024", None),
        ] {
            assert_eq!(endereco(saida).as_deref(), url, "{saida}");
        }
    }
}
