//! Pedidos que a equipe faz sozinha na hora marcada, com o programa aberto.
//!
//! A hora vale no relógio do computador. Quem conta os dias é o SQLite, que
//! conhece o fuso do sistema.

use crate::{
    banco::{self, Execucao, FORMATO},
    erro::{Erro, Resultado},
    quadro::{self, NovaMissao},
};
use rusqlite::{Connection, OptionalExtension, Row, params};
use serde::{Deserialize, Serialize};

const ROTINAS_MAXIMO: i64 = 20;
const LETRAS_MAXIMO: usize = 20_000;
/// Até quanto depois da hora ainda roda: o computador pode ter ligado mais tarde
/// ou a equipe podia estar ocupada. Depois disso, espera o usuário.
const TOLERANCIA: &str = "-3 hours";

#[derive(Serialize)]
pub struct Rotina {
    pub id: i64,
    pub projeto_id: i64,
    /// "equipe" ou "agente".
    tipo: String,
    agente_id: Option<i64>,
    agente: Option<String>,
    pub pedido: String,
    hora: String,
    /// Um bit por dia, a partir do domingo.
    dias: i64,
    ativa: bool,
    proxima_em: Option<String>,
    ultima_em: Option<String>,
    pub perdida_em: Option<String>,
    aviso: String,
}

/// Usado para criar e editar; ao editar, campo ausente não muda.
#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct DadosRotina {
    pedido: Option<String>,
    tipo: Option<String>,
    agente_id: Option<i64>,
    hora: Option<String>,
    dias: Option<i64>,
    ativa: Option<bool>,
}

/// O que uma rotina pôs em andamento.
pub enum Disparo {
    Missao(i64, Execucao),
    Conversa(Execucao),
    /// A sala ou o agente estão trabalhando: tenta de novo depois.
    Ocupada,
}

const TUDO: &str =
    "SELECT r.*, a.nome AS agente FROM rotinas r LEFT JOIN agentes a ON a.id = r.agente_id";

impl Rotina {
    fn ler(l: &Row) -> rusqlite::Result<Self> {
        Ok(Self {
            id: l.get("id")?,
            projeto_id: l.get("projeto_id")?,
            tipo: l.get("tipo")?,
            agente_id: l.get("agente_id")?,
            agente: l.get("agente")?,
            pedido: l.get("pedido")?,
            hora: l.get("hora")?,
            dias: l.get("dias")?,
            ativa: l.get("ativa")?,
            proxima_em: l.get("proxima_em")?,
            ultima_em: l.get("ultima_em")?,
            perdida_em: l.get("perdida_em")?,
            aviso: l.get("aviso")?,
        })
    }
}

pub fn listar(con: &Connection, projeto_id: i64) -> Resultado<Vec<Rotina>> {
    banco::projeto(con, projeto_id)?;
    let mut c = con.prepare_cached(&format!(
        "{TUDO} WHERE r.projeto_id = ? ORDER BY r.hora, r.id"
    ))?;
    Ok(c.query_map([projeto_id], Rotina::ler)?
        .collect::<Result<_, _>>()?)
}

fn rotina(con: &Connection, id: i64) -> Resultado<Rotina> {
    Ok(con.query_row(&format!("{TUDO} WHERE r.id = ?"), [id], Rotina::ler)?)
}

pub fn sala(con: &Connection, id: i64) -> Resultado<i64> {
    Ok(rotina(con, id)?.projeto_id)
}

/// A próxima hora marcada depois de agora, em UTC.
fn proxima(con: &Connection, hora: &str, dias: i64) -> Resultado<String> {
    // Oito dias: uma rotina só de hoje, que já passou, cai na semana que vem.
    con.query_row(
        &format!(
            "WITH RECURSIVE n(i) AS (SELECT 0 UNION ALL SELECT i + 1 FROM n WHERE i < 8),
               d AS (SELECT date('now', 'localtime', i || ' days') AS dia FROM n),
               h AS (SELECT dia, strftime({FORMATO}, dia || ' ' || ?1, 'utc') AS quando FROM d)
             SELECT quando FROM h WHERE (?2 >> CAST(strftime('%w', dia) AS INTEGER)) & 1
               AND quando > strftime({FORMATO}, 'now') ORDER BY quando LIMIT 1"
        ),
        params![hora, dias],
        |l| l.get(0),
    )
    .optional()?
    .ok_or_else(|| Erro::invalido("Escolha pelo menos um dia da semana."))
}

pub fn hora_valida(h: &str) -> bool {
    let b = h.as_bytes();
    let n = |i: usize| b[i].is_ascii_digit().then(|| b[i] - b'0');
    b.len() == 5
        && b[2] == b':'
        && matches!((n(0), n(1), n(3), n(4)), (Some(a), Some(b), Some(c), Some(_)) if a * 10 + b < 24 && c < 6)
}

