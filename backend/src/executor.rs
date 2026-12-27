//! Monta o comando do `claude` oficial e interpreta o que ele devolve.

use crate::permissoes;
use serde_json::Value;
use std::{
    path::{Path, PathBuf},
    process::Stdio,
};
use tokio::process::Command;

/// Tudo de que uma execução precisa, já lido do banco.
pub struct Trabalho {
    pub execucao_id: i64,
    pub sessao_id: i64,
    pub projeto_id: i64,
    pub modelo: String,
    /// Nível de esforço do agente; vazio deixa o normal do modelo.
    pub esforco: String,
    pub instrucoes: String,
    /// Pedido do usuário já com o contexto das outras sessões.
    pub entrada: String,
    pub pasta: Option<PathBuf>,
    pub retomar: Option<String>,
    pub bifurcar: bool,
    pub turnos_max: u32,
    pub pastas_extras: Vec<PathBuf>,
    /// O projeto, ou o de uma sessão que esta acompanha, não pode ir para fora do Claude.
    pub privado: bool,
    /// Só escreve uma resposta: não abre arquivos, não usa a web nem o quadro.
    pub sem_ferramentas: bool,
}

/// Endereço das ferramentas do aplicativo e a chave que vale só para uma execução.
pub struct Acesso {
    pub url: String,
    pub chave: String,
}

#[derive(Debug, Default, PartialEq)]
pub struct Uso {
    pub entrada: i64,
    pub cache: i64,
    pub saida: i64,
    pub custo_estimado_usd: f64,
}

#[derive(Debug, PartialEq)]
pub enum Sinal {
    /// A conversa já existe no Claude Code e pode ser retomada por este id.
    Sessao(String),
    Pedaco(String),
    Fala(String),
    Ferramenta {
        nome: String,
        alvo: String,
    },
    /// Buscou ou abriu uma página: o número do uso, a ferramenta e o endereço.
    Web {
        id: String,
        nome: String,
        url: String,
    },
    /// O que uma ferramenta devolveu, sem erro.
    Voltou {
        id: String,
        texto: String,
    },
    Limite(Value),
    Falha(String),
    Fim {
        erro: Option<(String, String)>,
        uso: Uso,
    },
}

/// `$EQUIPE_CLAUDIO_CLAUDE_BIN`, o `claude` do PATH ou `~/.local/bin/claude`,
/// que costuma faltar no PATH de programas abertos pelo menu.
pub fn localizar() -> Option<PathBuf> {
    if let Some(p) = std::env::var_os("EQUIPE_CLAUDIO_CLAUDE_BIN") {
        return Some(p.into());
    }
    let caminhos = std::env::var_os("PATH").unwrap_or_default();
    std::env::split_paths(&caminhos)
        .chain(std::env::home_dir().map(|h| h.join(".local/bin")))
        .map(|p| p.join("claude"))
        .find(|p| p.is_file())
}

/// O agente lê à vontade dentro das pastas liberadas. Todo o resto passa pela
/// ferramenta `permissao`, que pergunta ao usuário. As extensões e configurações
/// pessoais ficam de fora: gastam limite e poderiam liberar outras ações.
pub fn comando(programa: &Path, t: &Trabalho, area: &Path, acesso: &Acesso) -> Command {
    // `setpriv` faz o sistema encerrar o `claude` se este daemon morrer.
    let mut c = Command::new("setpriv");
    c.args(["--pdeathsig", "TERM", "--"])
        .arg(programa)
        .args(["-p", "--output-format", "stream-json", "--verbose"])
        .args(["--include-partial-messages", "--strict-mcp-config"])
        .args(["--disable-slash-commands", "--setting-sources="])
        .arg(format!("--model={}", t.modelo))
        .arg(format!("--max-turns={}", t.turnos_max));
    if t.sem_ferramentas {
        c.arg("--tools=");
    } else {
        c.arg("--permission-prompt-tool=mcp__quadro__permissao")
            .arg("--tools=Read,Glob,Grep,Edit,Write,Bash,WebSearch,WebFetch")
            .arg(format!("--disallowedTools={}", proibidas()));
    }
    if !t.esforco.is_empty() {
        c.arg(format!("--effort={}", t.esforco));
    }
    for p in &t.pastas_extras {
        c.arg(format!("--add-dir={}", p.display()));
    }
    if !t.instrucoes.is_empty() {
        c.arg(format!("--append-system-prompt={}", t.instrucoes));
    }
    if let Some(id) = &t.retomar {
        c.arg(format!("--resume={id}"));
        if t.bifurcar {
            c.arg("--fork-session");
        }
    }
    // Uma chave de API no ambiente faria o uso ser cobrado fora do plano.
    for (nome, _) in std::env::vars_os() {
        let n = nome.to_string_lossy();
        if (n.starts_with("CLAUDE") && n != "CLAUDE_CONFIG_DIR")
            || n.starts_with("ANTHROPIC")
            || e_segredo(&n)
        {
            c.env_remove(&nome);
        }
    }
    if !t.sem_ferramentas {
        ligar_quadro(&mut c, acesso);
    }
    c.current_dir(t.pasta.as_deref().unwrap_or(area))
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .process_group(0)
        .kill_on_drop(true);
    c
}

