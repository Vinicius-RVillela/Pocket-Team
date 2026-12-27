//! O que fazer quando os gratuitos chegam no limite: o pedido volta para a fila com a
//! conversa guardada e anda sozinho depois. Não gasta o plano de ninguém.

use crate::erro::Resultado;
use rusqlite::{Connection, OptionalExtension, params};
use serde_json::{Value, json};

/// Lotação costuma passar em minutos.
const ESPERA_CURTA: i64 = 5 * 60;
/// Depois disto, desiste e mostra o erro: algo além do limite está errado.
const TENTATIVAS: i64 = 24;

pub fn e_limite(codigo: &str) -> bool {
    matches!(
        codigo,
        "limite_gratuito" | "limite_do_dia" | "gratuitos_lotados"
    )
}

/// Guarda a conversa e marca a volta. Devolve o aviso, ou `None` se já insistiu demais.
pub fn guardar(
    con: &Connection,
    execucao: i64,
    codigo: &str,
    conversa: &[Value],
) -> Resultado<Option<String>> {
    let antes: i64 = con
        .query_row(
            "SELECT tentativas FROM retomadas WHERE execucao_id = ?",
            [execucao],
            |l| l.get(0),
        )
        .optional()?
        .unwrap_or(0);
    if antes >= TENTATIVAS {
        return Ok(None);
    }
    // A cota do dia vira à meia-noite UTC.
    let volta = if codigo == "limite_do_dia" {
        "(unixepoch() / 86400 + 1) * 86400 + 120"
    } else {
        "unixepoch() + ?3"
    };
    let espera = std::env::var("EQUIPE_CLAUDIO_ESPERA_GRATUITOS_S")
        .ok()
        .and_then(|s| s.parse::<i64>().ok());
    let volta = if espera.is_some() {
        "unixepoch() + ?3"
    } else {
        volta
    };
    // Imagens são grandes e o modelo pode pedir de novo.
    let mut leve = conversa.to_vec();
    for m in &mut leve {
        if m["content"].is_array() {
            m["content"] = json!("(Havia uma imagem aqui.)");
        }
    }
    let hora: String = con.query_row(
        &format!(
            "INSERT INTO retomadas (execucao_id, conversa, nao_antes) VALUES (?1, ?2, {volta})
             ON CONFLICT (execucao_id) DO UPDATE SET conversa = excluded.conversa,
               nao_antes = excluded.nao_antes, tentativas = tentativas + 1
             RETURNING strftime('%H:%M', nao_antes, 'unixepoch', 'localtime'), ?3"
        ),
        params![
            execucao,
            Value::Array(leve).to_string(),
            espera.unwrap_or(ESPERA_CURTA)
        ],
        |l| l.get(0),
    )?;
    let motivo = if codigo == "limite_do_dia" {
        "A cota grátis de hoje acabou"
    } else {
        "Os modelos grátis estão no limite"
    };
    Ok(Some(format!("{motivo}. Volto sozinho às {hora}.")))
}

pub fn conversa(con: &Connection, execucao: i64) -> Resultado<Option<Vec<Value>>> {
    let t: Option<String> = con
        .query_row(
            "SELECT conversa FROM retomadas WHERE execucao_id = ?",
            [execucao],
            |l| l.get(0),
        )
        .optional()?;
    Ok(t.and_then(|t| serde_json::from_str(&t).ok()))
}

pub fn esquecer(con: &Connection, execucao: i64) -> Resultado<()> {
    con.execute("DELETE FROM retomadas WHERE execucao_id = ?", [execucao])?;
    Ok(())
}

/// Há um pedido na fila cuja hora de voltar chegou.
pub fn ha_vencida(con: &Connection) -> Resultado<bool> {
    Ok(con.query_row(
        "SELECT EXISTS (SELECT 1 FROM retomadas r JOIN execucoes e ON e.id = r.execucao_id
         WHERE e.estado = 'fila' AND r.nao_antes <= unixepoch())",
        [],
        |l| l.get(0),
    )?)
}

/// Trecho da consulta da fila: ainda não chegou a hora deste pedido.
pub const ESPERANDO: &str = "EXISTS (SELECT 1 FROM retomadas r
    WHERE r.execucao_id = e.id AND r.nao_antes > unixepoch())";
