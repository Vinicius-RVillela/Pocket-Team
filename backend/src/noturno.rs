//! Modo noturno: missões da fila que esperam a noite, quando o limite está folgado.
//!
//! Nada é aprovado sozinho. O que pedir permissão espera o prazo normal e segue sem ela.

use crate::{
    banco::{AGORA, FORMATO},
    erro::Resultado,
    fila_missoes::{self, Marcadas},
};
use rusqlite::Connection;
use rustix::process::{Pid, Signal, kill_process_group};
use serde::Serialize;
use std::{fs, path::PathBuf, process::Stdio};
use tokio::process::{Child, Command};

/// Uma missão grande não começa com menos da metade do limite de 5 horas.
pub const JANELA_MAXIMA: f64 = 0.5;
/// Nem quando gastaria o que sobrou da semana.
pub const SEMANA_MAXIMA: f64 = 0.85;

#[derive(Serialize)]
pub struct Feita {
    missao_id: i64,
    projeto_id: i64,
    sala: String,
    pedido: String,
    estado: String,
    terminada_em: Option<String>,
    nova: bool,
}

#[derive(Serialize)]
pub struct Noite {
    de: String,
    ate: String,
    /// Está no horário agora.
    pub agora: bool,
    /// Missões que ainda vão começar, em todas as salas.
    pub esperando: i64,
    /// As que não vão, e por quê.
    presas: Vec<Marcadas>,
    #[serde(skip)]
    pub vale_esperar: bool,
    pub rodando: i64,
    /// As da última noite.
    feitas: Vec<Feita>,
    /// Terminadas que o usuário ainda não viu.
    pub novas: i64,
    pub com_problema: i64,
}

pub fn ver(con: &Connection) -> Resultado<Noite> {
    let (de, ate, agora, comeco): (String, String, bool, String) = con.query_row(
        &format!(
            "WITH h AS (SELECT noite_de AS de, noite_ate AS ate, strftime('%H:%M', 'now', 'localtime') AS t FROM ajustes)
             SELECT de, ate, iif(de < ate, t >= de AND t < ate, t >= de OR t < ate),
               strftime({FORMATO}, date('now', 'localtime', iif(t >= de, '0 days', '-1 day')) || ' ' || de, 'utc') FROM h"
        ),
        [],
        |l| Ok((l.get(0)?, l.get(1)?, l.get(2)?, l.get(3)?)),
    )?;
    let feitas: Vec<Feita> = con
        .prepare_cached(
            "SELECT m.id, m.projeto_id, p.nome, m.pedido, m.estado, m.terminada_em,
               COALESCE(m.terminada_em > (SELECT noite_vista FROM ajustes), 0)
             FROM missoes m JOIN projetos p ON p.id = m.projeto_id
             WHERE m.noturna = 1 AND (m.criada_em >= ?1 OR m.estado = 'ativa'
               OR m.terminada_em > (SELECT noite_vista FROM ajustes))
             ORDER BY m.id DESC LIMIT 60",
        )?
        .query_map([comeco], |l| {
            Ok(Feita {
                missao_id: l.get(0)?,
                projeto_id: l.get(1)?,
                sala: l.get(2)?,
                pedido: l.get::<_, String>(3)?.chars().take(300).collect(),
                estado: l.get(4)?,
                terminada_em: l.get(5)?,
                nova: l.get(6)?,
            })
        })?
        .collect::<Result<_, _>>()?;
    let marcadas = fila_missoes::da_noite(con)?;
    let esperando = marcadas
        .iter()
        .filter(|m| m.motivo.is_empty())
        .map(|m| m.missoes)
        .sum();
    // O teto do dia zera à meia-noite: vale ficar acordado por ela.
    let vale_esperar = marcadas
        .iter()
        .any(|m| m.motivo.is_empty() || m.solta_sozinha);
    let presas = marcadas
        .into_iter()
        .filter(|m| !m.motivo.is_empty())
        .collect();
    let conta = |f: &dyn Fn(&Feita) -> bool| feitas.iter().filter(|x| f(x)).count() as i64;
    Ok(Noite {
        rodando: conta(&|f| f.estado == "ativa"),
        novas: conta(&|f| f.nova),
        com_problema: conta(&|f| f.nova && f.estado != "concluida"),
        de,
        ate,
        agora,
        esperando,
        presas,
        vale_esperar,
        feitas,
    })
}

pub fn vista(con: &Connection) -> Resultado<()> {
    con.execute(&format!("UPDATE ajustes SET noite_vista = {AGORA}"), [])?;
    Ok(())
}

/// Sem tomada, uma noite de trabalho descarregaria o notebook. Computador de mesa não tem bateria.
pub fn na_tomada() -> bool {
    let pasta = std::env::var_os("EQUIPE_CLAUDIO_ENERGIA")
        .map_or_else(|| PathBuf::from("/sys/class/power_supply"), PathBuf::from);
    let ler = |p: PathBuf| fs::read_to_string(p).unwrap_or_default().trim().to_owned();
    let (mut bateria, mut ligada) = (false, false);
    for i in fs::read_dir(pasta).into_iter().flatten().flatten() {
        let tipo = ler(i.path().join("type"));
        // Mouse e fone também aparecem como bateria.
        bateria |= tipo == "Battery" && ler(i.path().join("scope")) != "Device";
        ligada |= tipo != "Battery" && ler(i.path().join("online")) == "1";
    }
    ligada || !bateria
}

/// Enquanto existir, o computador não suspende sozinho por falta de uso.
pub struct Acordado(Child);

impl Acordado {
    pub fn vivo(&mut self) -> bool {
        matches!(self.0.try_wait(), Ok(None))
    }
}

impl Drop for Acordado {
    fn drop(&mut self) {
        // O grupo todo: quem segura abre outro processo por baixo.
        if let Some(p) = self.0.id().and_then(|p| Pid::from_raw(p as i32)) {
            let _ = kill_process_group(p, Signal::TERM);
        }
    }
}

pub fn segurar_acordado() -> Option<Acordado> {
    let (programa, args): (_, &[&str]) = match std::env::var_os("EQUIPE_CLAUDIO_ACORDADO") {
        Some(p) => (PathBuf::from(p), &[]),
        None if PathBuf::from("/usr/bin/kde-inhibit").is_file() => {
            ("/usr/bin/kde-inhibit".into(), &["--power"])
        }
        None => (
            "systemd-inhibit".into(),
            &["--what=idle", "--who=Pocket Team", "--why=Modo noturno"],
        ),
    };
    // Se o programa cair, o `tail` percebe e solta o computador.
    Command::new(programa)
        .args(args)
        .args(["tail", "-f", "/dev/null", "--pid"])
        .arg(std::process::id().to_string())
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .process_group(0)
        .spawn()
        .inspect_err(|e| tracing::warn!("suspensão: {e}"))
        .ok()
        .map(Acordado)
}
