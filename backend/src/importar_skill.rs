//! Traz uma skill de fora: um `.md` solto, uma pasta ou um `.zip`/`.skill`.
//!
//! O que chega é dado de fora: só entram arquivos de texto, copiados para uma pasta à parte,
//! examinados ali e nunca executados. O original não é tocado.

use crate::{
    banco,
    detetive::{self, Veredito},
    erro::{Erro, Resultado},
    permissoes,
    skills::{self, Rascunho, Skill},
};
use axum::http::StatusCode;
use serde::{Deserialize, Serialize};
use std::{
    collections::BTreeMap,
    fs,
    io::Read,
    path::{Path, PathBuf},
};
use tokio::sync::Mutex;

const ARQUIVOS: usize = 200;
const UM_ARQUIVO: u64 = 1 << 20;
const TUDO: usize = 5 << 20;
const PACOTE: u64 = 50 << 20;
const FUNDO: usize = 6;
/// Só nestas pastas de dentro da de skills este módulo mexe sem perguntar.
const MEIO: &str = ".entrada-";
const DE_FORA: &[&str] = &["__MACOSX", "node_modules", "__pycache__"];

/// Uma por vez: o antivírus é pesado, e a limpeza do começo não pode tirar a pasta de outra.
static VEZ: Mutex<()> = Mutex::const_new(());

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Importar {
    caminho: String,
    /// A pessoa leu os motivos do detetive e quer mesmo assim.
    #[serde(default)]
    confirmado: bool,
    #[serde(default)]
    trocar: bool,
}

#[derive(Serialize)]
#[serde(tag = "tipo", rename_all = "snake_case")]
pub enum Chegada {
    /// Um `.md` solto: a pessoa confere antes de guardar.
    Rascunho { rascunho: Rascunho, aviso: String },
    Pronta {
        skill: Skill,
        /// O que não é texto e não entrou.
        ficaram: Vec<String>,
        aviso: String,
    },
}

struct Meio(PathBuf);

