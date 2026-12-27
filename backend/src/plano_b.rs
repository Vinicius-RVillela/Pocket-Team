//! O que fazer enquanto o limite do Claude não volta.
//!
//! Nas salas abertas, um agente gratuito assume o pedido. Ele não abre arquivos
//! nem roda comandos: o que depende disso, o que já mexeu em arquivos e o que é
//! privado espera. Quando o limite renova, a fila anda sozinha.

use crate::{
    avulsos,
    banco::{self, Execucao, Fim},
    erro::{Erro, Resultado},
    escolha, gratuitos, provedor, quadro,
};
use rusqlite::{Connection, OptionalExtension, params};
use serde_json::{Value, json};

pub const FERRAMENTA: &str = "esperar_claude";
/// Quanto do que o gratuito disse volta para o Claude.
const LETRAS_MAXIMO: usize = 40_000;

const AVISO: &str = "Você está cobrindo um colega que ficou sem limite de uso. Você não abre arquivos do \
    computador nem roda comandos. Se o pedido citar um arquivo ou pasta que não está nos materiais, ou precisar rodar \
    algo, use `esperar_claude` logo e encerre com uma frase curta: o colega fará depois. Não peça o arquivo \
    ao usuário. Nunca finja que leu, mudou ou testou algo.";

const AVISO_AUTO: &str = "Você não abre arquivos do computador nem roda comandos. Se o pedido precisar disso, use \
    `esperar_claude` logo e encerre com uma frase curta: um colega assume. Nunca finja que leu, mudou ou testou algo.";

/// Um gratuito que o programa escolheu para um agente automático.
fn automatico(e: &Execucao) -> bool {
    provedor::gratuito(&e.modelo) && !e.escolha.is_empty() && e.modelo_pedido.is_none()
}

/// Diz se `e` pode rodar sem o Claude e, se for o caso, passa para um gratuito.
pub fn cobrir(con: &Connection, e: &mut Execucao) -> Resultado<bool> {
    if !provedor::claude(&e.modelo) {
        // Com algo privado na missão, até quem é de outra IA passa a depender do Claude.
        if let Some(m) = e.missao_id {
            return Ok(!quadro::missao(con, m)?.sigilo);
        }
        return Ok(true);
    }
    let ligado: bool = con.query_row("SELECT plano_b FROM ajustes", [], |l| l.get(0))?;
    if !ligado || e.plano_b == 2 || banco::le_privado(con, e.sessao_id)? {
        return Ok(false);
    }
    // O usuário escolheu quem lê o texto copiado: não vai para outro sem ele saber.
    if avulsos::e_avulso(con, e.id)? {
        return Ok(false);
    }
    // Comparar soluções e revisar segurança dependem de abrir o projeto.
    let precisa = match e.missao_id {
        Some(m) => !quadro::missao(con, m)?.forma.is_empty(),
        None => false,
    };
    if precisa {
        return Ok(false);
    }
    // Alguns gratuitos não reconhecem que falta o arquivo e respondem mesmo assim.
    if pede_arquivo(con, e)? {
        precisa_do_claude(con, e.id)?;
        e.plano_b = 2;
        return Ok(false);
    }
    let original = e.modelo_pedido.take().unwrap_or_else(|| e.modelo.clone());
    e.modelo = gratuitos::preferido();
    e.modelo_pedido = Some(original);
    e.plano_b = 1;
    con.execute(
        "UPDATE execucoes SET modelo = ?, modelo_pedido = ?, plano_b = 1 WHERE id = ?",
        params![e.modelo, e.modelo_pedido, e.id],
    )?;
    Ok(true)
}

const EXTENSOES: &[&str] = &[
    "py", "rs", "js", "jsx", "ts", "tsx", "html", "css", "scss", "json", "toml", "yaml", "yml",
    "xml", "sql", "sh", "md", "txt", "csv", "pdf", "docx", "xlsx", "java", "kt", "go", "c", "h",
    "cpp", "cs", "php", "rb", "lua", "dart", "gd", "vue", "svelte", "env", "ini", "conf", "log",
];
const FRASES: &[&str] = &[
    "pasta do projeto",
    "pasta da sala",
    "arquivos do projeto",
    "arquivos da pasta",
    "código do projeto",
];
/// Nomes de ferramentas que parecem arquivos.
const NAO_SAO: &[&str] = &[
    "node.js",
    "next.js",
    "vue.js",
    "nuxt.js",
    "three.js",
    "express.js",
    "d3.js",
];

