//! A ronda de segurança: confere o próprio programa e diz o que melhorar.

use crate::{atualizacao, banco, detetive, erro::Resultado, leitor, perigo, permissoes};
use rusqlite::Connection;
use serde::Serialize;
use std::{
    fs,
    os::unix::fs::PermissionsExt,
    path::{Path, PathBuf},
};

const LISTA_VELHA: u64 = 7;

#[derive(Serialize)]
pub struct Ponto {
    chave: &'static str,
    titulo: &'static str,
    /// "certo", "atencao" ou "perigo".
    estado: &'static str,
    detalhe: String,
    /// O programa consegue arrumar sozinho.
    arruma: bool,
}

fn ponto(chave: &'static str, titulo: &'static str, detalhe: impl Into<String>) -> Ponto {
    Ponto {
        chave,
        titulo,
        estado: "certo",
        detalhe: detalhe.into(),
        arruma: false,
    }
}

fn modo(p: &Path) -> u32 {
    fs::symlink_metadata(p).map_or(0, |m| m.permissions().mode())
}

/// O que é privado e está aberto para outros usuários do computador.
fn abertos(dados: &Path) -> Vec<PathBuf> {
    let mut l = vec![dados.to_owned()];
    for n in [
        "equipe.db",
        "equipe.db-wal",
        "equipe.db-shm",
        "backups",
        "cofres",
    ] {
        l.push(dados.join(n));
    }
    l.retain(|p| modo(p) & 0o077 != 0);
    l
}

fn regras_perigosas(con: &Connection) -> Resultado<Vec<(i64, String)>> {
    let mut c = con.prepare_cached("SELECT id, alvo FROM regras WHERE acao = 'comando'")?;
    let l = c
        .query_map([], |l| Ok((l.get(0)?, l.get::<_, String>(1)?)))?
        .collect::<Result<Vec<_>, _>>()?;
    Ok(l.into_iter()
        .filter(|(_, c)| perigo::do_comando(c).is_some() || perigo::quer_senhas(c))
        .collect())
}

/// Pastas liberadas que incluem senhas ou a pasta pessoal inteira.
fn pastas_amplas(con: &Connection) -> Resultado<Vec<String>> {
    let mut c = con.prepare_cached(
        "SELECT pasta FROM projetos WHERE pasta IS NOT NULL UNION SELECT caminho FROM pastas",
    )?;
    let l = c
        .query_map([], |l| l.get::<_, String>(0))?
        .collect::<Result<Vec<_>, _>>()?;
    let fechadas = permissoes::protegidas();
    Ok(l.into_iter()
        .filter(|p| fechadas.iter().any(|f| f.starts_with(p) && f.exists()))
        .collect())
}

pub fn conferir(con: &Connection, dados: &Path) -> Resultado<Vec<Ponto>> {
    let mut l = Vec::new();

    let mut p = ponto(
        "dados",
        "Seus dados neste computador",
        "Só o seu usuário consegue abrir as conversas, as cópias e os cofres.",
    );
    if !abertos(dados).is_empty() {
        p.estado = "perigo";
        p.arruma = true;
        p.detalhe = "Outros usuários deste computador conseguem ver parte dos seus dados.".into();
    }
    l.push(p);

    let av = detetive::antivirus();
    let mut p = ponto(
        "antivirus",
        "Antivírus do detetive",
        "Instalado e com a lista de vírus em dia.",
    );
    match (av["tem"].as_bool(), av["dias"].as_u64()) {
        (Some(true), Some(d)) if d <= LISTA_VELHA => {}
        (Some(true), Some(d)) => {
            p.estado = "atencao";
            p.detalhe = format!(
                "A lista de vírus tem {d} dias. Para manter em dia, ligue o clamav-freshclam no sistema."
            );
        }
        (Some(true), None) => {
            p.estado = "atencao";
            p.detalhe = "Instalado, mas sem lista de vírus. Rode o freshclam uma vez.".into();
        }
        _ => {
            p.estado = "atencao";
            p.detalhe = "Falta o clamav. Sem ele, o detetive usa só as regras próprias.".into();
        }
    }
    l.push(p);

    let mut p = ponto(
        "isolamento",
        "Arquivos abertos em separado",
        "PDFs, fotos, vídeos e projetos rodam presos, sem ver o resto do computador.",
    );
    if !leitor::tem("bwrap") {
        p.estado = "perigo";
        p.detalhe = "Falta o bubblewrap: sem ele o programa não abre arquivos de fora.".into();
    } else if !leitor::isolamento_funciona() {
        // Outra chave: a tela não oferece instalar o que já está instalado.
        p.chave = "isolamento_bloqueado";
        p.estado = "perigo";
        p.detalhe = "O bubblewrap está instalado, mas o sistema não deixa ele isolar (no Ubuntu e no Mint, costuma ser a regra do AppArmor). Por segurança, o programa não abre arquivos de fora.".into();
    }
    l.push(p);

    let ruins = regras_perigosas(con)?;
    let mut p = ponto(
        "regras",
        "Permissões que valem sempre",
        "Nenhum comando arriscado está liberado para sempre.",
    );
    if !ruins.is_empty() {
        p.estado = "atencao";
        p.arruma = true;
        p.detalhe = format!(
            "{} de antes desta versão. Eles já voltaram a pedir sua permissão; falta tirar da lista.",
            match ruins.len() {
                1 => "Há 1 comando arriscado".to_owned(),
                n => format!("Há {n} comandos arriscados"),
            }
        );
    }
    l.push(p);

    let amplas = pastas_amplas(con)?;
    let mut p = ponto(
        "pastas",
        "Pastas das salas",
        "Cada sala vê só a pasta dela.",
    );
    if !amplas.is_empty() {
        p.estado = "atencao";
        p.detalhe = format!(
            "Pasta grande demais: {}. Prefira a pasta do projeto. As de senhas continuam fechadas.",
            amplas.join(", ")
        );
    }
    l.push(p);

    if let Some(raiz) = atualizacao::raiz() {
        let mut p = ponto(
            "programa",
            "Arquivos do programa",
            "Só o seu usuário consegue trocar o programa ou pôr uma versão nova.",
        );
        if !atualizacao::de_outros(&raiz).is_empty() {
            p.estado = "perigo";
            p.arruma = true;
            p.detalhe = "Outros usuários deste computador conseguem trocar o programa.".into();
        }
        l.push(p);
    }
    if banco::acesso_total(con)? {
        let mut p = ponto(
            "acesso_total",
            "Acesso a tudo da máquina",
            "Ligado: os agentes do Claude mudam arquivos e rodam comandos sem perguntar.",
        );
        p.estado = "perigo";
        p.arruma = true;
        l.push(p);
    }
    Ok(l)
}

/// Fecha o que estava aberto e tira as regras arriscadas.
pub fn arrumar(con: &Connection, dados: &Path) -> Resultado<()> {
    let tirar = |p: &Path, bits: u32| -> std::io::Result<()> {
        fs::set_permissions(p, fs::Permissions::from_mode(modo(p) & 0o7777 & !bits))
    };
    for p in abertos(dados).iter().filter(|p| !p.is_symlink()) {
        tirar(p, 0o077)?;
    }
    if let Some(raiz) = atualizacao::raiz() {
        for p in atualizacao::de_outros(&raiz) {
            tirar(&p, 0o022)?;
        }
    }
    for (id, _) in regras_perigosas(con)? {
        permissoes::excluir_regra(con, id)?;
    }
    con.execute("UPDATE ajustes SET acesso_total = 0", [])?;
    Ok(())
}
