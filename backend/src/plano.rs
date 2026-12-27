//! O plano da missão: o usuário vê, muda e aprova antes de a equipe gastar.
use rusqlite::{Connection, params};
use serde::Deserialize;

use crate::{
    banco::{self, Execucao},
    erro::{Erro, Resultado},
    quadro::{self, Missao},
};

pub const INSTRUCOES: &str = "\n\nO usuário vai ver e aprovar o seu plano antes de alguém começar. Escreva \
    títulos claros para quem não é técnico e encerre a vez dizendo, em uma ou duas frases, como a equipe vai fazer.";

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Aprovar {
    /// O plano como o usuário deixou; quem não está aqui sai. Ausente: como o coordenador fez.
    tarefas: Option<Vec<Ajuste>>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Ajuste {
    id: i64,
    titulo: Option<String>,
    descricao: Option<String>,
    agente_id: Option<i64>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Mudar {
    texto: String,
}

/// Depois da vez do coordenador. Verdadeiro segura a missão até o usuário responder.
pub fn segura(con: &Connection, m: &Missao) -> Resultado<bool> {
    if m.plano == "pedir" {
        let ha: bool = con.query_row(
            "SELECT EXISTS (SELECT 1 FROM tarefas WHERE missao_id = ? AND estado = 'pendente')",
            [m.id],
            |l| l.get(0),
        )?;
        if ha {
            por(con, m.id, "esperando")?;
        }
        return Ok(ha);
    }
    Ok(m.plano == "esperando")
}

fn por(con: &Connection, id: i64, plano: &str) -> Resultado<()> {
    con.execute(
        "UPDATE missoes SET plano = ? WHERE id = ?",
        params![plano, id],
    )?;
    Ok(())
}

fn esperando(con: &Connection, id: i64) -> Resultado<Missao> {
    let m = quadro::missao(con, id)?;
    if m.estado != "ativa" || m.plano != "esperando" {
        return Err(Erro::conflito("Este plano não está esperando resposta."));
    }
    Ok(m)
}

pub fn aprovar(con: &mut Connection, id: i64, a: Aprovar) -> Resultado<Vec<Execucao>> {
    let tx = con.transaction()?;
    let m = esperando(&tx, id)?;
    if let Some(ajustes) = a.tarefas {
        ajustar(&tx, &m, &ajustes)?;
    }
    por(&tx, id, "aprovado")?;
    let novas = quadro::avancar(&tx, id)?;
    tx.commit()?;
    Ok(novas)
}

fn ajustar(con: &Connection, m: &Missao, ajustes: &[Ajuste]) -> Resultado<()> {
    let tarefas = quadro::tarefas(con, m.id)?;
    if ajustes.is_empty() {
        return Err(Erro::invalido(
            "Deixe pelo menos uma tarefa no plano, ou pare a missão.",
        ));
    }
    let equipe = banco::agentes(con, m.projeto_id)?;
    for a in ajustes {
        let t = tarefas
            .iter()
            .find(|t| t.id == a.id)
            .ok_or_else(|| Erro::invalido(format!("A tarefa {} não é deste plano.", a.id)))?;
        if let Some(novo) = a.agente_id.filter(|n| Some(*n) != t.agente_id) {
            let serve = equipe
                .iter()
                .any(|x| x.id == novo && Some(x.id) != m.coordenador_id);
            if !serve || t.agente_id.is_none() {
                return Err(Erro::invalido("Escolha alguém da equipe para esta tarefa."));
            }
        }
        let titulo = a.titulo.as_deref().map(quadro::preenchido).transpose()?;
        let descricao = a.descricao.as_deref().map(quadro::preenchido).transpose()?;
        con.execute(
            "UPDATE tarefas SET titulo = COALESCE(?2, titulo), descricao = COALESCE(?3, descricao),
             agente_id = COALESCE(?4, agente_id) WHERE id = ?1",
            params![a.id, titulo, descricao, a.agente_id],
        )?;
    }
    for t in tarefas
        .iter()
        .filter(|t| !ajustes.iter().any(|a| a.id == t.id))
    {
        // Quem dependia dela passa a esperar o que ela esperava.
        con.execute(
            "INSERT OR IGNORE INTO dependencias (tarefa_id, depende_id)
             SELECT q.tarefa_id, d.depende_id FROM dependencias q JOIN dependencias d ON d.tarefa_id = q.depende_id
             WHERE q.depende_id = ?",
            [t.id],
        )?;
        con.execute("DELETE FROM tarefas WHERE id = ?", [t.id])?;
    }
    Ok(())
}

/// O coordenador refaz o plano com o recado do usuário.
pub fn mudar(con: &mut Connection, id: i64, p: &Mudar) -> Resultado<Execucao> {
    let texto = quadro::preenchido(&p.texto)?;
    let tx = con.transaction()?;
    let m = esperando(&tx, id)?;
    tx.execute(
        "DELETE FROM tarefas WHERE missao_id = ? AND estado = 'pendente'",
        [id],
    )?;
    por(&tx, id, "pedir")?;
    let e = quadro::chamar_coordenador(
        &tx,
        &m,
        &format!(
            "O usuário pediu mudanças no plano. As tarefas que você tinha criado foram apagadas: crie de novo \
             todas as que valem.\n\nPedido do usuário:\n{texto}"
        ),
        false,
    )?;
    tx.commit()?;
    Ok(e)
}