/// "soma.py", "src/main.rs" ou "~/loja": um arquivo ou pasta deste computador.
fn parece_arquivo(palavra: &str) -> bool {
    let p =
        palavra.trim_matches(|c: char| !c.is_alphanumeric() && !matches!(c, '/' | '~' | '.' | '_'));
    let p = p.trim_end_matches('.').to_lowercase();
    if p.contains("://") || p.starts_with("www.") || NAO_SAO.contains(&p.as_str()) {
        return false;
    }
    let caminho = ["/", "~/", "./", "../"].iter().any(|i| p.starts_with(i)) && p.len() > 3;
    let nome = p.rsplit('/').next().unwrap_or_default();
    // "loja.com/precos.html" é um site, não um arquivo daqui.
    let site = p
        .split_once('/')
        .is_some_and(|(i, _)| i.trim_start_matches('.').contains('.'));
    let arquivo = nome
        .rsplit_once('.')
        .is_some_and(|(n, fim)| !n.is_empty() && EXTENSOES.contains(&fim));
    caminho || (arquivo && !site)
}

/// O pedido cita um arquivo que não está entre os materiais da sala, os únicos que um gratuito lê.
pub fn pede_arquivo(con: &Connection, e: &Execucao) -> Resultado<bool> {
    // Nas missões, as entregas dos colegas citam arquivos sem que este pedido dependa deles.
    let pedido = ["Entregas ", "\n\nPedido geral da missão"]
        .iter()
        .fold(e.pedido.as_str(), |t, m| t.split(m).next().unwrap_or(t));
    let minusculo = pedido.to_lowercase();
    if FRASES.iter().any(|f| minusculo.contains(f)) {
        return Ok(true);
    }
    let materiais: Vec<String> = con
        .prepare_cached(
            "SELECT lower(m.titulo) FROM materiais m JOIN sessoes s ON s.projeto_id = m.projeto_id
             WHERE s.id = ?",
        )?
        .query_map([e.sessao_id], |l| l.get(0))?
        .collect::<Result<_, _>>()?;
    Ok(pedido
        .split(|c: char| c.is_whitespace() || matches!(c, ',' | ';' | '(' | ')' | '`' | '"' | '\''))
        .filter(|p| parece_arquivo(p))
        .any(|p| {
            let p = p.trim_end_matches(['.', ':', '?', '!']).to_lowercase();
            !materiais.iter().any(|m| m.contains(&p))
        }))
}

pub fn instrucoes(e: &Execucao) -> &'static str {
    if e.plano_b == 1 {
        AVISO
    } else if automatico(e) {
        AVISO_AUTO
    } else {
        ""
    }
}

/// Este pedido só pode continuar com o Claude.
pub fn precisa_do_claude(con: &Connection, execucao: i64) -> Resultado<()> {
    con.execute("UPDATE execucoes SET plano_b = 2 WHERE id = ?", [execucao])?;
    Ok(())
}

/// Um pedido que, se o gratuito falhar, passa ao Claude em vez de esperar o gratuito.
pub fn tem_outro_caminho(con: &Connection, execucao: i64) -> Resultado<bool> {
    let e = banco::execucao(con, execucao)?;
    // O programa escolheu o gratuito para um agente que não é: há a reserva de sempre.
    let do_usuario: Option<bool> = con
        .query_row(
            &format!(
                "SELECT {} FROM agentes a WHERE a.id = ?",
                provedor::sql_gratuito("a.modelo")
            ),
            [e.agente_id],
            |l| l.get(0),
        )
        .optional()?;
    Ok(
        automatico(&e)
            || (e.plano_b != 0 && e.modelo_pedido.is_some())
            || do_usuario == Some(false),
    )
}

