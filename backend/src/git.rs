//! Versões do projeto pelo app: ver o que mudou, salvar e voltar. Nunca envia para a internet.
//!
//! O repositório pode ter sido mexido por agentes, então nada configurado dentro
//! dele roda: ganchos, filtros, vigias e comparadores externos ficam desligados.
use crate::{
    desfazer,
    erro::{Erro, Resultado},
    permissoes, seguranca,
};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{
    collections::HashSet,
    fs,
    path::{Component, Path, PathBuf},
    process::Stdio,
    time::Duration,
};
use tokio::{io::AsyncWriteExt, process::Command, time::timeout};

const PRAZO: Duration = Duration::from_secs(60);
const LISTA_MAXIMA: usize = 500;
const PESADO: u64 = 50 * 1024 * 1024;
const IGNORAR: &str = "# Criado pelo Pocket Team: o que não deve entrar nas versões.
.env
.env.*
!.env.example
*.pem
*.key
node_modules/
target/
build/
dist/
__pycache__/
.venv/
venv/
*.log
";

#[derive(Serialize)]
pub struct Mudou {
    pub caminho: String,
    /// novo, mudado ou apagado.
    tipo: &'static str,
    /// Por que talvez não deva ser salvo.
    alerta: Option<String>,
}

#[derive(Serialize, Default)]
pub struct Estado {
    /// sem_pasta, sem_git, dentro_de_outro, filtro ou pronto.
    situacao: &'static str,
    ramo: String,
    /// Um merge ou rebase pela metade, ou fora de um ramo: aqui só dá para olhar.
    impedimento: Option<String>,
    arquivos: Vec<Mudou>,
    cortou: bool,
    tem_versoes: bool,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Salvar {
    texto: String,
    /// Só estes; ausente, tudo.
    caminhos: Option<Vec<String>>,
    /// O usuário viu os alertas e quer salvar assim mesmo.
    #[serde(default)]
    assim_mesmo: bool,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct VerArquivo {
    caminho: String,
    /// Sem ela, compara o que está na pasta com a última versão.
    versao: Option<String>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Voltar {
    versao: String,
    #[serde(default)]
    assim_mesmo: bool,
}

struct Saida {
    certo: bool,
    texto: Vec<u8>,
    erro: String,
}

impl Saida {
    fn linha(&self) -> String {
        String::from_utf8_lossy(&self.texto).trim_end().to_owned()
    }
}

async fn rodar(pasta: &Path, args: &[&str], entrada: Option<&[u8]>) -> Resultado<Saida> {
    let mut c = Command::new("git");
    for (nome, _) in std::env::vars_os() {
        if nome.to_string_lossy().starts_with("GIT_") {
            c.env_remove(nome);
        }
    }
    c.env("GIT_TERMINAL_PROMPT", "0")
        .env("GIT_OPTIONAL_LOCKS", "0")
        .env("GIT_LITERAL_PATHSPECS", "1")
        .env("LC_ALL", "C.UTF-8")
        .arg("--no-pager");
    for opcao in [
        "core.hooksPath=/dev/null",
        "core.fsmonitor=false",
        "core.attributesFile=/dev/null",
        "core.quotePath=false",
        "commit.gpgSign=false",
        "diff.external=",
        "gc.auto=0",
        "maintenance.auto=false",
        "submodule.recurse=false",
        "protocol.allow=never",
    ] {
        c.args(["-c", opcao]);
    }
    c.arg("-C")
        .arg(pasta)
        .args(args)
        .stdin(if entrada.is_some() {
            Stdio::piped()
        } else {
            Stdio::null()
        })
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .kill_on_drop(true);
    let mut p = c
        .spawn()
        .map_err(|_| Erro::conflito("O Git não está instalado neste computador."))?;
    if let (Some(mut tubo), Some(dados)) = (p.stdin.take(), entrada) {
        tubo.write_all(dados).await?;
    }
    let s = timeout(PRAZO, p.wait_with_output())
        .await
        .map_err(|_| Erro::conflito("O Git demorou demais."))??;
    Ok(Saida {
        certo: s.status.success(),
        texto: s.stdout,
        erro: String::from_utf8_lossy(&s.stderr).trim().to_owned(),
    })
}

async fn exigir(pasta: &Path, args: &[&str], entrada: Option<&[u8]>) -> Resultado<Saida> {
    let s = rodar(pasta, args, entrada).await?;
    if s.certo {
        return Ok(s);
    }
    let erro: String = s.erro.chars().take(400).collect();
    Err(Erro::conflito(format!("O Git não conseguiu: {erro}")))
}

fn partes(b: &[u8]) -> Vec<String> {
    b.split(|c| *c == 0)
        .filter(|p| !p.is_empty())
        .map(|p| String::from_utf8_lossy(p).into_owned())
        .collect()
}

/// Filtros são programas que rodam até para olhar o que mudou.
async fn tem_filtro(pasta: &Path) -> Resultado<bool> {
    let config = rodar(
        pasta,
        &[
            "config",
            "--local",
            "--includes",
            "--get-regexp",
            r"^filter\.",
        ],
        None,
    )
    .await?;
    if config.certo {
        return Ok(true);
    }
    let lista = exigir(
        pasta,
        &[
            "ls-files",
            "-z",
            "--cached",
            "--others",
            "--exclude-standard",
        ],
        None,
    )
    .await?;
    let interno = exigir(pasta, &["rev-parse", "--git-path", "info/attributes"], None).await?;
    Ok(partes(&lista.texto)
        .into_iter()
        .filter(|p| p == ".gitattributes" || p.ends_with("/.gitattributes"))
        .chain([interno.linha()])
        .any(|p| fs::read_to_string(pasta.join(p)).is_ok_and(|t| t.contains("filter="))))
}

/// "pronto" ou o motivo de não dar para usar.
async fn situacao(pasta: &Path) -> Resultado<&'static str> {
    let raiz = rodar(pasta, &["rev-parse", "--show-toplevel"], None).await?;
    if !raiz.certo {
        return Ok("sem_git");
    }
    if Path::new(&raiz.linha()).canonicalize().ok() != pasta.canonicalize().ok() {
        return Ok("dentro_de_outro");
    }
    Ok(if tem_filtro(pasta).await? {
        "filtro"
    } else {
        "pronto"
    })
}

async fn pronto(pasta: &Path) -> Resultado<()> {
    match situacao(pasta).await? {
        "pronto" => Ok(()),
        "sem_git" => Err(Erro::conflito("Este projeto ainda não guarda versões.")),
        "dentro_de_outro" => Err(Erro::conflito(
            "A pasta da sala fica dentro de outro projeto com Git. Escolha a pasta principal dele.",
        )),
        _ => Err(Erro::conflito(
            "Este projeto usa filtros do Git (como o LFS), que o app não roda. Use o terminal nele.",
        )),
    }
}

async fn impedimento(pasta: &Path) -> Resultado<Option<String>> {
    for (nome, texto) in [
        ("MERGE_HEAD", "Há uma junção (merge) pela metade."),
        ("rebase-merge", "Há um rebase pela metade."),
        ("rebase-apply", "Há um rebase pela metade."),
        ("CHERRY_PICK_HEAD", "Há uma cópia de versão pela metade."),
        ("REVERT_HEAD", "Há uma reversão pela metade."),
        (
            "index.lock",
            "Outro programa está usando o Git deste projeto.",
        ),
    ] {
        let p = exigir(pasta, &["rev-parse", "--git-path", nome], None)
            .await?
            .linha();
        if pasta.join(p).exists() {
            return Ok(Some(format!(
                "{texto} Termine no terminal antes de salvar por aqui."
            )));
        }
    }
    if !rodar(pasta, &["symbolic-ref", "-q", "HEAD"], None)
        .await?
        .certo
    {
        return Ok(Some(
            "O projeto está parado numa versão antiga, fora de um ramo.".into(),
        ));
    }
    Ok(None)
}

async fn mudados(pasta: &Path) -> Resultado<Vec<Mudou>> {
    let s = exigir(
        pasta,
        &[
            "status",
            "--porcelain=v1",
            "-z",
            "--no-renames",
            "--untracked-files=all",
            "--ignore-submodules=all",
        ],
        None,
    )
    .await?;
    let pasta = pasta.to_owned();
    // Olhar dentro dos arquivos pode demorar.
    tokio::task::spawn_blocking(move || {
        partes(&s.texto)
            .into_iter()
            .filter_map(|l| {
                let (estado, caminho) = l.split_at_checked(3)?;
                let p = pasta.join(caminho);
                let tipo = match estado.trim() {
                    "??" | "A" | "AM" => "novo",
                    e if e.contains('D') && fs::symlink_metadata(&p).is_err() => "apagado",
                    _ => "mudado",
                };
                let alerta = (tipo != "apagado").then(|| alerta(&p, caminho)).flatten();
                Some(Mudou {
                    caminho: caminho.to_owned(),
                    tipo,
                    alerta,
                })
            })
            .collect()
    })
    .await
    .map_err(Erro::interno)
}

fn alerta(p: &Path, caminho: &str) -> Option<String> {
    let nome = Path::new(caminho)
        .file_name()?
        .to_string_lossy()
        .to_lowercase();
    let exemplo = ["example", "exemplo", "sample", "template"]
        .iter()
        .any(|e| nome.contains(e));
    let chave = (nome.starts_with(".env") && !exemplo)
        || [".pem", ".key", ".p12", ".pfx", ".kdbx", ".jks"]
            .iter()
            .any(|f| nome.ends_with(f))
        || [
            "id_rsa",
            "id_ed25519",
            "id_ecdsa",
            "credentials.json",
            ".netrc",
            ".npmrc",
            ".pypirc",
        ]
        .contains(&nome.as_str());
    if chave {
        return Some("Costuma guardar senhas ou chaves.".into());
    }
    let meta = fs::symlink_metadata(p).ok()?;
    if meta.len() > PESADO {
        return Some("É muito pesado para guardar em cada versão.".into());
    }
    if meta.is_file() && meta.len() < 2_000_000 {
        let texto = fs::read_to_string(p).ok()?;
        if seguranca::tem_segredo(&texto) {
            return Some("Parece ter uma senha ou chave escrita dentro.".into());
        }
    }
    None
}

pub async fn ver(pasta: Option<PathBuf>) -> Resultado<Estado> {
    let Some(pasta) = pasta else {
        return Ok(Estado {
            situacao: "sem_pasta",
            ..Default::default()
        });
    };
    let situacao = situacao(&pasta).await?;
    if situacao != "pronto" {
        return Ok(Estado {
            situacao,
            ..Default::default()
        });
    }
    let mut arquivos = mudados(&pasta).await?;
    let cortou = arquivos.len() > LISTA_MAXIMA;
    // O que tem alerta nunca some da lista.
    arquivos.sort_by_key(|a| a.alerta.is_none());
    arquivos.truncate(LISTA_MAXIMA);
    Ok(Estado {
        situacao,
        ramo: rodar(&pasta, &["branch", "--show-current"], None)
            .await?
            .linha(),
        impedimento: impedimento(&pasta).await?,
        arquivos,
        cortou,
        tem_versoes: tem_versoes(&pasta).await?,
    })
}

async fn tem_versoes(pasta: &Path) -> Resultado<bool> {
    Ok(rodar(
        pasta,
        &["rev-parse", "-q", "--verify", "HEAD^{commit}"],
        None,
    )
    .await?
    .certo)
}

/// Começa a guardar versões. A primeira só é salva quando o usuário pedir.
pub async fn criar(pasta: &Path) -> Resultado<()> {
    if situacao(pasta).await? != "sem_git" {
        return Err(Erro::conflito(
            "Esta pasta já guarda versões, ou fica dentro de outro projeto.",
        ));
    }
    if permissoes::protegida(pasta) || std::env::home_dir().is_some_and(|c| c.starts_with(pasta)) {
        return Err(Erro::conflito(
            "A pasta da sala é ampla demais. Escolha a pasta do projeto.",
        ));
    }
    exigir(pasta, &["init", "-q", "--template=", "-b", "main"], None).await?;
    let lista = pasta.join(".gitignore");
    if fs::symlink_metadata(&lista).is_err() {
        fs::write(lista, IGNORAR)?;
    }
    Ok(())
}

fn relativo(caminho: &str) -> Resultado<&str> {
    let certo = !caminho.is_empty()
        && !caminho.contains('\0')
        && Path::new(caminho)
            .components()
            .all(|c| matches!(c, Component::Normal(_)));
    if certo {
        Ok(caminho)
    } else {
        Err(Erro::invalido("Caminho inválido."))
    }
}

pub async fn salvar(pasta: &Path, s: &Salvar) -> Resultado<String> {
    let texto = s.texto.trim();
    if texto.is_empty() || texto.chars().count() > 2_000 {
        return Err(Erro::invalido("Escreva em poucas palavras o que mudou."));
    }
    pronto(pasta).await?;
    if let Some(i) = impedimento(pasta).await? {
        return Err(Erro::conflito(i));
    }
    let mut lista = mudados(pasta).await?;
    if let Some(quais) = &s.caminhos {
        for q in quais {
            relativo(q)?;
        }
        lista.retain(|a| quais.contains(&a.caminho));
    }
    gravar(pasta, texto, &lista, s.assim_mesmo).await
}

/// `lista` vazia é recusada: não há versão sem mudança.
async fn gravar(
    pasta: &Path,
    texto: &str,
    lista: &[Mudou],
    assim_mesmo: bool,
) -> Resultado<String> {
    if lista.is_empty() {
        return Err(Erro::conflito("Nada mudou desde a última versão."));
    }
    let alertas: Vec<_> = lista
        .iter()
        .filter(|a| a.alerta.is_some())
        .map(|a| a.caminho.as_str())
        .collect();
    if !alertas.is_empty() && !assim_mesmo {
        return Err(Erro {
            codigo: "tem_segredo",
            ..Erro::conflito(format!(
                "Confira antes de salvar: {}. O que entra numa versão fica guardado no histórico.",
                alertas
                    .iter()
                    .take(8)
                    .copied()
                    .collect::<Vec<_>>()
                    .join(", ")
            ))
        });
    }
    // Pela entrada: a lista pode ser grande demais para a linha de comando.
    let caminhos = lista
        .iter()
        .map(|a| a.caminho.as_str())
        .collect::<Vec<_>>()
        .join("\0");
    let de = ["--pathspec-from-file=-", "--pathspec-file-nul"];
    exigir(
        pasta,
        &["add", "-A", "-f", de[0], de[1]],
        Some(caminhos.as_bytes()),
    )
    .await?;
    let mensagem = format!("--message={texto}");
    let mut args = Vec::new();
    // Sem nome configurado, o Git recusaria.
    if !rodar(pasta, &["config", "user.email"], None).await?.certo {
        args.extend([
            "-c",
            "user.name=Pocket Team",
            "-c",
            "user.email=equipe@localhost",
        ]);
    }
    args.extend([
        "commit",
        "-q",
        "--no-verify",
        "--no-gpg-sign",
        "--cleanup=whitespace",
        &mensagem,
        "--only",
        de[0],
        de[1],
    ]);
    exigir(pasta, &args, Some(caminhos.as_bytes())).await?;
    Ok(exigir(pasta, &["rev-parse", "HEAD"], None).await?.linha())
}

pub async fn versoes(pasta: &Path, pular: u32) -> Resultado<Value> {
    pronto(pasta).await?;
    if !tem_versoes(pasta).await? {
        return Ok(json!([]));
    }
    let s = exigir(
        pasta,
        &[
            "log",
            "-n50",
            &format!("--skip={pular}"),
            "--no-show-signature",
            "--format=%H%x1f%cI%x1f%an%x1f%s%x1f%b%x1e",
            "HEAD",
        ],
        None,
    )
    .await?;
    let texto = String::from_utf8_lossy(&s.texto);
    Ok(texto
        .split('\u{1e}')
        .filter_map(|l| {
            let mut c = l.trim_start_matches('\n').split('\u{1f}');
            Some(json!({"versao": c.next().filter(|h| !h.is_empty())?, "em": c.next()?, "autor": c.next()?,
                "titulo": c.next()?, "texto": c.next()?.trim()}))
        })
        .collect())
}

/// Aceita só o código completo de uma versão que existe.
async fn versao<'a>(pasta: &Path, v: &'a str) -> Resultado<&'a str> {
    let forma = matches!(v.len(), 40 | 64) && v.bytes().all(|b| b.is_ascii_hexdigit());
    if !forma
        || !rodar(pasta, &["cat-file", "-e", &format!("{v}^{{commit}}")], None)
            .await?
            .certo
    {
        return Err(Erro::nao_encontrado("Essa versão não existe."));
    }
    Ok(v)
}

