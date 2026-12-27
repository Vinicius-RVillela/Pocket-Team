//! Programas que abrem arquivos de fora (PDF, vídeo, foto, zip e o antivírus) rodam
//! presos: sem internet, sem ver a pasta pessoal e com limite de memória e de tamanho.
//!
//! Um arquivo feito para enganar o leitor só alcança a pasta provisória dele.

use std::{
    os::unix::fs::DirBuilderExt,
    path::{Path, PathBuf},
    process::Stdio,
    time::Duration,
};
use tokio::{io::AsyncReadExt, process::Command};

const PRAZO: Duration = Duration::from_secs(180);
/// Um zip pequeno pode virar gigabytes ao abrir.
const SAIDA_MAXIMA: u64 = 40_000_000;
const MEMORIA: u64 = 6 << 30;
/// O maior arquivo que um leitor pode criar.
const ESCRITA: u64 = 12 << 30;
/// O que os leitores precisam ver do sistema, além de `/usr`.
const DO_SISTEMA: &[&str] = &[
    "/etc/fonts",
    // Debian e Mint escolhem várias bibliotecas e programas por aqui.
    "/etc/alternatives",
    "/etc/ld.so.cache",
    "/etc/clamav",
    "/var/lib/clamav",
    "/var/cache/fontconfig",
];
const DA_REDE: &[&str] = &[
    "/etc/ssl",
    "/etc/ca-certificates",
    "/etc/nsswitch.conf",
    "/etc/hosts",
];

/// Pasta privada, apagada ao sair.
pub struct Temporaria(pub PathBuf);

impl Temporaria {
    pub fn nova() -> Result<Self, String> {
        let nome = crate::token::Token::gerar().map_err(|e| e.to_string())?;
        let p = std::env::temp_dir().join(format!("equipe-{}", &nome.expor()[..16]));
        std::fs::DirBuilder::new()
            .mode(0o700)
            .create(&p)
            .map_err(|e| e.to_string())?;
        Ok(Self(p))
    }
}

impl Drop for Temporaria {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.0);
    }
}

fn achar(programa: &str) -> Option<PathBuf> {
    let direto = Path::new(programa);
    if direto.is_absolute() {
        return direto.is_file().then(|| direto.to_owned());
    }
    std::env::split_paths(&std::env::var_os("PATH")?)
        .map(|p| p.join(programa))
        .find(|p| p.is_file())
}

pub fn tem(programa: &str) -> bool {
    achar(programa).is_some()
}

/// Se o isolamento abre mesmo um programa. Estar instalado não basta: o sistema pode proibir
/// (AppArmor no Ubuntu e no Mint), e a tela Proteção não pode dizer que está certo.
pub fn isolamento_funciona() -> bool {
    let Ok(t) = Temporaria::nova() else {
        return false;
    };
    // O mesmo comando que abre os arquivos de verdade, com um programa que só sai.
    comando("true", &[], &t.0, false)
        .is_ok_and(|mut c| c.as_std_mut().status().is_ok_and(|s| s.success()))
}

/// O comando para instalar, conforme a distribuição: os pacotes mudam de nome.
pub fn como_instalar(arch: &str, debian: &str) -> String {
    if Path::new("/etc/debian_version").exists() {
        format!("sudo apt install {debian}")
    } else {
        format!("sudo pacman -S {arch}")
    }
}

