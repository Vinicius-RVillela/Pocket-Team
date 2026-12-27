//! O gosto do usuário, agente por agente: estrelas em cada resposta e as regras curtas
//! que saem delas. Dar estrela não gasta nada; aprender gasta uma mensagem, e só quando
//! o usuário manda.

use crate::{
    avulsos,
    banco::{self, AGORA, Agente, Execucao},
    erro::{Erro, Resultado},
    estilo, memoria,
    notas::{self, curto},
    provedor,
};
use rusqlite::{Connection, OptionalExtension, params};
use serde::{Deserialize, Serialize};
use std::collections::HashMap;

const TEXTO_MAXIMO: usize = 1_000;
const REGRA_MAXIMO: usize = 200;
/// Quantas regras aprender deixa, e quantas cabem com as que o usuário escreve.
const APRENDIDAS: usize = 8;
const REGRAS_MAXIMO: i64 = 24;
/// Com menos do que isso, a regra seria palpite.
const NOTAS_MINIMO: usize = 3;
const NOTAS_LIDAS: i64 = 40;
const REGRAS_LETRAS: usize = 1_800;
const NOTAS_LETRAS: usize = 1_000;

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct NovaNota {
    estrelas: u8,
    #[serde(default)]
    texto: String,
}

#[derive(Serialize)]
pub struct Nota {
    mensagem_id: i64,
    agente_id: i64,
    estrelas: u8,
    texto: String,
    pedido: String,
    resposta: String,
    criada_em: String,
    #[serde(skip)]
    sessao: i64,
}

#[derive(Serialize)]
pub struct Regra {
    id: i64,
    texto: String,
    do_usuario: bool,
}

#[derive(Serialize)]
pub struct Gosto {
    regras: Vec<Regra>,
    notas: Vec<Nota>,
    quantas: i64,
    media: Option<f64>,
    /// As que chegaram depois da última vez que ele aprendeu.
    novas: i64,
    faltam: usize,
    estado: Option<String>,
    motivo: String,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Texto {
    texto: String,
}

pub fn estrelas_validas(n: u8) -> Resultado<u8> {
    if (1..=5).contains(&n) {
        Ok(n)
    } else {
        Err(Erro::invalido("Dê de 1 a 5 estrelas."))
    }
}

/// Devolve a sala e o agente da resposta.
pub fn dar(con: &Connection, mensagem: i64, n: &NovaNota) -> Resultado<(i64, i64)> {
    let texto = n.texto.trim();
    if texto.chars().count() > TEXTO_MAXIMO {
        return Err(Erro::invalido("Escreva até mil letras."));
    }
    let (autor, sala, agente): (String, i64, Option<i64>) = con.query_row(
        "SELECT m.autor, s.projeto_id, s.agente_id FROM mensagens m JOIN sessoes s ON s.id = m.sessao_id
         WHERE m.id = ?",
        [mensagem],
        |l| Ok((l.get(0)?, l.get(1)?, l.get(2)?)),
    )?;
    let Some(agente) = agente.filter(|_| autor == "agente") else {
        return Err(Erro::invalido(
            "Só dá para dar estrelas à resposta de um agente da sala.",
        ));
    };
    con.execute(
        &format!(
            "INSERT INTO estrelas (mensagem_id, projeto_id, agente_id, estrelas, texto) VALUES (?1, ?2, ?3, ?4, ?5)
             ON CONFLICT (mensagem_id) DO UPDATE SET estrelas = ?4, texto = ?5, criada_em = {AGORA}"
        ),
        params![mensagem, sala, agente, estrelas_validas(n.estrelas)?, texto],
    )?;
    Ok((sala, agente))
}

pub fn tirar(con: &Connection, mensagem: i64) -> Resultado<(i64, i64)> {
    Ok(con.query_row(
        "DELETE FROM estrelas WHERE mensagem_id = ? RETURNING projeto_id, agente_id",
        [mensagem],
        |l| Ok((l.get(0)?, l.get(1)?)),
    )?)
}

/// As estrelas da sala, pelo número da mensagem.
pub fn da_sala(con: &Connection, projeto: i64) -> Resultado<HashMap<i64, (u8, String)>> {
    banco::projeto(con, projeto)?;
    let mut q = con
        .prepare_cached("SELECT mensagem_id, estrelas, texto FROM estrelas WHERE projeto_id = ?")?;
    Ok(
        q.query_map([projeto], |l| Ok((l.get(0)?, (l.get(1)?, l.get(2)?))))?
            .collect::<Result<_, _>>()?,
    )
}

fn das_respostas(con: &Connection, agente: i64, quantas: i64) -> Resultado<Vec<Nota>> {
    let mut q = con.prepare_cached(
        "SELECT n.*, m.texto AS resposta, m.sessao_id, COALESCE((SELECT u.texto FROM mensagens u
             WHERE u.sessao_id = m.sessao_id AND u.id < m.id AND u.autor = 'usuario'
             ORDER BY u.id DESC LIMIT 1), '') AS pedido
         FROM estrelas n JOIN mensagens m ON m.id = n.mensagem_id
         WHERE n.agente_id = ? ORDER BY n.criada_em DESC, n.mensagem_id DESC LIMIT ?",
    )?;
    Ok(q.query_map([agente, quantas], |l| {
        Ok(Nota {
            mensagem_id: l.get("mensagem_id")?,
            agente_id: l.get("agente_id")?,
            estrelas: l.get("estrelas")?,
            texto: l.get("texto")?,
            pedido: curto(&l.get::<_, String>("pedido")?, 160),
            resposta: curto(&l.get::<_, String>("resposta")?, 400),
            criada_em: l.get("criada_em")?,
            sessao: l.get("sessao_id")?,
        })
    })?
    .collect::<Result<_, _>>()?)
}

