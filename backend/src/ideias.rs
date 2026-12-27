//! Tempestade de ideias: cada agente cola ideias no quadro branco, e o usuário vota.
//!
//! Por dentro é uma reunião em que todos falam ao mesmo tempo e ninguém fecha decisão.

use crate::{
    banco::{self, Execucao},
    busca,
    erro::{Erro, Resultado},
    quadro::{self, Missao},
};
use rusqlite::{Connection, params};
use serde::{Deserialize, Serialize};
use std::collections::HashSet;

const PARTICIPANTES_MAXIMO: usize = 5;
/// De cada agente por vez, e somando tudo no quadro.
const POR_AGENTE: usize = 6;
const NO_QUADRO: i64 = 60;
const TITULO: usize = 80;
const DETALHE: usize = 400;
const VOTOS_MAXIMO: i64 = 3;

pub const INSTRUCOES: &str = "Você está numa tempestade de ideias com colegas, diante do quadro branco do \
    escritório. Dê ideias do ponto de vista da sua função, variadas entre si: algumas seguras e pelo menos uma \
    ousada. Cada ideia precisa ser concreta, algo que dá para começar a fazer. Responda só com a lista, uma \
    ideia por linha, neste formato, sem introdução nem conclusão:\n- Título curto: explicação em uma frase\n\
    Não altere arquivos nem execute nada: aqui só se propõe.";

#[derive(Serialize)]
pub struct Tempestade {
    id: i64,
    tema: String,
    criada_em: String,
    /// A missão em andamento, e quem ainda está pensando.
    missao_id: Option<i64>,
    pensando: Vec<i64>,
    /// Quantos não conseguiram dar ideias na última rodada.
    falharam: i64,
    ideias: Vec<Ideia>,
}

