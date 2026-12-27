//! Versões novas do programa, procuradas nas pastas dele. Nada vem da internet.
//!
//! Cada versão fica na sua pasta, e o atalho `atual` diz qual abre. A nova só vira a
//! atual depois de uma cópia de segurança e de um ensaio sobre uma cópia do banco.
use crate::{
    backup, contas,
    erro::{Erro, Resultado},
};
use rusqlite::{Connection, OpenFlags};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{
    fs::{self, DirBuilder},
    os::unix::fs::{DirBuilderExt, MetadataExt, PermissionsExt, symlink},
    path::{Path, PathBuf},
    process::Stdio,
    time::{Duration, Instant},
};
use tokio::{process::Command, time::timeout};

pub const VERSAO: &str = env!("CARGO_PKG_VERSION");
/// Onde o usuário põe as versões, dentro da pasta do programa.
const PASTAS: &[&str] = &[
    "versoes do Pocket Team",
    "atualizacoes",
    "versoes do MY EQUIP IA",
];
const INSTALADO: &str = "instalado";
const ATUAL: &str = "atual";
const PACOTE: &str = "programa.tar.zst";
const DADOS: &str = "versao.json";
const MOTOR: &str = "equipe-claudiod";
const PRAZO_DO_ENSAIO: Duration = Duration::from_secs(120);

/// A pasta do programa. Só o `abrir.sh` de lá diz qual é: rodando do código, não há o que atualizar.
pub fn raiz() -> Option<PathBuf> {
    let p = PathBuf::from(std::env::var_os("EQUIPE_CLAUDIO_RAIZ")?);
    p.canonicalize().ok().filter(|p| p.is_dir())
}

/// Um agente não pode plantar uma versão nem mexer na instalada.
pub fn protegidas() -> Vec<PathBuf> {
    let Some(r) = raiz() else { return Vec::new() };
    let itens = PASTAS.iter().chain(&[INSTALADO, ATUAL, "abrir.sh"]);
    itens.map(|n| r.join(n)).collect()
}

/// O que outro usuário do computador conseguiria trocar.
pub fn de_outros(raiz: &Path) -> Vec<PathBuf> {
    let mut l = vec![raiz.to_owned(), raiz.join("abrir.sh"), raiz.join(INSTALADO)];
    for pasta in PASTAS {
        let p = raiz.join(pasta);
        for i in fs::read_dir(&p).into_iter().flatten().flatten() {
            l.extend([i.path(), i.path().join(DADOS), i.path().join(PACOTE)]);
        }
        l.push(p);
    }
    for i in fs::read_dir(raiz.join(INSTALADO))
        .into_iter()
        .flatten()
        .flatten()
    {
        l.push(i.path());
    }
    l.retain(|p| aberto_a_outros(p));
    l
}

fn aberto_a_outros(p: &Path) -> bool {
    fs::symlink_metadata(p).is_ok_and(|m| {
        !m.is_symlink()
            && (m.permissions().mode() & 0o002 != 0
                || (m.permissions().mode() & 0o020 != 0
                    && m.gid() != rustix::process::getgid().as_raw())
                || m.uid() != rustix::process::getuid().as_raw())
    })
}

/// "1.0.10" vira números, para ficar depois de "1.0.9".
fn numeros(v: &str) -> Option<[u32; 3]> {
    let mut partes = v.split('.');
    let mut n = || {
        let p = partes.next()?;
        let limpo = p.len() <= 6 && (p == "0" || !p.starts_with('0'));
        (limpo && p.bytes().all(|b| b.is_ascii_digit())).then(|| p.parse().ok())?
    };
    let r = [n()?, n()?, n()?];
    partes.next().is_none().then_some(r)
}

#[derive(Deserialize)]
struct Ficha {
    versao: String,
    #[serde(default)]
    data: String,
    #[serde(default)]
    novidades: Vec<String>,
    sha256: String,
}

#[derive(Serialize, Clone)]
pub struct Versao {
    versao: String,
    data: String,
    novidades: Vec<String>,
    tamanho_bytes: u64,
    /// Em qual das pastas está.
    pasta: String,
    #[serde(skip)]
    onde: PathBuf,
    #[serde(skip)]
    sha256: String,
}

