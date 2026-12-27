//! Entrar de novo nas IAs pagas depois de uma atualização.
//!
//! O login é do Claude Code, não daqui: o programa só pede para ele abrir a entrada
//! oficial num terminal e espera o resultado. Nunca sai da conta nem lê senha ou token,
//! porque isso também derrubaria o Claude Code do resto do computador.
use crate::{
    erro::{Erro, Resultado},
    executor,
    provedor::Ia,
};
use serde_json::{Value, json};
use std::{
    ffi::OsStr,
    fs,
    io::ErrorKind,
    os::unix::fs::PermissionsExt,
    path::{Path, PathBuf},
    process::Stdio,
    time::Duration,
};
use tokio::{process::Command, time::timeout};

/// Na pasta de dados: existe enquanto falta entrar.
const PENDENTE: &str = "login-pendente";
const PRAZO: Duration = Duration::from_secs(15 * 60);
/// Terminais e como cada um recebe o comando e fica aberto até ele acabar.
const TERMINAIS: &[(&str, &[&str])] = &[
    ("konsole", &["--separate", "-e"]),
    ("kitty", &[]),
    ("alacritty", &["-e"]),
    ("foot", &[]),
    ("gnome-terminal", &["--wait", "--"]),
    // As opções abaixo fazem o terminal só terminar quando o comando acaba.
    ("xfce4-terminal", &["--disable-server", "-x"]),
    ("mate-terminal", &["--disable-factory", "-x"]),
    ("xterm", &["-e"]),
];

pub fn exigir(dados: &Path) -> std::io::Result<()> {
    fs::write(dados.join(PENDENTE), "claude\n")
}

pub fn dispensar(dados: &Path) -> std::io::Result<()> {
    match fs::remove_file(dados.join(PENDENTE)) {
        Err(e) if e.kind() != ErrorKind::NotFound => Err(e),
        _ => Ok(()),
    }
}

pub fn pendente(dados: &Path) -> bool {
    dados.join(PENDENTE).exists()
}

/// As IAs pagas que o programa usa. Uma nova entra aqui e segue a mesma regra.
pub fn ver(dados: &Path) -> Value {
    json!([{"id": "claude", "nome": "Claude", "pendente": pendente(dados)}])
}

fn terminal() -> Option<(PathBuf, &'static [&'static str])> {
    if let Some(p) = std::env::var_os("EQUIPE_CLAUDIO_TERMINAL") {
        return Some((p.into(), &[]));
    }
    let caminhos = std::env::var_os("PATH").unwrap_or_default();
    TERMINAIS.iter().find_map(|(nome, args)| {
        std::env::split_paths(&caminhos)
            .map(|p| p.join(nome))
            .find(|p| p.is_file())
            .map(|p| (p, *args))
    })
}

const ROTEIRO: &str = r#"#!/bin/sh
# $1: o claude; $2: onde dizer como terminou.
trap 'echo 1 >"$2"; exit 1' HUP TERM INT
unset ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN CLAUDECODE
echo "Entre na sua conta do Claude. O navegador vai abrir."
echo
"$1" auth login
r=$?
echo $r >"$2"
[ $r = 0 ] && echo "Pronto, pode fechar." && sleep 2 && exit 0
echo "Não deu certo. Volte ao programa e tente de novo."
sleep 5
"#;

const ROTEIRO_DA_IA: &str = r#"#!/bin/sh
# $1: onde dizer como terminou; $2: o nome da IA; o resto: o comando oficial de entrar.
fim=$1; nome=$2; shift 2
trap 'echo 1 >"$fim"; exit 1' HUP TERM INT
unset OPENAI_API_KEY CODEX_API_KEY GEMINI_API_KEY GOOGLE_API_KEY XAI_API_KEY META_API_KEY
echo "Entre na sua conta do $nome. A página oficial vai abrir no navegador."
echo "O Pocket Team não vê a sua senha."
echo
"$@"
r=$?
echo $r >"$fim"
[ $r = 0 ] && echo "Pronto, pode fechar." && sleep 2 && exit 0
echo "Não deu certo. Volte ao programa e tente de novo."
sleep 5
"#;

