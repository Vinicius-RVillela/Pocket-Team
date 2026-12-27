//! O mapa da memória: anotações, assuntos, notas e entregas, e o que liga cada um.
//! Funciona com os cofres trancados; abertos, as notas deles entram também.

use crate::{
    banco,
    cofres::{self, Cofre},
    erro::Resultado,
    lembranca, memoria,
};
use rusqlite::Connection;
use serde::Serialize;
use std::{
    collections::{HashMap, HashSet},
    path::Path,
};

/// O que ainda dá para entender numa tela.
const NOTAS_MAXIMO: usize = 120;
const ENTREGAS_MAXIMO: i64 = 30;
const TEXTO: usize = 600;

#[derive(Serialize)]
struct No {
    id: String,
    /// sala, geral, assunto, memoria, nota ou entrega.
    tipo: &'static str,
    titulo: String,
    texto: String,
    quem: String,
    /// Para abrir a nota inteira.
    cofre_id: Option<i64>,
    caminho: Option<String>,
}

#[derive(Serialize)]
pub struct Mapa {
    nos: Vec<No>,
    ligacoes: Vec<(String, String)>,
    /// Notas que não couberam.
    fora: usize,
}

/// Para onde os [[links]] de um texto apontam, sem a pasta, o trecho nem o apelido.
fn links(t: &str) -> Vec<String> {
    t.split("[[")
        .skip(1)
        .filter_map(|p| p.split_once("]]"))
        .map(|(l, _)| {
            let l = l.split(['|', '#']).next().unwrap_or_default();
            cofres::nome_da_nota(l.trim()).to_lowercase()
        })
        .filter(|l| !l.is_empty() && l != "início")
        .collect()
}

fn curto(t: &str, n: usize) -> String {
    let c = t.trim();
    if c.chars().count() <= n {
        return c.to_owned();
    }
    c.chars().take(n).collect::<String>() + "…"
}