fn ler(onde: &Path, pasta: &str) -> Result<Versao, &'static str> {
    if [onde, &onde.join(DADOS), &onde.join(PACOTE)]
        .iter()
        .any(|p| aberto_a_outros(p))
    {
        return Err("Outro usuário deste computador pode ter mexido nela. Arrume em Proteção.");
    }
    let texto = fs::read_to_string(onde.join(DADOS)).map_err(|_| "Falta o arquivo versao.json.")?;
    let f: Ficha =
        serde_json::from_str(&texto).map_err(|_| "O arquivo versao.json não está completo.")?;
    numeros(&f.versao).ok_or("O número da versão não é do tipo 1.0.2.")?;
    let tamanho = fs::metadata(onde.join(PACOTE)).map_err(|_| "Falta o arquivo do programa.")?;
    Ok(Versao {
        versao: f.versao,
        data: f.data.chars().take(20).collect(),
        novidades: f
            .novidades
            .iter()
            .take(30)
            .map(|n| n.chars().take(300).collect())
            .collect(),
        tamanho_bytes: tamanho.len(),
        pasta: pasta.into(),
        onde: onde.into(),
        sha256: f.sha256.to_lowercase(),
    })
}

/// Tudo o que há nas pastas, da mais nova para a mais antiga, e o que não serve.
fn procurar(raiz: &Path) -> (Vec<Versao>, Vec<Value>) {
    let (mut boas, mut ruins) = (Vec::<Versao>::new(), Vec::new());
    for pasta in PASTAS {
        for i in fs::read_dir(raiz.join(pasta))
            .into_iter()
            .flatten()
            .flatten()
        {
            let nome = i.file_name().to_string_lossy().into_owned();
            if nome.starts_with('.') || !i.file_type().is_ok_and(|t| t.is_dir()) {
                continue;
            }
            match ler(&i.path(), pasta) {
                Ok(v) if boas.iter().any(|b| b.versao == v.versao) => {}
                Ok(v) => boas.push(v),
                Err(motivo) => {
                    ruins.push(json!({"nome": nome, "pasta": pasta, "motivo": motivo}));
                }
            }
        }
    }
    boas.sort_by_key(|v| std::cmp::Reverse(numeros(&v.versao)));
    (boas, ruins)
}