/// Chaves de outros programas, que um comando de um agente mostraria com `env`.
pub fn e_segredo(nome: &str) -> bool {
    let n = nome.to_uppercase();
    [
        "TOKEN",
        "SECRET",
        "PASSWORD",
        "PASSWD",
        "SENHA",
        "CREDENTIAL",
        "APIKEY",
        "API_KEY",
        "ACCESS_KEY",
        "PRIVATE_KEY",
    ]
    .iter()
    .any(|p| n.contains(p))
        || n.ends_with("_KEY")
        || n.ends_with("_PAT")
        || matches!(n.as_str(), "DATABASE_URL" | "REDIS_URL" | "MONGODB_URI")
        || n.starts_with("EQUIPE_CLAUDIO_")
}

fn ligar_quadro(c: &mut Command, acesso: &Acesso) {
    // A chave vai pelo ambiente: a linha de comando aparece para todo o sistema.
    let servidor = serde_json::json!({"mcpServers": {"quadro": {"type": "http", "url": acesso.url,
        "headers": {"Authorization": "Bearer ${EQUIPE_QUADRO_CHAVE}"}}}});
    c.arg(format!("--mcp-config={servidor}"))
        .arg("--allowedTools=mcp__quadro")
        .env("EQUIPE_QUADRO_CHAVE", &acesso.chave)
        // Tempo para o usuário responder a um pedido de permissão.
        .env("MCP_TOOL_TIMEOUT", "1800000")
        // Limite à parte, de 5 minutos se não for definido.
        .env("CLAUDE_CODE_MCP_TOOL_IDLE_TIMEOUT", "1800000");
}

/// As pastas de senhas, no formato de regras do Claude Code.
fn proibidas() -> String {
    permissoes::protegidas()
        .iter()
        .flat_map(|p| {
            let p = p.display();
            // Caminho absoluto começa com duas barras nessas regras.
            ["Read", "Edit"].map(|f| format!("{f}(/{p}),{f}(/{p}/**)"))
        })
        .collect::<Vec<_>>()
        .join(",")
}

fn texto(v: &Value) -> String {
    v.as_str().unwrap_or_default().to_owned()
}