/// O programa, vendo só os arquivos de `le` e escrevendo só na pasta `escreve`.
pub fn comando(
    programa: &str,
    le: &[&Path],
    escreve: &Path,
    rede: bool,
) -> Result<Command, String> {
    let falta = |p: &str| format!("Falta o programa {p} para ler este tipo.");
    let alvo = achar(programa).ok_or_else(|| falta(programa))?;
    achar("bwrap").ok_or_else(|| falta("bubblewrap"))?;
    let mut c = Command::new("nice");
    c.args(["-n", "12", "prlimit"])
        .arg(format!("--as={MEMORIA}"))
        .arg(format!("--fsize={ESCRITA}"))
        .args(["--core=0", "--", "bwrap", "--die-with-parent"])
        .args(["--new-session", "--unshare-all"])
        .args(rede.then_some("--share-net"))
        .args(["--ro-bind", "/usr", "/usr", "--symlink", "usr/bin", "/bin"])
        .args([
            "--symlink",
            "usr/lib",
            "/lib",
            "--symlink",
            "usr/lib64",
            "/lib64",
        ])
        .args(["--proc", "/proc", "--dev", "/dev", "--tmpfs", "/tmp"]);
    let extras = DA_REDE.iter().filter(|_| rede);
    for p in DO_SISTEMA.iter().chain(extras) {
        c.args(["--ro-bind-try", p, p]);
    }
    if rede && let Ok(dns) = Path::new("/etc/resolv.conf").canonicalize() {
        c.arg("--ro-bind-try").arg(&dns).arg("/etc/resolv.conf");
    }
    if !alvo.starts_with("/usr") {
        c.arg("--ro-bind").arg(&alvo).arg(&alvo);
    }
    c.arg("--bind").arg(escreve).arg(escreve);
    for p in le.iter().filter(|p| !p.starts_with(escreve)) {
        c.arg("--ro-bind").arg(p).arg(p);
    }
    c.arg("--chdir").arg(escreve).arg("--").arg(alvo);
    c.env_clear()
        .env("PATH", std::env::var_os("PATH").unwrap_or_default())
        .env("HOME", escreve)
        .env("LANG", std::env::var_os("LANG").unwrap_or("C.UTF-8".into()))
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .kill_on_drop(true);
    Ok(c)
}

/// O que o programa escreveu e o código com que saiu.
pub async fn saida(mut c: Command, prazo: Duration) -> Result<(Vec<u8>, Option<i32>), String> {
    let mut filho = c
        .stdout(Stdio::piped())
        .spawn()
        .map_err(|_| "Não consegui abrir o leitor.".to_owned())?;
    let tubo = filho.stdout.take().expect("configurado");
    let trabalho = async {
        let mut tudo = Vec::new();
        tubo.take(SAIDA_MAXIMA + 1)
            .read_to_end(&mut tudo)
            .await
            .map_err(|e| e.to_string())?;
        if tudo.len() as u64 > SAIDA_MAXIMA {
            return Err("Por dentro, o arquivo é grande demais para ler.".to_owned());
        }
        let s = filho.wait().await.map_err(|e| e.to_string())?;
        Ok((tudo, s.code()))
    };
    tokio::time::timeout(prazo, trabalho)
        .await
        .unwrap_or_else(|_| Err("A leitura demorou demais.".into()))
}

pub async fn rodar(
    programa: &str,
    args: &[&str],
    le: &Path,
    escreve: &Path,
    rede: bool,
) -> Result<Vec<u8>, String> {
    let mut c = comando(programa, &[le], escreve, rede)?;
    c.args(args);
    match saida(c, PRAZO).await? {
        (tudo, Some(0)) => Ok(tudo),
        _ => Err("O arquivo parece danificado ou protegido.".into()),
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    #[tokio::test]
    async fn leitor_nao_ve_a_casa_nem_a_internet() {
        let t = Temporaria::nova().unwrap();
        let fora = Temporaria::nova().unwrap();
        let (dado, outro) = (fora.0.join("dado.txt"), fora.0.join("outro.txt"));
        std::fs::write(&dado, "oi").unwrap();
        std::fs::write(&outro, "segredo").unwrap();
        let sh = |texto: String| {
            let (dado, t) = (dado.clone(), t.0.clone());
            async move { rodar("sh", &["-c", &texto], &dado, &t, false).await }
        };
        assert_eq!(sh(format!("cat {}", dado.display())).await.unwrap(), b"oi");
        assert!(sh(format!("cat {}", outro.display())).await.is_err());
        assert!(sh(format!("echo x > {}", dado.display())).await.is_err());
        let casa = std::env::home_dir().unwrap();
        assert!(sh(format!("ls {}/.config", casa.display())).await.is_err());
        let redes = sh("cat /proc/net/dev".into()).await.unwrap();
        assert_eq!(String::from_utf8_lossy(&redes).matches(':').count(), 1);
        assert!(sh("cat /dev/zero".into()).await.is_err());
        assert!(sh("echo certo > saiu".into()).await.is_ok() && t.0.join("saiu").exists());
    }
}