pub fn salvar(
    con: &Connection,
    projeto_id: i64,
    id: Option<i64>,
    d: DadosRotina,
) -> Resultado<Rotina> {
    let antes = id.map(|i| rotina(con, i)).transpose()?;
    let projeto_id = antes.as_ref().map_or(projeto_id, |a| a.projeto_id);
    let equipe = banco::agentes(con, projeto_id)?;
    if antes.is_none() {
        banco::projeto(con, projeto_id)?;
        let n: i64 = con.query_row(
            "SELECT count(*) FROM rotinas WHERE projeto_id = ?",
            [projeto_id],
            |l| l.get(0),
        )?;
        if n >= ROTINAS_MAXIMO {
            return Err(Erro::invalido("Cada sala pode ter até 20 rotinas."));
        }
    }
    let falta = |campo: &str| Erro::invalido(format!("Falta o campo \"{campo}\"."));
    let so_liga = antes.is_some() && d.pedido.is_none() && d.hora.is_none() && d.dias.is_none();
    let pedido = d
        .pedido
        .or_else(|| antes.as_ref().map(|a| a.pedido.clone()))
        .ok_or_else(|| falta("pedido"))?;
    let pedido = pedido.trim();
    if pedido.is_empty() || pedido.chars().count() > LETRAS_MAXIMO {
        return Err(Erro::invalido("Escreva o que a equipe deve fazer."));
    }
    let hora = d
        .hora
        .or_else(|| antes.as_ref().map(|a| a.hora.clone()))
        .ok_or_else(|| falta("hora"))?;
    if !hora_valida(&hora) {
        return Err(Erro::invalido("Escreva a hora assim: 09:00."));
    }
    let dias = d
        .dias
        .or_else(|| antes.as_ref().map(|a| a.dias))
        .ok_or_else(|| falta("dias"))?;
    if !(1..=127).contains(&dias) {
        return Err(Erro::invalido("Escolha pelo menos um dia da semana."));
    }
    // O destino muda inteiro: tipo e agente juntos.
    let (tipo, agente_id) = match (d.tipo, &antes) {
        (Some(t), _) => (t, d.agente_id),
        (None, Some(a)) => (a.tipo.clone(), a.agente_id),
        (None, None) => return Err(falta("tipo")),
    };
    let ativa = d
        .ativa
        .unwrap_or_else(|| antes.as_ref().is_none_or(|a| a.ativa));
    let agente_id = match tipo.as_str() {
        "equipe" => None,
        "agente" => {
            let certo = agente_id.is_some_and(|a| equipe.iter().any(|e| e.id == a));
            if ativa && !certo {
                return Err(Erro::invalido("Escolha um agente desta sala."));
            }
            agente_id.filter(|_| certo)
        }
        _ => return Err(Erro::invalido("Escolha a equipe ou um agente.")),
    };
    let proxima = ativa.then(|| proxima(con, &hora, dias)).transpose()?;
    let id = con.query_row(
        "INSERT INTO rotinas (id, projeto_id, tipo, agente_id, pedido, hora, dias, ativa, proxima_em)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)
         ON CONFLICT (id) DO UPDATE SET tipo = ?3, agente_id = ?4, pedido = ?5, hora = ?6,
           dias = ?7, ativa = ?8, proxima_em = ?9, aviso = '',
           perdida_em = iif(?10, perdida_em, NULL)
         RETURNING id",
        params![
            id, projeto_id, tipo, agente_id, pedido, hora, dias, ativa, proxima, so_liga && ativa
        ],
        |l| l.get(0),
    )?;
    rotina(con, id)
}

pub fn excluir(con: &Connection, id: i64) -> Resultado<i64> {
    Ok(con.query_row(
        "DELETE FROM rotinas WHERE id = ? RETURNING projeto_id",
        [id],
        |l| l.get(0),
    )?)
}

/// Sem o agente, a rotina dele para: não pode virar trabalho para a equipe toda.
pub fn agente_saiu(con: &Connection, agente_id: i64) -> Resultado<()> {
    con.execute(
        "UPDATE rotinas SET ativa = 0, proxima_em = NULL, aviso = 'O agente saiu da sala.'
         WHERE agente_id = ?",
        [agente_id],
    )?;
    Ok(())
}

