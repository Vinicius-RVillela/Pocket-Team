//! Salas que se ajudam: uma missão pede algo a outra sala e recebe a entrega.
//!
//! O pedido vira uma tarefa aqui e uma missão lá. Só acontece se o usuário ligou as
//! duas, e um nível só: a sala que ajuda não pede ajuda a uma terceira. O que vem de
//! sala privada marca a missão que recebe, e nada dela vai para modelos gratuitos.

use crate::{
    banco::{self, Execucao},
    erro::{Erro, Resultado},
    provedor,
    quadro::{self, Missao, NovaMissao, Tarefa},
};
use rusqlite::{Connection, params};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

pub const FERRAMENTA: &str = "pedir_a_sala";
const PEDIDOS_MAXIMO: i64 = 3;
/// Quem assume no lugar de um gratuito quando a missão tem algo privado.
const RESERVA: &str = "haiku";

#[derive(Serialize)]
pub struct Vizinha {
    pub id: i64,
    pub nome: String,
    objetivo: String,
    pub privado: bool,
}

fn varias(con: &Connection, sql: &str, id: i64) -> Resultado<Vec<Vizinha>> {
    let mut c = con.prepare_cached(sql)?;
    Ok(c.query_map([id], |l| {
        Ok(Vizinha {
            id: l.get(0)?,
            nome: l.get(1)?,
            objetivo: l.get(2)?,
            privado: l.get(3)?,
        })
    })?
    .collect::<Result<_, _>>()?)
}

/// As salas a que esta pode pedir ajuda.
pub fn ajudam(con: &Connection, projeto_id: i64) -> Resultado<Vec<Vizinha>> {
    varias(
        con,
        "SELECT p.id, p.nome, p.objetivo, p.privado FROM ligacoes l JOIN projetos p ON p.id = l.para_id
         WHERE l.de_id = ? ORDER BY p.id",
        projeto_id,
    )
}

/// Uma sala guardada não trabalha.
fn disponiveis(con: &Connection, projeto_id: i64) -> Resultado<Vec<Vizinha>> {
    let mut l = ajudam(con, projeto_id)?;
    l.retain(|v| banco::projeto(con, v.id).is_ok_and(|p| !p.guardada));
    Ok(l)
}

