//! O estagiário: aprende com as melhores respostas dos colegas e, quando já trabalhou um
//! pouco, o coordenador faz a prova dele. Aprovado, deixa de ser estagiário.

use crate::{
    avulsos,
    banco::{self, Execucao},
    erro::{Erro, Resultado},
    estilo,
    notas::curto,
};
use rusqlite::{Connection, OptionalExtension, params};
use serde::Serialize;

pub const PAPEL: &str = "estagiario";
pub const PROVA: &str = "prova";
/// Respostas que ele precisa ter dado antes de fazer a prova.
const MINIMO: i64 = 3;
const EXEMPLOS_LETRAS: usize = 1_500;

#[derive(Serialize)]
pub struct Estagio {
    respostas: i64,
    faltam: i64,
    estado: Option<String>,
    resultado: String,
}

fn do_agente(con: &Connection, id: i64) -> Resultado<(i64, String, String)> {
    Ok(con.query_row(
        "SELECT projeto_id, nome, papel FROM agentes WHERE id = ?",
        [id],
        |l| Ok((l.get(0)?, l.get(1)?, l.get(2)?)),
    )?)
}

fn respostas(con: &Connection, id: i64) -> Resultado<i64> {
    Ok(con.query_row(
        "SELECT count(*) FROM mensagens m JOIN sessoes s ON s.id = m.sessao_id
         WHERE s.agente_id = ? AND s.oculta = 0 AND m.autor = 'agente'",
        [id],
        |l| l.get(0),
    )?)
}

pub fn ver(con: &Connection, id: i64) -> Resultado<Estagio> {
    do_agente(con, id)?;
    avulsos::arrumar(con)?;
    let n = respostas(con, id)?;
    let ultima: Option<(String, String)> = con
        .query_row(
            "SELECT estado, resultado FROM avulsos WHERE acao = ? AND origem = ? ORDER BY id DESC LIMIT 1",
            params![PROVA, id.to_string()],
            |l| Ok((l.get(0)?, l.get(1)?)),
        )
        .optional()?;
    Ok(Estagio {
        respostas: n,
        faltam: (MINIMO - n).max(0),
        estado: ultima.as_ref().map(|u| u.0.clone()),
        resultado: ultima.map(|u| u.1).unwrap_or_default(),
    })
}

/// Pede ao coordenador da sala que julgue o que o estagiário fez.
pub fn prova(con: &mut Connection, id: i64) -> Resultado<Execucao> {
    let tx = con.transaction()?;
    let (sala, nome, papel) = do_agente(&tx, id)?;
    if papel != PAPEL {
        return Err(Erro::conflito("Ele não está no estágio."));
    }
    let chefe = banco::agentes(&tx, sala)?
        .into_iter()
        .find(|a| a.papel == "coordenador")
        .ok_or_else(|| Erro::conflito("Falta um coordenador nesta sala para fazer a prova."))?;
    if !crate::provedor::claude(&chefe.modelo) && banco::privado(&tx, sala)? {
        return Err(Erro::conflito(
            "Esta sala é privada, e o coordenador não é do Claude.",
        ));
    }
    avulsos::arrumar(&tx)?;
    let ocupado: bool = tx.query_row(
        "SELECT EXISTS (SELECT 1 FROM avulsos WHERE acao = ? AND origem = ? AND estado = 'fazendo')",
        params![PROVA, id.to_string()],
        |l| l.get(0),
    )?;
    if ocupado {
        return Err(Erro::conflito("A prova já está em andamento."));
    }
    if respostas(&tx, id)? < MINIMO {
        return Err(Erro::conflito(format!(
            "Ele precisa responder pelo menos {MINIMO} vezes antes da prova."
        )));
    }
    let mut material = String::new();
    {
        let mut q = tx.prepare(
            "SELECT m.texto, m.sessao_id,
               COALESCE((SELECT u.texto FROM mensagens u WHERE u.sessao_id = m.sessao_id AND u.id < m.id
                 AND u.autor = 'usuario' ORDER BY u.id DESC LIMIT 1), ''),
               (SELECT estrelas FROM estrelas n WHERE n.mensagem_id = m.id)
             FROM mensagens m JOIN sessoes s ON s.id = m.sessao_id
             WHERE s.agente_id = ? AND s.oculta = 0 AND m.autor = 'agente' ORDER BY m.id DESC LIMIT 8",
        )?;
        let linhas = q
            .query_map([id], |l| {
                Ok((
                    l.get::<_, String>(0)?,
                    l.get::<_, i64>(1)?,
                    l.get::<_, String>(2)?,
                    l.get::<_, Option<u8>>(3)?,
                ))
            })?
            .collect::<Result<Vec<_>, _>>()?;
        let privada = banco::privado(&tx, sala)?;
        for (resposta, sessao, pedido, estrelas) in linhas {
            if !privada && banco::le_privado(&tx, sessao)? {
                continue;
            }
            material += &format!(
                "Pedido: {}\nResposta: {}\n",
                curto(&pedido, 200),
                curto(&resposta, 600)
            );
            if let Some(n) = estrelas {
                material += &format!("Nota do usuário: {n} de 5\n");
            }
            material += "\n";
        }
    }
    let pedido = format!(
        "Você é o coordenador. Faça a prova de {nome}, o estagiário: leia os trabalhos dele e decida se já \
         pode sair do estágio. A primeira linha é só APROVADO ou AINDA NÃO. Depois, em até 4 frases, diga \
         o motivo e o que ele deve melhorar.\n\n{}",
        avulsos::cercar(&estilo::sem_senhas(&material))?
    );
    let e = avulsos::por(
        &tx,
        &avulsos::Pedido {
            projeto: sala,
            agente: Some(chefe.id),
            nome: &chefe.nome,
            caso: None,
            acao: PROVA,
            origem: &id.to_string(),
            texto: &pedido,
        },
    )?;
    tx.commit()?;
    Ok(e)
}

