//! Agentes com modelos gratuitos do OpenRouter. Conversam, usam o quadro e o
//! Firefox, mas não têm acesso a arquivos nem a comandos.

use crate::{
    banco::Fim,
    executor::{Trabalho, Uso},
    mcp,
    motor::Motor,
    plano_b, retomada,
};
use reqwest::{Client, StatusCode, header};
use serde::Serialize;
use serde_json::{Value, json};
use std::{collections::HashSet, process::Stdio, time::Duration};
use tokio::time::sleep;

/// Um agente usa um modelo gratuito quando o modelo começa assim.
pub const PREFIXO: &str = "openrouter:";

/// Outro serviço na nuvem com plano grátis. Sem um `:free` no nome para garantir o custo,
/// só valem os modelos listados aqui, que o serviço anuncia como grátis.
pub struct Extra {
    pub prefixo: &'static str,
    nome: &'static str,
    conta: &'static str,
    /// Como as chaves dele começam, para outra coisa guardada por engano não sair daqui.
    chaves: &'static [&'static str],
    url: &'static str,
    variavel: &'static str,
    modelos: &'static [(&'static str, &'static str)],
}

pub const EXTRAS: &[Extra] = &[
    Extra {
        prefixo: "groq:",
        nome: "Groq",
        conta: "groq",
        chaves: &["gsk_"],
        url: "https://api.groq.com/openai/v1",
        variavel: "EQUIPE_CLAUDIO_GROQ_URL",
        modelos: &[
            ("openai/gpt-oss-120b", "GPT-OSS 120B"),
            ("openai/gpt-oss-20b", "GPT-OSS 20B"),
            ("qwen/qwen3.8-27b", "Qwen 3.8 27B"),
        ],
    },
    Extra {
        prefixo: "googleai:",
        nome: "Google (o plano grátis usa as conversas para melhorar produtos)",
        conta: "googleai",
        chaves: &["AIza", "AQ."],
        url: "https://generativelanguage.googleapis.com/v1beta/openai",
        variavel: "EQUIPE_CLAUDIO_GOOGLEAI_URL",
        modelos: &[
            ("gemini-3.8-flash", "Gemini 3.8 Flash"),
            ("gemini-3.6-flash", "Gemini 3.6 Flash"),
            ("gemini-4-hydrogen", "Gemini 4 Hydrogen"),
            ("gemini-helium", "Gemini Helium"),
        ],
    },
];

fn extra(modelo: &str) -> Option<&'static Extra> {
    EXTRAS.iter().find(|x| modelo.starts_with(x.prefixo))
}
/// Quantos outros modelos experimentar. Cada tentativa conta no limite diário.
const RESERVAS: usize = 12;
/// Um modelo lotado pode segurar a conexão sem nunca responder.
const PRAZO_DO_MODELO: Duration = Duration::from_secs(120);
/// Segundos entre tentativas quando a conta passa do limite por minuto.
const ESPERAS: [u64; 3] = [20, 30, 30];

