//! Cópia de segurança: o banco e os arquivos das salas, uma vez por dia.
//!
//! O perfil do Firefox fica de fora, porque guarda logins. Voltar a uma cópia só
//! acontece na próxima abertura, antes de o banco ser usado, e o que havia antes
//! também é guardado.

use crate::{
    banco::{self, AGORA},
    cofres,
    erro::{Erro, Resultado},
    permissoes,
};
use rusqlite::{Connection, OpenFlags, params};
use serde::{Deserialize, Serialize};
use std::{
    fs::{self, DirBuilder},
    os::unix::fs::{DirBuilderExt, PermissionsExt},
    path::{Path, PathBuf},
    process::{Command, Stdio},
};

const GUARDADAS: usize = 7;
const AREAS_MAXIMO: u64 = 2 * 1024 * 1024 * 1024;
pub const BANCO: &str = "equipe.db";
const AREAS: &str = "areas.tar.zst";
/// Os cofres do Obsidian, do jeito que estão no disco: cifrados.
const COFRES: &str = "cofres.tar.zst";
/// As skills criadas ou trazidas para cá.
const SKILLS: &str = "skills.tar.zst";
/// Só na cópia de antes de atualizar: os arquivos que "Mudanças" usa para desfazer.
const MUDANCAS: &str = "mudancas.tar.zst";
/// Diz de qual versão é a cópia, que por isso nunca sai na limpeza das 7.
const FIXA: &str = "versao";
/// Na pasta de dados: qual cópia usar na próxima abertura.
const PEDIDO: &str = "restaurar";
/// Dá para gerar de novo; copiar só gastaria espaço.
const DE_FORA: &[&str] = &["node_modules", "target", ".venv", "__pycache__"];

#[derive(Serialize)]
pub struct Copia {
    pub nome: String,
    tamanho_bytes: u64,
    /// Tem também os arquivos das salas.
    arquivos: bool,
    /// Feita antes de atualizar: a versão que o programa tinha.
    versao: Option<String>,
}

#[derive(Serialize)]
pub struct Situacao {
    ligado: bool,
    pasta: String,
    pasta_padrao: String,
    ultima_em: Option<String>,
    erro: String,
    copias: Vec<Copia>,
}

fn padrao(dados: &Path) -> PathBuf {
    dados.join("backups")
}

/// "equipe-2026-12-25-0930": o que não tiver essa cara nunca é tocado.
fn nosso(nome: &str) -> bool {
    let molde = "equipe-0000-00-00-0000";
    nome.len() == molde.len()
        && nome.bytes().zip(molde.bytes()).all(|(n, m)| match m {
            b'0' => n.is_ascii_digit(),
            m => n == m,
        })
}

fn copias(pasta: &Path) -> Vec<Copia> {
    let mut lista: Vec<Copia> = fs::read_dir(pasta)
        .into_iter()
        .flatten()
        .flatten()
        .filter_map(|i| {
            let nome = i.file_name().into_string().ok().filter(|n| nosso(n))?;
            let tamanho = |n: &str| fs::metadata(i.path().join(n)).map(|m| m.len());
            let areas = tamanho(AREAS);
            let mudancas = [MUDANCAS, COFRES, SKILLS]
                .iter()
                .filter_map(|n| tamanho(n).ok())
                .sum::<u64>();
            Some(Copia {
                tamanho_bytes: tamanho(BANCO).ok()?
                    + areas.as_ref().copied().unwrap_or(0)
                    + mudancas,
                arquivos: areas.is_ok(),
                versao: fs::read_to_string(i.path().join(FIXA)).ok(),
                nome,
            })
        })
        .collect();
    lista.sort_by(|a, b| b.nome.cmp(&a.nome));
    lista
}

fn escolhida(con: &Connection) -> Resultado<String> {
    Ok(con.query_row("SELECT backup_pasta FROM ajustes", [], |l| l.get(0))?)
}

fn onde(con: &Connection, dados: &Path) -> Resultado<PathBuf> {
    let p = escolhida(con)?;
    Ok(if p.is_empty() {
        padrao(dados)
    } else {
        p.into()
    })
}

