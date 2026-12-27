//! Quanto cada sala e cada agente gastam do plano.
//!
//! A medida é o custo que o Claude Code estima para cada execução. No plano ele
//! não é cobrado, mas compara bem modelos e tamanhos de conversa.

use crate::{
    banco::{self, FORMATO},
    erro::{Erro, Resultado},
    provedor,
};
use rusqlite::{Connection, params};
use serde_json::{Value, json};

/// O gasto da sala `p` desde o começo do dia ou da semana, no relógio daqui.
/// A semana começa na segunda.
const GASTO: &str = "(SELECT COALESCE(sum(x.custo_estimado_usd), 0) FROM execucoes x
     JOIN sessoes y ON y.id = x.sessao_id WHERE y.projeto_id = p.id
       AND COALESCE(x.terminada_em, x.iniciada_em) >= iif(p.teto_periodo = 'dia',
         strftime('%Y-%m-%dT%H:%M:%fZ', 'now', 'localtime', 'start of day', 'utc'),
         strftime('%Y-%m-%dT%H:%M:%fZ', 'now', 'localtime', '-6 days', 'weekday 1', 'start of day', 'utc')))";

/// Condição para a sala `p` ter chegado ao teto.
pub fn estourou() -> String {
    format!("(p.teto_usd > 0 AND {GASTO} >= p.teto_usd)")
}

pub fn no_teto(con: &Connection) -> Resultado<Vec<(i64, String)>> {
    let mut c = con.prepare_cached(&format!(
        "SELECT p.id, p.nome FROM projetos p WHERE {} ORDER BY p.id",
        estourou()
    ))?;
    Ok(c.query_map([], |l| Ok((l.get(0)?, l.get(1)?)))?
        .collect::<Result<_, _>>()?)
}

fn linhas(
    con: &Connection,
    sql: &str,
    p: impl rusqlite::Params,
    f: impl FnMut(&rusqlite::Row) -> rusqlite::Result<Value>,
) -> Resultado<Vec<Value>> {
    let mut c = con.prepare_cached(sql)?;
    Ok(c.query_map(p, f)?.collect::<Result<_, _>>()?)
}

/// Os últimos `dias`, contando hoje.
pub fn ver(con: &Connection, dias: i64) -> Resultado<Value> {
    if !(1..=31).contains(&dias) {
        return Err(Erro::invalido("Escolha de 1 a 31 dias."));
    }
    let (primeiro, desde): (String, String) = con.query_row(
        &format!(
            "WITH d AS (SELECT date('now', 'localtime', ?1 || ' days') AS dia)
             SELECT dia, strftime({FORMATO}, dia, 'utc') FROM d"
        ),
        [1 - dias],
        |l| Ok((l.get(0)?, l.get(1)?)),
    )?;
    let calendario: Vec<String> = con
        .prepare_cached(
            "WITH RECURSIVE n(i) AS (SELECT 0 UNION ALL SELECT i + 1 FROM n WHERE i + 1 < ?2)
             SELECT date(?1, i || ' days') FROM n",
        )?
        .query_map(params![primeiro, dias], |l| l.get(0))?
        .collect::<Result<_, _>>()?;
    let quando = "COALESCE(e.terminada_em, e.iniciada_em)";
    let agentes = linhas(
        con,
        &format!(
            "SELECT s.projeto_id, e.agente_id, a.nome, a.modelo, count(*),
               sum({g}), sum(COALESCE({}, 0) AND e.plano_b = 0),
               sum(e.tokens_entrada + e.tokens_saida), sum(e.tokens_cache), sum(e.custo_estimado_usd),
               sum(NOT {} AND NOT {g})
             FROM execucoes e JOIN sessoes s ON s.id = e.sessao_id LEFT JOIN agentes a ON a.id = e.agente_id
             WHERE {quando} >= ? GROUP BY s.projeto_id, e.agente_id
             ORDER BY sum(e.custo_estimado_usd) DESC, count(*) DESC",
            provedor::sql_claude("e.modelo_pedido"),
            provedor::sql_claude("e.modelo"),
            g = provedor::sql_gratuito("e.modelo")
        ),
        [&desde],
        |l| {
            Ok(
                json!({"projeto_id": l.get::<_, i64>(0)?, "agente_id": l.get::<_, Option<i64>>(1)?,
                "nome": l.get::<_, Option<String>>(2)?, "modelo": l.get::<_, Option<String>>(3)?,
                "pedidos": l.get::<_, i64>(4)?, "gratuitos": l.get::<_, i64>(5)?,
                "economizados": l.get::<_, i64>(6)?, "tokens": l.get::<_, i64>(7)?,
                "tokens_cache": l.get::<_, i64>(8)?, "custo_usd": l.get::<_, f64>(9)?,
                "externas": l.get::<_, i64>(10)?}),
            )
        },
    )?;
    let por_dia = linhas(
        con,
        &format!(
            "SELECT date({quando}, 'localtime'), s.projeto_id, count(*), sum(e.custo_estimado_usd)
             FROM execucoes e JOIN sessoes s ON s.id = e.sessao_id
             WHERE {quando} >= ? GROUP BY 1, 2 ORDER BY 1, 2"
        ),
        [&desde],
        |l| {
            Ok(
                json!({"dia": l.get::<_, String>(0)?, "projeto_id": l.get::<_, i64>(1)?,
                "pedidos": l.get::<_, i64>(2)?, "custo_usd": l.get::<_, f64>(3)?}),
            )
        },
    )?;
    let salas = linhas(
        con,
        &format!(
            "SELECT p.id, p.nome, p.teto_usd, p.teto_periodo, {GASTO} FROM projetos p ORDER BY p.id"
        ),
        [],
        |l| {
            Ok(
                json!({"id": l.get::<_, i64>(0)?, "nome": l.get::<_, String>(1)?,
                "teto_usd": l.get::<_, f64>(2)?, "teto_periodo": l.get::<_, String>(3)?,
                "gasto_usd": l.get::<_, f64>(4)?}),
            )
        },
    )?;
    let rodando = linhas(
        con,
        "SELECT s.projeto_id, a.nome, e.modelo, e.iniciada_em FROM execucoes e
         JOIN sessoes s ON s.id = e.sessao_id LEFT JOIN agentes a ON a.id = e.agente_id
         WHERE e.estado = 'rodando' ORDER BY e.id",
        [],
        |l| {
            Ok(
                json!({"projeto_id": l.get::<_, i64>(0)?, "agente": l.get::<_, Option<String>>(1)?,
                "modelo": l.get::<_, String>(2)?, "iniciada_em": l.get::<_, Option<String>>(3)?}),
            )
        },
    )?;
    Ok(
        json!({"dias": calendario, "salas": salas, "agentes": agentes, "por_dia": por_dia,
        "rodando": rodando}),
    )
}

