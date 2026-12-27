//! O que aconteceu numa sala num dia, só com o que já está guardado.
//! O dia é o do relógio do computador; o banco guarda tudo em UTC.

use crate::{
    banco::{self, FORMATO},
    erro::{Erro, Resultado},
    provedor,
};
use rusqlite::{Connection, OptionalExtension, params};
use serde::Serialize;

const FEITOS_MAXIMO: i64 = 500;
/// Missões paradas há mais tempo que isso não voltam a cada dia no resumo.
const DIAS_PENDENTES: i64 = 7;

#[derive(Serialize)]
struct Feito {
    /// entregou, conferiu, devolveu, reuniao, concluiu, respondeu ou falhou.
    tipo: String,
    texto: String,
    quando: String,
}

#[derive(Serialize)]
struct DoAgente {
    /// `null` reúne quem já saiu da sala.
    agente_id: Option<i64>,
    nome: Option<String>,
    feitos: Vec<Feito>,
}

#[derive(Serialize)]
struct Pendente {
    /// missao, reuniao, permissao, fila ou rotina.
    tipo: String,
    texto: String,
    estado: String,
    missao_id: Option<i64>,
}

#[derive(Serialize)]
pub struct Resumo {
    dia: String,
    hoje: bool,
    agentes: Vec<DoAgente>,
    pendentes: Vec<Pendente>,
    /// Pedidos feitos ao Claude, que contam no plano.
    do_plano: i64,
    gratuitos: i64,
    /// Feitos por ChatGPT, Gemini, Grok ou Muse.
    externas: i64,
    arquivos: i64,
}

pub fn ver(con: &Connection, projeto_id: i64, dia: Option<&str>) -> Resultado<Resumo> {
    banco::projeto(con, projeto_id)?;
    let (dia, hoje, de, ate): (String, bool, String, String) = con
        .query_row(
            &format!(
                "SELECT d, d = date('now', 'localtime'), strftime({FORMATO}, d, 'utc'),
                        strftime({FORMATO}, d, '+1 day', 'utc')
                 FROM (SELECT COALESCE(?1, date('now', 'localtime')) AS d) WHERE date(d) = d"
            ),
            [dia],
            |l| Ok((l.get(0)?, l.get(1)?, l.get(2)?, l.get(3)?)),
        )
        .optional()?
        .ok_or_else(|| Erro::invalido("Esse dia não existe."))?;

    let mut agentes: Vec<DoAgente> = banco::agentes(con, projeto_id)?
        .into_iter()
        .map(|a| DoAgente {
            agente_id: Some(a.id),
            nome: Some(a.nome),
            feitos: Vec::new(),
        })
        .collect();
    let mut c = con.prepare_cached(
        "SELECT t.agente_id AS quem, 'entregou' AS tipo, t.titulo AS texto, t.terminada_em AS quando
           FROM tarefas t JOIN missoes m ON m.id = t.missao_id
           WHERE m.projeto_id = ?1 AND m.tipo = 'missao' AND t.estado = 'entregue'
             AND t.terminada_em >= ?2 AND t.terminada_em < ?3
         UNION ALL
         SELECT r.revisor_id, iif(r.aprovado, 'conferiu', 'devolveu'), t.titulo, r.criada_em
           FROM revisoes r JOIN tarefas t ON t.id = r.tarefa_id JOIN missoes m ON m.id = t.missao_id
           WHERE m.projeto_id = ?1 AND r.aprovado IS NOT NULL
             AND r.criada_em >= ?2 AND r.criada_em < ?3
         UNION ALL
         SELECT t.agente_id, 'reuniao', m.pedido, max(t.terminada_em)
           FROM tarefas t JOIN missoes m ON m.id = t.missao_id
           WHERE m.projeto_id = ?1 AND m.tipo = 'reuniao' AND t.estado = 'entregue'
             AND t.terminada_em >= ?2 AND t.terminada_em < ?3
           GROUP BY m.id, t.agente_id
         UNION ALL
         SELECT m.coordenador_id, 'concluiu', m.pedido, m.terminada_em FROM missoes m
           WHERE m.projeto_id = ?1 AND m.tipo = 'missao' AND m.estado = 'concluida'
             AND m.terminada_em >= ?2 AND m.terminada_em < ?3
         UNION ALL
         SELECT e.agente_id, iif(e.estado = 'erro', 'falhou', 'respondeu'),
                iif(e.estado = 'erro', COALESCE(e.erro_mensagem, ''), e.pedido), e.terminada_em
           FROM execucoes e JOIN sessoes s ON s.id = e.sessao_id
           WHERE s.projeto_id = ?1 AND e.terminada_em >= ?2 AND e.terminada_em < ?3
             AND (e.estado = 'erro' OR (e.estado = 'concluida' AND e.missao_id IS NULL))
         ORDER BY quando DESC LIMIT ?4",
    )?;
    let mut linhas = c.query(params![projeto_id, de, ate, FEITOS_MAXIMO])?;
    while let Some(l) = linhas.next()? {
        let quem: Option<i64> = l.get(0)?;
        let texto: String = l.get(2)?;
        let feito = Feito {
            tipo: l.get(1)?,
            texto: texto.chars().take(300).collect(),
            quando: l.get(3)?,
        };
        match agentes.iter_mut().find(|a| a.agente_id == quem) {
            Some(a) => a.feitos.push(feito),
            None => agentes.push(DoAgente {
                agente_id: None,
                nome: None,
                feitos: vec![feito],
            }),
        }
    }

    let (do_plano, gratuitos, externas) = con.query_row(
        &format!(
            "SELECT count(*) FILTER (WHERE {0}), count(*) FILTER (WHERE {1}),
                    count(*) FILTER (WHERE NOT {0} AND NOT {1})
             FROM execucoes e JOIN sessoes s ON s.id = e.sessao_id
             WHERE s.projeto_id = ?1 AND e.iniciada_em >= ?2 AND e.iniciada_em < ?3",
            provedor::sql_claude("e.modelo"),
            provedor::sql_gratuito("e.modelo")
        ),
        params![projeto_id, de, ate],
        |l| Ok((l.get(0)?, l.get(1)?, l.get(2)?)),
    )?;
    let arquivos = con.query_row(
        "SELECT count(*) FROM arquivos
         WHERE projeto_id = ? AND atualizado_em >= ? AND atualizado_em < ?",
        params![projeto_id, de, ate],
        |l| l.get(0),
    )?;
    let pendentes = if hoje {
        pendentes(con, projeto_id)?
    } else {
        Vec::new()
    };
    Ok(Resumo {
        dia,
        hoje,
        agentes,
        pendentes,
        do_plano,
        gratuitos,
        externas,
        arquivos,
    })
}