/// Os arquivos que uma versão mudou em relação à anterior.
pub async fn ver_versao(pasta: &Path, v: &str) -> Resultado<Value> {
    pronto(pasta).await?;
    let v = versao(pasta, v).await?;
    let s = exigir(
        pasta,
        &[
            "diff-tree",
            "-r",
            "-z",
            "--root",
            "--no-commit-id",
            "--name-status",
            "--no-renames",
            "--no-ext-diff",
            "-m",
            "--first-parent",
            v,
        ],
        None,
    )
    .await?;
    let p = partes(&s.texto);
    Ok(p.as_chunks::<2>()
        .0
        .iter()
        .take(LISTA_MAXIMA)
        .map(|c| {
            let tipo = match c[0].as_str() {
                "A" => "novo",
                "D" => "apagado",
                _ => "mudado",
            };
            json!({"caminho": c[1], "tipo": tipo})
        })
        .collect())
}

async fn guardado(pasta: &Path, versao: &str, caminho: &str) -> Resultado<Option<Vec<u8>>> {
    let s = rodar(
        pasta,
        &["cat-file", "blob", &format!("{versao}:{caminho}")],
        None,
    )
    .await?;
    Ok(s.certo.then_some(s.texto))
}

/// Um arquivo linha a linha: numa versão antiga, ou o que está na pasta agora.
pub async fn arquivo(pasta: &Path, a: &VerArquivo) -> Resultado<Value> {
    pronto(pasta).await?;
    let c = relativo(&a.caminho)?;
    let (velho, novo) = if let Some(v) = &a.versao {
        let v = versao(pasta, v).await?;
        (
            guardado(pasta, &format!("{v}^"), c).await?,
            guardado(pasta, v, c).await?,
        )
    } else {
        let p = pasta.join(c);
        // Um atalho não pode mostrar algo de fora da pasta.
        if p.exists()
            && permissoes::resolver(&p).is_none_or(|r| !permissoes::dentro(&r, &[pasta.to_owned()]))
        {
            return Err(Erro::invalido("Este arquivo aponta para fora da pasta."));
        }
        (guardado(pasta, "HEAD", c).await?, desfazer::conteudo(&p)?)
    };
    tokio::task::spawn_blocking(move || desfazer::linhas(velho.as_deref(), novo.as_deref()))
        .await
        .map_err(Erro::interno)
}