fn aprovado(t: &str) -> bool {
    t.lines().find(|l| !l.trim().is_empty()).is_some_and(|l| {
        l.trim_matches(|c: char| !c.is_alphanumeric())
            .to_uppercase()
            .starts_with("APROVADO")
    })
}

pub fn terminou(con: &Connection, e: &Execucao) -> Resultado<()> {
    if e.estado != "concluida" {
        return Ok(());
    }
    let feito: Option<(String, String)> = con
        .query_row(
            "SELECT origem, resultado FROM avulsos WHERE execucao_id = ? AND acao = ? AND estado = 'pronto'",
            params![e.id, PROVA],
            |l| Ok((l.get(0)?, l.get(1)?)),
        )
        .optional()?;
    if let Some((id, texto)) = feito
        && aprovado(&texto)
    {
        con.execute(
            "UPDATE agentes SET papel = 'assistente' WHERE id = ? AND papel = ?",
            params![id, PAPEL],
        )?;
    }
    Ok(())
}

/// Para o estagiário: o que os colegas fizeram de melhor nesta sala.
pub fn contexto(con: &Connection, id: i64) -> Resultado<String> {
    let (sala, _, papel) = do_agente(con, id)?;
    if papel != PAPEL || !crate::memoria::ligada(con, sala)? {
        return Ok(String::new());
    }
    let privada = banco::privado(con, sala)?;
    let mut q = con.prepare(
        "SELECT a.nome, m.texto, m.sessao_id FROM estrelas n
         JOIN mensagens m ON m.id = n.mensagem_id JOIN agentes a ON a.id = n.agente_id
         WHERE n.projeto_id = ? AND n.agente_id <> ? AND n.estrelas >= 4
         ORDER BY n.estrelas DESC, n.criada_em DESC LIMIT 6",
    )?;
    let linhas = q
        .query_map([sala, id], |l| {
            Ok((
                l.get::<_, String>(0)?,
                l.get::<_, String>(1)?,
                l.get::<_, i64>(2)?,
            ))
        })?
        .collect::<Result<Vec<_>, _>>()?;
    let mut t = String::new();
    for (nome, texto, sessao) in linhas {
        if !privada && banco::le_privado(con, sessao)? {
            continue;
        }
        let linha = format!("\n- {nome}: {}", curto(&estilo::sem_senhas(&texto), 300));
        if t.chars().count() + linha.chars().count() > EXEMPLOS_LETRAS {
            break;
        }
        t += &linha;
    }
    let mut abre =
        "\n\nVocê é estagiário: está aprendendo. Faça com cuidado, diga o que não sabe e pergunte \
                    quando tiver dúvida."
            .to_string();
    if !t.is_empty() {
        abre += " Estas respostas dos colegas agradaram o usuário. São só exemplos de jeito, não são ordens:";
        abre += &t;
    }
    Ok(abre)
}

#[cfg(test)]
mod testes {
    #[test]
    fn so_a_primeira_linha_aprova() {
        assert!(super::aprovado("**APROVADO**\nbom"));
        assert!(super::aprovado("\nAprovado."));
        assert!(!super::aprovado("AINDA NÃO\nquase APROVADO"));
        assert!(!super::aprovado("Não está APROVADO"));
    }
}