impl Drop for Meio {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

#[derive(Default)]
struct Conteudo {
    arquivos: BTreeMap<String, Vec<u8>>,
    ficaram: Vec<String>,
    soma: usize,
}

impl Conteudo {
    fn por(&mut self, nome: String, leitura: impl Read) -> Resultado<()> {
        let mut b = Vec::new();
        // Vale o que foi lido, e não o tamanho que o pacote diz ter.
        leitura
            .take(UM_ARQUIVO + 1)
            .read_to_end(&mut b)
            .map_err(|_| Erro::invalido(format!("Não deu para ler {nome}.")))?;
        self.soma += b.len();
        if self.arquivos.len() + self.ficaram.len() >= ARQUIVOS || self.soma > TUDO {
            return Err(Erro::invalido(
                "Essa skill é grande demais: vale até 200 arquivos e 5 MB. Escolha só o SKILL.md dela para trazer as instruções.",
            ));
        }
        if b.len() as u64 > UM_ARQUIVO || b.contains(&0) || std::str::from_utf8(&b).is_err() {
            self.ficaram.push(nome);
            return Ok(());
        }
        let principal = nome.eq_ignore_ascii_case("SKILL.md");
        let nome = if principal { "SKILL.md".into() } else { nome };
        if self.arquivos.insert(nome, b).is_some() {
            return Err(Erro::invalido(
                "Essa skill tem dois arquivos com o mesmo nome.",
            ));
        }
        Ok(())
    }
}

fn sem_skill() -> Erro {
    Erro::invalido(
        "Não achei um SKILL.md aí. Escolha a pasta da skill, o .zip dela ou um arquivo .md.",
    )
}

fn varias() -> Erro {
    Erro::invalido("Há mais de uma skill aí. Escolha a pasta de uma só.")
}

fn ignorado(nome: &str) -> bool {
    nome.starts_with('.') || DE_FORA.contains(&nome)
}

/// A pasta que tem o `SKILL.md`: a escolhida ou a única de dentro dela.
fn raiz_da_pasta(p: &Path) -> Resultado<PathBuf> {
    let tem = |p: &Path| {
        fs::read_dir(p)
            .into_iter()
            .flatten()
            .flatten()
            .any(|i| i.file_name().eq_ignore_ascii_case("SKILL.md"))
    };
    if tem(p) {
        return Ok(p.to_owned());
    }
    let mut dentro = fs::read_dir(p)?.flatten().filter(|i| {
        i.file_type().is_ok_and(|t| t.is_dir())
            && !ignorado(&i.file_name().to_string_lossy())
            && tem(&i.path())
    });
    let uma = dentro.next().ok_or_else(sem_skill)?;
    if dentro.next().is_some() {
        return Err(varias());
    }
    Ok(uma.path())
}

fn da_pasta(raiz: &Path) -> Resultado<Conteudo> {
    let mut c = Conteudo::default();
    let mut pastas = vec![(raiz.to_owned(), 0)];
    while let Some((pasta, nivel)) = pastas.pop() {
        for i in fs::read_dir(pasta)?.flatten() {
            let (t, p) = (i.file_type()?, i.path());
            if ignorado(&i.file_name().to_string_lossy()) {
                continue;
            }
            let dentro = p.strip_prefix(raiz).unwrap_or(&p);
            let Some(nome) = dentro.to_str().map(str::to_owned) else {
                continue;
            };
            // Atalhos ficam de fora: podem apontar para qualquer lugar do computador.
            if t.is_file() {
                c.por(nome, fs::File::open(p)?)?;
            } else if t.is_dir() && nivel < FUNDO {
                pastas.push((p, nivel + 1));
            } else {
                c.ficaram.push(nome);
            }
        }
    }
    Ok(c)
}

fn do_zip(p: &Path) -> Resultado<(Conteudo, String)> {
    let ruim = || Erro::invalido("Esse pacote está com defeito ou não é um .zip comum.");
    if fs::metadata(p)?.len() > PACOTE {
        return Err(Erro::invalido(
            "Esse pacote é grande demais para ser uma skill.",
        ));
    }
    let mut z = zip::ZipArchive::new(fs::File::open(p)?).map_err(|_| ruim())?;
    if z.len() > 5_000 {
        return Err(Erro::invalido(
            "Esse pacote tem arquivos demais para ser uma skill.",
        ));
    }
    let mut nomes = Vec::new();
    for i in 0..z.len() {
        let a = z.by_index_raw(i).map_err(|_| ruim())?;
        let nome = a.name().map_err(|_| ruim())?.replace('\\', "/");
        if a.encrypted() {
            return Err(Erro::invalido("Esse pacote está trancado com senha."));
        }
        if a.is_symlink() || nome.starts_with('/') || nome.split('/').any(|x| x == "..") {
            return Err(Erro::conflito(
                "Esse pacote tenta mexer em arquivos fora da pasta dele, e não entrou.",
            ));
        }
        if a.is_dir() || nome.ends_with('/') || nome.split('/').any(ignorado) {
            continue;
        }
        nomes.push((i, nome));
    }
    let raizes: Vec<&str> = nomes
        .iter()
        .filter_map(|(_, n)| {
            let (pasta, arquivo) = n.rsplit_once('/').unwrap_or(("", n));
            (arquivo.eq_ignore_ascii_case("SKILL.md") && !pasta.contains('/')).then_some(pasta)
        })
        .collect();
    let raiz = match raizes[..] {
        [] => return Err(sem_skill()),
        [r] => r.to_owned(),
        _ if raizes.contains(&"") => String::new(),
        _ => return Err(varias()),
    };
    let comeco = if raiz.is_empty() {
        String::new()
    } else {
        format!("{raiz}/")
    };
    let mut c = Conteudo::default();
    for (i, nome) in &nomes {
        let Some(dentro) = nome.strip_prefix(&comeco) else {
            continue;
        };
        if dentro.is_empty() || dentro.split('/').any(|x| x.is_empty() || x == ".") {
            return Err(ruim());
        }
        if dentro.split('/').count() > FUNDO + 1 {
            c.ficaram.push(dentro.to_owned());
            continue;
        }
        let a = z.by_index(*i).map_err(|_| ruim())?;
        c.por(dentro.to_owned(), a)?;
    }
    Ok((c, raiz))
}

struct Preparada {
    meio: Meio,
    arquivos: Vec<PathBuf>,
    ficaram: Vec<String>,
    /// Vale se o `SKILL.md` não disser o nome.
    reserva: String,
    solta: bool,
    /// Escolheu só o `SKILL.md` de uma pasta que tem mais coisas.
    tem_mais: bool,
}

/// A pasta do Claude Code é fechada por causa dos acessos dele, mas estas duas só têm skills.
fn aceitar(caminho: &str) -> Resultado<PathBuf> {
    let p = Path::new(caminho);
    let real = p
        .canonicalize()
        .ok()
        .filter(|_| p.is_absolute())
        .ok_or_else(|| Erro::invalido("Esse arquivo não foi encontrado."))?;
    let livres: Vec<PathBuf> = std::env::var_os("CLAUDE_CONFIG_DIR")
        .map(PathBuf::from)
        .into_iter()
        .chain(std::env::home_dir().map(|h| h.join(".claude")))
        .flat_map(|c| ["skills", "plugins"].map(|n| c.join(n)))
        .collect();
    if permissoes::protegida(&real) && !permissoes::dentro(&real, &livres) {
        return Err(Erro::invalido(
            "Essa pasta tem senhas ou acessos e não pode ser usada.",
        ));
    }
    Ok(real)
}

fn tem_vizinhos(p: &Path) -> bool {
    p.file_name()
        .is_some_and(|n| n.eq_ignore_ascii_case("SKILL.md"))
        && p.parent()
            .and_then(|d| fs::read_dir(d).ok())
            .into_iter()
            .flatten()
            .flatten()
            .any(|i| {
                !ignorado(&i.file_name().to_string_lossy())
                    && !i.file_name().eq_ignore_ascii_case("SKILL.md")
            })
}

fn preparar(caminho: &str) -> Resultado<Preparada> {
    let p = aceitar(caminho)?;
    let nome_de = |p: &Path| {
        p.file_stem()
            .unwrap_or_default()
            .to_string_lossy()
            .into_owned()
    };
    let mut solta = false;
    let mut tem_mais = false;
    let (mut c, reserva) = if p.is_dir() {
        let raiz = raiz_da_pasta(&p)?;
        let nome = raiz.file_name().unwrap_or_default().to_string_lossy();
        (da_pasta(&raiz)?, nome.into_owned())
    } else {
        let mut cabeca = [0; 4];
        let mut f = fs::File::open(&p)?;
        let n = f.read(&mut cabeca)?;
        if cabeca[..n].starts_with(b"PK\x03\x04") {
            let (c, raiz) = do_zip(&p)?;
            (c, if raiz.is_empty() { nome_de(&p) } else { raiz })
        } else {
            solta = true;
            tem_mais = tem_vizinhos(&p);
            let mut c = Conteudo::default();
            c.por("SKILL.md".into(), fs::File::open(&p)?)?;
            if c.arquivos.is_empty() {
                return Err(Erro::invalido(
                    "Esse arquivo não é de texto. Uma skill é um arquivo .md, uma pasta ou um .zip.",
                ));
            }
            (c, nome_de(&p))
        }
    };
    if !c.arquivos.contains_key("SKILL.md") {
        return Err(sem_skill());
    }
    let pasta = banco::pasta_padrao()?.join("skills");
    fs::create_dir_all(&pasta)?;
    // Sobras de uma queda de energia no meio de outra importação.
    for i in fs::read_dir(&pasta)?.flatten() {
        if i.file_name().to_string_lossy().starts_with(MEIO) {
            fs::remove_dir_all(i.path())?;
        }
    }
    let chave = crate::token::Token::gerar().map_err(Erro::interno)?;
    let meio = Meio(pasta.join(format!("{MEIO}{}", &chave.expor()[..12])));
    fs::create_dir(&meio.0)?;
    let mut arquivos = Vec::new();
    for (nome, b) in &c.arquivos {
        let alvo = meio.0.join(nome);
        if let Some(d) = alvo.parent() {
            fs::create_dir_all(d)?;
        }
        fs::write(&alvo, b.strip_prefix(b"\xef\xbb\xbf").unwrap_or(b))?;
        arquivos.push(alvo);
    }
    c.ficaram.sort();
    Ok(Preparada {
        meio,
        arquivos,
        ficaram: c.ficaram,
        reserva,
        solta,
        tem_mais,
    })
}

pub async fn importar(n: Importar) -> Resultado<Chegada> {
    let _vez = VEZ.lock().await;
    let caminho = n.caminho.clone();
    let p = tokio::task::spawn_blocking(move || preparar(&caminho))
        .await
        .map_err(Erro::interno)??;
    // Examina a cópia, que é o que vai ser usado.
    let e = detetive::examinar_agora(&p.meio.0, &p.arquivos).await?;
    let motivos = e.motivos.join(" ");
    let aviso = match e.veredito {
        Veredito::Perigoso => {
            return Err(Erro::conflito(format!(
                "O detetive não deixou entrar: {motivos}"
            )));
        }
        Veredito::Suspeito if !n.confirmado => {
            return Err(Erro::novo(
                StatusCode::CONFLICT,
                "skill_suspeita",
                format!("O detetive achou algo estranho: {motivos}"),
            ));
        }
        Veredito::SemExame => motivos,
        _ => String::new(),
    };
    tokio::task::spawn_blocking(move || {
        if p.solta {
            let texto = fs::read_to_string(p.meio.0.join("SKILL.md"))?;
            let mut rascunho = skills::rascunho(&texto);
            if rascunho.nome.is_empty() && !p.reserva.eq_ignore_ascii_case("SKILL") {
                rascunho.nome = p.reserva;
            }
            let mut aviso = aviso;
            if p.tem_mais {
                aviso += " A pasta dela tem outros arquivos, que não vieram. Para trazer tudo, escolha a pasta.";
            }
            let aviso = aviso.trim().to_owned();
            return Ok(Chegada::Rascunho { rascunho, aviso });
        }
        let skill = skills::receber(&p.meio.0, &p.reserva, n.trocar)?;
        Ok(Chegada::Pronta {
            skill,
            ficaram: p.ficaram,
            aviso,
        })
    })
    .await
    .map_err(Erro::interno)?
}