pub fn ver(con: &Connection, dados: &Path) -> Resultado<Situacao> {
    let pasta = onde(con, dados)?;
    Ok(con.query_row(
        "SELECT backup, backup_em, backup_erro FROM ajustes",
        [],
        |l| {
            Ok(Situacao {
                ligado: l.get(0)?,
                ultima_em: l.get(1)?,
                erro: l.get(2)?,
                pasta: pasta.display().to_string(),
                pasta_padrao: padrao(dados).display().to_string(),
                copias: copias(&pasta),
            })
        },
    )?)
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Mudar {
    ligado: Option<bool>,
    /// Texto vazio volta para a pasta padrão.
    pasta: Option<String>,
}

pub fn mudar(con: &Connection, m: &Mudar) -> Resultado<()> {
    let pasta = match m.pasta.as_deref().map(str::trim) {
        Some("") => Some(String::new()),
        Some(p) => {
            let real = Path::new(p)
                .canonicalize()
                .ok()
                .filter(|r| r.is_dir() && !permissoes::protegida(r))
                .ok_or_else(|| Erro::invalido("Escolha uma pasta que exista."))?;
            Some(real.display().to_string())
        }
        None => None,
    };
    con.execute(
        "UPDATE ajustes SET backup = COALESCE(?, backup), backup_pasta = COALESCE(?, backup_pasta)",
        params![m.ligado, pasta],
    )?;
    Ok(())
}

/// Ligado e ainda sem cópia hoje.
pub fn esta_na_hora(con: &Connection) -> Resultado<bool> {
    Ok(con.query_row(
        "SELECT backup AND date(COALESCE(backup_em, '2000-01-01'), 'localtime') < date('now', 'localtime')
         FROM ajustes",
        [],
        |l| l.get(0),
    )?)
}

fn tamanho(pasta: &Path) -> u64 {
    let (mut soma, mut pastas) = (0, vec![pasta.to_owned()]);
    while let Some(p) = pastas.pop() {
        for i in fs::read_dir(p).into_iter().flatten().flatten() {
            let Ok(m) = i.metadata() else { continue };
            if !m.is_dir() {
                soma += m.len();
            } else if !DE_FORA.iter().any(|d| i.file_name() == *d) {
                pastas.push(i.path());
            }
        }
    }
    soma
}

pub fn integro(banco: &Path) -> bool {
    // Um arquivo vazio ou cortado no começo passaria por um banco novo, sem defeito.
    Connection::open_with_flags(banco, OpenFlags::SQLITE_OPEN_READ_ONLY)
        .and_then(|c| {
            let nosso: i64 = c.query_row("PRAGMA user_version", [], |l| l.get(0))?;
            let r: String = c.query_row("PRAGMA integrity_check", [], |l| l.get(0))?;
            Ok(nosso > 0 && r == "ok")
        })
        .unwrap_or(false)
}

fn criar_privada(p: &Path) -> std::io::Result<()> {
    DirBuilder::new().recursive(true).mode(0o700).create(p)
}

/// O banco sai na hora; os arquivos são compactados depois, sem segurar o banco.
struct Parcial {
    pasta: PathBuf,
    nome: String,
    destino: PathBuf,
}

fn copiar_banco(con: &Connection, destino: &Path) -> Resultado<Parcial> {
    let nome: String = con.query_row(
        "SELECT strftime('equipe-%Y-%m-%d-%H%M', 'now', 'localtime')",
        [],
        |l| l.get(0),
    )?;
    let pasta = destino.join(format!(".{nome}.parcial"));
    criar_privada(destino)?;
    limpar(&pasta);
    criar_privada(&pasta)?;
    let banco = pasta.join(BANCO);
    con.execute("VACUUM INTO ?", [banco.to_string_lossy()])?;
    fs::set_permissions(&banco, fs::Permissions::from_mode(0o600))?;
    Ok(Parcial {
        pasta,
        nome,
        destino: destino.to_owned(),
    })
}

/// Compacta `dados/item`. Um arquivo que mude durante a leitura não estraga a cópia.
fn compactar(dados: &Path, item: &str, alvo: &Path) -> Resultado<()> {
    let certo = Command::new("nice")
        .args(["-n", "15", "tar", "--zstd", "-cf"])
        .arg(alvo)
        .args(DE_FORA.iter().map(|d| format!("--exclude={d}")))
        .arg("-C")
        .arg(dados)
        .arg(item)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()?
        .code()
        .is_some_and(|c| c < 2);
    if !certo {
        return Err(Erro::conflito(
            "Não foi possível guardar os arquivos das salas.",
        ));
    }
    fs::set_permissions(alvo, fs::Permissions::from_mode(0o600))?;
    Ok(())
}

/// Com `fixa`, a cópia de antes de atualizar: leva tudo, sem limite de tamanho.
fn completar(p: &Parcial, dados: &Path, fixa: Option<&str>) -> Resultado<String> {
    if !integro(&p.pasta.join(BANCO)) {
        return Err(Erro::conflito("A cópia do banco saiu com defeito."));
    }
    let mut aviso = String::new();
    if fixa.is_none() && tamanho(&dados.join("areas")) > AREAS_MAXIMO {
        aviso = "Os arquivos das salas passam de 2 GB e ficaram de fora da cópia.".into();
    } else if dados.join("areas").is_dir() {
        compactar(dados, "areas", &p.pasta.join(AREAS))?;
    }
    if fixa.is_none() && tamanho(&dados.join(cofres::PASTA)) > AREAS_MAXIMO {
        aviso += " Os cofres do Obsidian passam de 2 GB e ficaram de fora da cópia.";
    } else if dados.join(cofres::PASTA).is_dir() {
        compactar(dados, cofres::PASTA, &p.pasta.join(COFRES))?;
    }
    if dados.join("skills").is_dir() {
        compactar(dados, "skills", &p.pasta.join(SKILLS))?;
    }
    if let Some(v) = fixa {
        if dados.join("copias").is_dir() {
            compactar(dados, "copias", &p.pasta.join(MUDANCAS))?;
        }
        fs::write(p.pasta.join(FIXA), v)?;
    }
    let fim = p.destino.join(&p.nome);
    if fixa.is_none() && fim.join(FIXA).exists() {
        // Outra no mesmo minuto da que guarda a versão de antes: aquela já basta.
        limpar(&p.pasta);
    } else {
        limpar(&fim);
        fs::rename(&p.pasta, &fim)?;
    }
    let soltas = copias(&p.destino);
    let soltas = soltas.iter().filter(|c| c.versao.is_none());
    for velha in soltas.skip(GUARDADAS) {
        limpar(&p.destino.join(&velha.nome));
    }
    Ok(aviso)
}

/// A troca não aconteceu: a cópia passa a ser uma das comuns, para não acumular.
pub fn soltar(copia: &Path) {
    let _ = fs::remove_file(copia.join(FIXA));
}

/// Só tira os arquivos que este módulo cria; uma pasta com algo mais fica.
fn limpar(p: &Path) {
    for n in [
        BANCO,
        "equipe.db-journal",
        AREAS,
        COFRES,
        SKILLS,
        MUDANCAS,
        FIXA,
    ] {
        let _ = fs::remove_file(p.join(n));
    }
    let _ = fs::remove_dir(p);
}

/// Faz a cópia. Se a pasta escolhida não responder, guarda na pasta padrão e avisa.
pub async fn fazer(
    b: &banco::Banco,
    dados: &Path,
    fixa: Option<&'static str>,
) -> Resultado<PathBuf> {
    let d = dados.to_owned();
    let r = b
        .usar(move |c| {
            let escolhida = onde(c, &d)?;
            if escolhida != padrao(&d) && !escolhida.is_dir() {
                let aviso = format!(
                    "A pasta {} não está acessível. A cópia foi para a pasta padrão.",
                    escolhida.display()
                );
                return Ok((copiar_banco(c, &padrao(&d))?, aviso));
            }
            Ok((copiar_banco(c, &escolhida)?, String::new()))
        })
        .await;
    let d = dados.to_owned();
    let r = match r {
        Ok((p, aviso)) => tokio::task::spawn_blocking(move || {
            let r = completar(&p, &d, fixa);
            if r.is_err() {
                limpar(&p.pasta);
            }
            r.map(|outro| {
                (
                    p.destino.join(&p.nome),
                    format!("{aviso} {outro}").trim().to_owned(),
                )
            })
        })
        .await
        .map_err(Erro::interno)?,
        Err(e) => Err(e),
    };
    let (certo, texto) = match &r {
        Ok((_, aviso)) => (true, aviso.clone()),
        Err(e) => (false, e.mensagem.clone()),
    };
    b.usar(move |c| {
        c.execute(
            &format!("UPDATE ajustes SET backup_erro = ?, backup_em = iif(?, {AGORA}, backup_em)"),
            params![texto, certo],
        )?;
        Ok(())
    })
    .await?;
    r.map(|(onde, _)| onde)
}

/// Marca a cópia para a próxima abertura.
pub fn pedir_volta(con: &Connection, dados: &Path, nome: &str) -> Resultado<()> {
    let ocupada: bool = con.query_row(
        "SELECT EXISTS (SELECT 1 FROM execucoes WHERE estado = 'rodando')",
        [],
        |l| l.get(0),
    )?;
    if ocupada {
        return Err(Erro::conflito(
            "A equipe está trabalhando. Espere terminar ou pare todos.",
        ));
    }
    let copia = onde(con, dados)?.join(nome);
    if !nosso(nome) || !copia.join(BANCO).is_file() {
        return Err(Erro::nao_encontrado("Essa cópia não existe mais."));
    }
    if !integro(&copia.join(BANCO)) {
        return Err(Erro::conflito("Essa cópia está com defeito."));
    }
    fs::write(dados.join(PEDIDO), copia.to_string_lossy().as_bytes())?;
    Ok(())
}

fn manter_escolhas(atual: &Connection, novo: &Path) -> rusqlite::Result<()> {
    let (ligado, pasta): (bool, String) =
        atual.query_row("SELECT backup, backup_pasta FROM ajustes", [], |l| {
            Ok((l.get(0)?, l.get(1)?))
        })?;
    Connection::open(novo)?.execute(
        "UPDATE ajustes SET backup = ?, backup_pasta = ?, backup_erro = ''",
        params![ligado, pasta],
    )?;
    Ok(())
}

/// Antes de abrir o banco. Se algo falhar, tudo fica como estava.
pub fn aplicar_pedido(dados: &Path) -> std::io::Result<bool> {
    let pedido = dados.join(PEDIDO);
    let Ok(copia) = fs::read_to_string(&pedido) else {
        return Ok(false);
    };
    // Uma cópia ruim não pode impedir o programa de abrir para sempre.
    fs::remove_file(&pedido)?;
    let copia = PathBuf::from(copia);
    let novo = dados.join("equipe-voltando.db");
    fs::copy(copia.join(BANCO), &novo)?;
    fs::set_permissions(&novo, fs::Permissions::from_mode(0o600))?;
    if !integro(&novo) {
        fs::remove_file(&novo)?;
        return Err(std::io::Error::other("a cópia está com defeito"));
    }
    let agora = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |d| d.as_millis());
    let mut voltam = Vec::new();
    for (pacote, item) in [
        (AREAS, "areas"),
        (COFRES, cofres::PASTA),
        (SKILLS, "skills"),
    ] {
        if !copia.join(pacote).is_file() {
            continue;
        }
        let meio = dados.join(format!("{item}-voltando"));
        criar_privada(&meio)?;
        voltam.push((item, meio.clone()));
        let certo = Command::new("tar")
            .arg("--zstd")
            .arg("-xf")
            .arg(copia.join(pacote))
            .arg("-C")
            .arg(&meio)
            .status()?
            .success();
        if !certo {
            for (_, m) in voltam {
                fs::remove_dir_all(m)?;
            }
            fs::remove_file(&novo)?;
            return Err(std::io::Error::other("os arquivos das salas não abriram"));
        }
    }
    let atual = dados.join(BANCO);
    // O que ainda está no diário entra no arquivo antes de ele ser guardado.
    if let Ok(c) = Connection::open(&atual) {
        let _ = c.query_row("PRAGMA wal_checkpoint(TRUNCATE)", [], |_| Ok(()));
        // Onde as cópias ficam é de hoje: a pasta daquele dia pode nem existir mais.
        // Um banco de versão antiga não tem estes campos, e aí vale o padrão.
        let _ = manter_escolhas(&c, &novo);
    }
    if atual.is_file() {
        fs::rename(&atual, dados.join(format!("equipe-antes-{agora}.db")))?;
    }
    for n in ["equipe.db-wal", "equipe.db-shm"] {
        let _ = fs::remove_file(dados.join(n));
    }
    fs::rename(&novo, &atual)?;
    for (item, meio) in voltam {
        let pasta = dados.join(item);
        if pasta.is_dir() {
            fs::rename(&pasta, dados.join(format!("{item}-antes-{agora}")))?;
        }
        fs::rename(meio.join(item), &pasta)?;
        fs::remove_dir(&meio)?;
    }
    if copia.join(MUDANCAS).is_file() {
        // Só repõe o que já saiu; sem isso, uma mudança antiga não dá mais para desfazer.
        let _ = Command::new("tar")
            .args(["--zstd", "--skip-old-files", "-xf"])
            .arg(copia.join(MUDANCAS))
            .arg("-C")
            .arg(dados)
            .status();
    }
    Ok(true)
}