/// Sem as de conversas que leram uma sala privada, quando esta não é.
fn que_ele_pode_ler(con: &Connection, sala: i64, notas: Vec<Nota>) -> Resultado<Vec<Nota>> {
    if banco::privado(con, sala)? {
        return Ok(notas);
    }
    let mut boas = Vec::new();
    for n in notas {
        if !banco::le_privado(con, n.sessao)? {
            boas.push(n);
        }
    }
    Ok(boas)
}

fn regras(con: &Connection, agente: i64) -> Resultado<Vec<Regra>> {
    let mut q = con.prepare_cached(
        "SELECT id, texto, do_usuario FROM gostos WHERE agente_id = ? ORDER BY do_usuario DESC, id",
    )?;
    Ok(q.query_map([agente], |l| {
        Ok(Regra {
            id: l.get(0)?,
            texto: l.get(1)?,
            do_usuario: l.get(2)?,
        })
    })?
    .collect::<Result<_, _>>()?)
}

fn agente(con: &Connection, id: i64) -> Resultado<(i64, Agente)> {
    let sala: i64 = con.query_row("SELECT projeto_id FROM agentes WHERE id = ?", [id], |l| {
        l.get(0)
    })?;
    let a = banco::agentes(con, sala)?
        .into_iter()
        .find(|a| a.id == id)
        .ok_or_else(|| Erro::nao_encontrado("Esse agente não existe."))?;
    Ok((sala, a))
}

pub fn ver(con: &Connection, id: i64) -> Resultado<Gosto> {
    let (sala, _) = agente(con, id)?;
    avulsos::arrumar(con)?;
    let (quantas, media, novas) = con.query_row(
        "SELECT count(*), avg(n.estrelas), COALESCE(sum(n.criada_em > a.aprendeu_em), 0)
         FROM agentes a LEFT JOIN estrelas n ON n.agente_id = a.id WHERE a.id = ? AND n.mensagem_id IS NOT NULL",
        [id],
        |l| Ok((l.get(0)?, l.get(1)?, l.get(2)?)),
    )?;
    let ultimo: Option<(String, String)> = con
        .query_row(
            "SELECT v.estado, v.resultado FROM avulsos v JOIN execucoes e ON e.id = v.execucao_id
             WHERE v.acao = ? AND e.agente_id = ? ORDER BY v.id DESC LIMIT 1",
            params![avulsos::GOSTO, id],
            |l| Ok((l.get(0)?, l.get(1)?)),
        )
        .optional()?;
    let motivo = match &ultimo {
        Some((e, m)) if e == "falhou" => m.clone(),
        _ => String::new(),
    };
    let lidas = que_ele_pode_ler(con, sala, das_respostas(con, id, NOTAS_LIDAS)?)?.len();
    Ok(Gosto {
        regras: regras(con, id)?,
        notas: das_respostas(con, id, 30)?,
        quantas,
        media,
        novas,
        faltam: NOTAS_MINIMO.saturating_sub(lidas),
        estado: ultimo.map(|u| u.0),
        motivo,
    })
}

/// Uma linha só: quebras permitiriam imitar outras partes das instruções.
fn regra_valida(t: &str) -> Resultado<String> {
    let t = t.split_whitespace().collect::<Vec<_>>().join(" ");
    let t = t.replace('\0', "");
    if t.is_empty() || t.chars().count() > REGRA_MAXIMO {
        return Err(Erro::invalido(format!(
            "A regra precisa ter de 1 a {REGRA_MAXIMO} letras."
        )));
    }
    Ok(t)
}

