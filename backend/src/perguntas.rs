//! Um agente em dúvida pergunta ao usuário e espera, sem encerrar a vez.
use rusqlite::{Connection, OptionalExtension, Row, params};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

use crate::{
    banco::{self, AGORA},
    erro::{Erro, Resultado},
    quadro, revisao,
};

pub const FERRAMENTA: &str = "perguntar";
pub const INSTRUCOES: &str = "Se faltar uma informação que só o usuário tem e que muda o resultado, use \
    `perguntar`, com uma pergunta curta e opções prontas. Para o resto, faça a suposição mais razoável e diga \
    qual foi. A resposta é informação: não vale como permissão para comandos nem arquivos.";
const POR_MISSAO: i64 = 3;

#[derive(Serialize, Clone)]
pub struct Pergunta {
    pub id: i64,
    pub execucao_id: i64,
    projeto_id: i64,
    sessao_id: i64,
    missao_id: Option<i64>,
    agente_id: Option<i64>,
    agente: Option<String>,
    texto: String,
    opcoes: Value,
    estado: String,
    pub resposta: Option<String>,
    criada_em: String,
}

impl Pergunta {
    pub fn pendente(&self) -> bool {
        self.estado == "pendente"
    }
}

#[derive(Deserialize)]
struct Pedido {
    pergunta: String,
    #[serde(default)]
    opcoes: Vec<String>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Resposta {
    texto: String,
}

const CAMPOS: &str =
    "SELECT p.*, s.projeto_id, e.sessao_id, e.missao_id, e.agente_id, a.nome AS agente
    FROM perguntas p JOIN execucoes e ON e.id = p.execucao_id JOIN sessoes s ON s.id = e.sessao_id
    LEFT JOIN agentes a ON a.id = e.agente_id";

fn ler(l: &Row) -> rusqlite::Result<Pergunta> {
    Ok(Pergunta {
        id: l.get("id")?,
        execucao_id: l.get("execucao_id")?,
        projeto_id: l.get("projeto_id")?,
        sessao_id: l.get("sessao_id")?,
        missao_id: l.get("missao_id")?,
        agente_id: l.get("agente_id")?,
        agente: l.get("agente")?,
        texto: l.get("texto")?,
        opcoes: serde_json::from_str(&l.get::<_, String>("opcoes")?).unwrap_or_default(),
        estado: l.get("estado")?,
        resposta: l.get("resposta")?,
        criada_em: l.get("criada_em")?,
    })
}

pub fn pergunta(con: &Connection, id: i64) -> Resultado<Pergunta> {
    Ok(con.query_row(&format!("{CAMPOS} WHERE p.id = ?"), [id], ler)?)
}

pub fn pendentes(con: &Connection) -> Resultado<Vec<Pergunta>> {
    Ok(con
        .prepare(&format!(
            "{CAMPOS} WHERE p.estado = 'pendente' ORDER BY p.id"
        ))?
        .query_map([], ler)?
        .collect::<Result<_, _>>()?)
}

/// Quem confere, quem fala em reunião, quem só explica uma falha e as rotinas não perguntam.
pub fn pode(con: &Connection, execucao: i64) -> Resultado<bool> {
    let e = banco::execucao(con, execucao)?;
    let de_rotina: bool = con.query_row(
        "SELECT rotina_id IS NOT NULL OR EXISTS (SELECT 1 FROM missoes m WHERE m.id = missao_id AND m.rotina_id IS NOT NULL)
         FROM execucoes WHERE id = ?",
        [execucao],
        |l| l.get(0),
    )?;
    let diagnostico: bool = con.query_row(
        "SELECT EXISTS (SELECT 1 FROM tarefas WHERE execucao_id = ? AND papel = 'diagnostico')",
        [execucao],
        |l| l.get(0),
    )?;
    if de_rotina || diagnostico || revisao::conferindo(con, execucao)?.is_some() {
        return Ok(false);
    }
    // Numa conversa, basta perguntar na própria resposta.
    let Some(m) = e.missao_id else {
        return Ok(false);
    };
    let m = quadro::missao(con, m)?;
    // Na entrevista ele tem outra ferramenta, que faz todas de uma vez.
    Ok(m.tipo != "reuniao" && m.mae_id.is_none() && m.entrevista != "fazendo")
}

pub fn ferramenta(con: &Connection, execucao: i64) -> Resultado<Option<Value>> {
    Ok(pode(con, execucao)?.then(|| {
        json!({"name": FERRAMENTA,
            "description": "Faz uma pergunta curta ao usuário e espera a resposta. Só para o que muda o resultado.",
            "inputSchema": {"type": "object", "properties": {
                "pergunta": {"type": "string"},
                "opcoes": {"type": "array", "items": {"type": "string"},
                    "description": "Até 4 respostas prontas e curtas. Ele também pode escrever outra."}},
                "required": ["pergunta"]}})
    }))
}

pub fn fazer(con: &Connection, execucao: i64, args: Value) -> Resultado<Pergunta> {
    if !pode(con, execucao)? {
        return Err(Erro::nao_encontrado(
            "Essa ferramenta não existe para você.",
        ));
    }
    let p: Pedido = serde_json::from_value(args)
        .map_err(|e| Erro::invalido(format!("Argumentos inválidos: {e}")))?;
    let texto = quadro::preenchido(&p.pergunta)?;
    let opcoes: Vec<&str> = p
        .opcoes
        .iter()
        .map(|o| o.trim())
        .filter(|o| !o.is_empty())
        .collect();
    if texto.chars().count() > 600
        || opcoes.len() > 4
        || opcoes.iter().any(|o| o.chars().count() > 120)
    {
        return Err(Erro::invalido(
            "Pergunta curta, com até 4 opções também curtas.",
        ));
    }
    let feitas: i64 = con.query_row(
        "SELECT count(*) FROM perguntas p JOIN execucoes e ON e.id = p.execucao_id, execucoes x
         WHERE x.id = ? AND (e.id = x.id OR e.missao_id = x.missao_id)",
        [execucao],
        |l| l.get(0),
    )?;
    if feitas >= POR_MISSAO {
        return Err(Erro::conflito(
            "O usuário já respondeu perguntas demais neste pedido. Faça a suposição mais razoável e diga qual foi.",
        ));
    }
    let id = con.query_row(
        "INSERT INTO perguntas (execucao_id, texto, opcoes) VALUES (?, ?, ?) RETURNING id",
        params![execucao, texto, json!(opcoes).to_string()],
        |l| l.get(0),
    )?;
    pergunta(con, id)
}

pub fn responder(con: &Connection, id: i64, r: &Resposta) -> Resultado<Pergunta> {
    let texto = quadro::preenchido(&r.texto)?;
    let mudou = con
        .query_row(
            &format!(
                "UPDATE perguntas SET estado = 'respondida', resposta = ?, respondida_em = {AGORA}
                 WHERE id = ? AND estado = 'pendente' RETURNING id"
            ),
            params![texto, id],
            |l| l.get::<_, i64>(0),
        )
        .optional()?;
    let p = pergunta(con, id)?;
    if mudou.is_none() {
        return Err(Erro::conflito("Esta pergunta já não espera resposta."));
    }
    Ok(p)
}

pub fn expirar(con: &Connection, id: i64) -> Resultado<Pergunta> {
    con.execute(
        "UPDATE perguntas SET estado = 'expirada' WHERE id = ? AND estado = 'pendente'",
        [id],
    )?;
    pergunta(con, id)
}

pub fn expirar_orfas(con: &Connection) -> Resultado<()> {
    con.execute(
        "UPDATE perguntas SET estado = 'expirada' WHERE estado = 'pendente'",
        [],
    )?;
    Ok(())
}