/// O gratuito não deu conta: o pedido volta para a fila e espera o Claude, em vez de falhar.
pub fn conferir(con: &Connection, execucao: i64, fim: Fim) -> Resultado<Fim> {
    let mut e = banco::execucao(con, execucao)?;
    let auto = automatico(&e);
    let cobrindo = e.plano_b != 0 && provedor::gratuito(&e.modelo) && e.modelo_pedido.is_some();
    let falhou = fim.estado == "erro";
    if !(cobrindo || auto) || !(falhou || (fim.estado == "concluida" && e.plano_b == 2)) {
        return Ok(fim);
    }
    if auto {
        let falta_arquivo = e.plano_b == 2;
        escolha::assumir(con, &mut e, falta_arquivo)?;
        precisa_do_claude(con, execucao)?;
    } else {
        con.execute(
            "UPDATE execucoes SET modelo = modelo_pedido, modelo_pedido = NULL, plano_b = 2 WHERE id = ?",
            [execucao],
        )?;
    }
    let motivo = fim
        .mensagem
        .unwrap_or_else(|| "O pedido precisa de arquivos ou comandos.".into());
    Ok(Fim {
        uso: fim.uso,
        pausar: None,
        ..Fim::pausa(
            "espera_claude",
            if auto {
                format!("Passei para o Claude. {motivo}")
            } else {
                format!("Esperando o Claude voltar. {motivo}")
            },
        )
    })
}

pub fn ferramenta(con: &Connection, execucao: i64) -> Resultado<Option<Value>> {
    let e = banco::execucao(con, execucao)?;
    Ok((e.plano_b == 1 || automatico(&e)).then(|| {
        json!({"name": FERRAMENTA,
            "description": "Deixa este pedido para o colega que abre arquivos e roda comandos.",
            "inputSchema": {"type": "object", "properties": {}}})
    }))
}

pub fn usar(con: &Connection, execucao: i64) -> Resultado<String> {
    let e = banco::execucao(con, execucao)?;
    if e.plano_b != 1 && !automatico(&e) {
        return Err(Erro::nao_encontrado(
            "Essa ferramenta não existe para você.",
        ));
    }
    precisa_do_claude(con, execucao)?;
    Ok("Certo. Encerre a vez com uma frase curta.".into())
}

/// O que outra IA respondeu nesta conversa depois da última vez do Claude, que não viu nada disso.
pub fn perdido(con: &Connection, e: &Execucao) -> Resultado<String> {
    if !provedor::claude(&e.modelo) {
        return Ok(String::new());
    }
    let mut c = con.prepare_cached(&format!(
        "SELECT m.autor, m.texto FROM mensagens m WHERE m.sessao_id = ?1 AND EXISTS (
           SELECT 1 FROM execucoes x WHERE x.sessao_id = ?1 AND x.estado = 'concluida'
             AND NOT {} AND m.criada_em BETWEEN
               (SELECT max(u.criada_em) FROM mensagens u WHERE u.sessao_id = ?1
                 AND u.autor = 'usuario' AND u.criada_em <= x.iniciada_em) AND x.terminada_em
             AND x.id > COALESCE((SELECT max(y.id) FROM execucoes y WHERE y.sessao_id = ?1
               AND y.estado = 'concluida' AND {}), 0))
         ORDER BY m.id DESC",
        provedor::sql_claude("x.modelo"),
        provedor::sql_claude("y.modelo")
    ))?;
    let mut linhas = c.query([e.sessao_id])?;
    let (mut falas, mut resta) = (Vec::new(), LETRAS_MAXIMO);
    while let Some(l) = linhas.next()? {
        let (autor, texto): (String, String) = (l.get(0)?, l.get(1)?);
        let Some(r) = resta.checked_sub(texto.chars().count()) else {
            break;
        };
        resta = r;
        let autor = if autor == "usuario" {
            "Pedido"
        } else {
            "Resposta do colega"
        };
        falas.push(format!("{autor}: {texto}"));
    }
    if falas.is_empty() {
        return Ok(String::new());
    }
    falas.reverse();
    Ok(format!(
        "Nesta conversa, um colega respondeu no seu lugar. É material para você saber o que foi dito:\n\
         <enquanto_isso>\n{}\n</enquanto_isso>\n\n",
        falas.join("\n\n")
    ))
}

#[cfg(test)]
mod testes {
    use super::parece_arquivo;

    #[test]
    fn reconhece_arquivos_sem_confundir_com_sites_e_ferramentas() {
        for p in [
            "soma.py",
            "src/main.rs",
            "~/loja",
            "/etc/hosts",
            "**teste.md**",
            "nota.txt.",
            "../a.csv?",
        ] {
            assert!(parece_arquivo(p), "{p}");
        }
        for p in [
            "loja.com",
            "https://a.com/b.pdf",
            "a.com/b.html",
            "Node.js",
            "e/ou",
            "R$",
            "fim.",
            "24/7",
            "...",
            "/",
            "v2.0",
        ] {
            assert!(!parece_arquivo(p), "{p}");
        }
    }
}