/// Abre um terminal com o roteiro e espera ele dizer se deu certo.
async fn no_terminal(sessao: &Path, texto: &str, args: &[&OsStr], nome: &str) -> Resultado<()> {
    let (programa, antes) = terminal().ok_or_else(|| {
        Erro::conflito(format!(
            "Nenhum terminal foi encontrado para abrir a entrada do {nome}."
        ))
    })?;
    let (roteiro, fim) = (sessao.join("entrar.sh"), sessao.join("entrar.fim"));
    let _ = fs::remove_file(&fim);
    fs::write(&roteiro, texto)?;
    fs::set_permissions(&roteiro, fs::Permissions::from_mode(0o700))?;
    let mut c = Command::new(programa);
    // Chaves de outros serviços não têm o que fazer ali.
    for (nome, _) in std::env::vars_os() {
        if executor::e_segredo(&nome.to_string_lossy()) {
            c.env_remove(&nome);
        }
    }
    let mut filho = c
        .args(antes)
        .arg(&roteiro)
        .args(args)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .kill_on_drop(true)
        .spawn()
        .map_err(|_| Erro::conflito("O terminal não abriu."))?;
    let espera = async {
        let mut fechou = false;
        loop {
            if let Ok(r) = fs::read_to_string(&fim)
                && !r.trim().is_empty()
            {
                return r.trim() == "0";
            }
            if fechou {
                return false;
            }
            fechou = matches!(filho.try_wait(), Ok(Some(_)) | Err(_));
            // Fechado o terminal, o roteiro ainda pode estar escrevendo.
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    };
    let certo = timeout(PRAZO, espera).await.unwrap_or(false);
    let _ = fs::remove_file(&fim);
    if !certo {
        return Err(desistiu(nome));
    }
    // Deixa a pessoa ler o "Pronto" antes de o terminal fechar sozinho.
    tokio::spawn(async move {
        let _ = timeout(Duration::from_secs(10), filho.wait()).await;
    });
    Ok(())
}

fn desistiu(nome: &str) -> Erro {
    Erro::conflito(format!("A entrada no {nome} não terminou. Tente de novo."))
}

/// A entrada oficial de outra IA. Quem tem um comando para isso confere se deu certo.
pub async fn entrar_na_ia(sessao: &Path, ia: &Ia, programa: &Path) -> Resultado<()> {
    let fim = sessao.join("entrar.fim");
    let mut args = vec![fim.as_os_str(), OsStr::new(ia.nome), programa.as_os_str()];
    args.extend(ia.entrar.iter().map(OsStr::new));
    no_terminal(sessao, ROTEIRO_DA_IA, &args, ia.nome).await?;
    if ia.conferir.is_empty() {
        return Ok(());
    }
    let mut c = Command::new(programa);
    for (nome, _) in std::env::vars_os() {
        if executor::e_segredo(&nome.to_string_lossy()) {
            c.env_remove(&nome);
        }
    }
    let s = c
        .args(ia.conferir)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .kill_on_drop(true)
        .status();
    let s = timeout(Duration::from_secs(30), s)
        .await
        .map_err(|_| desistiu(ia.nome))??;
    if s.success() {
        Ok(())
    } else {
        Err(desistiu(ia.nome))
    }
}

/// Abre a entrada oficial do Claude e só volta quando ela termina.
pub async fn entrar(sessao: &Path) -> Resultado<()> {
    let claude = executor::localizar()
        .ok_or_else(|| Erro::conflito("O Claude Code não foi encontrado neste computador."))?;
    let fim = sessao.join("entrar.fim");
    let desistiu = || desistiu("Claude");
    no_terminal(
        sessao,
        ROTEIRO,
        &[claude.as_os_str(), fim.as_os_str()],
        "Claude",
    )
    .await?;
    let s = timeout(
        Duration::from_secs(30),
        Command::new(claude)
            .args(["auth", "status"])
            .env_remove("ANTHROPIC_API_KEY")
            .env_remove("ANTHROPIC_AUTH_TOKEN")
            .stdin(Stdio::null())
            .kill_on_drop(true)
            .output(),
    )
    .await
    .map_err(|_| desistiu())??;
    // Do resto da resposta, como e-mail e plano, nada é guardado.
    let entrou = serde_json::from_slice::<Value>(&s.stdout).is_ok_and(|v| v["loggedIn"] == true);
    if entrou { Ok(()) } else { Err(desistiu()) }
}
