//! Tudo o que a equipe de uma sala produziu: arquivos e respostas das missões.

use crate::{
    banco,
    erro::{Erro, Resultado},
    permissoes, provedor,
};
use reqwest::Url;
use rusqlite::{Connection, params};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{
    fs,
    os::unix::fs::PermissionsExt,
    path::{Path, PathBuf},
    process::Stdio,
    time::SystemTime,
};
use tokio::process::Command;

/// Abrem num programa que só mostra. O resto aparece na pasta, para o usuário decidir.
const SEGUROS: &[&str] = &[
    "txt", "md", "pdf", "png", "jpg", "jpeg", "webp", "gif", "svg", "html", "htm", "csv", "tsv",
    "xlsx", "docx", "pptx", "odt", "ods", "odp", "json", "mp4", "webm", "mp3", "wav", "ogg",
];
const PESADAS: &[&str] = &["node_modules", "target", "venv", "__pycache__", "vendor"];
const ACHADOS_MAXIMO: usize = 100;
const LISTA_MAXIMO: i64 = 300;

#[derive(Serialize)]
struct Arquivo {
    id: i64,
    nome: String,
    caminho: String,
    agente: Option<String>,
    atualizado_em: String,
    tamanho: u64,
    /// Um clique abre; senão, mostra na pasta.
    abre: bool,
    arquivado: bool,
}

#[derive(Serialize)]
struct Resposta {
    missao_id: i64,
    tipo: String,
    pedido: String,
    resultado: String,
    terminada_em: Option<String>,
    arquivado: bool,
}

#[derive(Serialize)]
pub struct Estante {
    arquivos: Vec<Arquivo>,
    respostas: Vec<Resposta>,
    /// Quantos itens estão no arquivo morto.
    no_arquivo: i64,
}