#[derive(Serialize)]
struct Ideia {
    id: i64,
    agente_id: Option<i64>,
    /// Vazio: é do usuário.
    autor: String,
    titulo: String,
    detalhe: String,
    votos: i64,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Nova {
    tema: String,
    participantes: Vec<i64>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Mais {
    participantes: Vec<i64>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Minha {
    titulo: String,
    #[serde(default)]
    detalhe: String,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Voto {
    votos: i64,
}

fn das(con: &Connection, tempestade: i64) -> Resultado<Vec<Ideia>> {
    let mut q = con.prepare_cached("SELECT * FROM ideias WHERE tempestade_id = ? ORDER BY id")?;
    Ok(q.query_map([tempestade], |l| {
        Ok(Ideia {
            id: l.get("id")?,
            agente_id: l.get("agente_id")?,
            autor: l.get("autor")?,
            titulo: l.get("titulo")?,
            detalhe: l.get("detalhe")?,
            votos: l.get("votos")?,
        })
    })?
    .collect::<Result<_, _>>()?)
}

/// As da sala, da mais nova para a mais velha.
pub fn listar(con: &Connection, projeto: i64) -> Resultado<Vec<Tempestade>> {
    banco::projeto(con, projeto)?;
    let mut q = con.prepare_cached(
        "SELECT t.id, t.tema, t.criada_em,
           (SELECT max(id) FROM missoes WHERE tempestade_id = t.id AND estado = 'ativa'),
           (SELECT count(*) FROM tarefas WHERE estado = 'falhou' AND missao_id =
             (SELECT max(id) FROM missoes WHERE tempestade_id = t.id))
         FROM tempestades t WHERE t.projeto_id = ? ORDER BY t.id DESC LIMIT 30",
    )?;
    let mut l: Vec<Tempestade> = q
        .query_map([projeto], |l| {
            Ok(Tempestade {
                id: l.get(0)?,
                tema: l.get(1)?,
                criada_em: l.get(2)?,
                missao_id: l.get(3)?,
                falharam: l.get(4)?,
                pensando: Vec::new(),
                ideias: Vec::new(),
            })
        })?
        .collect::<Result<_, _>>()?;
    for t in &mut l {
        t.ideias = das(con, t.id)?;
        if let Some(m) = t.missao_id {
            let mut q = con.prepare_cached(
                "SELECT agente_id FROM tarefas WHERE missao_id = ? AND estado IN ('pendente', 'fazendo')
                   AND agente_id IS NOT NULL ORDER BY id",
            )?;
            t.pensando = q.query_map([m], |l| l.get(0))?.collect::<Result<_, _>>()?;
        }
    }
    Ok(l)
}

fn dono(con: &Connection, tempestade: i64) -> Resultado<i64> {
    Ok(con.query_row(
        "SELECT projeto_id FROM tempestades WHERE id = ?",
        [tempestade],
        |l| l.get(0),
    )?)
}

fn chamar_todos(
    con: &Connection,
    projeto: i64,
    tempestade: i64,
    tema: &str,
    quem: &[i64],
) -> Resultado<(i64, Vec<Execucao>)> {
    let equipe = banco::agentes(con, projeto)?;
    let unicos: HashSet<_> = quem.iter().collect();
    if quem.is_empty() || quem.len() > PARTICIPANTES_MAXIMO || unicos.len() != quem.len() {
        return Err(Erro::invalido("Escolha de 1 a 5 pessoas para dar ideias."));
    }
    if !quem.iter().all(|p| equipe.iter().any(|a| a.id == *p)) {
        return Err(Erro::invalido("Um dos agentes não é desta sala."));
    }
    let ocupada: bool = con.query_row(
        "SELECT EXISTS (SELECT 1 FROM missoes WHERE projeto_id = ? AND tempestade_id IS NOT NULL AND estado = 'ativa')",
        [projeto],
        |l| l.get(0),
    )?;
    if ocupada {
        return Err(Erro::conflito(
            "A equipe ainda está colando ideias. Espere terminar.",
        ));
    }
    let id: i64 = con.query_row(
        "INSERT INTO missoes (projeto_id, coordenador_id, pedido, tipo, tempestade_id)
         VALUES (?, ?, ?, 'reuniao', ?) RETURNING id",
        params![projeto, quem[0], tema, tempestade],
        |l| l.get(0),
    )?;
    for p in quem {
        con.execute(
            "INSERT INTO tarefas (missao_id, agente_id, rodada, titulo, descricao) VALUES (?, ?, 0, 'Ideias', '')",
            params![id, p],
        )?;
    }
    let novas = quadro::avancar(con, id)?;
    Ok((id, novas))
}

pub fn criar(con: &mut Connection, projeto: i64, n: &Nova) -> Resultado<(i64, Vec<Execucao>)> {
    let tema = quadro::preenchido(&n.tema)?;
    let tx = con.transaction()?;
    let id: i64 = tx.query_row(
        "INSERT INTO tempestades (projeto_id, tema) VALUES (?, ?) RETURNING id",
        params![projeto, tema],
        |l| l.get(0),
    )?;
    let r = chamar_todos(&tx, projeto, id, tema, &n.participantes)?;
    tx.commit()?;
    Ok(r)
}

/// Outra rodada no mesmo quadro, sem repetir o que já está lá.
pub fn mais(con: &mut Connection, id: i64, n: &Mais) -> Resultado<(i64, Vec<Execucao>)> {
    let tx = con.transaction()?;
    let projeto = dono(&tx, id)?;
    cabe(&tx, id)?;
    let tema: String = tx.query_row("SELECT tema FROM tempestades WHERE id = ?", [id], |l| {
        l.get(0)
    })?;
    let r = chamar_todos(&tx, projeto, id, &tema, &n.participantes)?;
    tx.commit()?;
    Ok(r)
}

fn cabe(con: &Connection, tempestade: i64) -> Resultado<()> {
    let n: i64 = con.query_row(
        "SELECT count(*) FROM ideias WHERE tempestade_id = ?",
        [tempestade],
        |l| l.get(0),
    )?;
    if n >= NO_QUADRO {
        return Err(Erro::conflito(
            "O quadro está cheio. Tire algumas ideias ou comece outro tema.",
        ));
    }
    Ok(())
}

fn curto(t: &str, maximo: usize) -> String {
    let t = t.split_whitespace().collect::<Vec<_>>().join(" ");
    if t.chars().count() <= maximo {
        return t;
    }
    t.chars()
        .take(maximo - 1)
        .collect::<String>()
        .trim_end()
        .to_owned()
        + "…"
}

/// "- Título: explicação", uma por linha. Quem respondeu de outro jeito vira um papel só.
fn separar(fala: &str) -> Vec<(String, String)> {
    let mut l = Vec::new();
    for linha in fala.lines() {
        let t = linha.trim();
        let numero = t.trim_start_matches(|c: char| c.is_ascii_digit());
        let item = t
            .strip_prefix(['-', '*', '•'])
            .filter(|r| r.starts_with(' ') || r.starts_with('*'))
            .or_else(|| {
                (numero.len() < t.len())
                    .then(|| numero.strip_prefix(['.', ')']))
                    .flatten()
            });
        let Some(item) = item else { continue };
        let item = item.replace("**", "").replace("__", "");
        let item = item.trim().trim_start_matches('*').trim();
        let (titulo, detalhe) = [": ", " — ", " – ", " - "]
            .iter()
            .filter_map(|s| item.split_once(s))
            .min_by_key(|(a, _)| a.len())
            .unwrap_or((item, ""));
        if !titulo.is_empty() {
            l.push((curto(titulo, TITULO), curto(detalhe, DETALHE)));
        }
    }
    l.truncate(POR_AGENTE);
    if l.is_empty() && !fala.trim().is_empty() {
        let tudo = curto(fala, DETALHE);
        l.push((curto(&tudo, 60), tudo));
    }
    l
}

fn colar(
    con: &Connection,
    tempestade: i64,
    agente: Option<i64>,
    autor: &str,
    novas: &[(String, String)],
) -> Resultado<()> {
    let igual = |t: &str| {
        busca::dobrar(t)
            .into_iter()
            .filter(|c| c.is_alphanumeric())
            .collect::<String>()
    };
    let mut ja: HashSet<String> = das(con, tempestade)?
        .iter()
        .map(|i| igual(&i.titulo))
        .collect();
    for (t, d) in novas {
        if ja.insert(igual(t)) && cabe(con, tempestade).is_ok() {
            con.execute(
                "INSERT INTO ideias (tempestade_id, agente_id, autor, titulo, detalhe) VALUES (?, ?, ?, ?, ?)",
                params![tempestade, agente, autor, t, d],
            )?;
        }
    }
    Ok(())
}

fn pedido(con: &Connection, m: &Missao, tempestade: i64) -> Resultado<String> {
    let mut t = format!(
        "Tempestade de ideias. Tema trazido pelo usuário:\n{}",
        m.pedido
    );
    let ja = das(con, tempestade)?;
    if !ja.is_empty() {
        t += "\n\nJá estão no quadro, então não repita:";
        for i in &ja {
            t += &format!("\n- {}", i.titulo);
        }
        let melhores: Vec<_> = ja
            .iter()
            .filter(|i| i.votos > 0)
            .map(|i| i.titulo.as_str())
            .collect();
        if !melhores.is_empty() {
            t += &format!(
                "\n\nO usuário gostou mais destas, então vá por esse caminho: {}.",
                melhores.join("; ")
            );
        }
    }
    Ok(t + "\n\nDê 5 ideias novas.")
}

/// Todos ao mesmo tempo. Quem falhar não atrapalha os outros.
pub fn avancar(con: &Connection, m: &Missao, tempestade: i64) -> Resultado<Vec<Execucao>> {
    let mut novas = Vec::new();
    let mut texto = None;
    let mut faltam = false;
    for t in quadro::tarefas(con, m.id)? {
        match t.estado.as_str() {
            "fazendo" => {
                let Some(e) = t.execucao_id else {
                    quadro::terminar_tarefa(con, t.id, "falhou", Some("A sessão foi excluída."))?;
                    continue;
                };
                let e = banco::execucao(con, e)?;
                match e.estado.as_str() {
                    "fila" | "rodando" => faltam = true,
                    "concluida" => {
                        let fala = quadro::ultima_fala(con, &e)?.unwrap_or_default();
                        let ideias = separar(&fala);
                        let como = if ideias.is_empty() {
                            "falhou"
                        } else {
                            "entregue"
                        };
                        let autor = t.agente.as_deref().unwrap_or("Ex-colega");
                        colar(con, tempestade, t.agente_id, autor, &ideias)?;
                        quadro::terminar_tarefa(con, t.id, como, Some(&fala))?;
                    }
                    "erro" => {
                        quadro::terminar_tarefa(con, t.id, "falhou", e.erro_mensagem.as_deref())?;
                    }
                    fim => return quadro::encerrar(con, m.id, fim, None),
                }
            }
            "pendente" if t.agente_id.is_none() => {
                quadro::terminar_tarefa(con, t.id, "falhou", Some("Saiu da sala."))?;
            }
            "pendente" => {
                if texto.is_none() {
                    texto = Some(pedido(con, m, tempestade)?);
                }
                let modelo = banco::modelo_da_ajuda(con, m.projeto_id)?;
                let p = texto.as_deref().unwrap_or_default();
                let e = quadro::chamar(con, m, t.agente_id, p, true, modelo.as_deref())?;
                con.execute(
                    "UPDATE tarefas SET estado = 'fazendo', execucao_id = ? WHERE id = ?",
                    params![e.id, t.id],
                )?;
                novas.push(e);
                faltam = true;
            }
            _ => {}
        }
    }
    if faltam {
        return Ok(novas);
    }
    let deram = quadro::tarefas(con, m.id)?
        .iter()
        .any(|t| t.estado == "entregue");
    let quantas = das(con, tempestade)?.len();
    quadro::encerrar(
        con,
        m.id,
        if deram { "concluida" } else { "erro" },
        Some(&format!("{quantas} ideias no quadro branco.")),
    )
}

/// O usuário cola a dele. Devolve a sala.
pub fn minha(con: &Connection, id: i64, n: &Minha) -> Resultado<i64> {
    let projeto = dono(con, id)?;
    let t = curto(quadro::preenchido(&n.titulo)?, TITULO);
    cabe(con, id)?;
    con.execute(
        "INSERT INTO ideias (tempestade_id, titulo, detalhe) VALUES (?, ?, ?)",
        params![id, t, curto(&n.detalhe, DETALHE)],
    )?;
    Ok(projeto)
}

fn da_ideia(con: &Connection, id: i64) -> Resultado<i64> {
    Ok(con.query_row(
        "SELECT t.projeto_id FROM ideias i JOIN tempestades t ON t.id = i.tempestade_id WHERE i.id = ?",
        [id],
        |l| l.get(0),
    )?)
}

pub fn votar(con: &Connection, id: i64, v: &Voto) -> Resultado<i64> {
    let projeto = da_ideia(con, id)?;
    if !(0..=VOTOS_MAXIMO).contains(&v.votos) {
        return Err(Erro::invalido("Dê de 0 a 3 votos."));
    }
    con.execute("UPDATE ideias SET votos = ? WHERE id = ?", [v.votos, id])?;
    Ok(projeto)
}

pub fn tirar(con: &Connection, id: i64) -> Resultado<i64> {
    let projeto = da_ideia(con, id)?;
    con.execute("DELETE FROM ideias WHERE id = ?", [id])?;
    Ok(projeto)
}

pub fn apagar(con: &Connection, id: i64) -> Resultado<i64> {
    let projeto = dono(con, id)?;
    let viva: bool = con.query_row(
        "SELECT EXISTS (SELECT 1 FROM execucoes e JOIN missoes m ON m.id = e.missao_id
           WHERE m.tempestade_id = ?1 AND e.estado IN ('fila', 'rodando'))
         OR EXISTS (SELECT 1 FROM missoes WHERE tempestade_id = ?1 AND estado = 'ativa')",
        [id],
        |l| l.get(0),
    )?;
    if viva {
        return Err(Erro::conflito("Pare a tempestade antes de apagar."));
    }
    con.execute("DELETE FROM tempestades WHERE id = ?", [id])?;
    Ok(projeto)
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn separa_as_ideias_de_varios_jeitos() {
        let l = separar(
            "Claro!\n- **Vale-troca**: dá desconto\n2) Vitrine viva — modelos na loja\n* Só o nome\n---\n",
        );
        let t: Vec<_> = l.iter().map(|(a, b)| (a.as_str(), b.as_str())).collect();
        assert_eq!(
            t,
            [
                ("Vale-troca", "dá desconto"),
                ("Vitrine viva", "modelos na loja"),
                ("Só o nome", "")
            ]
        );
        assert_eq!(separar("Eu faria uma feira.").len(), 1);
        assert!(separar("  \n").is_empty());
        assert_eq!(separar(&"- a: b\n".repeat(20)).len(), POR_AGENTE);
    }
}