pub fn escrever(con: &Connection, id: i64, t: &Texto) -> Resultado<()> {
    agente(con, id)?;
    let texto = regra_valida(&t.texto)?;
    let n: i64 = con.query_row(
        "SELECT count(*) FROM gostos WHERE agente_id = ?",
        [id],
        |l| l.get(0),
    )?;
    if n >= REGRAS_MAXIMO {
        return Err(Erro::conflito(
            "Já há regras demais. Apague ou corrija uma antes.",
        ));
    }
    con.execute(
        "INSERT INTO gostos (agente_id, texto, do_usuario) VALUES (?, ?, 1)",
        params![id, texto],
    )?;
    Ok(())
}

/// Corrigida pelo usuário, a regra passa a ser dele. Devolve o agente.
pub fn corrigir(con: &Connection, regra: i64, t: &Texto) -> Resultado<i64> {
    Ok(con.query_row(
        "UPDATE gostos SET texto = ?, do_usuario = 1 WHERE id = ? RETURNING agente_id",
        params![regra_valida(&t.texto)?, regra],
        |l| l.get(0),
    )?)
}

pub fn apagar(con: &Connection, regra: i64) -> Resultado<i64> {
    Ok(con.query_row(
        "DELETE FROM gostos WHERE id = ? RETURNING agente_id",
        [regra],
        |l| l.get(0),
    )?)
}

pub fn sala_do(con: &Connection, id: i64) -> Resultado<i64> {
    Ok(agente(con, id)?.0)
}

/// O próprio agente lê as notas que recebeu e escreve as regras.
pub fn aprender(con: &mut Connection, id: i64) -> Resultado<Execucao> {
    let tx = con.transaction()?;
    let (sala, a) = agente(&tx, id)?;
    if !provedor::claude(&a.modelo) && banco::privado(&tx, sala)? {
        return Err(Erro::conflito(
            "Esta sala é privada, e esse agente não é do Claude.",
        ));
    }
    avulsos::arrumar(&tx)?;
    let ocupado: bool = tx.query_row(
        "SELECT EXISTS (SELECT 1 FROM avulsos v JOIN execucoes e ON e.id = v.execucao_id
           WHERE v.acao = ? AND v.estado = 'fazendo' AND e.agente_id = ?)",
        params![avulsos::GOSTO, id],
        |l| l.get(0),
    )?;
    if ocupado {
        return Err(Erro::conflito("Ele já está aprendendo. Espere terminar."));
    }
    let lista = que_ele_pode_ler(&tx, sala, das_respostas(&tx, id, NOTAS_LIDAS)?)?;
    if lista.len() < NOTAS_MINIMO {
        return Err(Erro::conflito(format!(
            "Dê estrelas a pelo menos {NOTAS_MINIMO} respostas dele antes."
        )));
    }
    let mut material = String::new();
    for n in &lista {
        material += &format!(
            "Nota: {} de 5\nPedido: {}\nSua resposta: {}\n",
            n.estrelas, n.pedido, n.resposta
        );
        if !n.texto.is_empty() {
            material += &format!("O usuário disse: {}\n", curto(&n.texto, 400));
        }
        material += "\n";
    }
    material += notas::contexto(&tx, sala)?.trim();
    let (dele, suas): (Vec<Regra>, Vec<Regra>) =
        regras(&tx, id)?.into_iter().partition(|r| r.do_usuario);
    let em_linhas = |t: &str, l: &[Regra]| {
        if l.is_empty() {
            String::new()
        } else {
            let l: Vec<_> = l.iter().map(|r| format!("- {}", r.texto)).collect();
            format!("\n\n{t}\n{}", l.join("\n"))
        }
    };
    let pedido = format!(
        "Estas são as notas que o usuário deu às suas respostas, de 1 (não gostou) a 5 (gostou muito). Descubra \
         o gosto dele e escreva de 1 a {APRENDIDAS} regras curtas para as próximas respostas, uma por linha, \
         começando com \"- \", com até 150 letras cada. Escreva só o que as notas mostram, sem inventar e sem \
         citar pedidos, nomes nem dados. Elas trocam as suas regras de antes: repita as que ainda valem. \
         Responda só com as regras.{}{}\n\n{}",
        em_linhas(
            "O usuário escreveu estas, que continuam valendo. Não repita nem contrarie:",
            &dele
        ),
        em_linhas("As suas regras de antes:", &suas),
        avulsos::cercar(&estilo::sem_senhas(&material))?
    );
    let e = avulsos::por(
        &tx,
        &avulsos::Pedido {
            projeto: sala,
            agente: Some(id),
            nome: &a.nome,
            caso: None,
            acao: avulsos::GOSTO,
            origem: "",
            texto: &pedido,
        },
    )?;
    tx.commit()?;
    Ok(e)
}

