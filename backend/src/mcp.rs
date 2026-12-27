//! Servidor MCP mínimo (HTTP, sem fluxo contínuo) que dá aos agentes o quadro.

use crate::{
    cofres, decisoes,
    erro::Resultado,
    estante, materiais, memoria,
    motor::Motor,
    navegador::{self, Navegador},
    perguntas, pesquisa, planilha, plano_b, quadro, skills,
};
use base64::Engine;
use serde_json::{Value, json};

const VERSOES: &[&str] = &["2025-11-25", "2025-06-18", "2025-03-26"];

/// `None` para notificações, que não têm resposta. Pode demorar: algumas
/// ferramentas esperam o usuário.
pub async fn atender(motor: &Motor, execucao: i64, pedido: Value) -> Option<Value> {
    let id = pedido.get("id").cloned()?;
    let params = pedido["params"].clone();
    let resultado = match pedido["method"].as_str().unwrap_or_default() {
        "initialize" => {
            let pedida = params["protocolVersion"].as_str().unwrap_or_default();
            let versao = VERSOES
                .iter()
                .find(|v| **v == pedida)
                .unwrap_or(&VERSOES[0]);
            Ok(
                json!({"protocolVersion": versao, "capabilities": {"tools": {}},
                "serverInfo": {"name": "equipe-claudio", "version": env!("CARGO_PKG_VERSION")}}),
            )
        }
        "ping" => Ok(json!({})),
        "tools/list" => com_dono(motor, execucao)
            .await
            .map(|(mut f, do_claude)| {
                if do_claude {
                    f.push(permissao());
                }
                json!({"tools": f})
            })
            .map_err(|e| (-32603, e.mensagem)),
        "tools/call" => {
            let nome = params["name"].as_str().unwrap_or_default();
            let args = match &params["arguments"] {
                Value::Null => json!({}),
                a => a.clone(),
            };
            // Erro de uso volta como texto, para o agente ler e corrigir.
            let (saida, erro) = match usar(motor, execucao, nome, args).await {
                Ok(s) => (s, false),
                Err(mensagem) => (mensagem.into(), true),
            };
            let mut partes = vec![json!({"type": "text", "text": saida.texto})];
            if let Some(i) = saida.jpeg {
                partes.push(json!({"type": "image", "data": i, "mimeType": "image/jpeg"}));
            }
            Ok(json!({"content": partes, "isError": erro}))
        }
        _ => Err((-32601, "Método não suportado.".to_owned())),
    };
    Some(match resultado {
        Ok(r) => json!({"jsonrpc": "2.0", "id": id, "result": r}),
        Err((codigo, m)) => {
            json!({"jsonrpc": "2.0", "id": id, "error": {"code": codigo, "message": m}})
        }
    })
}

/// As ferramentas e se quem pede é o Claude.
async fn com_dono(motor: &Motor, execucao: i64) -> Resultado<(Vec<Value>, bool)> {
    let e = motor
        .banco
        .usar(move |c| crate::banco::execucao(c, execucao));
    let do_claude = crate::provedor::claude(&e.await?.modelo);
    Ok((ferramentas(motor, execucao).await?, do_claude))
}

pub async fn ferramentas(motor: &Motor, execucao: i64) -> Resultado<Vec<Value>> {
    let dados = motor.dados().to_owned();
    let (mut lista, so_web) = motor
        .banco
        .usar(move |c| {
            let mut lista = quadro::ferramentas(c, execucao)?;
            lista.extend(memoria::ferramenta(c, execucao)?);
            lista.extend(memoria::procura(c, execucao)?);
            lista.extend(decisoes::ferramentas(c, execucao)?);
            lista.extend(estante::ferramenta(c, execucao)?);
            lista.extend(plano_b::ferramenta(c, execucao)?);
            lista.extend(perguntas::ferramenta(c, execucao)?);
            lista.extend(skills::ferramenta(c, execucao)?);
            lista.extend(cofres::ferramentas(c, &dados, execucao)?);
            Ok((lista, pesquisa::de(c, execucao)?.is_some()))
        })
        .await?;
    if so_web {
        lista.retain(|f| NA_PESQUISA.iter().any(|n| f["name"] == *n));
        return Ok(lista);
    }
    lista.extend(materiais::ferramentas());
    if Navegador::disponivel() {
        lista.extend(navegador::ferramentas());
    }
    Ok(lista)
}

/// Quem lê a web à vontade não alcança mais nada: uma página maliciosa não tem o que levar.
const NA_PESQUISA: &[&str] = &["citar", "entregar", perguntas::FERRAMENTA];

/// Usada pelo próprio Claude Code, que não a mostra ao agente.
fn permissao() -> Value {
    json!({"name": "permissao", "description": "Uso interno do Claude Code.",
        "inputSchema": {"type": "object", "properties": {"tool_name": {"type": "string"},
            "input": {"type": "object"}, "tool_use_id": {"type": "string"}},
            "required": ["tool_name", "input"]}})
}