pub fn ver() -> Value {
    let Some(raiz) = raiz() else {
        return json!({"atual": VERSAO, "pasta": null, "nova": null, "versoes": [], "recusadas": []});
    };
    let (versoes, recusadas) = procurar(&raiz);
    let nova = versoes
        .first()
        .filter(|v| numeros(&v.versao) > numeros(VERSAO));
    let pastas: Vec<_> = PASTAS.iter().filter(|p| raiz.join(p).is_dir()).collect();
    json!({"atual": VERSAO, "pasta": raiz, "pastas": pastas, "nova": nova, "versoes": versoes, "recusadas": recusadas})
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Instalar {
    versao: String,
}

/// Some junto com o que estiver dentro, mesmo se algo falhar no meio.
struct Provisoria(PathBuf);

impl Provisoria {
    fn nova(p: PathBuf) -> std::io::Result<Self> {
        if p.exists() {
            fs::remove_dir_all(&p)?;
        }
        DirBuilder::new().recursive(true).mode(0o700).create(&p)?;
        Ok(Self(p))
    }
}

impl Drop for Provisoria {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

fn estragado() -> Erro {
    Erro::conflito("O arquivo desta versão está com defeito ou foi alterado. Copie de novo.")
}

/// Só arquivos e pastas comuns: um atalho levaria para fora.
fn so_comuns(raiz: &Path) -> std::io::Result<bool> {
    let mut pastas = vec![raiz.to_owned()];
    while let Some(p) = pastas.pop() {
        for i in fs::read_dir(p)? {
            let i = i?;
            let t = i.file_type()?;
            if t.is_dir() {
                pastas.push(i.path());
            } else if !t.is_file() {
                return Ok(false);
            }
        }
    }
    Ok(true)
}

/// Copia, confere e abre o pacote. Devolve a pasta provisória com o programa dentro.
async fn abrir_pacote(v: &Versao, instalado: &Path) -> Resultado<Provisoria> {
    let meio = Provisoria::nova(instalado.join(format!(".{}.parcial", v.versao)))?;
    let pacote = meio.0.join(PACOTE);
    // Confere a cópia, e não o original, que alguém poderia trocar no meio.
    let (de, para) = (v.onde.join(PACOTE), pacote.clone());
    tokio::task::spawn_blocking(move || fs::copy(de, para))
        .await
        .map_err(Erro::interno)??;
    let s = Command::new("sha256sum").arg(&pacote).output().await?;
    let soma = String::from_utf8_lossy(&s.stdout);
    if !s.status.success() || soma.trim_start_matches('\\').get(..64) != Some(v.sha256.as_str()) {
        return Err(estragado());
    }
    let programa = meio.0.join("programa");
    fs::create_dir(&programa)?;
    let certo = Command::new("tar")
        .args(["--zstd", "--no-same-owner", "-xf"])
        .arg(&pacote)
        .arg("-C")
        .arg(&programa)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .await?
        .success();
    let completo = programa.join(MOTOR).is_file() && programa.join("godot/abrir.sh").is_file();
    if !certo || !completo || !so_comuns(&programa)? {
        return Err(estragado());
    }
    Ok(meio)
}

fn contar(banco: &Path) -> rusqlite::Result<[i64; 4]> {
    let c = Connection::open_with_flags(banco, OpenFlags::SQLITE_OPEN_READ_ONLY)?;
    let mut r = [0; 4];
    for (n, tabela) in r
        .iter_mut()
        .zip(["projetos", "agentes", "sessoes", "mensagens"])
    {
        *n = c.query_row(&format!("SELECT count(*) FROM {tabela}"), [], |l| l.get(0))?;
    }
    Ok(r)
}

/// Um comando da versão nova que só enxerga pastas de mentira.
fn isolado(programa: &Path, sala: &Path) -> Command {
    let mut c = Command::new(programa);
    c.env("EQUIPE_CLAUDIO_RUNTIME_DIR", sala)
        .env("EQUIPE_CLAUDIO_DATA_DIR", sala.join("dados"))
        .env("CLAUDE_CONFIG_DIR", sala.join("claude"))
        .env("EQUIPE_CLAUDIO_OPENROUTER_URL", "http://127.0.0.1:9")
        .env_remove("EQUIPE_CLAUDIO_RAIZ")
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .kill_on_drop(true);
    for n in [
        "CLAUDE_BIN",
        "SECRET_TOOL",
        "AVISAR",
        "ABRIR",
        "ACORDADO",
        "LIXEIRA",
        "ANTIVIRUS",
        "IAS",
    ] {
        c.env(format!("EQUIPE_CLAUDIO_{n}"), "/bin/false");
    }
    c
}

/// Abre a versão nova com uma cópia do banco: ela tem de subir, dizer o número certo e
/// manter tudo. O banco de verdade não é tocado.
async fn ensaiar(programa: &Path, versao: &str, copia: &Path, dados: &Path) -> Resultado<()> {
    let nao = |porque: &str| {
        Erro::conflito(format!(
            "A versão {versao} não passou no ensaio: {porque}. Nada mudou no seu programa."
        ))
    };
    let sala = Provisoria::nova(dados.join("ensaio"))?;
    fs::create_dir(sala.0.join("dados"))?;
    let banco = sala.0.join("dados/equipe.db");
    fs::copy(copia.join(backup::BANCO), &banco)?;
    // Nem a cópia pode pôr a equipe para trabalhar.
    contas::exigir(&sala.0.join("dados"))?;
    let antes = contar(&banco)?;
    let mut filho = isolado(&programa.join(MOTOR), &sala.0)
        .spawn()
        .map_err(|_| nao("o programa não abriu"))?;
    let limite = Instant::now() + PRAZO_DO_ENSAIO;
    let conexao = loop {
        let lida = fs::read(sala.0.join("conexao.json"))
            .ok()
            .and_then(|b| serde_json::from_slice::<crate::conexao::DadosConexao>(&b).ok());
        if let Some(c) = lida {
            break c;
        }
        if filho.try_wait()?.is_some() || Instant::now() > limite {
            return Err(nao("o programa não abriu com os seus dados"));
        }
        tokio::time::sleep(Duration::from_millis(50)).await;
    };
    if let Some(p) = filho
        .id()
        .and_then(|p| rustix::process::Pid::from_raw(p as i32))
    {
        let _ = rustix::process::kill_process(p, rustix::process::Signal::TERM);
    }
    if timeout(Duration::from_secs(15), filho.wait())
        .await
        .is_err()
    {
        return Err(nao("o programa não fechou direito"));
    }
    if conexao.versao != versao {
        return Err(nao("o número de dentro é outro"));
    }
    if !backup::integro(&banco) || contar(&banco)? != antes {
        return Err(nao("ela perderia parte dos seus dados"));
    }
    // A janela lê os desenhos na primeira vez; se faltar um arquivo, aparece agora.
    let mut janela = isolado(&programa.join("godot/abrir.sh"), &sala.0);
    janela.args(["--headless", "--import"]);
    let saida = timeout(
        PRAZO_DO_ENSAIO,
        janela
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .output(),
    )
    .await
    .map_err(|_| nao("a janela não respondeu"))??;
    let texto = [saida.stdout, saida.stderr].concat();
    let texto = String::from_utf8_lossy(&texto);
    if !saida.status.success() || texto.contains("Parse Error") || texto.contains("SCRIPT ERROR") {
        return Err(nao("a janela tem um defeito"));
    }
    Ok(())
}

fn apontar(raiz: &Path, versao: &str) -> std::io::Result<()> {
    let novo = raiz.join(".atual-novo");
    let _ = fs::remove_file(&novo);
    symlink(Path::new(INSTALADO).join(versao), &novo)?;
    fs::rename(novo, raiz.join(ATUAL))
}

/// O que será instalado, se ainda estiver lá e for mais novo.
pub fn escolhida(i: &Instalar) -> Resultado<(PathBuf, Versao)> {
    let raiz = raiz().ok_or_else(|| {
        Erro::conflito("Abra o programa pelo abrir.sh da pasta dele para poder atualizar.")
    })?;
    let v = procurar(&raiz)
        .0
        .into_iter()
        .find(|v| v.versao == i.versao)
        .ok_or_else(|| Erro::nao_encontrado("Essa versão não está mais na pasta."))?;
    if numeros(&v.versao) <= numeros(VERSAO) {
        return Err(Erro::conflito("Você já usa esta versão ou uma mais nova."));
    }
    Ok((raiz, v))
}

/// Depois da cópia de segurança em `copia`. Se algo falhar, a versão de hoje continua a atual.
pub async fn instalar(
    raiz: &Path,
    v: &Versao,
    copia: &Path,
    dados: &Path,
    passo: impl Fn(&str),
) -> Resultado<()> {
    let instalado = raiz.join(INSTALADO);
    fs::create_dir_all(&instalado)?;
    passo("Conferindo o arquivo da versão nova");
    let meio = abrir_pacote(v, &instalado).await?;
    let programa = meio.0.join("programa");
    passo("Ensaiando com uma cópia dos seus dados");
    ensaiar(&programa, &v.versao, copia, dados).await?;
    passo("Trocando de versão");
    let destino = instalado.join(&v.versao);
    if destino.exists() {
        // Sobra de uma tentativa ou de uma volta: a que está em uso nunca chega aqui.
        fs::remove_dir_all(&destino)?;
    }
    fs::rename(&programa, &destino)?;
    // Para o `abrir.sh --voltar`: a versão de antes e a cópia que ela sabe ler.
    fs::write(
        instalado.join("voltar"),
        format!("{VERSAO}\n{}\n", copia.display()),
    )?;
    contas::exigir(dados)?;
    if let Err(e) = apontar(raiz, &v.versao) {
        let _ = contas::dispensar(dados);
        return Err(e.into());
    }
    Ok(())
}

#[cfg(test)]
mod testes {
    use super::numeros;

    #[test]
    fn compara_versoes_por_numero() {
        assert!(numeros("1.0.10") > numeros("1.0.9"));
        assert!(numeros("2.0.0") > numeros("1.99.99"));
        for ruim in [
            "", "1", "1.0", "1.0.1.1", "1.0.x", "../..", "1.0.-1", "01.0.1", "1.0.1 ",
        ] {
            assert_eq!(numeros(ruim), None, "{ruim}");
        }
    }
}
