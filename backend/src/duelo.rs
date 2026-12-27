//! Duas soluções para o mesmo pedido: cada agente trabalha numa cópia da pasta
//! da sala, e o usuário escolhe qual entra no projeto.
//!
//! Há três cópias: `base` (como estava), `1` e `2`. Comparar com a base mostra
//! tudo o que mudou, também o que foi feito por comandos.
use crate::{
    banco::{self, Execucao},
    desfazer,
    erro::{Erro, Resultado},
    permissoes, pesquisa, provedor,
    quadro::{self, Missao},
    seguranca,
};
use rusqlite::{Connection, OptionalExtension, params};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{
    collections::BTreeSet,
    fs::{self, DirBuilder},
    os::unix::fs::{DirBuilderExt, PermissionsExt},
    path::{Component, Path, PathBuf},
    time::{Duration, SystemTime},
};

const ARQUIVOS_MAXIMO: usize = 20_000;
const TAMANHO_MAXIMO: u64 = 300 * 1024 * 1024;
const VELHA: Duration = Duration::from_secs(30 * 24 * 3600);
/// O que se refaz sozinho e pesa: não é copiado nem comparado.
pub const FORA: &[&str] = &[
    ".git",
    "node_modules",
    "target",
    "build",
    "dist",
    ".venv",
    "venv",
    "__pycache__",
    ".next",
    ".godot",
    ".cache",
    ".gradle",
    ".pytest_cache",
];

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Novo {
    pedido: String,
    agentes: Vec<i64>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Escolha {
    tarefa_id: i64,
    /// Mesmo que o projeto tenha mudado enquanto eles trabalhavam.
    #[serde(default)]
    forcar: bool,
}

#[derive(Serialize)]
pub struct Arquivo {
    caminho: String,
    /// novo, mudado ou apagado.
    tipo: &'static str,
    mais: i64,
    menos: i64,
}

fn grande() -> Erro {
    Erro::conflito(
        "A pasta da sala é grande demais para copiar duas vezes. Escolha uma pasta menor.",
    )
}

/// Arquivos comuns, em caminhos relativos. Atalhos ficam de fora: levariam para fora da cópia.
pub fn arquivos(raiz: &Path) -> Resultado<BTreeSet<PathBuf>> {
    let (mut lista, mut pastas, mut soma) = (BTreeSet::new(), vec![PathBuf::new()], 0);
    while let Some(p) = pastas.pop() {
        for item in fs::read_dir(raiz.join(&p))? {
            let item = item?;
            let (nome, tipo) = (item.file_name(), item.file_type()?);
            if tipo.is_dir() && !FORA.iter().any(|f| nome == *f) {
                pastas.push(p.join(nome));
            } else if tipo.is_file() {
                soma += item.metadata()?.len();
                lista.insert(p.join(nome));
                if lista.len() > ARQUIVOS_MAXIMO || soma > TAMANHO_MAXIMO {
                    return Err(grande());
                }
            }
        }
    }
    Ok(lista)
}

/// Copia a pasta três vezes, antes de a missão existir. Devolve onde ficou.
pub fn preparar(pasta: Option<&Path>, duelos: &Path) -> Resultado<PathBuf> {
    if let Some(p) = pasta
        && (permissoes::protegida(p) || std::env::home_dir().is_some_and(|c| c.starts_with(p)))
    {
        return Err(Erro::conflito(
            "A pasta da sala é ampla demais para copiar. Escolha a pasta do projeto.",
        ));
    }
    let marca = SystemTime::now()
        .duration_since(SystemTime::UNIX_EPOCH)
        .map_or(0, |d| d.as_nanos());
    let onde = duelos.join(marca.to_string());
    let r = (|| {
        let lista = pasta.map(arquivos).transpose()?.unwrap_or_default();
        for copia in ["base", "1", "2"] {
            let raiz = onde.join(copia);
            DirBuilder::new()
                .recursive(true)
                .mode(0o700)
                .create(&raiz)?;
            for a in &lista {
                let destino = raiz.join(a);
                if let Some(pai) = destino.parent() {
                    fs::create_dir_all(pai)?;
                }
                fs::copy(pasta.unwrap_or(&raiz).join(a), destino)?;
            }
        }
        Ok(())
    })();
    if let Err(e) = r {
        let _ = fs::remove_dir_all(&onde);
        return Err(e);
    }
    Ok(onde)
}

pub fn criar(
    con: &mut Connection,
    projeto_id: i64,
    n: &Novo,
    onde: &Path,
) -> Resultado<(i64, Vec<Execucao>)> {
    let pedido = quadro::preenchido(&n.pedido)?;
    let tx = con.transaction()?;
    let equipe = banco::agentes(&tx, projeto_id)?;
    let [a, b] = n.agentes[..] else {
        return Err(Erro::invalido("Escolha dois agentes."));
    };
    if a == b || ![a, b].iter().all(|x| equipe.iter().any(|e| e.id == *x)) {
        return Err(Erro::invalido(
            "Escolha dois agentes diferentes desta sala.",
        ));
    }
    let id: i64 = tx.query_row(
        "INSERT INTO missoes (projeto_id, pedido, forma) VALUES (?, ?, 'duelo') RETURNING id",
        params![projeto_id, pedido],
        |l| l.get(0),
    )?;
    for (i, agente) in [a, b].iter().enumerate() {
        tx.execute(
            "INSERT INTO tarefas (missao_id, agente_id, rodada, titulo, descricao, copia) VALUES (?, ?, 0, ?, ?, ?)",
            params![id, agente, format!("Solução {}", i + 1), pedido,
                onde.join((i + 1).to_string()).to_string_lossy()],
        )?;
    }
    let novas = quadro::avancar(&tx, id)?;
    tx.commit()?;
    Ok((id, novas))
}

/// Uma missão de um agente só, sem coordenador: revisão de segurança ou pesquisa.
/// `so_claude` recusa modelos que não abrem arquivos.
pub fn missao_de_um(
    con: &Connection,
    projeto: i64,
    agente: i64,
    forma: &str,
    pedido: &str,
    so_claude: bool,
) -> Resultado<(i64, Vec<Execucao>)> {
    let equipe = banco::agentes(con, projeto)?;
    let a = equipe
        .iter()
        .find(|x| x.id == agente)
        .ok_or_else(|| Erro::invalido("Esse agente não é desta sala."))?;
    if so_claude && !provedor::claude(&a.modelo) {
        return Err(Erro::invalido(
            "Escolha um agente do Claude: os de outras IAs não mudam arquivos.",
        ));
    }
    let id: i64 = con.query_row(
        "INSERT INTO missoes (projeto_id, pedido, forma) VALUES (?, ?, ?) RETURNING id",
        params![projeto, pedido, forma],
        |l| l.get(0),
    )?;
    con.execute(
        "INSERT INTO tarefas (missao_id, agente_id, rodada, titulo, descricao) VALUES (?, ?, 0, ?, '')",
        params![id, agente, pedido.chars().take(120).collect::<String>()],
    )?;
    let novas = quadro::avancar(con, id)?;
    Ok((id, novas))
}

/// A cópia em que esta execução trabalha, e a pasta original, que ela não pode mudar.
pub fn lugar(con: &Connection, execucao: i64) -> Resultado<Option<(PathBuf, Option<PathBuf>)>> {
    Ok(con
        .prepare_cached(
            "SELECT t.copia, p.pasta FROM execucoes e JOIN tarefas t ON t.missao_id = e.missao_id
               AND t.agente_id = e.agente_id AND t.copia IS NOT NULL
             JOIN missoes m ON m.id = t.missao_id JOIN projetos p ON p.id = m.projeto_id WHERE e.id = ?",
        )?
        .query_row([execucao], |l| {
            Ok((
                PathBuf::from(l.get::<_, String>(0)?),
                l.get::<_, Option<String>>(1)?.map(PathBuf::from),
            ))
        })
        .optional()?)
}

/// Recusa o que mexeria fora da cópia, mesmo com uma regra "sempre".
pub fn recusa(lugar: &(PathBuf, Option<PathBuf>), nome: &str, entrada: &Value) -> Option<String> {
    let (copia, original) = lugar;
    let aviso = || {
        Some(format!(
            "Aqui você só pode mudar arquivos dentro da sua cópia: {}",
            copia.display()
        ))
    };
    match nome {
        "Write" | "Edit" | "NotebookEdit" => {
            let p = entrada["file_path"]
                .as_str()
                .or(entrada["notebook_path"].as_str())?;
            let dentro = permissoes::resolver(&copia.join(p))
                .is_some_and(|p| permissoes::dentro(&p, std::slice::from_ref(copia)));
            if dentro { None } else { aviso() }
        }
        "Bash" => {
            let comando = entrada["command"].as_str().unwrap_or_default();
            let o = original.as_ref()?.to_string_lossy().into_owned();
            if comando.contains(&o) { aviso() } else { None }
        }
        _ => None,
    }
}

pub fn avancar(con: &Connection, m: &Missao) -> Resultado<Vec<Execucao>> {
    let mut novas = Vec::new();
    for t in quadro::tarefas(con, m.id)? {
        match (t.estado.as_str(), t.agente_id, t.execucao_id) {
            ("pendente", None, _) => {
                quadro::terminar_tarefa(con, t.id, "falhou", Some("O agente saiu da sala."))?;
            }
            ("pendente", agente, _) => {
                let texto = match m.forma.as_str() {
                    "seguranca" => seguranca::pedido(con, m)?,
                    "pesquisa" => pesquisa::pedido(m),
                    _ => format!(
                        "{}\n\nVocê está na pasta {}, uma cópia só sua do projeto: faça tudo nela, com caminhos \
                     dentro dela. Outro colega faz o mesmo pedido em outra cópia, e o usuário escolherá uma das \
                     duas. Termine com `entregar`, explicando em poucas frases o que fez e a vantagem da sua solução.",
                        m.pedido,
                        t.copia.as_deref().unwrap_or(".")
                    ),
                };
                let e = quadro::chamar(con, m, agente, &texto, false, None)?;
                con.execute(
                    "UPDATE tarefas SET estado = 'fazendo', execucao_id = ? WHERE id = ?",
                    [e.id, t.id],
                )?;
                novas.push(e);
            }
            ("fazendo", _, None) => {
                quadro::terminar_tarefa(con, t.id, "falhou", Some("A sessão foi excluída."))?;
            }
            ("fazendo", _, Some(e)) => {
                let e = banco::execucao(con, e)?;
                match e.estado.as_str() {
                    "fila" | "rodando" => {}
                    "concluida" => {
                        let fala = match t.resultado {
                            Some(_) => None,
                            None => quadro::ultima_fala(con, &e)?,
                        };
                        quadro::terminar_tarefa(con, t.id, "entregue", fala.as_deref())?;
                    }
                    "erro" => {
                        quadro::terminar_tarefa(con, t.id, "falhou", e.erro_mensagem.as_deref())?
                    }
                    fim => return quadro::encerrar(con, m.id, fim, None),
                }
            }
            _ => {}
        }
    }
    let lista = quadro::tarefas(con, m.id)?;
    if lista
        .iter()
        .any(|t| matches!(t.estado.as_str(), "pendente" | "fazendo"))
    {
        return Ok(novas);
    }
    if m.forma != "duelo" {
        let t = lista.first().filter(|t| t.estado == "entregue");
        let estado = if t.is_some() { "concluida" } else { "erro" };
        if m.forma == "pesquisa"
            && let Some(r) = t.and_then(|t| t.resultado.as_deref())
        {
            return quadro::encerrar(con, m.id, estado, Some(&pesquisa::fechar(con, m, r)?));
        }
        return quadro::encerrar(con, m.id, estado, t.and_then(|t| t.resultado.as_deref()));
    }
    let prontas = lista.iter().filter(|t| t.estado == "entregue").count();
    let (estado, texto) = match prontas {
        0 => ("erro", ""),
        1 => (
            "concluida",
            "Só uma das duas soluções ficou pronta. Veja se ela serve.",
        ),
        _ => (
            "concluida",
            "As duas soluções estão prontas. Compare e escolha uma.",
        ),
    };
    quadro::encerrar(con, m.id, estado, Some(texto))
}

fn base(copia: &Path) -> PathBuf {
    copia.with_file_name("base")
}

fn ler(p: &Path) -> Resultado<Option<Vec<u8>>> {
    Ok(desfazer::conteudo(p)?)
}

/// O que esta cópia mudou em relação à base.
fn mudancas(copia: &Path) -> Resultado<Vec<Arquivo>> {
    let base = base(copia);
    if !copia.is_dir() || !base.is_dir() {
        return Err(Erro::conflito(
            "As cópias desta comparação já foram apagadas.",
        ));
    }
    let (velhos, novos) = (arquivos(&base)?, arquivos(copia)?);
    let mut lista = Vec::new();
    for a in velhos.union(&novos) {
        let (v, n) = (ler(&base.join(a))?, ler(&copia.join(a))?);
        if v == n {
            continue;
        }
        let tipo = match (&v, &n) {
            (None, _) => "novo",
            (_, None) => "apagado",
            _ => "mudado",
        };
        let (mais, menos) = desfazer::contar(v.as_deref(), n.as_deref());
        lista.push(Arquivo {
            caminho: a.to_string_lossy().into_owned(),
            tipo,
            mais,
            menos,
        });
    }
    Ok(lista)
}

/// As cópias de um duelo: tarefa, agente e pasta.
pub fn copias(con: &Connection, missao: i64) -> Resultado<Vec<(i64, PathBuf)>> {
    let m = quadro::missao(con, missao)?;
    if m.forma != "duelo" {
        return Err(Erro::nao_encontrado("Esta missão não tem duas soluções."));
    }
    Ok(quadro::tarefas(con, missao)?
        .into_iter()
        .filter_map(|t| Some((t.id, t.copia?.into())))
        .collect())
}

pub fn comparar(copias: &[(i64, PathBuf)]) -> Vec<Value> {
    copias
        .iter()
        .map(|(id, c)| match mudancas(c) {
            Ok(l) => json!({"tarefa_id": id, "arquivos": l}),
            Err(e) => json!({"tarefa_id": id, "arquivos": [], "erro": e.mensagem}),
        })
        .collect()
}

/// Um arquivo da solução, linha a linha, contra o original.
pub fn arquivo(copia: &Path, caminho: &str) -> Resultado<Value> {
    let p = Path::new(caminho);
    if !p.components().all(|c| matches!(c, Component::Normal(_))) || caminho.is_empty() {
        return Err(Erro::invalido("Caminho inválido."));
    }
    let (v, n) = (base(copia).join(p), copia.join(p));
    // Um atalho criado pelo agente não pode mostrar algo de fora.
    for (raiz, x) in [(base(copia), &v), (copia.to_owned(), &n)] {
        if x.exists() && permissoes::resolver(x).is_none_or(|r| !r.starts_with(&raiz)) {
            return Err(Erro::invalido("Este arquivo aponta para fora da cópia."));
        }
    }
    Ok(desfazer::linhas(ler(&v)?.as_deref(), ler(&n)?.as_deref()))
}

/// Põe a solução escolhida no projeto. Entra em "Mudanças", e dá para desfazer.
pub fn escolher(
    con: &mut Connection,
    missao: i64,
    e: &Escolha,
    guardadas: &Path,
) -> Resultado<PathBuf> {
    let tx = con.transaction()?;
    let m = quadro::missao(&tx, missao)?;
    let tarefas = quadro::tarefas(&tx, missao)?;
    if m.estado != "concluida" || tarefas.iter().any(|t| t.escolhida) {
        return Err(Erro::conflito("Não há solução esperando a sua escolha."));
    }
    let t = tarefas
        .iter()
        .find(|t| t.id == e.tarefa_id && t.estado == "entregue")
        .ok_or_else(|| Erro::invalido("Esta solução não ficou pronta."))?;
    let (Some(copia), Some(execucao)) = (t.copia.as_deref().map(Path::new), t.execucao_id) else {
        return Err(Erro::conflito("Esta solução não tem mais arquivos."));
    };
    let mudou = mudancas(copia)?;
    let pasta: Option<String> = tx.query_row(
        "SELECT pasta FROM projetos WHERE id = ?",
        [m.projeto_id],
        |l| l.get(0),
    )?;
    if !mudou.is_empty() {
        let pasta = pasta.map(PathBuf::from).ok_or_else(|| {
            Erro::conflito("Escolha a pasta da sala em Personalizar para receber os arquivos.")
        })?;
        aplicar(&tx, &pasta, copia, &mudou, execucao, e.forcar, guardadas)?;
    }
    tx.execute("UPDATE tarefas SET escolhida = 1 WHERE id = ?", [t.id])?;
    let resultado = t.resultado.as_deref().unwrap_or_default();
    tx.execute(
        "UPDATE missoes SET resultado = ? WHERE id = ?",
        params![
            format!(
                "Você escolheu a solução de {}.\n\n{resultado}",
                t.agente.as_deref().unwrap_or("?")
            ),
            missao
        ],
    )?;
    tx.commit()?;
    Ok(copia.parent().unwrap_or(copia).to_owned())
}

fn aplicar(
    con: &Connection,
    pasta: &Path,
    copia: &Path,
    mudou: &[Arquivo],
    execucao: i64,
    forcar: bool,
    guardadas: &Path,
) -> Resultado<()> {
    let base = base(copia);
    let mut conflitos = Vec::new();
    for a in mudou {
        let p = pasta.join(&a.caminho);
        if permissoes::protegida(&p) || permissoes::resolver(&p).as_ref() != Some(&p) {
            return Err(Erro::conflito(format!(
                "{} fica fora da pasta da sala.",
                a.caminho
            )));
        }
        let atual = ler(&p)?;
        if atual != ler(&base.join(&a.caminho))? && atual != ler(&copia.join(&a.caminho))? {
            conflitos.push(a.caminho.as_str());
        }
    }
    if !conflitos.is_empty() && !forcar {
        return Err(Erro {
            codigo: "mudou_depois",
            ..Erro::conflito(format!(
                "O projeto mudou enquanto eles trabalhavam: {}. Usar esta solução troca essas mudanças.",
                conflitos.join(", ")
            ))
        });
    }
    let antigos = mudou
        .iter()
        .map(|a| ler(&pasta.join(&a.caminho)))
        .collect::<Resultado<Vec<_>>>()?;
    for a in mudou {
        desfazer::antes(con, execucao, &pasta.join(&a.caminho), guardadas)?;
    }
    let r = mudou.iter().try_for_each(|a| -> Resultado<()> {
        let (de, para) = (copia.join(&a.caminho), pasta.join(&a.caminho));
        let Some(dados) = ler(&de)? else {
            if para.exists() {
                fs::remove_file(&para)?;
            }
            return Ok(());
        };
        if let Some(pai) = para.parent() {
            fs::create_dir_all(pai)?;
        }
        let modo = fs::metadata(&de)?.permissions().mode() & 0o777;
        Ok(desfazer::gravar(&para, &dados, modo)?)
    });
    if r.is_err() {
        // Meia solução é pior que nenhuma: volta tudo como estava.
        for (a, velho) in mudou.iter().zip(antigos) {
            let para = pasta.join(&a.caminho);
            let modo = fs::metadata(base.join(&a.caminho))
                .map_or(0o644, |m| m.permissions().mode() & 0o777);
            let volta = match velho {
                Some(d) => desfazer::gravar(&para, &d, modo),
                None if para.exists() => fs::remove_file(&para),
                None => Ok(()),
            };
            if let Err(e) = volta {
                tracing::error!("{} não voltou: {e}", para.display());
            }
        }
        return r;
    }
    desfazer::depois(con, Some(execucao), guardadas)?;
    Ok(())
}

/// Apaga cópias já resolvidas, de missões excluídas ou esquecidas há um mês.
pub fn limpar(con: &Connection, duelos: &Path) -> Resultado<()> {
    let vivas: Vec<String> = con
        .prepare(
            "SELECT copia FROM tarefas t WHERE copia IS NOT NULL AND NOT EXISTS
               (SELECT 1 FROM tarefas o WHERE o.missao_id = t.missao_id AND o.escolhida = 1)",
        )?
        .query_map([], |l| l.get(0))?
        .collect::<Result<_, _>>()?;
    for item in fs::read_dir(duelos).into_iter().flatten().flatten() {
        let p = item.path();
        let velha = item
            .metadata()
            .and_then(|m| m.created())
            .is_ok_and(|c| c.elapsed().is_ok_and(|d| d > VELHA));
        if velha || !vivas.iter().any(|v| Path::new(v).starts_with(&p)) {
            let _ = fs::remove_dir_all(p);
        }
    }
    Ok(())
}