/// O que ainda espera alguma coisa agora.
fn pendentes(con: &Connection, projeto_id: i64) -> Resultado<Vec<Pendente>> {
    let mut c = con.prepare_cached(&format!(
        "SELECT 'permissao', COALESCE(a.nome, 'Um agente'), p.estado, NULL FROM aprovacoes p
           JOIN execucoes e ON e.id = p.execucao_id JOIN sessoes s ON s.id = e.sessao_id
           LEFT JOIN agentes a ON a.id = e.agente_id
           WHERE s.projeto_id = ?1 AND p.estado = 'pendente'
         UNION ALL
         SELECT * FROM (SELECT tipo, pedido, estado, id FROM missoes
           WHERE projeto_id = ?1 AND estado <> 'concluida'
             AND criada_em >= strftime({FORMATO}, 'now', '-{DIAS_PENDENTES} days')
           ORDER BY id DESC LIMIT 30)
         UNION ALL
         SELECT 'fila', e.pedido, e.estado, NULL FROM execucoes e
           JOIN sessoes s ON s.id = e.sessao_id
           WHERE s.projeto_id = ?1 AND e.missao_id IS NULL AND e.estado IN ('fila', 'rodando')
         UNION ALL
         SELECT 'rotina', pedido, 'perdida', NULL FROM rotinas
           WHERE projeto_id = ?1 AND perdida_em IS NOT NULL"
    ))?;
    Ok(c.query_map([projeto_id], |l| {
        let texto: String = l.get(1)?;
        Ok(Pendente {
            tipo: l.get(0)?,
            texto: texto.chars().take(300).collect(),
            estado: l.get(2)?,
            missao_id: l.get(3)?,
        })
    })?
    .collect::<Result<_, _>>()?)
}

#[derive(Serialize)]
pub struct DaSemana {
    /// `None`: quem já saiu da sala.
    nome: Option<String>,
    mensagens: i64,
    entregas: i64,
    falhas: i64,
    tokens: i64,
    /// O que custaria pela API: estimativa, no plano não é cobrado.
    custo: f64,
}

#[derive(Serialize)]
pub struct Semana {
    /// Segunda e domingo, no calendário do computador.
    de: String,
    ate: String,
    atual: bool,
    agentes: Vec<DaSemana>,
    /// Gasto estimado de cada um dos sete dias.
    dias: Vec<f64>,
    custo_anterior: f64,
    mensagens_anterior: i64,
    missoes: i64,
}

