//! A lixeira da sala: o que cai nela vai para a lixeira do sistema, de onde dá para
//! voltar. O programa nunca apaga de vez nem esvazia a lixeira.

use crate::{
    atualizacao, banco,
    erro::{Erro, Resultado},
    estante,
    motor::Motor,
    permissoes,
};
use rusqlite::{Connection, params};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{
    fs,
    path::{Path, PathBuf},
    process::Stdio,
    time::Duration,
};

const DE_UMA_VEZ: usize = 100;
/// Além da pasta pessoal, os discos que o usuário liga.
const DE_FORA: &[&str] = &["/run/media", "/media", "/mnt", "/tmp"];

#[derive(Serialize)]
pub struct Item {
    id: i64,
    nome: String,
    caminho: String,
    quem: String,
    voltou: bool,
    criado_em: String,
}

pub fn listar(con: &Connection) -> Resultado<Vec<Item>> {
    let mut c = con.prepare_cached("SELECT * FROM lixeira ORDER BY id DESC LIMIT 100")?;
    Ok(c.query_map([], |l| {
        Ok(Item {
            id: l.get("id")?,
            nome: l.get("nome")?,
            caminho: l.get("caminho")?,
            quem: l.get("quem")?,
            voltou: l.get("voltou")?,
            criado_em: l.get("criado_em")?,
        })
    })?
    .collect::<Result<_, _>>()?)
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Jogar {
    caminhos: Vec<String>,
}

/// Downloads, Documentos e as outras que o sistema cria.
fn pastas_do_usuario(casa: &Path) -> Vec<PathBuf> {
    let texto = fs::read_to_string(casa.join(".config/user-dirs.dirs")).unwrap_or_default();
    texto
        .lines()
        .filter(|l| l.starts_with("XDG_"))
        .filter_map(|l| {
            let v = l.split_once('=')?.1.trim().trim_matches('"');
            Some(casa.join(v.strip_prefix("$HOME/")?))
        })
        .collect()
}

/// Por que isto não pode ir para a lixeira daqui. `p` já é o endereço real.
fn recusa(p: &Path, salas: &[PathBuf], dados: &Path, casa: &Path) -> Option<&'static str> {
    let ampla = "É uma pasta importante demais para ir inteira. Escolha o que está dentro dela.";
    if casa.starts_with(p) || pastas_do_usuario(casa).iter().any(|d| d.starts_with(p)) {
        return Some(ampla);
    }
    let fechadas = permissoes::protegidas();
    let real = |f: &PathBuf| f.canonicalize().unwrap_or_else(|_| f.clone());
    if permissoes::dentro(p, &fechadas) || fechadas.iter().any(|f| real(f).starts_with(p)) {
        return Some("Ali há senhas, acessos ou o próprio programa.");
    }
    if salas.iter().any(|s| real(s).starts_with(p)) {
        return Some("É a pasta de uma sala. Tire a sala do programa antes.");
    }
    let dados = real(&dados.to_owned());
    if let Ok(r) = p.strip_prefix(&dados) {
        // Dentro da área de uma sala pode; a área em si e o resto dos dados, não.
        let partes: Vec<_> = r.components().collect();
        if partes.len() < 3 || !r.starts_with("areas") {
            return Some("Ali ficam os dados do próprio programa.");
        }
    }
    if let Some(r) = atualizacao::raiz()
        && (p.starts_with(&r) || r.starts_with(p))
    {
        return Some("Ali fica o próprio programa.");
    }
    if p.components().any(|c| c.as_os_str() == "Trash") {
        return Some("Isso já está na lixeira.");
    }
    let de_casa = p.strip_prefix(casa).ok();
    if de_casa.is_none() && !DE_FORA.iter().any(|f| p.starts_with(f)) {
        return Some("Isso é do sistema, e não da sua pasta pessoal.");
    }
    let oculta = de_casa.is_some_and(|r| {
        let mut c = r.components();
        c.next()
            .is_some_and(|c| c.as_os_str().to_string_lossy().starts_with('.'))
            && c.next().is_none()
    });
    if oculta && p.is_dir() {
        return Some("É a pasta de configurações de um programa.");
    }
    None
}

/// O item em si: um atalho vai para a lixeira, e não aquilo que ele aponta.
fn endereco(p: &Path) -> Option<PathBuf> {
    let pai = p
        .parent()
        .filter(|_| p.is_absolute())?
        .canonicalize()
        .ok()?;
    let r = pai.join(p.file_name()?);
    fs::symlink_metadata(&r).ok().map(|_| r)
}