/// Uma linha do `stream-json`. Tipos desconhecidos são ignorados, para uma
/// versão nova do Claude Code não quebrar o programa.
pub fn interpretar(linha: &str) -> Vec<Sinal> {
    let Ok(v) = serde_json::from_str::<Value>(linha) else {
        return Vec::new();
    };
    // Falas de subagentes não são do agente da sessão.
    if v["parent_tool_use_id"].is_string() {
        return Vec::new();
    }
    let mut sinais = Vec::new();
    match v["type"].as_str() {
        Some("stream_event") => {
            sinais.push(Sinal::Sessao(texto(&v["session_id"])));
            let delta = &v["event"]["delta"];
            if delta["type"] == "text_delta" {
                sinais.push(Sinal::Pedaco(texto(&delta["text"])));
            }
        }
        Some("assistant") => {
            if let Some(erro) = v["error"].as_str() {
                return vec![Sinal::Falha(erro.to_owned())];
            }
            sinais.push(Sinal::Sessao(texto(&v["session_id"])));
            for b in v["message"]["content"].as_array().into_iter().flatten() {
                match b["type"].as_str() {
                    Some("text") => sinais.push(Sinal::Fala(texto(&b["text"]))),
                    Some("tool_use") => {
                        let i = &b["input"];
                        let alvo = ["file_path", "pattern", "path", "command", "url"]
                            .iter()
                            .find_map(|c| i[c].as_str())
                            .unwrap_or_default();
                        sinais.push(Sinal::Ferramenta {
                            nome: texto(&b["name"]),
                            alvo: alvo.chars().take(200).collect(),
                        });
                        if matches!(b["name"].as_str(), Some("WebFetch" | "WebSearch")) {
                            sinais.push(Sinal::Web {
                                id: texto(&b["id"]),
                                nome: texto(&b["name"]),
                                url: texto(&i["url"]),
                            });
                        }
                    }
                    _ => {}
                }
            }
        }
        Some("user") => {
            for b in v["message"]["content"].as_array().into_iter().flatten() {
                if b["type"] != "tool_result" || b["is_error"] == true {
                    continue;
                }
                let c = &b["content"];
                let partes = c.as_array().into_iter().flatten();
                sinais.push(Sinal::Voltou {
                    id: texto(&b["tool_use_id"]),
                    texto: c.as_str().map_or_else(
                        || {
                            partes
                                .filter_map(|p| p["text"].as_str())
                                .collect::<Vec<_>>()
                                .join("\n")
                        },
                        str::to_owned,
                    ),
                });
            }
        }
        Some("rate_limit_event") => sinais.push(Sinal::Limite(v["rate_limit_info"].clone())),
        Some("result") => {
            let n = |c: &str| v["usage"][c].as_i64().unwrap_or(0);
            let uso = Uso {
                entrada: n("input_tokens") + n("cache_creation_input_tokens"),
                cache: n("cache_read_input_tokens"),
                saida: n("output_tokens"),
                custo_estimado_usd: v["total_cost_usd"].as_f64().unwrap_or(0.0),
            };
            let erro = v["is_error"].as_bool().unwrap_or(false).then(|| {
                let mensagem = v["result"]
                    .as_str()
                    .or_else(|| v["errors"][0].as_str())
                    .unwrap_or("O Claude terminou com erro.");
                let codigo = match v["subtype"].as_str() {
                    Some("error_max_turns") => "limite_de_turnos",
                    _ => "erro_do_claude",
                };
                (codigo.to_owned(), mensagem.to_owned())
            });
            sinais.push(Sinal::Fim { erro, uso });
        }
        _ => {}
    }
    sinais
}

#[cfg(test)]
mod testes {
    use super::*;
    use serde_json::json;

    #[test]
    fn interpreta_as_linhas_do_claude() {
        let ler = |v: Value| interpretar(&v.to_string());
        assert_eq!(
            ler(
                json!({"type": "stream_event", "session_id": "s", "event": {"type": "content_block_delta",
                "delta": {"type": "text_delta", "text": "Oi"}}})
            ),
            [Sinal::Sessao("s".into()), Sinal::Pedaco("Oi".into())]
        );
        assert_eq!(
            ler(
                json!({"type": "assistant", "session_id": "s", "message": {"content": [
                {"type": "thinking", "thinking": "x"}, {"type": "text", "text": "Oi"},
                {"type": "tool_use", "name": "Read", "input": {"file_path": "/a"}}]}})
            ),
            [
                Sinal::Sessao("s".into()),
                Sinal::Fala("Oi".into()),
                Sinal::Ferramenta {
                    nome: "Read".into(),
                    alvo: "/a".into()
                }
            ]
        );
        assert_eq!(
            ler(
                json!({"type": "assistant", "error": "authentication_failed", "message": {"content":
                [{"type": "text", "text": "Not logged in"}]}})
            ),
            [Sinal::Falha("authentication_failed".into())]
        );
        assert_eq!(
            ler(
                json!({"type": "result", "subtype": "error_max_turns", "is_error": true, "errors": ["fim"]})
            ),
            [Sinal::Fim {
                erro: Some(("limite_de_turnos".into(), "fim".into())),
                uso: Uso::default()
            }]
        );
        assert!(
            ler(
                json!({"type": "assistant", "parent_tool_use_id": "t", "message": {"content":
            [{"type": "text", "text": "subagente"}]}})
            )
            .is_empty()
        );
        assert!(ler(json!({"type": "novidade"})).is_empty());
        assert!(interpretar("isto não é json").is_empty());
    }
}