pub type Falha = (&'static str, String);
const SEM_CHAVE: &str = "Falta a chave do OpenRouter. Crie uma em openrouter.ai/keys e guarde com: \
    secret-tool store --label='Pocket Team' servico equipe-claudio conta openrouter";

fn endereco() -> String {
    std::env::var("EQUIPE_CLAUDIO_OPENROUTER_URL")
        .unwrap_or_else(|_| "https://openrouter.ai/api/v1".into())
}

fn cliente() -> Result<Client, String> {
    Client::builder()
        .connect_timeout(Duration::from_secs(15))
        .timeout(Duration::from_secs(300))
        .build()
        .map_err(|e| e.to_string())
}

/// Só modelos com `:free` no fim, ou os listados dos outros serviços: o resto seria cobrado.
pub fn modelo_valido(modelo: &str) -> bool {
    if let Some(x) = extra(modelo) {
        let m = &modelo[x.prefixo.len()..];
        return x.modelos.iter().any(|(id, _)| *id == m);
    }
    modelo
        .strip_prefix(PREFIXO)
        .is_none_or(|m| m.len() > 5 && m.ends_with(":free"))
}

/// Lê a chave na carteira de senhas do sistema (KWallet).
async fn chave(conta: &str) -> Option<String> {
    let programa =
        std::env::var_os("EQUIPE_CLAUDIO_SECRET_TOOL").unwrap_or_else(|| "secret-tool".into());
    let saida = tokio::process::Command::new(programa)
        .args(["lookup", "servico", "equipe-claudio", "conta", conta])
        .stdin(Stdio::null())
        .kill_on_drop(true)
        .output();
    // A carteira pode estar pedindo a senha dela ao usuário.
    let saida = tokio::time::timeout(Duration::from_secs(60), saida)
        .await
        .ok()?
        .ok()?;
    let chave = String::from_utf8(saida.stdout).ok()?.trim().to_owned();
    (saida.status.success() && !chave.is_empty()).then_some(chave)
}

#[derive(Serialize)]
pub struct Modelo {
    id: String,
    nome: String,
    contexto: u64,
    ve_imagens: bool,
}

/// Modelos gratuitos de agora que sabem usar ferramentas.
pub async fn modelos() -> Result<Vec<Modelo>, String> {
    let pedido = cliente()?
        .get(format!("{}/models", endereco()))
        .timeout(Duration::from_secs(20));
    let resposta = pedido.send().await.and_then(|r| r.error_for_status());
    let v: Value = resposta
        .map_err(erro_de_rede)?
        .json()
        .await
        .map_err(erro_de_rede)?;
    let usa_ferramentas = |m: &&Value| {
        m["supported_parameters"]
            .as_array()
            .is_some_and(|p| p.iter().any(|p| p == "tools"))
    };
    Ok(v["data"]
        .as_array()
        .into_iter()
        .flatten()
        .filter(usa_ferramentas)
        .filter_map(|m| {
            let id = m["id"]
                .as_str()
                .filter(|i| i.ends_with(":free") && !i.starts_with('~'))?;
            Some(Modelo {
                id: format!("{PREFIXO}{id}"),
                nome: m["name"].as_str().unwrap_or(id).to_owned(),
                contexto: m["context_length"].as_u64().unwrap_or(0),
                ve_imagens: m["architecture"]["input_modalities"]
                    .as_array()
                    .is_some_and(|t| t.iter().any(|t| t == "image")),
            })
        })
        .collect())
}

/// Os dos outros serviços aparecem sempre; a chave só é pedida na hora de usar.
pub fn modelos_extras() -> Vec<Modelo> {
    EXTRAS
        .iter()
        .flat_map(|x| {
            x.modelos.iter().map(|(id, nome)| Modelo {
                id: format!("{}{id}", x.prefixo),
                nome: format!("{nome} · {}", x.nome),
                contexto: 0,
                ve_imagens: false,
            })
        })
        .collect()
}

fn erro_de_rede(e: reqwest::Error) -> String {
    format!("Sem resposta do serviço grátis: {}", e.without_url())
}

pub async fn executar(motor: &Motor, t: &Trabalho) -> Fim {
    let mut uso = Uso::default();
    let mut conversa = Vec::new();
    let fim = conversar(motor, t, &mut uso, &mut conversa).await;
    match fim {
        Ok(()) => Fim::sem_erro("concluida", uso),
        Err((codigo, mensagem)) => {
            if retomada::e_limite(codigo)
                && let Some(aviso) = esperar(motor, t.execucao_id, codigo, conversa).await
            {
                return Fim {
                    uso,
                    codigo: Some(codigo.into()),
                    mensagem: Some(aviso),
                    ..Fim::sem_erro("fila", Uso::default())
                };
            }
            Fim {
                uso,
                ..Fim::erro(codigo, mensagem)
            }
        }
    }
}

/// Deixa o pedido na fila para depois. Quem cobre o Claude não espera: o pedido volta a ele.
async fn esperar(
    motor: &Motor,
    id: i64,
    codigo: &'static str,
    conversa: Vec<Value>,
) -> Option<String> {
    let guardado = motor.banco.usar(move |c| {
        if plano_b::tem_outro_caminho(c, id)? {
            return Ok(None);
        }
        retomada::guardar(c, id, codigo, &conversa)
    });
    guardado.await.unwrap_or_else(|e| {
        tracing::error!("retomada: {}", e.mensagem);
        None
    })
}

/// Para onde vai um modelo, com que chave e com que nome lá.
struct Destino {
    url: String,
    chave: String,
}

/// A chave guardada, se for mesmo uma. Outra coisa guardada por engano, como uma
/// senha, não sai daqui.
async fn destino(modelo: &str) -> Result<Destino, Falha> {
    let Some(x) = extra(modelo) else {
        let chave = chave("openrouter")
            .await
            .ok_or(("sem_chave", SEM_CHAVE.to_owned()))?;
        if !chave.starts_with("sk-or-") {
            return Err((
                "chave_invalida",
                format!(
                    "O que está guardado não é uma chave do OpenRouter (elas começam com sk-or-). {SEM_CHAVE}"
                ),
            ));
        }
        return Ok(Destino {
            url: endereco(),
            chave,
        });
    };
    let como = format!(
        "Crie a chave numa conta sem cobrança ativada e guarde com: \
         secret-tool store --label='Pocket Team' servico equipe-claudio conta {}",
        x.conta
    );
    let chave = chave(x.conta)
        .await
        .ok_or(("sem_chave", format!("Falta a chave deste serviço. {como}")))?;
    if !x.chaves.iter().any(|c| chave.starts_with(c)) {
        return Err((
            "chave_invalida",
            format!("O que está guardado não parece uma chave deste serviço. {como}"),
        ));
    }
    Ok(Destino {
        url: std::env::var(x.variavel).unwrap_or_else(|_| x.url.into()),
        chave,
    })
}

/// Quantos pedidos grátis restam hoje, pelo que o OpenRouter diz da chave.
pub async fn cota() -> Option<Value> {
    let d = destino(PREFIXO).await.ok()?;
    let pedido = cliente().ok()?.get(format!("{}/key", d.url));
    let resposta = pedido.bearer_auth(d.chave).timeout(Duration::from_secs(10));
    let v: Value = resposta
        .send()
        .await
        .ok()?
        .error_for_status()
        .ok()?
        .json()
        .await
        .ok()?;
    let c = &v["data"]["free_model_daily_requests"];
    Some(json!({"restam": c["remaining"].as_u64()?, "limite": c["limit"].as_u64()?}))
}

/// Uma pergunta solta, sem ferramentas nem conversa. Quem chama garante que nada
/// privado vai junto. Devolve a resposta e o modelo que respondeu.
pub async fn responder(sistema: &str, pergunta: &str) -> Result<(String, String), Falha> {
    let cliente = cliente().map_err(|e| ("rede", e))?;
    let mut modelo = preferido();
    let corpo = json!({"messages": [{"role": "system", "content": sistema},
        {"role": "user", "content": pergunta}]});
    let v = perguntar(&cliente, &mut modelo, &corpo, None).await?;
    let texto = v["choices"][0]["message"]["content"].as_str();
    let texto = texto.unwrap_or_default().trim().to_owned();
    if texto.is_empty() {
        return Err(("sem_resposta", "O agente gratuito não respondeu.".into()));
    }
    Ok((texto, modelo))
}

async fn conversar(
    motor: &Motor,
    t: &Trabalho,
    uso: &mut Uso,
    mensagens: &mut Vec<Value>,
) -> Result<(), Falha> {
    if t.privado {
        return Err((
            "projeto_privado",
            "Este projeto, ou uma sessão que ele acompanha, é privado. Modelos gratuitos podem guardar \
             as conversas, então nada foi enviado."
                .into(),
        ));
    }
    let cliente = cliente().map_err(|e| ("rede", e))?;
    let interno = |e: crate::erro::Erro| (e.codigo, e.mensagem);

    mensagens.push(json!({"role": "system", "content": format!(
        "{}\n\nVocê não tem acesso aos arquivos do computador nem a comandos.", t.instrucoes)}));
    for (autor, texto) in motor.historico(t.sessao_id).await.map_err(interno)? {
        let papel = if autor == "agente" {
            "assistant"
        } else {
            "user"
        };
        mensagens.push(json!({"role": papel, "content": texto}));
    }
    mensagens.push(json!({"role": "user", "content": t.entrada}));
    // Parou num limite antes: continua de onde estava, com as instruções e memórias de agora.
    let id = t.execucao_id;
    let guardada = motor.banco.usar(move |c| retomada::conversa(c, id)).await;
    if let Some(antes) = guardada.map_err(interno)?.filter(|a| a.len() > 1) {
        mensagens.truncate(1);
        mensagens.extend(antes.into_iter().skip(1));
    }

    let lista = if t.sem_ferramentas {
        Vec::new()
    } else {
        mcp::ferramentas(motor, t.execucao_id)
            .await
            .map_err(interno)?
    };
    let ferramentas: Vec<_> = lista
        .into_iter()
        .map(|f| {
            json!({"type": "function", "function": {"name": f["name"],
            "description": f["description"], "parameters": f["inputSchema"]}})
        })
        .collect();

    // Quem enxerga imagens; só é preciso saber se aparecer uma.
    let mut visao: Option<HashSet<String>> = None;
    let mut modelo = t.modelo.clone();
    for _ in 0..t.turnos_max {
        let mut corpo = json!({"messages": mensagens});
        if !ferramentas.is_empty() {
            corpo["tools"] = json!(ferramentas);
        }
        let resposta = {
            let antes = modelo.clone();
            let r = perguntar(&cliente, &mut modelo, &corpo, visao.as_ref()).await?;
            if modelo != antes {
                motor
                    .trocar_modelo(t, modelo.clone())
                    .await
                    .map_err(interno)?;
            }
            r
        };
        let n = |c: &str| resposta["usage"][c].as_i64().unwrap_or(0);
        uso.entrada += n("prompt_tokens");
        uso.saida += n("completion_tokens");
        let mensagem = &resposta["choices"][0]["message"];
        let texto = mensagem["content"].as_str().unwrap_or_default();
        motor
            .gravar(t.sessao_id, texto.to_owned())
            .await
            .map_err(interno)?;
        let chamadas = mensagem["tool_calls"]
            .as_array()
            .cloned()
            .unwrap_or_default();
        if chamadas.is_empty() {
            if texto.trim().is_empty() {
                return Err((
                    "sem_resposta",
                    "O modelo devolveu uma resposta vazia.".into(),
                ));
            }
            return Ok(());
        }
        mensagens.push(json!({"role": "assistant", "content": texto, "tool_calls": chamadas}));
        let mut imagens = Vec::new();
        for c in &chamadas {
            let nome = c["function"]["name"].as_str().unwrap_or_default();
            let args = c["function"]["arguments"].as_str().unwrap_or("{}");
            motor.avisar_ferramenta(t, nome, args);
            let resultado = match serde_json::from_str(if args.is_empty() { "{}" } else { args }) {
                Ok(a) => mcp::usar(motor, t.execucao_id, nome, a)
                    .await
                    .unwrap_or_else(|e| format!("Erro: {e}").into()),
                Err(_) => "Erro: os argumentos não são um JSON válido."
                    .to_owned()
                    .into(),
            };
            imagens.extend(resultado.jpeg);
            mensagens
                .push(json!({"role": "tool", "tool_call_id": c["id"], "content": resultado.texto}));
        }
        if !imagens.is_empty() {
            if visao.is_none() {
                let lista = modelos().await.unwrap_or_default().into_iter();
                let veem = lista.filter(|m| m.ve_imagens);
                visao = Some(veem.map(|m| m.id).collect());
            }
            // Um reserva que não enxerga devolve a vez ao escolhido pelo usuário.
            let escolhido = &t.modelo;
            if visao
                .as_ref()
                .is_some_and(|v| !v.contains(&modelo) && v.contains(escolhido.as_str()))
            {
                escolhido.clone_into(&mut modelo);
            }
            let mut partes =
                vec![json!({"type": "text", "text": "Imagens dos materiais lidos agora:"})];
            partes.extend(imagens.iter().map(|i| {
                json!({"type": "image_url", "image_url": {"url": format!("data:image/jpeg;base64,{i}")}})
            }));
            mensagens.push(json!({"role": "user", "content": partes}));
        }
    }
    Err((
        "limite_de_turnos",
        format!("O agente passou de {} turnos.", t.turnos_max),
    ))
}

/// Reservas na ordem de preferência; os demais da lista do dia vêm depois.
const PREFERIDOS: &[&str] = &[
    "nvidia/nemotron-3.5-lightning:free",
    "nvidia/nemotron-3.5-super-vl:free",
    "z-ai/glm-5.3:free",
    "prime-intellect/intellect-4:free",
    "recursive/flint-v1.1:free",
];

/// Para quando ninguém escolheu um. Se estiver lotado, uma reserva assume.
pub fn preferido() -> String {
    format!("{PREFIXO}{}", PREFERIDOS[0])
}

/// Outros modelos do mesmo serviço, os preferidos na frente.
async fn outros(escolhido: &str, visao: Option<&HashSet<String>>) -> Vec<String> {
    if let Some(x) = extra(escolhido) {
        return (x.modelos.iter())
            .map(|(id, _)| format!("{}{id}", x.prefixo))
            .filter(|m| m != escolhido)
            .collect();
    }
    let mut outros: Vec<String> = modelos()
        .await
        .unwrap_or_default()
        .into_iter()
        .map(|m| m.id)
        .filter(|m| m != escolhido)
        .collect();
    // Com imagem na conversa, quem enxerga vem antes.
    outros.sort_by_key(|m| {
        let curto = m.trim_start_matches(PREFIXO);
        let posicao = PREFERIDOS.iter().position(|p| *p == curto);
        let cego = visao.is_some_and(|v| !v.contains(m));
        (cego, posicao.unwrap_or(PREFERIDOS.len()))
    });
    outros.truncate(RESERVAS);
    outros
}

/// O pedido para um modelo. Quem não enxerga recusaria a conversa inteira por
/// causa de uma imagem, então recebe só o texto.
fn para(corpo: &Value, modelo: &str, nome: &str, visao: Option<&HashSet<String>>) -> Value {
    let mut c = corpo.clone();
    c["model"] = json!(nome);
    let cego = visao.is_some_and(|v| !v.contains(modelo));
    // Campos que um serviço acrescenta às chamadas os outros recusam.
    let google = modelo.starts_with("googleai:");
    for m in c["messages"].as_array_mut().into_iter().flatten() {
        if cego && m["content"].is_array() {
            m["content"] = json!("(Havia uma imagem aqui, mas este modelo não enxerga imagens.)");
        }
        if !google {
            for chamada in m["tool_calls"].as_array_mut().into_iter().flatten() {
                if let Some(o) = chamada.as_object_mut() {
                    o.remove("extra_content");
                }
            }
        }
    }
    c
}

/// Os fornecedores gratuitos vivem lotados ou no limite: se um não atende, passa para o
/// próximo, e depois para os outros serviços de que há chave. `modelo` fica com o que
/// respondeu, para continuar com ele.
async fn perguntar(
    cliente: &Client,
    modelo: &mut String,
    corpo: &Value,
    visao: Option<&HashSet<String>>,
) -> Result<Value, Falha> {
    let primeiro = modelo.clone();
    let mut motivos = Vec::new();
    // O que dizer se ninguém atender: o limite do serviço escolhido manda na hora de voltar.
    let mut falha = None;
    let servicos = std::iter::once(PREFIXO).chain(EXTRAS.iter().map(|x| x.prefixo));
    let reservas = servicos.filter(|p| !primeiro.starts_with(p)).map(|p| {
        match EXTRAS.iter().find(|x| x.prefixo == p) {
            Some(x) => format!("{p}{}", x.modelos[0].0),
            None => preferido(),
        }
    });
    for (i, inicio) in std::iter::once(primeiro.clone())
        .chain(reservas)
        .enumerate()
    {
        let d = match destino(&inicio).await {
            Ok(d) => d,
            // Sem chave de um serviço reserva, ele só fica de fora.
            Err(e) if i == 0 => return Err(e),
            Err(_) => continue,
        };
        let mut fila = vec![inicio.clone()];
        let mut completa = false;
        let mut proximo = 0;
        while proximo < fila.len() {
            let atual = fila[proximo].clone();
            proximo += 1;
            let nome = atual.split_once(':').map_or(atual.as_str(), |x| x.1);
            let pedido = para(corpo, &atual, nome, visao);
            match tentar(cliente, &d, &pedido).await {
                Ok(Ok(v)) => {
                    *modelo = atual;
                    return Ok(v);
                }
                Ok(Err(motivo)) => motivos.push(format!("{atual}: {motivo}")),
                // O limite é da conta neste serviço: trocar de modelo nele não adianta.
                Err(e) if e.0.starts_with("limite") || i > 0 => {
                    motivos.push(format!("{atual}: {}", e.1));
                    falha.get_or_insert(e);
                    break;
                }
                Err(e) => return Err(e),
            }
            if !completa {
                completa = true;
                fila.extend(outros(&inicio, visao).await);
            }
        }
    }
    Err(falha.unwrap_or_else(|| {
        (
            "gratuitos_lotados",
            format!(
                "Nenhum modelo gratuito respondeu agora. Tente mais tarde. {}",
                motivos.join("; ")
            ),
        )
    }))
}

/// `Err` de fora encerra tudo; o de dentro só descarta este modelo.
async fn tentar(
    cliente: &Client,
    d: &Destino,
    corpo: &Value,
) -> Result<Result<Value, String>, Falha> {
    for espera in ESPERAS {
        let pedido = cliente
            .post(format!("{}/chat/completions", d.url))
            .bearer_auth(&d.chave)
            .json(corpo)
            .timeout(PRAZO_DO_MODELO)
            .send();
        let resposta = match pedido.await {
            Ok(r) => r,
            Err(e) if e.is_timeout() => return Ok(Err("demorou demais".into())),
            Err(e) => return Err(("rede", erro_de_rede(e))),
        };
        let status = resposta.status();
        let pedida = resposta.headers().get(header::RETRY_AFTER);
        let pedida = pedida.and_then(|v| v.to_str().ok()?.parse::<u64>().ok());
        let v: Value = match resposta.json().await {
            Ok(v) => v,
            Err(e) if e.is_timeout() => return Ok(Err("demorou demais".into())),
            Err(_) => return Ok(Err(format!("resposta ilegível ({status})"))),
        };
        // Erros do fornecedor às vezes chegam com código 200.
        if status.is_success() && v["error"].is_null() && v["choices"][0]["message"].is_object() {
            return Ok(Ok(v));
        }
        if status == StatusCode::UNAUTHORIZED {
            return Err((
                "chave_invalida",
                "O serviço grátis recusou a chave. Confira a chave guardada.".into(),
            ));
        }
        let detalhe = v["error"]["message"].as_str().unwrap_or("sem detalhes");
        // Estes limites são da conta: trocar de modelo não adianta.
        if detalhe.contains("free-models-per-day") {
            return Err((
                "limite_do_dia",
                "Os pedidos gratuitos de hoje acabaram. O limite volta amanhã.".into(),
            ));
        }
        if detalhe.contains("free-models-per-min") {
            sleep(Duration::from_secs(pedida.unwrap_or(espera).min(60))).await;
            continue;
        }
        let codigo = v["error"]["code"]
            .as_u64()
            .unwrap_or(status.as_u16().into());
        return Ok(Err(match codigo {
            429 => "lotado".into(),
            _ => format!("erro {codigo}, {detalhe}"),
        }));
    }
    Err((
        "limite_gratuito",
        "Muitos pedidos gratuitos por minuto. Tente de novo daqui a pouco.".into(),
    ))
}

#[cfg(test)]
mod testes {
    use super::modelo_valido;

    #[test]
    fn so_aceita_modelo_gratuito() {
        assert!(modelo_valido("openrouter:z-ai/glm-5.3:free") && modelo_valido("opus"));
        assert!(!modelo_valido("openrouter:openai/gpt-6") && !modelo_valido("openrouter::free"));
        assert!(
            modelo_valido("groq:openai/gpt-oss-20b") && modelo_valido("googleai:gemini-3.6-flash")
        );
        assert!(!modelo_valido("groq:outro") && !modelo_valido("googleai:gemini-4-carbon"));
    }
}
