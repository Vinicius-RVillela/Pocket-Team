//! O que os agentes mexeram: cada ferramenta usada vira uma linha num arquivo à parte, para a
//! TV da sala mostrar. Fica fora do banco, e não guarda nada além do nome e do alvo.

use crate::erro::Resultado;
use rusqlite::{Connection, OptionalExtension};
use serde_json::{Value, json};
use std::{
    fs::{self, OpenOptions},
    io::Write,
    os::unix::fs::OpenOptionsExt,
    path::Path,
};

const NOME: &str = "acoes.jsonl";
const MAXIMO: u64 = 1024 * 1024;
const MOSTRA: usize = 200;

/// Só o que lê ou muda alguma coisa fora do quadro da equipe.
fn interessa(ferramenta: &str) -> bool {
    matches!(
        ferramenta,
        "Read"
            | "Write"
            | "Edit"
            | "NotebookEdit"
            | "Bash"
            | "WebFetch"
            | "WebSearch"
            | "abrir_site"
            | "clicar"
            | "digitar"
            | "consultar_planilha"
            | "ler_material"
    )
}

/// Os modelos grátis mandam os argumentos em JSON: daí só sai o arquivo, o comando ou o endereço.
/// O que se digita numa página nunca é guardado.
fn limpar(alvo: &str) -> String {
    let t = alvo.trim();
    let so = if t.starts_with('{') {
        serde_json::from_str::<Value>(t)
            .ok()
            .and_then(|v| {
                [
                    "file_path",
                    "path",
                    "arquivo",
                    "caminho",
                    "url",
                    "command",
                    "query",
                    "nome",
                ]
                .iter()
                .find_map(|c| v[c].as_str().map(str::to_owned))
            })
            .unwrap_or_default()
    } else {
        t.to_owned()
    };
    sem_segredo(&so).chars().take(200).collect()
}

/// Senhas e chaves que apareçam num comando não vão para o arquivo.
fn sem_segredo(alvo: &str) -> String {
    let mut esconder = false;
    alvo.split(' ')
        .map(|p| {
            let m = p.to_lowercase();
            if esconder {
                esconder = false;
                return "••••".into();
            }
            if matches!(
                m.trim_matches(['"', '\'', ':']),
                "bearer" | "--password" | "--token" | "-p"
            ) {
                esconder = true;
                return p.to_owned();
            }
            if ["token=", "senha=", "password=", "secret=", "key="]
                .iter()
                .any(|k| m.contains(k))
                || ["sk-", "ghp_", "github_pat_", "aiza", "xoxb-"]
                    .iter()
                    .any(|k| m.trim_start_matches(['"', '\'']).starts_with(k))
                || (m.contains("://") && m.contains('@'))
            {
                return "••••".into();
            }
            p.to_owned()
        })
        .collect::<Vec<_>>()
        .join(" ")
}

pub fn anotar(dados: &Path, execucao: i64, ferramenta: &str, alvo: &str) {
    let ferramenta = ferramenta.rsplit("__").next().unwrap_or(ferramenta);
    if !interessa(ferramenta) {
        return;
    }
    let arquivo = dados.join(NOME);
    // Cheio, fica a metade mais nova.
    if fs::metadata(&arquivo).is_ok_and(|m| m.len() > MAXIMO)
        && let Ok(t) = fs::read_to_string(&arquivo)
    {
        let linhas: Vec<&str> = t.lines().collect();
        let _ = fs::write(&arquivo, linhas[linhas.len() / 2..].join("\n") + "\n");
    }
    let linha = json!({"e": execucao, "f": ferramenta, "a": limpar(alvo),
        "q": std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_secs())});
    if let Ok(mut f) = OpenOptions::new()
        .create(true)
        .append(true)
        .mode(0o600)
        .open(arquivo)
    {
        let _ = writeln!(f, "{linha}");
    }
}

/// As últimas desta sala, da mais nova para a mais antiga, com o nome de quem fez.
pub fn da_sala(con: &Connection, dados: &Path, projeto: i64) -> Resultado<Vec<Value>> {
    let texto = fs::read_to_string(dados.join(NOME)).unwrap_or_default();
    let mut quem = con.prepare_cached(
        "SELECT a.nome FROM execucoes e JOIN sessoes s ON s.id = e.sessao_id
         LEFT JOIN agentes a ON a.id = e.agente_id WHERE e.id = ? AND s.projeto_id = ?",
    )?;
    let mut lista = Vec::new();
    for l in texto.lines().rev() {
        let Ok(v) = serde_json::from_str::<Value>(l) else {
            continue;
        };
        let nome: Option<Option<String>> = quem
            .query_row([v["e"].as_i64().unwrap_or(0), projeto], |l| l.get(0))
            .optional()?;
        if let Some(nome) = nome {
            lista.push(json!({"agente": nome.unwrap_or_else(|| "Ex-colega".into()),
                "ferramenta": v["f"], "alvo": v["a"], "quando": v["q"]}));
            if lista.len() >= MOSTRA {
                break;
            }
        }
    }
    Ok(lista)
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn guarda_o_que_mexe_e_esconde_segredos() {
        assert_eq!(
            sem_segredo("curl -H Authorization: Bearer abc123 https://x.y"),
            "curl -H Authorization: Bearer •••• https://x.y"
        );
        assert_eq!(
            sem_segredo("export API_KEY=xyz; sk-abc"),
            "export •••• ••••"
        );
        assert_eq!(
            sem_segredo("git clone https://eu:senha@h/r"),
            "git clone ••••"
        );
        assert_eq!(
            limpar(r#"{"url": "https://a.b", "texto": "x"}"#),
            "https://a.b"
        );
        assert_eq!(limpar(r#"{"texto": "minha senha"}"#), "");
        let d = std::env::temp_dir().join(format!("pocket-acoes-{}", std::process::id()));
        fs::create_dir_all(&d).unwrap();
        anotar(&d, 1, "mcp__quadro__ver_quadro", "");
        anotar(&d, 1, "Write", "/tmp/a.txt");
        anotar(&d, 2, "Read", "/outra/sala");
        let con = Connection::open_in_memory().unwrap();
        con.execute_batch(
            "CREATE TABLE agentes (id INTEGER PRIMARY KEY, nome TEXT);
             CREATE TABLE sessoes (id INTEGER PRIMARY KEY, projeto_id INTEGER);
             CREATE TABLE execucoes (id INTEGER PRIMARY KEY, sessao_id INTEGER, agente_id INTEGER);
             INSERT INTO agentes VALUES (1, 'Ana');
             INSERT INTO sessoes VALUES (1, 1), (2, 2);
             INSERT INTO execucoes VALUES (1, 1, 1), (2, 2, 1);",
        )
        .unwrap();
        let l = da_sala(&con, &d, 1).unwrap();
        assert_eq!(l.len(), 1, "{l:?}");
        assert_eq!(
            (&l[0]["agente"], &l[0]["ferramenta"]),
            (&json!("Ana"), &json!("Write"))
        );
        fs::remove_dir_all(d).unwrap();
    }
}
