//! O que tem a ver com um pedido, sem gastar IA: compara palavras, e palavra rara vale mais.

use crate::{
    busca::{achar, dobrar, palavras},
    erro::Resultado,
};
use rusqlite::{Connection, OptionalExtension};
use std::collections::{HashMap, HashSet};

/// Um pedido longo é comparado só pelo começo.
const PALAVRAS_MAXIMO: usize = 40;

/// Um texto que combina com o pedido.
pub struct Combina {
    pub qual: usize,
    pub pontos: f64,
    /// Quantas palavras do pedido ele tem.
    pub palavras: usize,
    /// Em que letra a primeira delas aparece.
    pub onde: usize,
}

/// Os que combinam, do melhor para o pior. Cada texto é (título, corpo).
pub fn combinam(pedido: &str, textos: &[(&str, &str)]) -> Vec<Combina> {
    let mut p = palavras(pedido);
    p.retain(|p| p.len() > 2);
    p.truncate(PALAVRAS_MAXIMO);
    let mut vezes = vec![0_u32; p.len()];
    let mut achados = Vec::new();
    for (qual, (titulo, corpo)) in textos.iter().enumerate() {
        let (titulo, corpo) = (dobrar(titulo), dobrar(corpo));
        let mut certas = Vec::new();
        let mut onde = None;
        for (i, p) in p.iter().enumerate() {
            let no_corpo = achar(&corpo, p);
            let no_titulo = achar(&titulo, p).is_some();
            if no_corpo.is_some() || no_titulo {
                vezes[i] += 1;
                certas.push((i, no_titulo));
            }
            onde = onde.or(no_corpo);
        }
        if !certas.is_empty() {
            achados.push((qual, certas, onde.unwrap_or(0)));
        }
    }
    let total = textos.len().max(1) as f64;
    let peso = |i: usize| (1.0 + total / f64::from(vezes[i].max(1))).ln();
    let mut l: Vec<_> = achados
        .into_iter()
        .map(|(qual, certas, onde)| Combina {
            qual,
            pontos: certas
                .iter()
                .map(|(i, titulo)| peso(*i) * if *titulo { 1.5 } else { 1.0 })
                .sum(),
            palavras: certas.len(),
            onde,
        })
        .collect();
    l.sort_by(|a, b| b.pontos.total_cmp(&a.pontos).then(a.qual.cmp(&b.qual)));
    l
}

/// Pares de textos que falam da mesma coisa. Cada um se liga a até `cada` outros.
pub fn parecidos(textos: &[&str], cada: usize) -> Vec<(usize, usize)> {
    let p: Vec<HashSet<Vec<char>>> = textos
        .iter()
        .map(|t| {
            let mut p = palavras(t);
            p.retain(|p| p.len() > 3);
            p.truncate(PALAVRAS_MAXIMO);
            p.into_iter().collect()
        })
        .collect();
    let mut vezes: HashMap<&Vec<char>, f64> = HashMap::new();
    for x in p.iter().flatten() {
        *vezes.entry(x).or_default() += 1.0;
    }
    let total = textos.len() as f64;
    let peso = |x: &Vec<char>| (1.0 + total / vezes[x]).ln();
    let tamanho: Vec<f64> = p
        .iter()
        .map(|p| p.iter().map(peso).sum::<f64>().max(0.001))
        .collect();
    let mut pares = HashSet::new();
    for a in 0..p.len() {
        let mut l: Vec<(f64, usize)> = (0..p.len())
            .filter(|b| *b != a)
            .filter_map(|b| {
                let comum: f64 = p[a].intersection(&p[b]).map(peso).sum();
                let quanto = comum / tamanho[a].min(tamanho[b]);
                (quanto > 0.3).then_some((quanto, b))
            })
            .collect();
        l.sort_by(|a, b| b.0.total_cmp(&a.0).then(a.1.cmp(&b.1)));
        pares.extend(l.iter().take(cada).map(|(_, b)| (a.min(*b), a.max(*b))));
    }
    let mut pares: Vec<_> = pares.into_iter().collect();
    pares.sort_unstable();
    pares
}

/// Os nomes que aparecem num texto, inteiros.
pub fn citados<'a>(texto: &str, nomes: &'a [String]) -> Vec<&'a str> {
    let t = dobrar(texto);
    nomes
        .iter()
        .filter(|n| achar(&t, &dobrar(n)).is_some())
        .map(String::as_str)
        .collect()
}

/// Do que esta execução trata. Numa missão, um pedido automático como "Entregas da sua
/// equipe" não diz nada: valem o pedido do usuário e a tarefa.
pub fn do_que_trata(con: &Connection, execucao: i64, pedido: &str) -> Resultado<String> {
    let da_missao: Option<String> = con
        .query_row(
            "SELECT COALESCE((SELECT t.titulo || ' ' || t.descricao FROM tarefas t
                 WHERE t.missao_id = m.id AND t.execucao_id = e.id LIMIT 1), '') || ' ' || m.pedido
             FROM execucoes e JOIN missoes m ON m.id = e.missao_id WHERE e.id = ?",
            [execucao],
            |l| l.get(0),
        )
        .optional()?;
    Ok(da_missao.unwrap_or_else(|| pedido.to_owned()))
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn acha_o_que_combina_sem_acento_e_junta_parecidos() {
        let t = [
            ("", "O cliente gosta de azul"),
            ("", "O lançamento da loja é em março"),
            ("", "Reunião toda segunda"),
            ("Loja", "Horário das nove às seis"),
        ];
        let l = combinam("Quando e o LANCAMENTO da loja?", &t);
        assert_eq!(l.iter().map(|c| c.qual).collect::<Vec<_>>(), [1, 3]);
        assert!(combinam("xyz", &t).is_empty() && combinam("", &t).is_empty());
        let p = [
            "Caneca azul vende bem no Natal",
            "Natal pede caneca vermelha",
            "Senha do roteador",
        ];
        assert_eq!(parecidos(&p, 2), [(0, 1)]);
    }
}