pub fn ver(con: &Connection, dados: &Path, projeto: i64) -> Resultado<Mapa> {
    let sala = banco::projeto(con, projeto)?;
    let mut nos = vec![No {
        id: "sala".into(),
        tipo: "sala",
        titulo: sala.nome().to_owned(),
        texto: String::new(),
        quem: String::new(),
        cofre_id: None,
        caminho: None,
    }];
    let mut ligacoes: HashSet<(String, String)> = HashSet::new();
    let mut ligar = |a: &str, b: &str| {
        if a != b {
            let (a, b) = if a < b { (a, b) } else { (b, a) };
            ligacoes.insert((a.to_owned(), b.to_owned()));
        }
    };
    let anotacoes = memoria::listar(con, projeto)?;
    let assuntos = memoria::assuntos(con, projeto)?;
    // Pelo nome, para os links das notas acharem o alvo.
    let mut por_nome: HashMap<String, String> = HashMap::new();
    for a in &assuntos {
        let id = format!("assunto:{a}");
        ligar("sala", &id);
        por_nome.insert(a.to_lowercase(), id.clone());
        nos.push(No {
            id,
            tipo: "assunto",
            titulo: a.clone(),
            texto: String::new(),
            quem: String::new(),
            cofre_id: None,
            caminho: None,
        });
    }
    for m in &anotacoes {
        let id = format!("memoria:{}", m.id);
        if m.assunto.is_empty() {
            ligar("sala", &id);
        } else {
            ligar(&format!("assunto:{}", m.assunto), &id);
        }
        nos.push(No {
            id,
            tipo: "memoria",
            titulo: curto(&m.texto, 60),
            texto: m.texto.clone(),
            quem: m.quem(),
            cofre_id: None,
            caminho: None,
        });
    }
    let textos: Vec<_> = anotacoes.iter().map(|m| m.texto.as_str()).collect();
    for (a, b) in lembranca::parecidos(&textos, 2) {
        ligar(
            &format!("memoria:{}", anotacoes[a].id),
            &format!("memoria:{}", anotacoes[b].id),
        );
    }
    let mut q = con.prepare_cached(
        "SELECT id, pedido, resultado FROM missoes WHERE projeto_id = ? AND estado = 'concluida'
           AND tempestade_id IS NULL AND trim(COALESCE(resultado, '')) <> '' ORDER BY id DESC LIMIT ?",
    )?;
    let entregas: Vec<(i64, String, String)> = q
        .query_map([projeto, ENTREGAS_MAXIMO], |l| {
            Ok((l.get(0)?, l.get(1)?, l.get(2)?))
        })?
        .collect::<Result<_, _>>()?;
    for (m, pedido, resultado) in entregas {
        let id = format!("entrega:{m}");
        let citados = lembranca::citados(&format!("{pedido} {resultado}"), &assuntos);
        if citados.is_empty() {
            ligar("sala", &id);
        }
        for a in citados.into_iter().take(4) {
            ligar(&format!("assunto:{a}"), &id);
        }
        nos.push(No {
            id,
            tipo: "entrega",
            titulo: curto(&pedido, 60),
            texto: curto(&resultado, TEXTO),
            quem: String::new(),
            cofre_id: None,
            caminho: None,
        });
    }
    let abertos: Vec<Cofre> = cofres::listar(con, dados)?
        .into_iter()
        .filter(|c| c.aberto && (c.geral || c.projeto_id == Some(projeto)))
        .collect();
    let mut fora = 0;
    let mut notas = Vec::new();
    for c in &abertos {
        if c.geral {
            nos.push(No {
                id: "geral".into(),
                tipo: "geral",
                titulo: c.nome.clone(),
                texto: "Vale para todas as salas.".into(),
                quem: String::new(),
                cofre_id: None,
                caminho: None,
            });
            ligar("sala", "geral");
        }
        let raiz = if c.geral { "geral" } else { "sala" };
        for (caminho, texto) in cofres::notas_de(c.pasta()) {
            // Estas já entraram pelo banco.
            let da_casa = ["Memória/", "Entregas/", "Assuntos/"];
            if caminho == "Início.md" || !c.geral && da_casa.iter().any(|p| caminho.starts_with(p))
            {
                continue;
            }
            if notas.len() >= NOTAS_MAXIMO {
                fora += 1;
                continue;
            }
            let id = format!("nota:{}:{caminho}", c.id);
            let nome = cofres::nome_da_nota(&caminho);
            por_nome
                .entry(nome.to_lowercase())
                .or_insert_with(|| id.clone());
            nos.push(No {
                id: id.clone(),
                tipo: "nota",
                titulo: nome,
                texto: curto(cofres::corpo(&texto), TEXTO),
                quem: String::new(),
                cofre_id: Some(c.id),
                caminho: Some(caminho),
            });
            notas.push((id, raiz, links(&texto)));
        }
    }
    let mut solta: Vec<(&str, &str)> = Vec::new();
    let mut ligada: HashSet<&str> = HashSet::new();
    for (id, raiz, l) in &notas {
        let alvos: Vec<_> = l
            .iter()
            .filter_map(|n| por_nome.get(n))
            .filter(|a| *a != id)
            .collect();
        for a in &alvos {
            ligar(id, a);
            ligada.insert(id);
        }
        solta.push((id, raiz));
    }
    // Quem não aponta para ninguém fica preso à raiz, para não voar pela tela.
    for (id, raiz) in solta {
        if !ligada.contains(id) {
            ligar(raiz, id);
        }
    }
    let mut ligacoes: Vec<_> = ligacoes.into_iter().collect();
    ligacoes.sort();
    Ok(Mapa {
        nos,
        ligacoes,
        fora,
    })
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn acha_os_links() {
        assert_eq!(
            links("sala: \"[[Início]]\"\n[[Pasta/Cores|as cores]] e [[Prazos#Março]] [[aberto"),
            ["cores", "prazos"]
        );
    }
}