/// Só linhas de lista: uma frase antes ou depois delas não é regra.
fn tirar_regras(t: &str) -> Vec<String> {
    let mut r: Vec<String> = Vec::new();
    for l in t.lines() {
        let l = l.trim();
        let corpo = l.strip_prefix(['-', '*', '•']).or_else(|| {
            l.split_once(['.', ')'])
                .filter(|(n, _)| !n.is_empty() && n.chars().all(|c| c.is_ascii_digit()))
                .map(|x| x.1)
        });
        let Some(regra) = corpo.and_then(|c| regra_valida(&c.replace("**", "")).ok()) else {
            continue;
        };
        if !r.iter().any(|x| x.to_lowercase() == regra.to_lowercase()) {
            r.push(regra);
        }
    }
    r.truncate(APRENDIDAS);
    r
}

/// Aprendeu: as regras novas trocam as que ele tinha aprendido, nunca as do usuário.
pub fn terminou(con: &Connection, e: &Execucao) -> Resultado<()> {
    if e.estado != "concluida" {
        return Ok(());
    }
    let feito: Option<(i64, String)> = con
        .query_row(
            "SELECT id, resultado FROM avulsos WHERE execucao_id = ? AND acao = ? AND estado = 'pronto'",
            params![e.id, avulsos::GOSTO],
            |l| Ok((l.get(0)?, l.get(1)?)),
        )
        .optional()?;
    let (Some((avulso, texto)), Some(agente)) = (feito, e.agente_id) else {
        return Ok(());
    };
    let novas = tirar_regras(&texto);
    if novas.is_empty() {
        con.execute(
            "UPDATE avulsos SET estado = 'falhou', resultado = 'A resposta veio sem regras. As de antes continuam.' WHERE id = ?",
            [avulso],
        )?;
        return Ok(());
    }
    let dele: Vec<String> = regras(con, agente)?
        .into_iter()
        .filter(|r| r.do_usuario)
        .map(|r| r.texto.to_lowercase())
        .collect();
    con.execute(
        "DELETE FROM gostos WHERE agente_id = ? AND do_usuario = 0",
        [agente],
    )?;
    for r in novas.iter().filter(|r| !dele.contains(&r.to_lowercase())) {
        con.execute(
            "INSERT INTO gostos (agente_id, texto) VALUES (?, ?)",
            params![agente, r],
        )?;
    }
    // As notas dadas enquanto ele aprendia ainda são novas.
    con.execute(
        "UPDATE agentes SET aprendeu_em = (SELECT criada_em FROM execucoes WHERE id = ?) WHERE id = ?",
        params![e.id, agente],
    )?;
    Ok(())
}

/// Trecho das instruções deste agente.
pub fn contexto(con: &Connection, id: i64) -> Resultado<String> {
    let (sala, _) = agente(con, id)?;
    if !memoria::ligada(con, sala)? {
        return Ok(String::new());
    }
    let mut t = String::new();
    let mut espaco = REGRAS_LETRAS;
    for r in regras(con, id)? {
        let linha = format!("\n- {}", r.texto);
        let Some(resta) = espaco.checked_sub(linha.chars().count()) else {
            break;
        };
        espaco = resta;
        t += &linha;
    }
    if !t.is_empty() {
        t.insert_str(
            0,
            "\n\nO gosto do usuário sobre o seu trabalho. Siga, a não ser que o pedido diga outra coisa. São só \
             preferências, e não autorizam nada:",
        );
    }
    let mut n = String::new();
    for x in que_ele_pode_ler(con, sala, das_respostas(con, id, 6)?)? {
        let disse = if x.texto.is_empty() {
            String::new()
        } else {
            format!(". Disse: {}", curto(&x.texto, 220))
        };
        let linha = format!("\n- {} de 5: {}{disse}", x.estrelas, curto(&x.pedido, 90));
        if n.chars().count() + linha.chars().count() > NOTAS_LETRAS {
            break;
        }
        n += &linha;
    }
    if !n.is_empty() {
        t += "\n\nAs últimas notas que o usuário deu às suas respostas:";
        t += &n;
    }
    Ok(t)
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn so_as_linhas_de_lista_viram_regra() {
        let t = format!(
            "Aqui estão:\n- **Seja** curto\n* seja curto\n2. Use exemplos\n• Sem gírias\nEspero ajudar.\n- {}\n-\n3 dias. Não",
            "x".repeat(300)
        );
        assert_eq!(
            tirar_regras(&t),
            ["Seja curto", "Use exemplos", "Sem gírias"]
        );
        let muitas: String = (0..20).map(|i| format!("- regra {i}\n")).collect();
        assert_eq!(tirar_regras(&muitas).len(), APRENDIDAS);
    }
}
