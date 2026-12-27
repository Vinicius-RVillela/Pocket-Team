//! Quanto do limite de 5 horas uma missão costuma gastar, pelo que as últimas gastaram.

use crate::erro::Resultado;
use rusqlite::{Connection, params};
use serde_json::{Value, json};

/// Menos que isto não dá para dizer nada.
const MINIMO: usize = 3;

/// Guarda o uso do limite, de 0 a 1, antes do primeiro pedido e depois do último.
pub fn anotar(con: &Connection, missao: i64, usado: f64) -> Resultado<()> {
    con.execute(
        "UPDATE missoes SET gasto_antes = COALESCE(gasto_antes, ?1),
           gasto_depois = iif(estado = 'ativa', NULL, ?1) WHERE id = ?2",
        params![usado, missao],
    )?;
    Ok(())
}

/// A mediana das últimas dez. Uma missão que atravessou a renovação fica de fora.
pub fn ver(con: &Connection) -> Resultado<Value> {
    let mut gastos: Vec<f64> = con
        .prepare_cached(
            "SELECT gasto_depois - gasto_antes FROM missoes
             WHERE gasto_depois >= gasto_antes ORDER BY id DESC LIMIT 10",
        )?
        .query_map([], |l| l.get(0))?
        .collect::<Result<_, _>>()?;
    let n = gastos.len();
    gastos.sort_by(f64::total_cmp);
    let por_cento = (n >= MINIMO).then(|| (gastos[(n - 1) / 2] + gastos[n / 2]) / 2.0 * 100.0);
    // Quanto costuma demorar: a missão inteira e cada pedido de cada agente, em segundos.
    let missao = mediana(
        con,
        "SELECT (julianday(terminada_em) - julianday(criada_em)) * 86400 FROM missoes
         WHERE estado = 'concluida' AND tipo = 'missao' AND terminada_em IS NOT NULL AND ?1 = 0
         ORDER BY id DESC LIMIT 10",
        0,
    )?;
    let mut agentes = serde_json::Map::new();
    let ids: Vec<i64> = con
        .prepare_cached("SELECT id FROM agentes")?
        .query_map([], |l| l.get(0))?
        .collect::<Result<_, _>>()?;
    for id in ids {
        let s = mediana(
            con,
            "SELECT (julianday(terminada_em) - julianday(iniciada_em)) * 86400 FROM execucoes
             WHERE agente_id = ?1 AND estado = 'concluida' AND iniciada_em IS NOT NULL
             ORDER BY id DESC LIMIT 10",
            id,
        )?;
        if let Some(s) = s {
            agentes.insert(id.to_string(), json!(s.round()));
        }
    }
    Ok(
        json!({"por_cento": por_cento, "missoes": n, "missao_s": missao.map(f64::round), "agentes_s": agentes}),
    )
}

fn mediana(con: &Connection, sql: &str, id: i64) -> Resultado<Option<f64>> {
    let mut v: Vec<f64> = con
        .prepare_cached(sql)?
        .query_map([id], |l| l.get(0))?
        .collect::<Result<_, _>>()?;
    v.sort_by(f64::total_cmp);
    let n = v.len();
    Ok((n >= MINIMO).then(|| (v[(n - 1) / 2] + v[n / 2]) / 2.0))
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn so_preve_com_historico_e_ignora_a_renovacao() {
        let con = Connection::open_in_memory().unwrap();
        con.execute_batch(
            "CREATE TABLE missoes (id INTEGER PRIMARY KEY, estado TEXT, gasto_antes REAL, gasto_depois REAL,
                                   tipo TEXT DEFAULT 'missao', criada_em TEXT, terminada_em TEXT);
             CREATE TABLE agentes (id INTEGER PRIMARY KEY);
             CREATE TABLE execucoes (agente_id INTEGER, estado TEXT, iniciada_em TEXT, terminada_em TEXT, id INTEGER PRIMARY KEY);
             INSERT INTO agentes VALUES (1), (2);
             INSERT INTO execucoes (agente_id, estado, iniciada_em, terminada_em) VALUES
               (1, 'concluida', '2026-01-01T10:00:00Z', '2026-01-01T10:01:00Z'),
               (1, 'concluida', '2026-01-01T10:00:00Z', '2026-01-01T10:02:00Z'),
               (1, 'concluida', '2026-01-01T10:00:00Z', '2026-01-01T10:09:00Z'),
               (2, 'concluida', '2026-01-01T10:00:00Z', '2026-01-01T10:01:00Z');
             INSERT INTO missoes (estado) VALUES ('ativa'), ('ativa'), ('ativa'), ('ativa');",
        )
        .unwrap();
        // Três missões de 4, 8 e 10 por cento, e uma que atravessou a renovação.
        for (id, antes, depois) in [
            (1, 0.1, 0.14),
            (2, 0.2, 0.28),
            (3, 0.9, 0.05),
            (4, 0.3, 0.4),
        ] {
            anotar(&con, id, antes).unwrap();
            con.execute("UPDATE missoes SET estado = 'concluida' WHERE id = ?", [id])
                .unwrap();
            anotar(&con, id, depois).unwrap();
            if id == 2 {
                assert!(ver(&con).unwrap()["por_cento"].is_null());
            }
        }
        let v = ver(&con).unwrap();
        assert_eq!(v["missoes"], 3);
        assert!(
            (v["por_cento"].as_f64().unwrap() - 8.0).abs() < 0.001,
            "{v}"
        );
        // O agente 1 tem três pedidos; o 2 só um, e ainda não dá para dizer.
        assert_eq!(v["agentes_s"]["1"], 120.0, "{v}");
        assert!(v["agentes_s"]["2"].is_null() && v["missao_s"].is_null());
    }
}