fn salas(con: &Connection) -> Resultado<Vec<PathBuf>> {
    let mut c = con.prepare_cached(
        "SELECT pasta FROM projetos WHERE pasta IS NOT NULL UNION SELECT caminho FROM pastas",
    )?;
    Ok(c.query_map([], |l| l.get::<_, String>(0))?
        .map(|p| p.map(PathBuf::from))
        .collect::<Result<_, _>>()?)
}

fn do_sistema() -> PathBuf {
    std::env::var_os("XDG_DATA_HOME")
        .filter(|p| !p.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| {
            std::env::home_dir()
                .unwrap_or_default()
                .join(".local/share")
        })
        .join("Trash")
}

/// "%C3%A1" no arquivo da lixeira é "á" no nome.
fn sem_codigo(t: &str) -> Vec<u8> {
    let b = t.as_bytes();
    let (mut r, mut i) = (Vec::with_capacity(b.len()), 0);
    while i < b.len() {
        let par = b
            .get(i + 1..i + 3)
            .filter(|_| b[i] == b'%')
            .and_then(|h| std::str::from_utf8(h).ok())
            .and_then(|h| u8::from_str_radix(h, 16).ok());
        r.push(par.unwrap_or(b[i]));
        i += if par.is_some() { 3 } else { 1 };
    }
    r
}

/// O mais novo da lixeira que saiu de `caminho`: a ficha e o que foi guardado.
fn guardado(lixeira: &Path, caminho: &str) -> Option<(PathBuf, PathBuf)> {
    fs::read_dir(lixeira.join("info"))
        .ok()?
        .flatten()
        .filter_map(|i| {
            let ficha = i.path();
            let nome = ficha.file_name()?.to_str()?.strip_suffix(".trashinfo")?;
            let item = lixeira.join("files").join(nome);
            let texto = fs::read_to_string(&ficha).ok()?;
            let campo = |c: &str| texto.lines().find_map(|l| l.strip_prefix(c));
            if sem_codigo(campo("Path=")?) != caminho.as_bytes() {
                return None;
            }
            fs::symlink_metadata(&item).ok()?;
            let quando = campo("DeletionDate=").unwrap_or_default().to_owned();
            Some((quando, ficha, item))
        })
        .max()
        .map(|(_, f, i)| (f, i))
}

fn trazer(caminho: &str) -> Resultado<()> {
    let outro = || {
        Erro::conflito(
            "Não achei esse item na lixeira. Ela pode ter sido esvaziada, ou ele está na lixeira de outro disco.",
        )
    };
    let (ficha, item) = guardado(&do_sistema(), caminho).ok_or_else(outro)?;
    let destino = Path::new(caminho);
    if fs::symlink_metadata(destino).is_ok() {
        return Err(Erro::conflito(
            "Já existe outro arquivo com esse nome no lugar antigo.",
        ));
    }
    if !destino.parent().is_some_and(Path::is_dir) {
        return Err(Erro::conflito("A pasta de onde ele saiu não existe mais."));
    }
    fs::rename(&item, destino).map_err(|_| outro())?;
    let _ = fs::remove_file(ficha);
    Ok(())
}

impl Motor {
    /// Põe um item na lixeira do sistema. Se ela recusar, o item fica onde está.
    pub async fn jogar_um(&self, p: &Path, quem: &'static str) -> Resultado<()> {
        let real = endereco(p)
            .ok_or_else(|| Erro::nao_encontrado("Esse arquivo não está mais no lugar."))?;
        let das_salas = self.banco.usar(|c| salas(c)).await?;
        let casa = std::env::home_dir().unwrap_or_default();
        if let Some(motivo) = recusa(&real, &das_salas, self.dados(), &casa) {
            return Err(Erro::conflito(motivo));
        }
        let programa = std::env::var_os("EQUIPE_CLAUDIO_LIXEIRA").unwrap_or_else(|| "gio".into());
        let s = tokio::process::Command::new(programa)
            .arg("trash")
            .arg(&real)
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .kill_on_drop(true)
            .status();
        let certo = tokio::time::timeout(Duration::from_secs(60), s)
            .await
            .is_ok_and(|s| s.is_ok_and(|s| s.success()));
        if !certo || fs::symlink_metadata(&real).is_ok() {
            return Err(Erro::conflito(
                "A lixeira do sistema não aceitou. O arquivo continua no lugar.",
            ));
        }
        self.banco
            .usar(move |c| {
                c.execute(
                    "INSERT INTO lixeira (nome, caminho, quem) VALUES (?, ?, ?)",
                    params![
                        real.file_name().unwrap_or_default().to_string_lossy(),
                        real.to_string_lossy(),
                        quem
                    ],
                )?;
                Ok(())
            })
            .await
    }

