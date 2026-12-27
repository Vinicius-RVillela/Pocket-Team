//! O campeonato de pebolim da sala: quem ganhou de quem, e quem está com o troféu.

use crate::{
    banco,
    erro::{Erro, Resultado},
};
use rusqlite::{Connection, params};
use serde::{Deserialize, Serialize};

const GOLS: i64 = 5;
/// As mais velhas saem: a mesa não para nunca.
const GUARDADAS: i64 = 3_000;

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Partida {
    vencedor: i64,
    perdedor: i64,
    /// Gols de quem perdeu; quem vence faz cinco.
    sofridos: i64,
}

#[derive(Serialize)]
struct Linha {
    nome: String,
    vitorias: i64,
    jogos: i64,
    saldo: i64,
}

#[derive(Serialize)]
struct Placar {
    vencedor: String,
    perdedor: String,
    gols: i64,
    sofridos: i64,
    jogada_em: String,
}

#[derive(Serialize)]
pub struct Campeonato {
    mes: Vec<Linha>,
    sempre: Vec<Linha>,
    ultimas: Vec<Placar>,
}

fn tabela(con: &Connection, projeto: i64, do_mes: bool) -> Resultado<Vec<Linha>> {
    // Quem trocou de nome continua sendo a mesma pessoa; quem saiu fica pelo nome.
    let mut q = con.prepare_cached(
        "WITH j(id, nome, venceu, saldo) AS (
           SELECT vencedor_id, vencedor, 1, gols - sofridos FROM partidas WHERE projeto_id = ?1
             AND (NOT ?2 OR strftime('%Y-%m', jogada_em, 'localtime') = strftime('%Y-%m', 'now', 'localtime'))
           UNION ALL
           SELECT perdedor_id, perdedor, 0, sofridos - gols FROM partidas WHERE projeto_id = ?1
             AND (NOT ?2 OR strftime('%Y-%m', jogada_em, 'localtime') = strftime('%Y-%m', 'now', 'localtime')))
         SELECT COALESCE(a.nome, j.nome), sum(venceu), count(*), sum(saldo)
         FROM j LEFT JOIN agentes a ON a.id = j.id
         GROUP BY COALESCE('#' || j.id, j.nome) ORDER BY 2 DESC, 4 DESC, 3, 1 LIMIT 20",
    )?;
    Ok(q.query_map(params![projeto, do_mes], |l| {
        Ok(Linha {
            nome: l.get(0)?,
            vitorias: l.get(1)?,
            jogos: l.get(2)?,
            saldo: l.get(3)?,
        })
    })?
    .collect::<Result<_, _>>()?)
}

pub fn ver(con: &Connection, projeto: i64) -> Resultado<Campeonato> {
    banco::projeto(con, projeto)?;
    let mut q = con.prepare_cached(
        "SELECT vencedor, perdedor, gols, sofridos, jogada_em FROM partidas WHERE projeto_id = ?
         ORDER BY id DESC LIMIT 10",
    )?;
    let ultimas = q.query_map([projeto], |l| {
        Ok(Placar {
            vencedor: l.get(0)?,
            perdedor: l.get(1)?,
            gols: l.get(2)?,
            sofridos: l.get(3)?,
            jogada_em: l.get(4)?,
        })
    })?;
    Ok(Campeonato {
        ultimas: ultimas.collect::<Result<_, _>>()?,
        mes: tabela(con, projeto, true)?,
        sempre: tabela(con, projeto, false)?,
    })
}

pub fn jogar(con: &Connection, projeto: i64, p: &Partida) -> Resultado<Campeonato> {
    let equipe = banco::agentes(con, projeto)?;
    let nome = |id: i64| equipe.iter().find(|a| a.id == id).map(|a| a.nome.clone());
    let (Some(v), Some(d)) = (nome(p.vencedor), nome(p.perdedor)) else {
        return Err(Erro::invalido("Os dois precisam ser desta sala."));
    };
    if p.vencedor == p.perdedor || !(0..GOLS).contains(&p.sofridos) {
        return Err(Erro::invalido("Esse placar não existe."));
    }
    con.execute(
        "INSERT INTO partidas (projeto_id, vencedor_id, perdedor_id, vencedor, perdedor, gols, sofridos)
         VALUES (?, ?, ?, ?, ?, ?, ?)",
        params![projeto, p.vencedor, p.perdedor, v, d, GOLS, p.sofridos],
    )?;
    con.execute(
        "DELETE FROM partidas WHERE projeto_id = ?1 AND id <=
           (SELECT id FROM partidas WHERE projeto_id = ?1 ORDER BY id DESC LIMIT 1 OFFSET ?2)",
        params![projeto, GUARDADAS],
    )?;
    ver(con, projeto)
}

/// Zera a tabela da sala.
pub fn zerar(con: &Connection, projeto: i64) -> Resultado<()> {
    banco::projeto(con, projeto)?;
    con.execute("DELETE FROM partidas WHERE projeto_id = ?", [projeto])?;
    Ok(())
}
