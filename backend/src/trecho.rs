//! Ajustar só um pedaço do resultado de uma missão.
//!
//! O agente devolve apenas o pedaço novo e o programa o encaixa: o resto do texto
//! fica idêntico, letra por letra.

use crate::{
    banco::{self, Execucao},
    erro::{Erro, Resultado},
    quadro,
};
use rusqlite::{Connection, OptionalExtension, params};
use serde::{Deserialize, Serialize};

const PEDIDO_MAXIMO: usize = 4_000;

#[derive(Serialize)]
pub struct Trecho {
    id: i64,
    pedido: String,
    estado: String,
    aviso: String,
    criado_em: String,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Novo {
    /// Posições em letras no resultado, e o que está entre elas para conferir.
    de: usize,
    ate: usize,
    texto: String,
    pedido: String,
}

fn cortar(t: &str, de: usize, ate: usize) -> Option<(String, String, String)> {
    let l: Vec<char> = t.chars().collect();
    (de < ate && ate <= l.len()).then(|| {
        (
            l[..de].iter().collect(),
            l[de..ate].iter().collect(),
            l[ate..].iter().collect(),
        )
    })
}

/// Quem parou no meio não volta sozinho.
fn arrumar(con: &Connection) -> Resultado<()> {
    con.execute(
        "UPDATE trechos SET estado = 'falhou', aviso = 'O ajuste parou antes do fim.'
         WHERE estado = 'fazendo' AND NOT EXISTS
           (SELECT 1 FROM execucoes e WHERE e.id = execucao_id AND e.estado IN ('fila', 'rodando'))",
        [],
    )?;
    Ok(())
}

pub fn da_missao(con: &Connection, missao: i64) -> Resultado<Vec<Trecho>> {
    arrumar(con)?;
    let mut c = con.prepare_cached(
        "SELECT id, pedido, estado, aviso, criado_em FROM trechos WHERE missao_id = ? ORDER BY id",
    )?;
    Ok(c.query_map([missao], |l| {
        Ok(Trecho {
            id: l.get(0)?,
            pedido: l.get(1)?,
            estado: l.get(2)?,
            aviso: l.get(3)?,
            criado_em: l.get(4)?,
        })
    })?
    .collect::<Result<_, _>>()?)
}

pub fn pedir(con: &mut Connection, missao: i64, n: &Novo) -> Resultado<Execucao> {
    let pedido = quadro::preenchido(&n.pedido)?;
    if pedido.chars().count() > PEDIDO_MAXIMO {
        return Err(Erro::invalido("Escreva o que mudar em menos palavras."));
    }
    let tx = con.transaction()?;
    arrumar(&tx)?;
    let m = quadro::missao(&tx, missao)?;
    let texto = m
        .resultado
        .as_deref()
        .filter(|_| m.estado == "concluida")
        .ok_or_else(|| Erro::conflito("Só dá para ajustar uma missão pronta."))?;
    let (antes, meio, depois) = cortar(texto, n.de, n.ate)
        .filter(|(_, meio, _)| *meio == n.texto && !meio.trim().is_empty())
        .ok_or_else(|| Erro::conflito("O texto mudou. Marque o trecho de novo."))?;
    let ocupada: bool = tx.query_row(
        "SELECT EXISTS (SELECT 1 FROM trechos WHERE missao_id = ? AND estado = 'fazendo')",
        [missao],
        |l| l.get(0),
    )?;
    if ocupada {
        return Err(Erro::conflito("Já há um ajuste em andamento neste texto."));
    }
    let agente = m
        .coordenador_id
        .or(banco::agentes(&tx, m.projeto_id)?.first().map(|a| a.id))
        .ok_or_else(|| Erro::conflito("Não há ninguém nesta sala para ajustar."))?;
    // Ligada à missão: o que ela tem de privado vale aqui também.
    let sessao: i64 = tx.query_row(
        "INSERT INTO sessoes (projeto_id, agente_id, missao_id, titulo) VALUES (?, ?, ?, ?) RETURNING id",
        params![m.projeto_id, agente, missao, format!("Ajuste na missão {missao}")],
        |l| l.get(0),
    )?;
    let fim = |t: &str, n: usize| -> String {
        let l: Vec<char> = t.chars().collect();
        l[l.len().saturating_sub(n)..].iter().collect()
    };
    let comeco = |t: &str, n: usize| t.chars().take(n).collect::<String>();
    let prompt = format!(
        "Reescreva só um trecho de um texto já pronto. O que o usuário pediu para mudar:\n{pedido}\n\n\
         Vem antes do trecho:\n<antes>\n{}\n</antes>\n\nO trecho:\n<trecho>\n{meio}\n</trecho>\n\n\
         Vem depois:\n<depois>\n{}\n</depois>\n\nResponda apenas com o trecho novo, entre <trecho> e \
         </trecho>, sem explicar nada. Ele entra exatamente no lugar do antigo, então mantenha o estilo e \
         não repita o que vem antes ou depois.",
        fim(&antes, 6_000),
        comeco(&depois, 6_000)
    );
    let e = banco::nova_execucao(&tx, sessao, &prompt, None, true)?;
    tx.execute(
        "INSERT INTO trechos (missao_id, execucao_id, de, ate, pedido, antes) VALUES (?, ?, ?, ?, ?, ?)",
        params![missao, e.id, n.de as i64, n.ate as i64, pedido, texto],
    )?;
    tx.commit()?;
    Ok(e)
}

/// O que está entre as marcas, sem as quebras que elas pedem.
fn novo_trecho(fala: &str) -> Option<String> {
    let (_, resto) = fala.split_once("<trecho>")?;
    let t = resto.rsplit_once("</trecho>")?.0;
    let t = t.strip_prefix('\n').unwrap_or(t);
    let t = t.strip_suffix('\n').unwrap_or(t);
    (!t.trim().is_empty()).then(|| t.to_owned())
}

/// A execução acabou: se era um ajuste, encaixa o pedaço.
pub fn terminou(con: &Connection, e: &Execucao) -> Resultado<()> {
    let linha = con
        .query_row(
            "SELECT id, missao_id, de, ate, antes FROM trechos WHERE execucao_id = ? AND estado = 'fazendo'",
            [e.id],
            |l| {
                Ok((
                    l.get::<_, i64>(0)?,
                    l.get::<_, i64>(1)?,
                    l.get::<_, i64>(2)? as usize,
                    l.get::<_, i64>(3)? as usize,
                    l.get::<_, String>(4)?,
                ))
            },
        )
        .optional()?;
    let Some((id, missao, de, ate, antes)) = linha else {
        return Ok(());
    };
    let falhou = |aviso: &str| -> Resultado<()> {
        con.execute(
            "UPDATE trechos SET estado = 'falhou', aviso = ? WHERE id = ?",
            params![aviso, id],
        )?;
        Ok(())
    };
    match e.estado.as_str() {
        "fila" | "rodando" => return Ok(()),
        "concluida" => {}
        "erro" => {
            return falhou(
                e.erro_mensagem
                    .as_deref()
                    .unwrap_or("O ajuste não deu certo."),
            );
        }
        _ => return falhou("O ajuste foi parado."),
    }
    let Some(novo) = quadro::ultima_fala(con, e)?
        .as_deref()
        .and_then(novo_trecho)
    else {
        return falhou("O agente não devolveu o trecho. O texto ficou como estava.");
    };
    if quadro::missao(con, missao)?.resultado.as_deref() != Some(antes.as_str()) {
        return falhou("O texto mudou enquanto isso, então nada foi trocado.");
    }
    let (a, _, d) = cortar(&antes, de, ate).ok_or_else(|| Erro::interno("trecho fora do texto"))?;
    con.execute(
        "UPDATE missoes SET resultado = ? WHERE id = ?",
        params![a + &novo + &d, missao],
    )?;
    con.execute("UPDATE trechos SET estado = 'feito' WHERE id = ?", [id])?;
    // O cofre ganha uma nota com o texto novo; a antiga pode ter anotações do usuário.
    con.execute("DELETE FROM cofre_entregas WHERE missao_id = ?", [missao])?;
    Ok(())
}

pub fn missao_da(con: &Connection, execucao: i64) -> Resultado<Option<i64>> {
    Ok(con
        .query_row(
            "SELECT missao_id FROM trechos WHERE execucao_id = ?",
            [execucao],
            |l| l.get(0),
        )
        .optional()?)
}

/// Desfaz o último ajuste.
pub fn voltar(con: &mut Connection, missao: i64) -> Resultado<()> {
    let tx = con.transaction()?;
    if da_missao(&tx, missao)?
        .iter()
        .any(|t| t.estado == "fazendo")
    {
        return Err(Erro::conflito("Espere o ajuste terminar."));
    }
    let ultimo: Option<(i64, String)> = tx
        .query_row(
            "SELECT id, antes FROM trechos WHERE missao_id = ? AND estado = 'feito' ORDER BY id DESC LIMIT 1",
            [missao],
            |l| Ok((l.get(0)?, l.get(1)?)),
        )
        .optional()?;
    let (id, antes) = ultimo.ok_or_else(|| Erro::conflito("Não há ajuste para desfazer."))?;
    tx.execute(
        "UPDATE missoes SET resultado = ? WHERE id = ?",
        params![antes, missao],
    )?;
    tx.execute("UPDATE trechos SET estado = 'desfeito' WHERE id = ?", [id])?;
    tx.commit()?;
    Ok(())
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn corta_por_letras_e_nao_por_bytes() {
        let (a, m, d) = cortar("Olá, você é ótimo", 5, 9).unwrap();
        assert_eq!(
            (a.as_str(), m.as_str(), d.as_str()),
            ("Olá, ", "você", " é ótimo")
        );
        assert!(cortar("abc", 2, 9).is_none() && cortar("abc", 2, 2).is_none());
        assert_eq!(
            novo_trecho("Aqui:\n<trecho>\nnovo\n</trecho>").as_deref(),
            Some("novo")
        );
        assert!(novo_trecho("sem marcas").is_none() && novo_trecho("<trecho> </trecho>").is_none());
    }
}