fn abre(caminho: &Path, dados: &fs::Metadata) -> bool {
    let tipo = caminho
        .extension()
        .map(|e| e.to_string_lossy().to_lowercase());
    dados.permissions().mode() & 0o111 == 0 && tipo.is_some_and(|t| SEGUROS.contains(&t.as_str()))
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Quais {
    /// O arquivo morto, em vez da estante.
    #[serde(default)]
    morto: bool,
}

pub fn listar(con: &Connection, projeto_id: i64, q: &Quais) -> Resultado<Estante> {
    banco::projeto(con, projeto_id)?;
    let mut c = con.prepare_cached(
        "SELECT r.id, r.caminho, r.atualizado_em, a.nome FROM arquivos r
         LEFT JOIN agentes a ON a.id = r.agente_id
         WHERE r.projeto_id = ? AND (r.arquivado_em IS NOT NULL) = ? ORDER BY r.atualizado_em DESC, r.id DESC LIMIT ?",
    )?;
    let linhas = c
        .query_map(params![projeto_id, q.morto, LISTA_MAXIMO], |l| {
            Ok((l.get(0)?, l.get::<_, String>(1)?, l.get(2)?, l.get(3)?))
        })?
        .collect::<Result<Vec<_>, _>>()?;
    // Quem foi apagado ou movido some da lista, e volta se o arquivo voltar.
    let arquivos = linhas
        .into_iter()
        .filter_map(|(id, caminho, atualizado_em, agente)| {
            let p = Path::new(&caminho);
            let dados = fs::metadata(p).ok().filter(fs::Metadata::is_file)?;
            Some(Arquivo {
                id,
                nome: p.file_name()?.to_string_lossy().into_owned(),
                agente,
                atualizado_em,
                tamanho: dados.len(),
                abre: abre(p, &dados),
                arquivado: q.morto,
                caminho,
            })
        })
        .collect();
    let mut c = con.prepare_cached(
        "SELECT id, tipo, pedido, resultado, terminada_em FROM missoes
         WHERE projeto_id = ? AND estado = 'concluida' AND resultado IS NOT NULL
           AND (arquivada_em IS NOT NULL) = ?
         ORDER BY id DESC LIMIT ?",
    )?;
    let respostas = c
        .query_map(params![projeto_id, q.morto, LISTA_MAXIMO], |l| {
            Ok(Resposta {
                missao_id: l.get(0)?,
                tipo: l.get(1)?,
                pedido: l.get(2)?,
                resultado: l.get(3)?,
                terminada_em: l.get(4)?,
                arquivado: q.morto,
            })
        })?
        .collect::<Result<_, _>>()?;
    let no_arquivo = con.query_row(
        "SELECT (SELECT count(*) FROM arquivos WHERE projeto_id = ?1 AND arquivado_em IS NOT NULL)
           + (SELECT count(*) FROM missoes WHERE projeto_id = ?1 AND arquivada_em IS NOT NULL)",
        [projeto_id],
        |l| l.get(0),
    )?;
    Ok(Estante {
        arquivos,
        respostas,
        no_arquivo,
    })
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Arquivar {
    #[serde(default)]
    arquivos: Vec<i64>,
    #[serde(default)]
    missoes: Vec<i64>,
    /// Tudo o que está parado há mais dias do que isto.
    dias: Option<u32>,
    /// `false` traz de volta para a estante.
    guardar: bool,
}

/// Leva para o arquivo morto, ou traz de volta. Nenhum arquivo sai do lugar. Devolve quantos mudaram.
pub fn arquivar(con: &mut Connection, projeto_id: i64, a: &Arquivar) -> Resultado<usize> {
    banco::projeto(con, projeto_id)?;
    let tx = con.transaction()?;
    let mut n = 0;
    let valor = if a.guardar { banco::AGORA } else { "NULL" };
    for (tabela, coluna, ids) in [
        ("arquivos", "arquivado_em", &a.arquivos),
        ("missoes", "arquivada_em", &a.missoes),
    ] {
        let mut c = tx.prepare(&format!(
            "UPDATE {tabela} SET {coluna} = {valor}
             WHERE id = ? AND projeto_id = ? AND ({coluna} IS NULL) = ?"
        ))?;
        for id in ids {
            n += c.execute(params![id, projeto_id, a.guardar])?;
        }
    }
    if let Some(dias) = a.dias.filter(|_| a.guardar) {
        let desde = format!("-{dias} days");
        for (tabela, coluna, quando, so) in [
            ("arquivos", "arquivado_em", "atualizado_em", ""),
            (
                "missoes",
                "arquivada_em",
                "terminada_em",
                "AND estado = 'concluida' AND resultado IS NOT NULL",
            ),
        ] {
            n += tx.execute(
                &format!(
                    "UPDATE {tabela} SET {coluna} = {valor} WHERE projeto_id = ?1 AND {coluna} IS NULL
                       AND {quando} < strftime({}, 'now', ?2) {so}",
                    banco::FORMATO
                ),
                params![projeto_id, desde],
            )?;
        }
    }
    tx.commit()?;
    Ok(n)
}

/// Devolve o projeto, para o aviso na janela.
pub fn guardar(con: &Connection, execucao: i64, caminhos: &[PathBuf]) -> Resultado<i64> {
    let (projeto, agente): (i64, Option<i64>) = con.query_row(
        "SELECT s.projeto_id, e.agente_id FROM execucoes e JOIN sessoes s ON s.id = e.sessao_id
         WHERE e.id = ?",
        [execucao],
        |l| Ok((l.get(0)?, l.get(1)?)),
    )?;
    let mut c = con.prepare_cached(&format!(
        "INSERT INTO arquivos (projeto_id, agente_id, caminho) VALUES (?, ?, ?)
         ON CONFLICT (projeto_id, caminho) DO UPDATE
           SET agente_id = excluded.agente_id, atualizado_em = {}, arquivado_em = NULL",
        banco::AGORA
    ))?;
    for p in caminhos.iter().filter_map(|p| p.to_str()) {
        c.execute(params![projeto, agente, p])?;
    }
    Ok(projeto)
}

/// Dos achados numa varredura, os que ninguém registrou desde `inicio`: com dois
/// agentes ao mesmo tempo, o arquivo é de quem o escreveu, não do último a sair.
pub fn sem_dono(
    con: &Connection,
    projeto_id: i64,
    achados: Vec<PathBuf>,
    inicio: &str,
) -> Resultado<Vec<PathBuf>> {
    let mut c = con.prepare_cached(
        "SELECT EXISTS (SELECT 1 FROM arquivos
           WHERE projeto_id = ? AND caminho = ? AND atualizado_em >= ?)",
    )?;
    let mut livres = Vec::new();
    for p in achados {
        let registrado: bool =
            c.query_row(params![projeto_id, p.to_str(), inicio], |l| l.get(0))?;
        if !registrado {
            livres.push(p);
        }
    }
    Ok(livres)
}

/// Tira da lista. O arquivo continua no lugar dele.
pub fn tirar(con: &Connection, id: i64) -> Resultado<()> {
    banco::removido(con.execute("DELETE FROM arquivos WHERE id = ?", [id])?)
}

pub fn caminho(con: &Connection, id: i64) -> Resultado<PathBuf> {
    let c: String = con.query_row("SELECT caminho FROM arquivos WHERE id = ?", [id], |l| {
        l.get(0)
    })?;
    Ok(c.into())
}

/// Onde o `Write` ou o `Edit` acabou de ser permitido.
pub fn escrito(ferramenta: &str, entrada: &Value) -> Option<PathBuf> {
    if !matches!(ferramenta, "Write" | "Edit" | "NotebookEdit") {
        return None;
    }
    let c = entrada["file_path"]
        .as_str()
        .or(entrada["notebook_path"].as_str())?;
    permissoes::resolver(Path::new(c))
}

/// O que apareceu ou mudou na área do projeto desde `inicio`: pega o que foi
/// feito por comandos. As pastas do usuário não são vasculhadas.
pub fn novos(area: &Path, inicio: SystemTime) -> Vec<PathBuf> {
    // O endereço real: é ele que `abrir` confere.
    let Ok(area) = area.canonicalize() else {
        return Vec::new();
    };
    let (mut achados, mut pastas) = (Vec::new(), vec![(area, 0)]);
    while let Some((pasta, nivel)) = pastas.pop() {
        for item in fs::read_dir(pasta).into_iter().flatten().flatten() {
            let nome = item.file_name().to_string_lossy().into_owned();
            // `file_type` não segue atalhos: eles ficam de fora.
            let Ok(tipo) = item.file_type() else { continue };
            if nome.starts_with('.') || PESADAS.contains(&nome.as_str()) {
                continue;
            }
            if tipo.is_dir() && nivel < 6 {
                pastas.push((item.path(), nivel + 1));
            } else if tipo.is_file()
                && item
                    .metadata()
                    .and_then(|m| m.modified())
                    .is_ok_and(|m| m >= inicio)
            {
                achados.push(item.path());
                if achados.len() >= ACHADOS_MAXIMO {
                    return achados;
                }
            }
        }
    }
    achados
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Abrir {
    /// Mostrar a pasta, em vez do arquivo.
    #[serde(default)]
    pub pasta: bool,
}

/// Abre no programa do usuário. Devolve o que foi aberto: "arquivo" ou "pasta".
pub fn abrir(p: &Path, a: &Abrir) -> Resultado<&'static str> {
    let sumiu = || Erro::nao_encontrado("Esse arquivo não está mais no lugar.");
    // Trocado por um atalho depois de guardado, o endereço real seria outro.
    let real = p.canonicalize().map_err(|_| sumiu())?;
    let dados = fs::metadata(&real)?;
    if real != p || !dados.is_file() || permissoes::protegida(&real) {
        return Err(sumiu());
    }
    let (alvo, oque) = if !a.pasta && abre(&real, &dados) {
        (real.as_path(), "arquivo")
    } else {
        (real.parent().ok_or_else(sumiu)?, "pasta")
    };
    // Como endereço, nomes com `#`, `%` ou espaço chegam inteiros.
    let url = Url::from_file_path(alvo).map_err(|()| sumiu())?;
    abrir_endereco(url.as_str())?;
    Ok(oque)
}

/// Entrega um endereço ao programa padrão do usuário.
pub fn abrir_endereco(url: &str) -> Resultado<()> {
    let programa = std::env::var_os("EQUIPE_CLAUDIO_ABRIR").unwrap_or_else(|| "xdg-open".into());
    let mut filho = Command::new(programa)
        .arg(url)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .process_group(0)
        .spawn()
        .map_err(|_| Erro::conflito("Falta o programa que abre arquivos (xdg-utils)."))?;
    tokio::spawn(async move { filho.wait().await });
    Ok(())
}

pub const FERRAMENTA: &str = "guardar_na_estante";

/// Só o Claude cria arquivos.
pub fn ferramenta(con: &Connection, execucao: i64) -> Resultado<Option<Value>> {
    let do_claude = provedor::claude(&banco::execucao(con, execucao)?.modelo);
    Ok(do_claude.then(|| {
        json!({"name": FERRAMENTA,
            "description": "Põe na estante do usuário um arquivo pronto que você criou com um comando. Os criados com Write e Edit já entram sozinhos.",
            "inputSchema": {"type": "object", "properties": {
                "caminho": {"type": "string", "description": "Caminho completo."}},
                "required": ["caminho"], "additionalProperties": false}})
    }))
}

pub fn usar(con: &Connection, execucao: i64, areas: &Path, a: &Value) -> Resultado<i64> {
    let real = a["caminho"]
        .as_str()
        .and_then(|c| Path::new(c).canonicalize().ok())
        .filter(|p| p.is_file())
        .ok_or_else(|| Erro::invalido("Esse arquivo não existe."))?;
    let pastas = permissoes::pastas_da(con, execucao, areas)?;
    if !permissoes::dentro(&real, &pastas) || permissoes::protegida(&real) {
        return Err(Erro::invalido(
            "Só entram na estante arquivos das pastas desta sala.",
        ));
    }
    guardar(con, execucao, &[real])
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn so_conta_o_que_foi_escrito() {
        let e = json!({"file_path": "/tmp/nota nova.md"});
        assert!(escrito("Write", &e).is_some_and(|p| p.ends_with("nota nova.md")));
        assert!(escrito("Read", &e).is_none());
        assert!(escrito("Write", &json!({"file_path": "nota.md"})).is_none());
    }
}