/// As que chegaram na hora e as que passaram demais dela. Estas ficam marcadas
/// uma vez só, por mais dias que o computador tenha ficado desligado.
pub fn vencidas(con: &mut Connection) -> Resultado<(Vec<i64>, Vec<Rotina>)> {
    let tx = con.transaction()?;
    let velhas: Vec<Rotina> = tx
        .prepare_cached(&format!(
            "{TUDO} WHERE r.ativa = 1 AND NOT (SELECT guardada FROM projetos WHERE id = r.projeto_id) AND r.proxima_em < strftime({FORMATO}, 'now', '{TOLERANCIA}')"
        ))?
        .query_map([], Rotina::ler)?
        .collect::<Result<_, _>>()?;
    for r in &velhas {
        tx.execute(
            "UPDATE rotinas SET perdida_em = proxima_em, proxima_em = ? WHERE id = ?",
            params![proxima(&tx, &r.hora, r.dias)?, r.id],
        )?;
    }
    let prontas = tx
        .prepare_cached(&format!(
            "SELECT id FROM rotinas WHERE ativa = 1 AND NOT (SELECT guardada FROM projetos WHERE id = projeto_id) AND proxima_em <= strftime({FORMATO}, 'now')
             ORDER BY proxima_em, id"
        ))?
        .query_map([], |l| l.get(0))?
        .collect::<Result<_, _>>()?;
    tx.commit()?;
    Ok((prontas, velhas))
}

/// Faz o pedido da rotina e já marca a próxima vez, tudo junto ou nada.
pub fn disparar(con: &mut Connection, id: i64) -> Resultado<Disparo> {
    let tx = con.transaction()?;
    let r = rotina(&tx, id)?;
    let ocupada: bool = tx.query_row(
        "SELECT iif(?2 IS NULL,
           EXISTS (SELECT 1 FROM missoes WHERE projeto_id = ?1 AND estado = 'ativa'),
           EXISTS (SELECT 1 FROM execucoes WHERE agente_id = ?2 AND estado IN ('fila', 'rodando')))",
        params![r.projeto_id, r.agente_id],
        |l| l.get(0),
    )?;
    if ocupada {
        return Ok(Disparo::Ocupada);
    }
    let feito = match (r.tipo.as_str(), r.agente_id) {
        ("equipe", _) => {
            let (m, e) = quadro::criar_em(
                &tx,
                r.projeto_id,
                NovaMissao {
                    // Ninguém está olhando: o plano ficaria esperando.
                    plano: Some(false),
                    ..NovaMissao::de(&r.pedido)
                },
            )?;
            tx.execute("UPDATE missoes SET rotina_id = ? WHERE id = ?", [id, m])?;
            Disparo::Missao(m, e)
        }
        (_, Some(agente)) => {
            let sessao = banco::conversa_do_agente(&tx, r.projeto_id, agente)?;
            let e = banco::enfileirar(&tx, sessao, &r.pedido)?;
            tx.execute(
                "UPDATE execucoes SET rotina_id = ? WHERE id = ?",
                [id, e.id],
            )?;
            Disparo::Conversa(e)
        }
        _ => return Err(Erro::conflito("O agente saiu da sala.")),
    };
    let proxima = r.ativa.then(|| proxima(&tx, &r.hora, r.dias)).transpose()?;
    tx.execute(
        &format!(
            "UPDATE rotinas SET ultima_em = strftime({FORMATO}, 'now'), perdida_em = NULL,
             aviso = '', proxima_em = ? WHERE id = ?"
        ),
        params![proxima, id],
    )?;
    tx.commit()?;
    Ok(feito)
}

/// Não deu para fazer o pedido: diz por quê e espera a próxima vez.
pub fn falhou(con: &Connection, id: i64, motivo: &str) -> Resultado<Rotina> {
    let r = rotina(con, id)?;
    con.execute(
        "UPDATE rotinas SET aviso = ?, perdida_em = proxima_em, proxima_em = ? WHERE id = ?",
        params![motivo, proxima(con, &r.hora, r.dias)?, id],
    )?;
    rotina(con, id)
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn a_proxima_hora_cai_no_dia_certo() {
        let con = Connection::open_in_memory().unwrap();
        let local = |s: &str| -> String {
            con.query_row("SELECT strftime('%w %H:%M', ?, 'localtime')", [s], |l| {
                l.get(0)
            })
            .unwrap()
        };
        for dia in 0..7 {
            for hora in ["00:00", "09:30", "23:59"] {
                let p = proxima(&con, hora, 1 << dia).unwrap();
                assert_eq!(local(&p), format!("{dia} {hora}"));
                let cabe: bool = con
                    .query_row(
                        &format!(
                            "SELECT ?1 > strftime({FORMATO}, 'now') AND
                                    ?1 <= strftime({FORMATO}, 'now', '8 days')"
                        ),
                        [&p],
                        |l| l.get(0),
                    )
                    .unwrap();
                assert!(cabe, "{p}");
            }
        }
        assert!(proxima(&con, "09:00", 0).is_err());
        assert!(hora_valida("23:59") && hora_valida("00:00"));
        for h in ["24:00", "9:00", "09:60", "ab:cd", "09-00", ""] {
            assert!(!hora_valida(h), "{h}");
        }
    }
}