    pub async fn jogar_fora(&self, j: Jogar) -> Resultado<Value> {
        if j.caminhos.is_empty() || j.caminhos.len() > DE_UMA_VEZ {
            return Err(Erro::invalido("Ponha de 1 a 100 itens por vez na lixeira."));
        }
        let (mut foram, mut ficaram) = (0, Vec::new());
        for c in &j.caminhos {
            match self.jogar_um(Path::new(c), "voce").await {
                Ok(()) => foram += 1,
                Err(e) => {
                    let nome = Path::new(c).file_name().unwrap_or_default();
                    ficaram.push(json!({"nome": nome.to_string_lossy(), "motivo": e.mensagem}));
                }
            }
        }
        self.mudou_a_lixeira();
        Ok(json!({"foram": foram, "ficaram": ficaram}))
    }

    fn mudou_a_lixeira(&self) {
        self.eventos.publicar(json!({"tipo": "lixeira"}));
    }

    pub async fn tirar_da_lixeira(&self, id: i64) -> Resultado<()> {
        self.banco
            .usar(move |c| {
                let (caminho, voltou): (String, bool) = c.query_row(
                    "SELECT caminho, voltou FROM lixeira WHERE id = ?",
                    [id],
                    |l| Ok((l.get(0)?, l.get(1)?)),
                )?;
                if voltou {
                    return Err(Erro::conflito("Esse já voltou para o lugar."));
                }
                trazer(&caminho)?;
                banco::removido(c.execute("UPDATE lixeira SET voltou = 1 WHERE id = ?", [id])?)
            })
            .await?;
        self.mudou_a_lixeira();
        Ok(())
    }
}

/// A janela da lixeira, no gerenciador de arquivos do usuário.
pub fn abrir() -> Resultado<()> {
    estante::abrir_endereco("trash:/")
}

#[cfg(test)]
mod testes {
    use super::*;
    use crate::leitor::Temporaria;

    #[test]
    fn nao_joga_fora_o_que_importa() {
        let t = Temporaria::nova().unwrap();
        let casa = t.0.canonicalize().unwrap();
        let dados = casa.join(".local/share/equipe-claudio");
        let sala = casa.join("projetos/loja");
        for p in [
            dados.join("areas/1/sub"),
            sala.join("src"),
            casa.join("Downloads/a"),
            casa.join(".config"),
        ] {
            fs::create_dir_all(p).unwrap();
        }
        fs::write(
            casa.join(".config/user-dirs.dirs"),
            "XDG_DOWNLOAD_DIR=\"$HOME/Downloads\"\n",
        )
        .unwrap();
        let salas = [sala.clone()];
        let r = |p: PathBuf| recusa(&p, &salas, &dados, &casa);
        for ruim in [
            casa.clone(),
            "/".into(),
            "/usr/bin/ls".into(),
            casa.join("Downloads"),
            casa.join(".config"),
            sala.clone(),
            casa.join("projetos"),
            dados.clone(),
            dados.join("areas/1"),
            dados.join("backups/x"),
            casa.join(".local/share/Trash/files/x"),
        ] {
            assert!(r(ruim.clone()).is_some(), "{ruim:?}");
        }
        for bom in [
            casa.join("Downloads/a"),
            sala.join("src"),
            dados.join("areas/1/sub"),
            casa.join("nota.txt"),
        ] {
            assert_eq!(r(bom.clone()), None, "{bom:?}");
        }
        let chave = std::env::home_dir().unwrap().join(".ssh/id_x");
        assert!(r(chave).is_some());
    }

    #[test]
    fn acha_o_mais_novo_com_acento() {
        let t = Temporaria::nova().unwrap();
        for p in ["info", "files"] {
            fs::create_dir(t.0.join(p)).unwrap();
        }
        for (n, dia) in [("a.txt", "2026-01-01"), ("a.2.txt", "2026-02-01")] {
            fs::write(t.0.join("files").join(n), n).unwrap();
            fs::write(
                t.0.join("info").join(format!("{n}.trashinfo")),
                format!(
                    "[Trash Info]\nPath=/x/caf%C3%A9 100%25.txt\nDeletionDate={dia}T10:00:00\n"
                ),
            )
            .unwrap();
        }
        let (_, item) = guardado(&t.0, "/x/café 100%.txt").unwrap();
        assert!(item.ends_with("a.2.txt"));
        assert!(guardado(&t.0, "/x/outro").is_none());
    }
}
