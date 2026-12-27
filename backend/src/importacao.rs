//! Leitura das sessões que o Claude Code guarda em `~/.claude/projects`.
//!
//! Os arquivos são abertos somente para leitura. Entram só os textos do usuário
//! e do Claude: resultados de ferramentas, raciocínio, imagens e subagentes
//! ficam de fora, porque ocupam muito e podem conter dados sensíveis.

use crate::{
    erro::{Erro, Resultado},
    permissoes,
};
use serde::{Deserialize, Serialize};
use std::{
    collections::HashMap,
    fs::{self, File},
    io::{self, BufRead, BufReader, Read, Seek, SeekFrom},
    path::{Path, PathBuf},
    time::{SystemTime, UNIX_EPOCH},
};

/// Quanto ler do começo e do fim de cada arquivo ao listar.
const AMOSTRA: u64 = 512 * 1024;

#[derive(Serialize)]
pub struct Resumo {
    pub id: String,
    pub titulo: String,
    pub pasta: Option<String>,
    pub modificada_em_ms: u64,
    pub tamanho_bytes: u64,
    /// Dá para continuar com tudo, e não só com o texto.
    pub completa: bool,
}

pub struct Conversa {
    pub id: String,
    pub titulo: String,
    pub pasta: Option<String>,
    pub mensagens: Vec<Fala>,
}

pub struct Fala {
    pub autor: &'static str,
    pub texto: String,
    pub criada_em: String,
    pub uuid: String,
}

/// Só os campos usados; o resto da linha é ignorado sem ocupar memória.
#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Linha {
    #[serde(rename = "type")]
    tipo: String,
    uuid: Option<String>,
    timestamp: Option<String>,
    cwd: Option<String>,
    custom_title: Option<String>,
    ai_title: Option<String>,
    #[serde(default)]
    is_meta: bool,
    #[serde(default)]
    is_sidechain: bool,
    #[serde(default)]
    is_compact_summary: bool,
    message: Option<Corpo>,
}

#[derive(Deserialize)]
struct Corpo {
    content: Conteudo,
}

#[derive(Deserialize)]
#[serde(untagged)]
enum Conteudo {
    Texto(String),
    Blocos(Vec<Bloco>),
}

#[derive(Deserialize)]
struct Bloco {
    #[serde(rename = "type")]
    tipo: String,
    text: Option<String>,
}

#[derive(Default)]
struct Coleta {
    titulo_usuario: Option<String>,
    titulo_ia: Option<String>,
    primeira_fala: Option<String>,
    pasta: Option<String>,
}

impl Coleta {
    /// Aproveita a linha e devolve a fala, se houver uma.
    fn ver(&mut self, bruta: &[u8]) -> Option<Fala> {
        // Uma sessão em uso pode ter a última linha ainda incompleta.
        let l: Linha = serde_json::from_slice(bruta).ok()?;
        self.titulo_usuario = l.custom_title.or(self.titulo_usuario.take());
        self.titulo_ia = l.ai_title.or(self.titulo_ia.take());
        if self.pasta.is_none() {
            self.pasta = l.cwd;
        }
        if l.is_meta || l.is_sidechain {
            return None;
        }
        let autor = match l.tipo.as_str() {
            "user" if l.is_compact_summary => "resumo",
            "user" => "usuario",
            "assistant" => "agente",
            _ => return None,
        };
        let texto = match l.message?.content {
            Conteudo::Texto(t) => t,
            Conteudo::Blocos(b) => b
                .into_iter()
                .filter(|b| b.tipo == "text")
                .filter_map(|b| b.text)
                .collect::<Vec<_>>()
                .join("\n\n"),
        };
        let texto = sem_lembretes(&texto).trim().to_owned();
        if texto.is_empty() || (autor == "usuario" && automatica(&texto)) {
            return None;
        }
        if autor == "usuario" && self.primeira_fala.is_none() {
            self.primeira_fala = Some(texto.clone());
        }
        Some(Fala {
            autor,
            texto,
            criada_em: l.timestamp?,
            uuid: l.uuid?,
        })
    }

    fn titulo(&self) -> String {
        [&self.titulo_usuario, &self.titulo_ia, &self.primeira_fala]
            .into_iter()
            .flatten()
            .map(|t| t.split_whitespace().collect::<Vec<_>>().join(" "))
            .find(|t| !t.is_empty())
            .map_or_else(
                || "Sessão sem título".to_owned(),
                |t| t.chars().take(100).collect(),
            )
    }
}

/// Eventos que o Claude Code registra como se o usuário tivesse escrito.
fn automatica(texto: &str) -> bool {
    [
        "<task-notification",
        "<side-sessions-event",
        "<ci-monitor-event",
        "<local-command-stdout",
        "<wake",
    ]
    .iter()
    .any(|p| texto.starts_with(p))
}

/// Remove os avisos que o Claude Code insere no meio das mensagens.
fn sem_lembretes(texto: &str) -> String {
    let mut saida = String::with_capacity(texto.len());
    let mut resto = texto;
    while let Some(i) = resto.find("<system-reminder") {
        let Some(fecha) = resto[i..].find("</system-reminder") else {
            break;
        };
        let Some(fim) = resto[i + fecha..].find('>') else {
            break;
        };
        saida.push_str(&resto[..i]);
        resto = &resto[i + fecha + fim + 1..];
    }
    saida + resto
}

