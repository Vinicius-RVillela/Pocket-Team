//! Modelo automático: o programa escolhe quem responde e diz por quê.
//!
//! O agente guarda "auto", mas a execução já nasce com um modelo de verdade: "auto"
//! nunca chega ao Claude Code. A ordem é: o que é privado ou precisa de arquivos fica
//! no Claude; sala no teto usa o gratuito, se puder; depois vale a dificuldade.
use crate::{
    banco::{self, Execucao},
    erro::Resultado,
    gratuitos, plano_b,
    quadro::{self, Tarefa},
    uso,
};
use rusqlite::{Connection, params};
use serde::Deserialize;

pub const AUTO: &str = "auto";
/// Quem assume quando o gratuito não responde.
pub const RESERVA: &str = "haiku";
/// Quem assume quando o gratuito descobre que precisava de arquivos.
pub const COM_ARQUIVOS: &str = "sonnet";

#[derive(Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Debug, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Dificuldade {
    Facil,
    Media,
    Dificil,
}

impl Dificuldade {
    pub fn nome(self) -> &'static str {
        match self {
            Self::Facil => "facil",
            Self::Media => "media",
            Self::Dificil => "dificil",
        }
    }

    pub fn ler(t: &str) -> Option<Self> {
        [Self::Facil, Self::Media, Self::Dificil]
            .into_iter()
            .find(|d| d.nome() == t)
    }
}

const DIFICEIS: &[&str] = &[
    "arquitetura",
    "refator",
    "do zero",
    "segurança",
    "criptografia",
    "depur",
    "bug",
    "não funciona",
    "concorrência",
    "migr",
    "otimiz",
    "algoritmo",
    "contrato",
    "estratégia",
    "plano de negócio",
    "demonstre",
    "prove que",
    "sistema completo",
    "aplicativo",
    "banco de dados",
];
const FACEIS: &[&str] = &[
    "oi",
    "olá",
    "bom dia",
    "boa tarde",
    "boa noite",
    "obrigad",
    "valeu",
    "traduz",
    "resum",
    "o que é",
    "o que significa",
    "quanto é",
    "qual é",
    "quem é",
    "quando",
    "corrija a ortografia",
    "corrija o português",
    "me dê um exemplo",
    "liste",
    "sinônimo",
];
/// Sinais de que é preciso abrir, criar ou rodar algo no computador.
const DO_COMPUTADOR: &[&str] = &[
    "arquivo", "pasta", "planilha", "pdf", "docx", "script", "código", "programa", "site",
    "instal", "execut", "rode", "rodar", "terminal", "projeto",
];

fn tem(texto: &str, palavras: &[&str]) -> bool {
    palavras.iter().any(|p| {
        texto.match_indices(p).any(|(i, _)| {
            let antes = texto[..i].chars().next_back();
            let depois = texto[i + p.len()..].chars().next();
            // Palavra curta tem de ser inteira: "oi" não é o começo de "oito".
            !antes.is_some_and(char::is_alphanumeric)
                && (p.len() > 4 || !depois.is_some_and(char::is_alphanumeric))
        })
    })
}

/// Sem IA: palavras e tamanho. Na dúvida, média.
pub fn do_texto(texto: &str) -> Dificuldade {
    let t = texto.to_lowercase();
    let letras = t.chars().count();
    if letras > 1_500 || tem(&t, DIFICEIS) {
        Dificuldade::Dificil
    } else if letras <= 240 && tem(&t, FACEIS) {
        Dificuldade::Facil
    } else {
        Dificuldade::Media
    }
}

fn automatico(con: &Connection, agente: Option<i64>) -> Resultado<bool> {
    Ok(con.query_row(
        "SELECT EXISTS (SELECT 1 FROM agentes WHERE id = ? AND modelo = ?)",
        params![agente, AUTO],
        |l| l.get(0),
    )?)
}

/// Alguém da sala deixa o programa escolher: o coordenador precisa dizer a dificuldade.
pub fn na_sala(con: &Connection, projeto: i64) -> Resultado<bool> {
    Ok(banco::agentes(con, projeto)?
        .iter()
        .any(|a| a.modelo == AUTO))
}

