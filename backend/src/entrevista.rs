//! Entrevista: antes da missão, o coordenador pode fazer até três perguntas ao usuário.
//!
//! Ficam guardadas no banco, e a missão espera a resposta mesmo que o programa feche.

use crate::{
    banco::Execucao,
    erro::{Erro, Resultado},
    quadro::{self, Missao},
};
use rusqlite::{Connection, params};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

pub const FERRAMENTA: &str = "entrevistar";
const PERGUNTAS_MAXIMO: usize = 3;
const OPCOES_MAXIMO: usize = 4;
const LETRAS_MAXIMO: usize = 300;
const RESPOSTA_MAXIMA: usize = 2_000;

pub const INSTRUCOES: &str = "Você coordena uma missão e ainda não vai começá-la. Primeiro, veja se falta \
    alguma informação que só o usuário tem e que muda o resultado, como para quem é, o tamanho, o prazo ou o \
    gosto dele. Se faltar, use `entrevistar` uma única vez, com até três perguntas curtas, em português \
    simples, cada uma com duas a quatro respostas prontas. Não pergunte o que já está no pedido, na memória ou \
    nas notas. Se nada faltar, não pergunte. Depois encerre a vez com uma frase curta: você será chamado de \
    novo para dividir o trabalho.";

#[derive(Serialize)]
pub struct Pergunta {
    pergunta: String,
    opcoes: Value,
    resposta: String,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Respostas {
    /// Na ordem das perguntas. Vazia, ou faltando: o coordenador decide.
    #[serde(default)]
    respostas: Vec<String>,
}

pub fn da_missao(con: &Connection, id: i64) -> Resultado<Vec<Pergunta>> {
    let mut q = con.prepare_cached(
        "SELECT pergunta, opcoes, resposta FROM entrevistas WHERE missao_id = ? ORDER BY ordem",
    )?;
    Ok(q.query_map([id], |l| {
        Ok(Pergunta {
            pergunta: l.get(0)?,
            opcoes: serde_json::from_str(&l.get::<_, String>(1)?).unwrap_or_default(),
            resposta: l.get(2)?,
        })
    })?
    .collect::<Result<_, _>>()?)
}

fn por(con: &Connection, id: i64, como: &str) -> Resultado<()> {
    con.execute(
        "UPDATE missoes SET entrevista = ? WHERE id = ?",
        params![como, id],
    )?;
    Ok(())
}

pub fn ferramenta() -> Value {
    json!({"name": FERRAMENTA,
        "description": "Faz ao usuário, de uma vez, até três perguntas curtas antes de a missão começar.",
        "inputSchema": {"type": "object", "properties": {"perguntas": {"type": "array", "minItems": 1,
            "maxItems": PERGUNTAS_MAXIMO, "items": {"type": "object", "properties": {
                "pergunta": {"type": "string"},
                "opcoes": {"type": "array", "items": {"type": "string"},
                    "description": "De 2 a 4 respostas prontas e curtas. Ele também pode escrever outra."}},
                "required": ["pergunta"]}}},
            "required": ["perguntas"], "additionalProperties": false}})
}

pub fn usar(con: &Connection, m: &Missao, a: &Value) -> Resultado<String> {
    if m.entrevista != "fazendo" {
        return Err(Erro::conflito(
            "A entrevista já terminou. Siga com a missão.",
        ));
    }
    let curto = |v: &Value| -> String {
        let t = v.as_str().unwrap_or_default();
        let t = t.split_whitespace().collect::<Vec<_>>().join(" ");
        t.chars().take(LETRAS_MAXIMO).collect()
    };
    let l: Vec<(String, Vec<String>)> = a["perguntas"]
        .as_array()
        .into_iter()
        .flatten()
        .map(|p| {
            let opcoes = p["opcoes"].as_array().into_iter().flatten().map(curto);
            let opcoes = opcoes.filter(|o| !o.is_empty()).take(OPCOES_MAXIMO);
            (curto(&p["pergunta"]), opcoes.collect())
        })
        .filter(|(p, _)| !p.is_empty())
        .take(PERGUNTAS_MAXIMO)
        .collect();
    if l.is_empty() {
        return Err(Erro::invalido("Escreva pelo menos uma pergunta."));
    }
    con.execute("DELETE FROM entrevistas WHERE missao_id = ?", [m.id])?;
    for (i, (p, o)) in l.iter().enumerate() {
        con.execute(
            "INSERT INTO entrevistas (missao_id, ordem, pergunta, opcoes) VALUES (?, ?, ?, ?)",
            params![m.id, i as i64, p, json!(o).to_string()],
        )?;
    }
    Ok("As perguntas foram para o usuário. Encerre a vez com uma frase curta.".into())
}

/// Depois da vez do coordenador. `Some` segura a missão: esperando o usuário ou, se não
/// houve pergunta, com o coordenador chamado para começar de verdade.
pub fn segura(con: &Connection, m: &Missao) -> Resultado<Option<Vec<Execucao>>> {
    match m.entrevista.as_str() {
        "esperando" => Ok(Some(Vec::new())),
        "fazendo" if da_missao(con, m.id)?.is_empty() => Ok(Some(vec![comecar(con, m, &[])?])),
        "fazendo" => {
            por(con, m.id, "esperando")?;
            Ok(Some(Vec::new()))
        }
        _ => Ok(None),
    }
}

fn comecar(con: &Connection, m: &Missao, l: &[Pergunta]) -> Resultado<Execucao> {
    por(con, m.id, "feita")?;
    let m = quadro::missao(con, m.id)?;
    let mut t = String::new();
    if !l.is_empty() {
        t += "O usuário respondeu à sua entrevista:\n";
        for p in l {
            let r = match p.resposta.as_str() {
                "" => "não respondeu, então decida você e diga o que supôs",
                r => r,
            };
            t += &format!("- {} → {r}\n", p.pergunta);
        }
        t += "\nQuem recebe uma tarefa não vê esta entrevista: ponha na descrição o que importar dela.\n\n";
    }
    t += &format!("Agora comece a missão. Pedido do usuário:\n{}", m.pedido);
    quadro::chamar_coordenador(con, &m, &t, true)
}

pub fn responder(con: &mut Connection, id: i64, r: &Respostas) -> Resultado<Execucao> {
    let tx = con.transaction()?;
    let m = quadro::missao(&tx, id)?;
    if m.estado != "ativa" || m.entrevista != "esperando" {
        return Err(Erro::conflito(
            "Esta entrevista não está esperando resposta.",
        ));
    }
    for (i, t) in r.respostas.iter().enumerate() {
        let t = t.trim();
        if t.chars().count() > RESPOSTA_MAXIMA {
            return Err(Erro::invalido("Resuma cada resposta em até 2.000 letras."));
        }
        tx.execute(
            "UPDATE entrevistas SET resposta = ? WHERE missao_id = ? AND ordem = ?",
            params![t, id, i as i64],
        )?;
    }
    let e = comecar(&tx, &m, &da_missao(&tx, id)?)?;
    tx.commit()?;
    Ok(e)
}