/// A semana que começou há `atras` segundas-feiras; 0 é a de agora.
pub fn semana(con: &Connection, projeto_id: i64, atras: i64) -> Resultado<Semana> {
    banco::projeto(con, projeto_id)?;
    if !(0..=104).contains(&atras) {
        return Err(Erro::invalido("Essa semana é antiga demais."));
    }
    // Os limites em UTC da segunda deste, da passada e da que vem.
    let (de, ate, inicio, fim, antes): (String, String, String, String, String) = con.query_row(
        &format!(
            "WITH s AS (SELECT date('now', 'localtime', '-6 days', 'weekday 1', ?1 || ' days') AS d)
             SELECT d, date(d, '+6 days'), strftime({FORMATO}, d, 'utc'),
                    strftime({FORMATO}, d, '+7 days', 'utc'), strftime({FORMATO}, d, '-7 days', 'utc')
             FROM s"
        ),
        [-7 * atras],
        |l| Ok((l.get(0)?, l.get(1)?, l.get(2)?, l.get(3)?, l.get(4)?)),
    )?;
    const DA_SALA: &str = "FROM execucoes e JOIN sessoes s ON s.id = e.sessao_id
         LEFT JOIN agentes a ON a.id = e.agente_id
         WHERE s.projeto_id = ?1 AND COALESCE(e.terminada_em, e.iniciada_em) >= ?2
           AND COALESCE(e.terminada_em, e.iniciada_em) < ?3";
    let mut agentes: Vec<(Option<i64>, DaSemana)> = con
        .prepare_cached(&format!(
            "SELECT e.agente_id, a.nome, count(*), count(*) FILTER (WHERE e.estado = 'erro'),
                    sum(e.tokens_entrada + e.tokens_saida), sum(e.custo_estimado_usd)
             {DA_SALA} GROUP BY e.agente_id ORDER BY 6 DESC, 3 DESC"
        ))?
        .query_map(params![projeto_id, inicio, fim], |l| {
            Ok((
                l.get(0)?,
                DaSemana {
                    nome: l.get(1)?,
                    mensagens: l.get(2)?,
                    entregas: 0,
                    falhas: l.get(3)?,
                    tokens: l.get(4)?,
                    custo: l.get(5)?,
                },
            ))
        })?
        .collect::<Result<_, _>>()?;
    let mut c = con.prepare_cached(
        "SELECT t.agente_id, count(*) FROM tarefas t JOIN missoes m ON m.id = t.missao_id
         WHERE m.projeto_id = ?1 AND m.tipo = 'missao' AND t.estado = 'entregue'
           AND t.terminada_em >= ?2 AND t.terminada_em < ?3 GROUP BY t.agente_id",
    )?;
    let mut linhas = c.query(params![projeto_id, inicio, fim])?;
    while let Some(l) = linhas.next()? {
        let (quem, quantas): (Option<i64>, i64) = (l.get(0)?, l.get(1)?);
        if let Some((_, a)) = agentes.iter_mut().find(|(id, _)| *id == quem) {
            a.entregas = quantas;
        }
    }
    let mut dias = vec![0.0; 7];
    let mut c = con.prepare_cached(&format!(
        "SELECT CAST(julianday(date(COALESCE(e.terminada_em, e.iniciada_em), 'localtime'))
                     - julianday(?4) AS INTEGER), sum(e.custo_estimado_usd)
         {DA_SALA} GROUP BY 1"
    ))?;
    let mut linhas = c.query(params![projeto_id, inicio, fim, de])?;
    while let Some(l) = linhas.next()? {
        if let Some(d) = usize::try_from(l.get::<_, i64>(0)?)
            .ok()
            .and_then(|i| dias.get_mut(i))
        {
            *d = l.get(1)?;
        }
    }
    let (custo_anterior, mensagens_anterior) = con.query_row(
        &format!("SELECT COALESCE(sum(e.custo_estimado_usd), 0), count(*) {DA_SALA}"),
        params![projeto_id, antes, inicio],
        |l| Ok((l.get(0)?, l.get(1)?)),
    )?;
    let missoes = con.query_row(
        "SELECT count(*) FROM missoes WHERE projeto_id = ?1 AND tipo = 'missao' AND estado = 'concluida'
           AND terminada_em >= ?2 AND terminada_em < ?3",
        params![projeto_id, inicio, fim],
        |l| l.get(0),
    )?;
    Ok(Semana {
        de,
        ate,
        atual: atras == 0,
        agentes: agentes.into_iter().map(|(_, a)| a).collect(),
        dias,
        custo_anterior,
        mensagens_anterior,
        missoes,
    })
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn semana_soma_so_o_que_e_dela() {
        let c = banco::de_teste();
        c.execute_batch(
                    "INSERT INTO projetos (nome) VALUES ('Loja');
                     INSERT INTO agentes (projeto_id, nome, papel, modelo) VALUES (1, 'Ana', 'x', 'sonnet');
                     INSERT INTO sessoes (projeto_id, agente_id, titulo) VALUES (1, 1, 't');
                     INSERT INTO execucoes (sessao_id, agente_id, pedido, modelo, estado, custo_estimado_usd, tokens_saida, terminada_em)
                     VALUES (1, 1, 'a', 'sonnet', 'concluida', 0.5, 10, strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
                            (1, 1, 'b', 'sonnet', 'erro', 0.25, 5, strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
                            (1, 1, 'c', 'sonnet', 'concluida', 2.0, 5, strftime('%Y-%m-%dT%H:%M:%fZ', 'now', '-7 days'));",
                )
        .unwrap();
        let (s, antiga) = (semana(&c, 1, 0).unwrap(), semana(&c, 1, 1).unwrap());
        assert!(s.atual && !antiga.atual);
        assert_eq!(
            (
                s.agentes[0].mensagens,
                s.agentes[0].falhas,
                s.agentes[0].tokens
            ),
            (2, 1, 15)
        );
        assert_eq!(
            (s.agentes[0].custo, s.custo_anterior, s.mensagens_anterior),
            (0.75, 2.0, 1)
        );
        assert_eq!(s.dias.iter().sum::<f64>(), 0.75);
        assert_eq!(antiga.agentes[0].custo, 2.0);
    }
}
