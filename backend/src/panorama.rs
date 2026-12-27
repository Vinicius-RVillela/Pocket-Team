//! O que cada sala está fazendo agora, para o menu do programa.

use crate::{
    banco::{self, Projeto},
    erro::{Erro, Resultado},
};
use rusqlite::Connection;
use serde::Serialize;
use serde_json::Value;

#[derive(Serialize)]
pub struct Sala {
    id: i64,
    nome: String,
    guardada: bool,
    pessoas: i64,
    /// Pedidos rodando e esperando a vez.
    trabalhando: i64,
    esperando: i64,
    /// Permissões, dúvidas, planos e entrevistas que só o usuário responde.
    chamando: i64,
    /// Missões anotadas para depois.
    na_fila: i64,
    /// O pedido da missão, reunião ou debate em andamento.
    missao: Option<String>,
    missao_tipo: Option<String>,
    ultima_em: Option<String>,
    cofre: Option<String>,
}

pub fn salas(con: &Connection) -> Resultado<Vec<Sala>> {
    let mut c = con.prepare_cached(
        "SELECT p.id, p.nome, p.guardada,
           (SELECT count(*) FROM agentes WHERE projeto_id = p.id),
           (SELECT count(*) FROM execucoes e JOIN sessoes s ON s.id = e.sessao_id WHERE s.projeto_id = p.id AND e.estado = 'rodando'),
           (SELECT count(*) FROM execucoes e JOIN sessoes s ON s.id = e.sessao_id WHERE s.projeto_id = p.id AND e.estado = 'fila'),
           (SELECT count(*) FROM aprovacoes a JOIN execucoes e ON e.id = a.execucao_id JOIN sessoes s ON s.id = e.sessao_id WHERE s.projeto_id = p.id AND a.estado = 'pendente')
             + (SELECT count(*) FROM perguntas q JOIN execucoes e ON e.id = q.execucao_id JOIN sessoes s ON s.id = e.sessao_id WHERE s.projeto_id = p.id AND q.estado = 'pendente')
             + (SELECT count(*) FROM missoes WHERE projeto_id = p.id AND estado = 'ativa' AND (plano = 'esperando' OR entrevista = 'esperando')),
           (SELECT count(*) FROM fila_missoes WHERE projeto_id = p.id),
           m.pedido, iif(m.tempestade_id IS NULL, m.tipo, 'ideias'),
           (SELECT max(e.criada_em) FROM execucoes e JOIN sessoes s ON s.id = e.sessao_id WHERE s.projeto_id = p.id),
           (SELECT nome FROM cofres WHERE projeto_id = p.id)
         FROM projetos p
         LEFT JOIN missoes m ON m.id = (SELECT max(id) FROM missoes WHERE projeto_id = p.id AND estado = 'ativa')
         ORDER BY p.id",
    )?;
    Ok(c.query_map([], |l| {
        Ok(Sala {
            id: l.get(0)?,
            nome: l.get(1)?,
            guardada: l.get(2)?,
            pessoas: l.get(3)?,
            trabalhando: l.get(4)?,
            esperando: l.get(5)?,
            chamando: l.get(6)?,
            na_fila: l.get(7)?,
            missao: l.get(8)?,
            missao_tipo: l.get(9)?,
            ultima_em: l.get(10)?,
            cofre: l.get(11)?,
        })
    })?
    .collect::<Result<_, _>>()?)
}

/// Uma sala aberta com a equipe dela, para o painel de todas ao mesmo tempo.
#[derive(Serialize)]
pub struct Viva {
    projeto: Projeto,
    agentes: Vec<Value>,
}

pub fn vivas(con: &Connection) -> Resultado<Vec<Viva>> {
    let mut l = Vec::new();
    for projeto in banco::projetos(con)?.into_iter().filter(|p| !p.guardada) {
        let mut agentes = Vec::new();
        for a in banco::agentes(con, projeto.id())? {
            let (rodando, fila, chamando, fazendo): (bool, bool, bool, Option<String>) = con
                .prepare_cached(
                    "WITH v AS (SELECT e.id, e.estado, e.missao_id, e.pedido, e.automatica FROM execucoes e
                       JOIN sessoes s ON s.id = e.sessao_id WHERE s.agente_id = ? AND e.estado IN ('fila', 'rodando'))
                     SELECT EXISTS (SELECT 1 FROM v WHERE estado = 'rodando'), EXISTS (SELECT 1 FROM v),
                       EXISTS (SELECT 1 FROM v JOIN aprovacoes a ON a.execucao_id = v.id WHERE a.estado = 'pendente')
                         OR EXISTS (SELECT 1 FROM v JOIN perguntas q ON q.execucao_id = v.id WHERE q.estado = 'pendente'),
                       (SELECT COALESCE((SELECT t.titulo FROM tarefas t WHERE t.execucao_id = v.id LIMIT 1),
                          (SELECT m.pedido FROM missoes m WHERE m.id = v.missao_id), v.pedido)
                        FROM v ORDER BY v.estado = 'rodando' DESC, v.id LIMIT 1)",
                )?
                .query_row([a.id], |l| Ok((l.get(0)?, l.get(1)?, l.get(2)?, l.get(3)?)))?;
            let estado = match (chamando, rodando, fila) {
                (true, ..) => "chamando",
                (_, true, _) => "trabalhando",
                (_, _, true) => "esperando",
                _ => "livre",
            };
            let fazendo = fazendo.map(|t| t.chars().take(120).collect::<String>());
            let mut v = serde_json::to_value(&a).map_err(Erro::interno)?;
            v["estado"] = estado.into();
            v["fazendo"] = fazendo.into();
            // As instruções são longas e o painel não as mostra.
            v["instrucoes"] = "".into();
            agentes.push(v);
        }
        l.push(Viva { projeto, agentes });
    }
    Ok(l)
}