/// Resposta de uma ferramenta; a imagem vai em base64.
pub struct Saida {
    pub texto: String,
    pub jpeg: Option<String>,
}

impl From<String> for Saida {
    fn from(texto: String) -> Self {
        Self { texto, jpeg: None }
    }
}

/// Executa uma ferramenta. `Err` é uma explicação para o agente.
pub async fn usar(motor: &Motor, execucao: i64, nome: &str, args: Value) -> Result<Saida, String> {
    if nome == "permissao" {
        let ferramenta = args["tool_name"].as_str().unwrap_or_default();
        let entrada = args["input"].clone();
        let resposta = match motor.permitir(execucao, ferramenta, entrada.clone()).await {
            Ok(()) => json!({"behavior": "allow", "updatedInput": entrada}),
            Err(motivo) => json!({"behavior": "deny", "message": motivo}),
        };
        return Ok(resposta.to_string().into());
    }
    if !NA_PESQUISA.contains(&nome) {
        let p = motor.banco.usar(move |c| pesquisa::de(c, execucao)).await;
        if p.map_err(|e| e.mensagem)?.is_some() {
            return Err("Nesta pesquisa você só usa a web, `citar` e `entregar`.".into());
        }
    }
    if navegador::ferramentas().iter().any(|f| f["name"] == nome) {
        return motor.navegar(execucao, nome, args).await.map(Saida::from);
    }
    if nome == memoria::FERRAMENTA {
        let r = motor
            .banco
            .usar(move |c| memoria::usar(c, execucao, args))
            .await;
        let (texto, nova) = r.map_err(|e| e.mensagem)?;
        if let Some(m) = nova {
            motor
                .eventos
                .publicar(json!({"tipo": "memoria", "memoria": m}));
        }
        return Ok(texto.into());
    }
    if nome == memoria::PROCURAR {
        let r = motor
            .banco
            .usar(move |c| memoria::procurar(c, execucao, &args))
            .await;
        return r.map(Saida::from).map_err(|e| e.mensagem);
    }
    if nome == decisoes::REGISTRAR {
        let r = motor
            .banco
            .usar(move |c| decisoes::registrar(c, execucao, args))
            .await;
        let (texto, sala) = r.map_err(|e| e.mensagem)?;
        if let Some(s) = sala {
            motor.avisar_decisao(s);
        }
        return Ok(texto.into());
    }
    if nome == decisoes::CONSULTAR {
        let r = motor
            .banco
            .usar(move |c| decisoes::consultar(c, execucao, &args))
            .await;
        return r.map(Saida::from).map_err(|e| e.mensagem);
    }
    if nome == estante::FERRAMENTA {
        motor.por_na_estante(execucao, args).await?;
        return Ok("Está na estante.".to_owned().into());
    }
    if nome == plano_b::FERRAMENTA {
        let r = motor.banco.usar(move |c| plano_b::usar(c, execucao)).await;
        return r.map(Saida::from).map_err(|e| e.mensagem);
    }
    if [cofres::PROCURAR, cofres::LER, cofres::ANOTAR].contains(&nome) {
        let (dados, nome) = (motor.dados().to_owned(), nome.to_owned());
        let r = motor
            .banco
            .usar(move |c| cofres::usar(c, &dados, execucao, &nome, &args))
            .await;
        return r.map(Saida::from).map_err(|e| e.mensagem);
    }
    if nome == skills::FERRAMENTA {
        let r = motor
            .banco
            .usar(move |c| skills::usar(c, execucao, &args))
            .await;
        return r.map(Saida::from).map_err(|e| e.mensagem);
    }
    if nome == perguntas::FERRAMENTA {
        return motor.perguntar(execucao, args).await.map(Saida::from);
    }
    let n = nome.to_owned();
    if nome == "consultar_planilha" {
        let (p, aba, q) = motor
            .banco
            .usar(move |c| materiais::pedido_de_planilha(c, execucao, args))
            .await
            .map_err(|e| e.mensagem)?;
        let r =
            tokio::task::spawn_blocking(move || planilha::abrir(&p, aba.as_deref())?.consultar(&q));
        let r = r
            .await
            .map_err(|e| e.to_string())?
            .map_err(|e| e.mensagem)?;
        return Ok(format!("{}\n\n{r}", materiais::AVISO).into());
    }
    if materiais::ferramentas().iter().any(|f| f["name"] == nome) {
        let r = motor
            .banco
            .usar(move |c| materiais::usar(c, execucao, &n, &args))
            .await;
        let (texto, imagem) = r.map_err(|e| e.mensagem)?;
        let jpeg = imagem.map(|i| base64::engine::general_purpose::STANDARD.encode(i));
        return Ok(Saida { texto, jpeg });
    }
    let (texto, missao) = motor
        .banco
        .usar(move |c| quadro::usar(c, execucao, &n, args))
        .await
        .map_err(|e| e.mensagem)?;
    motor.avisar_quadro(missao);
    Ok(texto.into())
}