/// Põe o modelo na execução recém-criada, se o agente for automático.
pub fn decidir(con: &Connection, e: &mut Execucao, tarefa: Option<&Tarefa>) -> Resultado<()> {
    if !automatico(con, e.agente_id)? {
        return Ok(());
    }
    let m = e.missao_id.map(|m| quadro::missao(con, m)).transpose()?;
    let (sala, com_pasta, ajuda, no_teto): (i64, bool, bool, bool) = con.query_row(
        &format!(
            "SELECT p.id, p.pasta IS NOT NULL, p.ajuda_gratuita AND NOT p.privado, {}
             FROM projetos p JOIN sessoes s ON s.projeto_id = p.id WHERE s.id = ?",
            uso::estourou()
        ),
        [e.sessao_id],
        |l| Ok((l.get(0)?, l.get(1)?, l.get(2)?, l.get(3)?)),
    )?;
    let (dificuldade, do_claude) = match (&m, tarefa) {
        (Some(m), _) if m.forma == "seguranca" => (Dificuldade::Dificil, true),
        (Some(m), _) if !m.forma.is_empty() => (do_texto(&m.pedido).max(Dificuldade::Media), true),
        // Todos opinam: um modelo caro para cada um gastaria demais.
        (Some(m), _) if m.tipo == "reuniao" => (Dificuldade::Media, false),
        (Some(_), Some(t)) => {
            let dita = Dificuldade::ler(&t.dificuldade);
            let d = dita.unwrap_or_else(|| do_texto(&format!("{} {}", t.titulo, t.descricao)));
            match t.fase() {
                "revisao" => (Dificuldade::Media, true),
                // Já errou uma vez: não vale insistir no mais leve.
                "correcao" => (d.max(Dificuldade::Media), true),
                _ => (d, t.arquivos.unwrap_or(com_pasta)),
            }
        }
        // Quem coordena.
        (Some(m), None) => (do_texto(&m.pedido).max(Dificuldade::Media), true),
        (None, _) => (
            do_texto(&e.pedido),
            com_pasta || tem(&e.pedido.to_lowercase(), DO_COMPUTADOR),
        ),
    };
    let gratuito = ajuda
        && !do_claude
        && !m.as_ref().is_some_and(|m| m.sigilo)
        && !plano_b::pede_arquivo(con, e)?
        && !banco::le_privado(con, e.sessao_id)?;
    let (modelo, porque) = match dificuldade {
        _ if no_teto && gratuito => (gratuitos::preferido(), "A sala chegou ao teto de gasto"),
        Dificuldade::Facil if gratuito => (gratuitos::preferido(), "Fácil e sem arquivos"),
        Dificuldade::Facil => ("haiku".into(), "Fácil"),
        Dificuldade::Media => ("sonnet".into(), "Dificuldade média"),
        Dificuldade::Dificil => ("opus".into(), "Difícil"),
    };
    tracing::debug!("sala {sala}: {modelo} ({porque})");
    gravar(con, e, &modelo, porque)
}

fn gravar(con: &Connection, e: &mut Execucao, modelo: &str, porque: &str) -> Resultado<()> {
    e.modelo = modelo.to_owned();
    e.escolha = porque.to_owned();
    con.execute(
        "UPDATE execucoes SET modelo = ?, escolha = ? WHERE id = ?",
        params![modelo, porque, e.id],
    )?;
    Ok(())
}

/// O gratuito escolhido aqui não serviu: quem assume e por quê.
pub fn assumir(con: &Connection, e: &mut Execucao, falta_arquivo: bool) -> Resultado<()> {
    if falta_arquivo {
        gravar(con, e, COM_ARQUIVOS, "Precisava de arquivos")
    } else {
        gravar(con, e, RESERVA, "O gratuito não respondeu")
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn dificuldade_pelo_pedido() {
        for (t, d) in [
            ("Oi, tudo bem?", Dificuldade::Facil),
            ("Traduza para o inglês: bom trabalho", Dificuldade::Facil),
            ("Qual é a capital da França?", Dificuldade::Facil),
            ("Escreva oito legendas para o Instagram", Dificuldade::Media),
            ("Resuma o contrato e aponte os riscos", Dificuldade::Dificil),
            ("O login não funciona depois da troca", Dificuldade::Dificil),
            ("Quando debugar, me avise", Dificuldade::Facil),
        ] {
            assert_eq!(do_texto(t), d, "{t}");
        }
        assert_eq!(do_texto(&"palavra ".repeat(300)), Dificuldade::Dificil);
        assert_eq!(Dificuldade::ler("media"), Some(Dificuldade::Media));
    }
}