/// Quem pode pedir ajuda a esta.
pub fn pedem(con: &Connection, projeto_id: i64) -> Resultado<Vec<Vizinha>> {
    varias(
        con,
        "SELECT p.id, p.nome, p.objetivo, p.privado FROM ligacoes l JOIN projetos p ON p.id = l.de_id
         WHERE l.para_id = ? ORDER BY p.id",
        projeto_id,
    )
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Ligar {
    /// Todas as salas a que esta pode pedir ajuda.
    ajudam: Vec<i64>,
}

pub fn ligar(con: &mut Connection, projeto_id: i64, l: &Ligar) -> Resultado<()> {
    let tx = con.transaction()?;
    banco::projeto(&tx, projeto_id)?;
    tx.execute("DELETE FROM ligacoes WHERE de_id = ?", [projeto_id])?;
    for para in &l.ajudam {
        banco::projeto(&tx, *para)?;
        if *para == projeto_id {
            return Err(Erro::invalido("Uma sala não pede ajuda a ela mesma."));
        }
        tx.execute(
            "INSERT OR IGNORE INTO ligacoes VALUES (?, ?)",
            [projeto_id, *para],
        )?;
    }
    tx.commit()?;
    Ok(())
}

fn em_uma_linha(t: &str, letras: usize) -> String {
    let t = t.split_whitespace().collect::<Vec<_>>().join(" ");
    t.chars().take(letras).collect()
}

/// Somado às instruções de quem coordena.
pub fn instrucoes(con: &Connection, m: &Missao) -> Resultado<String> {
    if m.mae_id.is_some() {
        return Ok(String::new());
    }
    let lista = disponiveis(con, m.projeto_id)?;
    if lista.is_empty() {
        return Ok(String::new());
    }
    let salas: String = lista
        .iter()
        .map(|v| {
            format!(
                "\n- sala_id {}: {} ({})",
                v.id,
                em_uma_linha(&v.nome, 80),
                em_uma_linha(&v.objetivo, 200)
            )
        })
        .collect();
    Ok(format!(
        "\n\nOutras salas do usuário podem ajudar com `{FERRAMENTA}`, quando o pedido depender do que só \
         elas sabem ou fazem. Cada pedido põe uma equipe inteira para trabalhar, então use só se \
         precisar:{salas}"
    ))
}

pub fn ferramenta(con: &Connection, m: &Missao) -> Resultado<Option<Value>> {
    if m.mae_id.is_some() || disponiveis(con, m.projeto_id)?.is_empty() {
        return Ok(None);
    }
    Ok(Some(json!({"name": FERRAMENTA,
        "description": "Pede algo à equipe de outra sala. Vira uma tarefa do quadro; a entrega chega com as outras. Devolve o número dela, para usar em depende_de.",
        "inputSchema": {"type": "object", "properties": {
            "sala_id": {"type": "integer"}, "titulo": {"type": "string"},
            "pedido": {"type": "string", "description": "Tudo o que a outra equipe precisa saber: ela não vê esta conversa."},
            "depende_de": {"type": "array", "items": {"type": "integer"}}},
            "required": ["sala_id", "titulo", "pedido"], "additionalProperties": false}})))
}

#[derive(Deserialize)]
pub struct Pedido {
    pub sala_id: i64,
    pub titulo: String,
    pub pedido: String,
    #[serde(default)]
    pub depende_de: Vec<i64>,
}

/// Confere se dá para pedir. Quem coordena recebe o motivo e segue de outro jeito.
pub fn conferir(con: &Connection, m: &Missao, p: &Pedido) -> Resultado<()> {
    if m.mae_id.is_some() {
        return Err(Erro::conflito(
            "Esta missão já é uma ajuda para outra sala. Resolva com a sua equipe.",
        ));
    }
    let lista = ajudam(con, m.projeto_id)?;
    let sala = lista
        .iter()
        .find(|v| v.id == p.sala_id)
        .ok_or_else(|| Erro::invalido("Essa sala não está liberada para ajudar esta."))?;
    let feitos: i64 = con.query_row(
        "SELECT count(*) FROM tarefas WHERE missao_id = ? AND sala_id IS NOT NULL",
        [m.id],
        |l| l.get(0),
    )?;
    if feitos >= PEDIDOS_MAXIMO {
        return Err(Erro::conflito(
            "Esta missão já pediu ajuda demais a outras salas. Siga com a sua equipe.",
        ));
    }
    if !quadro::tem_equipe(con, sala.id)? {
        return Err(Erro::conflito(
            "Essa sala não tem coordenador e equipe para ajudar.",
        ));
    }
    // Antes de começar: um agente gratuito daqui não pode ver nem a tarefa pronta.
    if sala.privado {
        guardar_sigilo(con, m.id)?;
    }
    Ok(())
}

pub fn guardar_sigilo(con: &Connection, missao_id: i64) -> Resultado<()> {
    con.execute("UPDATE missoes SET sigilo = 1 WHERE id = ?", [missao_id])?;
    Ok(())
}

/// Começa a missão na outra sala.
pub fn despachar(con: &Connection, m: &Missao, t: &Tarefa, anexo: &str) -> Resultado<Execucao> {
    let sala = t
        .sala_id
        .ok_or_else(|| Erro::conflito("A sala que ia ajudar foi excluída."))?;
    if !ajudam(con, m.projeto_id)?.iter().any(|v| v.id == sala) {
        return Err(Erro::conflito("O usuário desligou a ajuda dessa sala."));
    }
    let nome: String = con.query_row(
        "SELECT nome FROM projetos WHERE id = ?",
        [m.projeto_id],
        |l| l.get(0),
    )?;
    let pedido = format!(
        "A sala \"{}\" pediu ajuda: {}\n\n{}{anexo}\n\nA resposta final volta para ela, que não vê esta \
         sala: entregue tudo o que ela precisa e nada além do pedido.",
        em_uma_linha(&nome, 80),
        t.titulo,
        t.descricao
    );
    let nova = NovaMissao {
        sigilo: banco::missao_le_privado(con, m.id)?,
        plano: Some(false),
        ..NovaMissao::de(&pedido)
    };
    let (filha, e) = quadro::criar_em(con, sala, nova)?;
    con.execute("UPDATE missoes SET mae_id = ? WHERE id = ?", [m.id, filha])?;
    con.execute(
        "UPDATE tarefas SET estado = 'fazendo', filha_id = ?, execucao_id = NULL WHERE id = ?",
        [filha, t.id],
    )?;
    Ok(e)
}

/// Olha a missão da outra sala e, se acabou, recebe a entrega.
pub fn receber(con: &Connection, m: &Missao, t: &Tarefa) -> Resultado<()> {
    let falhou = |texto: &str| quadro::terminar_tarefa(con, t.id, "falhou", Some(texto));
    let Some(filha) = t.filha_id else {
        return falhou("A sala que ia ajudar foi excluída.");
    };
    let f = quadro::missao(con, filha)?;
    match f.estado.as_str() {
        "ativa" => Ok(()),
        "concluida" => {
            if banco::missao_le_privado(con, filha)? {
                guardar_sigilo(con, m.id)?;
            }
            let texto = f.resultado.as_deref().unwrap_or("(sem texto)");
            quadro::terminar_tarefa(con, t.id, "entregue", Some(texto))
        }
        _ => falhou("A outra sala parou antes de terminar."),
    }
}

/// Uma missão com algo privado não usa gratuitos, mesmo em sala aberta.
pub fn proteger(con: &Connection, e: &mut Execucao) -> Resultado<bool> {
    let Some(m) = e.missao_id else {
        return Ok(false);
    };
    if provedor::claude(&e.modelo) || !quadro::missao(con, m)?.sigilo {
        return Ok(false);
    }
    e.modelo_pedido.get_or_insert_with(|| e.modelo.clone());
    e.modelo = RESERVA.into();
    con.execute(
        "UPDATE execucoes SET modelo = ?, modelo_pedido = ? WHERE id = ?",
        params![e.modelo, e.modelo_pedido, e.id],
    )?;
    Ok(true)
}