/// O modelo um degrau abaixo, se houver.
fn mais_leve(modelo: &str) -> Option<&'static str> {
    if !provedor::claude(modelo) {
        None
    } else if modelo.contains("opus") || modelo.contains("fable") {
        Some("sonnet")
    } else if modelo.contains("sonnet") {
        Some("haiku")
    } else {
        None
    }
}

/// Conferir, opinar na reunião ou cumprir uma tarefa que o coordenador marcou.
/// Conversas com o usuário e quem coordena ficam com o modelo escolhido.
fn simples(con: &Connection, execucao: i64) -> Resultado<bool> {
    Ok(con.query_row(
        "SELECT EXISTS (SELECT 1 FROM execucoes e JOIN missoes m ON m.id = e.missao_id
           LEFT JOIN tarefas t ON t.execucao_id = e.id
           WHERE e.id = ? AND e.agente_id IS NOT m.coordenador_id
             AND (m.tipo = 'reuniao' OR t.fase = 'revisao' OR t.simples = 1))",
        [execucao],
        |l| l.get(0),
    )?)
}

/// Decide o modelo na hora de começar. `usado` é a parte já gasta do limite de
/// 5 horas, se for conhecida. Diz se trocou por um mais leve.
pub fn escolher_modelo(
    con: &Connection,
    e: &mut banco::Execucao,
    usado: Option<f64>,
) -> Resultado<bool> {
    // Depois de uma pausa, o limite pode ter renovado: parte sempre do original.
    let original = e.modelo_pedido.take().unwrap_or_else(|| e.modelo.clone());
    let (ligado, em): (bool, f64) =
        // Com reserva, o Claude para antes dos 80%: a economia começa dez pontos antes disso.
        con.query_row(
            "SELECT economico, iif(reserva, min(economico_em, max(90 - reserva_janela, 5)), economico_em)
             FROM ajustes",
            [],
            |l| Ok((l.get(0)?, l.get(1)?)),
        )?;
    let perto = ligado && usado.is_some_and(|u| u * 100.0 >= em);
    let leve = mais_leve(&original).filter(|_| perto);
    match leve {
        // Quem deixou o programa escolher aceita descer um degrau, menos no que é difícil.
        Some(m) if simples(con, e.id)? || (!e.escolha.is_empty() && original == "sonnet") => {
            e.modelo = m.to_owned();
            e.modelo_pedido = Some(original);
        }
        _ => e.modelo = original,
    }
    con.execute(
        "UPDATE execucoes SET modelo = ?, modelo_pedido = ? WHERE id = ?",
        params![e.modelo, e.modelo_pedido, e.id],
    )?;
    Ok(e.modelo_pedido.is_some())
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn a_semana_comeca_na_segunda() {
        let con = Connection::open_in_memory().unwrap();
        for (dia, segunda) in [
            ("2026-12-21", "2026-12-21"),
            ("2026-12-25", "2026-12-21"),
            ("2026-12-27", "2026-12-21"),
            ("2026-12-28", "2026-12-28"),
        ] {
            let r: String = con
                .query_row("SELECT date(?, '-6 days', 'weekday 1')", [dia], |l| {
                    l.get(0)
                })
                .unwrap();
            assert_eq!(r, segunda);
        }
    }

    #[test]
    fn so_desce_um_degrau_e_nunca_mexe_nos_gratuitos() {
        assert_eq!(mais_leve("opus"), Some("sonnet"));
        assert_eq!(mais_leve("claude-sonnet-5-6"), Some("haiku"));
        assert_eq!(mais_leve("haiku"), None);
        assert_eq!(mais_leve("openrouter:x/opus:free"), None);
        assert_eq!(mais_leve("gemini:claude-opus"), None);
    }
}