/// `$CLAUDE_CONFIG_DIR/projects` ou `~/.claude/projects`.
pub fn pasta_padrao() -> io::Result<PathBuf> {
    std::env::var_os("CLAUDE_CONFIG_DIR")
        .map(PathBuf::from)
        .or_else(|| std::env::home_dir().map(|h| h.join(".claude")))
        .map(|p| p.join("projects"))
        .ok_or_else(|| io::Error::other("pasta pessoal não encontrada"))
}

/// Arquivos de sessão por `id`, sem subagentes (que ficam em subpastas) nem
/// atalhos. Ao mudar uma sessão de pasta, o Claude Code pode deixar a cópia
/// antiga para trás: vale a modificada por último.
fn arquivos(raiz: &Path) -> io::Result<HashMap<String, PathBuf>> {
    let mut achados: HashMap<String, (SystemTime, PathBuf)> = HashMap::new();
    let projetos = match fs::read_dir(raiz) {
        Err(e) if e.kind() == io::ErrorKind::NotFound => return Ok(HashMap::new()),
        r => r?,
    };
    for projeto in projetos {
        let projeto = projeto?;
        if !projeto.file_type()?.is_dir() {
            continue;
        }
        for item in fs::read_dir(projeto.path())? {
            let item = item?;
            let caminho = item.path();
            if !item.file_type()?.is_file() || caminho.extension().is_none_or(|e| e != "jsonl") {
                continue;
            }
            let Some(id) = caminho.file_stem().and_then(|n| n.to_str()) else {
                continue;
            };
            let modificada = item.metadata()?.modified()?;
            if achados.get(id).is_none_or(|(m, _)| *m < modificada) {
                achados.insert(id.to_owned(), (modificada, caminho));
            }
        }
    }
    Ok(achados.into_iter().map(|(id, (_, c))| (id, c)).collect())
}

fn resumir(id: String, caminho: &Path) -> io::Result<Resumo> {
    let mut arquivo = File::open(caminho)?;
    let meta = arquivo.metadata()?;
    let mut coleta = Coleta::default();
    let mut amostra = Vec::new();
    arquivo.by_ref().take(AMOSTRA).read_to_end(&mut amostra)?;
    for l in amostra.split(|b| *b == b'\n') {
        coleta.ver(l);
    }
    if meta.len() > AMOSTRA {
        amostra.clear();
        arquivo.seek(SeekFrom::Start(
            AMOSTRA.max(meta.len().saturating_sub(AMOSTRA)),
        ))?;
        arquivo.take(AMOSTRA).read_to_end(&mut amostra)?;
        for l in amostra.split(|b| *b == b'\n') {
            coleta.ver(l);
        }
    }
    let modificada = meta.modified()?.duration_since(UNIX_EPOCH);
    Ok(Resumo {
        id,
        titulo: coleta.titulo(),
        completa: coleta.pasta.as_deref().is_some_and(serve_para_continuar),
        pasta: coleta.pasta,
        modificada_em_ms: modificada.map_or(0, |d| d.as_millis() as u64),
        tamanho_bytes: meta.len(),
    })
}

/// O Claude Code só acha a conversa a partir da pasta dela, e o agente lê tudo o que
/// está na pasta onde trabalha. A pasta pessoal inteira seria acesso demais.
pub fn serve_para_continuar(pasta: &str) -> bool {
    let Ok(real) = Path::new(pasta).canonicalize() else {
        return false;
    };
    let casa = std::env::home_dir().and_then(|h| h.canonicalize().ok());
    real.is_dir() && !permissoes::protegida(&real) && casa.is_none_or(|h| !h.starts_with(&real))
}

/// Mais recentes primeiro. `busca` procura no título e na pasta.
pub fn listar(raiz: &Path, busca: &str) -> Resultado<Vec<Resumo>> {
    let busca = busca.trim().to_lowercase();
    let mut lista = Vec::new();
    for (id, caminho) in arquivos(raiz)? {
        match resumir(id, &caminho) {
            Ok(r) => lista.push(r),
            // Um arquivo com problema não esconde os outros.
            Err(e) => tracing::warn!("sessão ignorada, {}: {e}", caminho.display()),
        }
    }
    lista.retain(|r| {
        r.titulo.to_lowercase().contains(&busca)
            || r.pasta
                .as_ref()
                .is_some_and(|p| p.to_lowercase().contains(&busca))
    });
    lista.sort_by_key(|r| std::cmp::Reverse(r.modificada_em_ms));
    Ok(lista)
}

/// O `id` só é comparado com os arquivos encontrados, nunca vira caminho.
pub fn ler(raiz: &Path, id: &str) -> Resultado<Conversa> {
    let caminho = arquivos(raiz)?
        .remove(id)
        .ok_or_else(|| Erro::nao_encontrado("Sessão do Claude Code não encontrada."))?;
    let mut leitor = BufReader::with_capacity(1 << 20, File::open(caminho)?);
    let mut coleta = Coleta::default();
    let (mut linha, mut mensagens) = (Vec::new(), Vec::new());
    while leitor.read_until(b'\n', &mut linha)? > 0 {
        mensagens.extend(coleta.ver(&linha));
        linha.clear();
    }
    Ok(Conversa {
        id: id.to_owned(),
        titulo: coleta.titulo(),
        pasta: coleta.pasta,
        mensagens,
    })
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn remove_so_os_lembretes() {
        assert_eq!(
            sem_lembretes("a<system-reminder id=\"x\">b</system-reminder id=\"x\">c"),
            "ac"
        );
        assert_eq!(
            sem_lembretes("a <system-reminder> b"),
            "a <system-reminder> b"
        );
        assert_eq!(sem_lembretes("ação"), "ação");
    }
}