/// A tela de cópias mostra que a volta não aconteceu.
pub fn avisar_falha(con: &Connection, motivo: &str) -> Resultado<()> {
    con.execute(
        "UPDATE ajustes SET backup_erro = ?",
        [format!(
            "A cópia escolhida não pôde ser usada, e nada mudou: {motivo}."
        )],
    )?;
    Ok(())
}

/// Antes de uma versão nova mudar o formato do banco.
pub fn antes_de_migrar(con: &Connection, dados: &Path, versao: usize) -> rusqlite::Result<()> {
    let alvo = dados.join(format!("equipe-antes-da-versao-{}.db", versao + 1));
    if alvo.exists() {
        return Ok(());
    }
    con.execute("VACUUM INTO ?", [alvo.to_string_lossy()])?;
    let _ = fs::set_permissions(&alvo, fs::Permissions::from_mode(0o600));
    Ok(())
}

#[cfg(test)]
mod testes {
    use super::nosso;

    #[test]
    fn so_reconhece_as_proprias_copias() {
        assert!(nosso("equipe-2026-12-25-0930"));
        for n in [
            "equipe-2026-12-25",
            "fotos",
            "equipe-2026-12-25-093a",
            "../../etc/passwd-00000",
        ] {
            assert!(!nosso(n), "{n}");
        }
    }
}