async fn arquivos_de(pasta: &Path, versao: &str) -> Resultado<HashSet<String>> {
    let s = exigir(pasta, &["ls-tree", "-r", "-z", "--name-only", versao], None).await?;
    Ok(partes(&s.texto).into_iter().collect())
}

/// Deixa o projeto como naquela versão, em uma versão nova. Nada do histórico se perde,
/// e o que não estava salvo é salvo antes.
pub async fn voltar(pasta: &Path, v: &Voltar) -> Resultado<String> {
    pronto(pasta).await?;
    if let Some(i) = impedimento(pasta).await? {
        return Err(Erro::conflito(i));
    }
    let alvo = versao(pasta, &v.versao).await?;
    let titulo = exigir(
        pasta,
        &["log", "-n1", "--format=%s", "--no-show-signature", alvo],
        None,
    )
    .await?
    .linha();
    let titulo: String = titulo.chars().take(120).collect();
    let (atuais, antigos) = (
        arquivos_de(pasta, "HEAD").await?,
        arquivos_de(pasta, alvo).await?,
    );
    let soltos = mudados(pasta).await?;
    // Ignorados pelo Git não são salvos antes: não podem ser trocados calados.
    let bate = antigos.difference(&atuais).find(|c| {
        fs::symlink_metadata(pasta.join(c)).is_ok() && !soltos.iter().any(|s| s.caminho == **c)
    });
    if let Some(c) = bate {
        return Err(Erro::conflito(format!(
            "{c} existe na pasta e não está em nenhuma versão. Mova ou renomeie antes de voltar."
        )));
    }
    if !soltos.is_empty() {
        gravar(
            pasta,
            &format!("Antes de voltar para: {titulo}"),
            &soltos,
            v.assim_mesmo,
        )
        .await?;
    }
    if rodar(pasta, &["diff-tree", "--quiet", "HEAD", alvo], None)
        .await?
        .certo
    {
        return Err(Erro::conflito("O projeto já está igual a essa versão."));
    }
    let antes = exigir(pasta, &["rev-parse", "HEAD"], None).await?.linha();
    exigir(pasta, &["read-tree", "-m", "-u", "HEAD", alvo], None).await?;
    let mensagem = format!("--message=Voltou para: {titulo}");
    let mut args = Vec::new();
    if !rodar(pasta, &["config", "user.email"], None).await?.certo {
        args.extend([
            "-c",
            "user.name=Pocket Team",
            "-c",
            "user.email=equipe@localhost",
        ]);
    }
    args.extend(["commit", "-q", "--no-verify", "--no-gpg-sign", &mensagem]);
    if let Err(e) = exigir(pasta, &args, None).await {
        // Sem a versão nova, a pasta volta a como estava.
        exigir(pasta, &["read-tree", "-m", "-u", alvo, &antes], None).await?;
        return Err(e);
    }
    Ok(exigir(pasta, &["rev-parse", "HEAD"], None).await?.linha())
}
