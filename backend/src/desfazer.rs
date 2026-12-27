//! Voltar atrás no que os agentes mudaram em arquivos.
//!
//! Guarda uma cópia antes de cada `Write` ou `Edit` permitido e outra quando a
//! execução acaba. Só desfaz sozinho se o arquivo ainda estiver como o agente
//! deixou; se alguém mexeu depois, o usuário decide. O que foi mudado por
//! comandos fica de fora: não há como saber antes o que um comando vai tocar.

use crate::{
    banco::{self, AGORA},
    erro::{Erro, Resultado},
    permissoes,
};
use rusqlite::{Connection, OptionalExtension, Row, params};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{
    collections::HashMap,
    fs::{self, DirBuilder, OpenOptions},
    io::{self, Write},
    os::unix::fs::{DirBuilderExt, OpenOptionsExt, PermissionsExt},
    path::{Path, PathBuf},
};

const ARQUIVO_MAXIMO: u64 = 20 * 1024 * 1024;
const TUDO_MAXIMO: u64 = 1024 * 1024 * 1024;
const DIAS: i64 = 30;
/// Acima disto o antes e o depois não são comparados linha a linha.
const TEXTO_MAXIMO: usize = 400_000;
const LINHAS_MOSTRADAS: usize = 1_500;

#[derive(Serialize)]
pub struct Mudanca {
    id: i64,
    execucao_id: Option<i64>,
    pub projeto_id: i64,
    agente: Option<String>,
    missao_id: Option<i64>,
    caminho: String,
    novo: bool,
    #[serde(skip)]
    modo: u32,
    sem_copia: bool,
    mais: i64,
    menos: i64,
    desfeita: bool,
    criada_em: String,
    terminada_em: Option<String>,
}

const CONSULTA: &str = "SELECT m.*, a.nome AS agente, e.missao_id FROM mudancas m
    LEFT JOIN execucoes e ON e.id = m.execucao_id LEFT JOIN agentes a ON a.id = e.agente_id";

impl Mudanca {
    fn ler(l: &Row) -> rusqlite::Result<Self> {
        Ok(Self {
            id: l.get("id")?,
            execucao_id: l.get("execucao_id")?,
            projeto_id: l.get("projeto_id")?,
            agente: l.get("agente")?,
            missao_id: l.get("missao_id")?,
            caminho: l.get("caminho")?,
            novo: l.get("novo")?,
            modo: l.get("modo")?,
            sem_copia: l.get("sem_copia")?,
            mais: l.get("mais")?,
            menos: l.get("menos")?,
            desfeita: l.get("desfeita")?,
            criada_em: l.get("criada_em")?,
            terminada_em: l.get("terminada_em")?,
        })
    }

    fn antes(&self, copias: &Path) -> PathBuf {
        copias.join(format!("{}.antes", self.id))
    }

    fn depois(&self, copias: &Path) -> PathBuf {
        copias.join(format!("{}.depois", self.id))
    }
}

fn mudanca(con: &Connection, id: i64) -> Resultado<Mudanca> {
    Ok(con.query_row(&format!("{CONSULTA} WHERE m.id = ?"), [id], Mudanca::ler)?)
}

pub fn listar(con: &Connection, projeto_id: i64) -> Resultado<Vec<Mudanca>> {
    banco::projeto(con, projeto_id)?;
    let mut c = con.prepare_cached(&format!(
        "{CONSULTA} WHERE m.projeto_id = ? ORDER BY m.id DESC LIMIT 300"
    ))?;
    Ok(c.query_map([projeto_id], Mudanca::ler)?
        .collect::<Result<_, _>>()?)
}

/// O conteúdo, ou `None` se o arquivo não existe.
pub fn conteudo(p: &Path) -> io::Result<Option<Vec<u8>>> {
    match fs::read(p) {
        Ok(b) => Ok(Some(b)),
        Err(e) if e.kind() == io::ErrorKind::NotFound => Ok(None),
        Err(e) => Err(e),
    }
}

/// Grava ao lado e troca de uma vez: uma queda no meio não deixa meio arquivo.
pub fn gravar(p: &Path, dados: &[u8], modo: u32) -> io::Result<()> {
    let nome = p.file_name().unwrap_or_default().to_string_lossy();
    let temporario = p.with_file_name(format!(".{nome}.equipe-{}", std::process::id()));
    let r = (|| {
        let mut a = OpenOptions::new()
            .write(true)
            .create_new(true)
            .mode(0o600)
            .open(&temporario)?;
        a.write_all(dados)?;
        a.set_permissions(fs::Permissions::from_mode(modo))?;
        a.sync_all()?;
        fs::rename(&temporario, p)
    })();
    if r.is_err() {
        let _ = fs::remove_file(&temporario);
    }
    r
}

/// O agente acabou de receber permissão para mexer neste arquivo.
pub fn antes(con: &Connection, execucao: i64, caminho: &Path, copias: &Path) -> Resultado<()> {
    let texto = caminho.to_string_lossy();
    let aberta: Option<i64> = con
        .query_row(
            "UPDATE mudancas SET terminada_em = NULL WHERE execucao_id = ? AND caminho = ? RETURNING id",
            params![execucao, texto],
            |l| l.get(0),
        )
        .optional()?;
    // Vale o primeiro "antes" desta execução.
    if aberta.is_some() {
        return Ok(());
    }
    let meta = fs::metadata(caminho).ok();
    let grande = meta
        .as_ref()
        .is_some_and(|m| m.len() > ARQUIVO_MAXIMO || !m.is_file());
    let modo = meta
        .as_ref()
        .map_or(0o644, |m| m.permissions().mode() & 0o777);
    let id: i64 = con.query_row(
        "INSERT INTO mudancas (execucao_id, projeto_id, caminho, novo, modo, sem_copia)
         SELECT e.id, s.projeto_id, ?2, ?3, ?4, ?5 FROM execucoes e JOIN sessoes s ON s.id = e.sessao_id
         WHERE e.id = ?1 RETURNING id",
        params![execucao, texto, meta.is_none(), modo, grande],
        |l| l.get(0),
    )?;
    if meta.is_none() || grande {
        return Ok(());
    }
    DirBuilder::new()
        .recursive(true)
        .mode(0o700)
        .create(copias)?;
    let copia = conteudo(caminho)?.unwrap_or_default();
    gravar(&copias.join(format!("{id}.antes")), &copia, 0o600)?;
    Ok(())
}

/// A execução acabou: guarda como cada arquivo ficou. Devolve se algo mudou.
pub fn depois(con: &Connection, execucao: Option<i64>, copias: &Path) -> Resultado<bool> {
    let abertas = con
        .prepare_cached(&format!(
            "{CONSULTA} WHERE m.terminada_em IS NULL AND (?1 IS NULL OR m.execucao_id = ?1)"
        ))?
        .query_map([execucao], Mudanca::ler)?
        .collect::<Result<Vec<_>, _>>()?;
    for m in &abertas {
        let agora = Path::new(&m.caminho);
        let grande = fs::metadata(agora).is_ok_and(|d| d.len() > ARQUIVO_MAXIMO);
        if m.sem_copia || grande {
            con.execute(
                &format!("UPDATE mudancas SET sem_copia = 1, terminada_em = {AGORA} WHERE id = ?"),
                [m.id],
            )?;
            continue;
        }
        let velho = if m.novo {
            None
        } else {
            conteudo(&m.antes(copias))?
        };
        let novo = conteudo(agora)?;
        // Permitido, mas não aconteceu.
        if velho == novo {
            con.execute("DELETE FROM mudancas WHERE id = ?", [m.id])?;
            let _ = fs::remove_file(m.antes(copias));
            continue;
        }
        let (mais, menos) = contar(velho.as_deref(), novo.as_deref());
        if let Some(n) = novo {
            DirBuilder::new()
                .recursive(true)
                .mode(0o700)
                .create(copias)?;
            gravar(&m.depois(copias), &n, 0o600)?;
        }
        con.execute(
            &format!("UPDATE mudancas SET mais = ?, menos = ?, desfeita = 0, terminada_em = {AGORA} WHERE id = ?"),
            params![mais, menos, m.id],
        )?;
    }
    Ok(!abertas.is_empty())
}

/// Fecha o que uma queda deixou aberto e apaga as cópias velhas.
pub fn recuperar(con: &Connection, copias: &Path) -> Resultado<()> {
    depois(con, None, copias)?;
    con.execute(
        &format!(
            "DELETE FROM mudancas WHERE criada_em < strftime({}, 'now', '-{DIAS} days')",
            banco::FORMATO
        ),
        [],
    )?;
    let ids = con
        .prepare("SELECT id FROM mudancas ORDER BY id DESC")?
        .query_map([], |l| l.get::<_, i64>(0))?
        .collect::<Result<Vec<_>, _>>()?;
    let mut tamanhos: HashMap<i64, u64> = HashMap::new();
    for item in fs::read_dir(copias).into_iter().flatten().flatten() {
        let nome = item.file_name().to_string_lossy().into_owned();
        let Some(id) = nome.split('.').next().and_then(|n| n.parse::<i64>().ok()) else {
            continue;
        };
        if ids.binary_search_by(|i| id.cmp(i)).is_ok() {
            *tamanhos.entry(id).or_default() += item.metadata().map_or(0, |m| m.len());
        } else {
            let _ = fs::remove_file(item.path());
        }
    }
    let mut soma = 0;
    for id in ids {
        soma += tamanhos.get(&id).copied().unwrap_or(0);
        if soma > TUDO_MAXIMO {
            con.execute("DELETE FROM mudancas WHERE id = ?", [id])?;
            for fim in ["antes", "depois"] {
                let _ = fs::remove_file(copias.join(format!("{id}.{fim}")));
            }
        }
    }
    Ok(())
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Voltar {
    ids: Vec<i64>,
    /// Desfazer o desfeito.
    #[serde(default)]
    refazer: bool,
    /// Mesmo que o arquivo tenha mudado depois.
    #[serde(default)]
    forcar: bool,
}

/// Desfaz ou refaz. Confere tudo antes de tocar no primeiro arquivo.
pub fn voltar(con: &Connection, v: &Voltar, copias: &Path) -> Resultado<Vec<i64>> {
    let mut lista = v
        .ids
        .iter()
        .map(|id| mudanca(con, *id))
        .collect::<Resultado<Vec<_>>>()?;
    lista.retain(|m| m.desfeita == v.refazer);
    // O que veio por último sai primeiro.
    lista.sort_by_key(|m| if v.refazer { m.id } else { -m.id });
    let mut salas = Vec::new();
    // Como cada arquivo estará quando chegar a vez dele.
    let mut atuais: HashMap<&str, Option<Vec<u8>>> = HashMap::new();
    let mut passos = Vec::new();
    let mut mudaram: Vec<&str> = Vec::new();
    for m in &lista {
        let p = Path::new(&m.caminho);
        if m.sem_copia {
            return Err(Erro::conflito(format!(
                "{} é grande demais e não tem cópia para voltar.",
                m.caminho
            )));
        }
        let rodando: bool = con.query_row(
            "SELECT EXISTS (SELECT 1 FROM execucoes e JOIN sessoes s ON s.id = e.sessao_id
               WHERE s.projeto_id = ? AND e.estado = 'rodando')",
            [m.projeto_id],
            |l| l.get(0),
        )?;
        if rodando || m.terminada_em.is_none() {
            return Err(Erro::conflito(
                "A equipe está trabalhando nesta sala. Espere terminar ou pare todos.",
            ));
        }
        // Um atalho posto no caminho depois não pode levar a outro lugar.
        if permissoes::protegida(p) || permissoes::resolver(p).as_deref() != Some(p) {
            return Err(Erro::conflito(format!("{} mudou de lugar.", m.caminho)));
        }
        let velho = if m.novo {
            None
        } else {
            conteudo(&m.antes(copias))?
        };
        if !m.novo && velho.is_none() {
            return Err(Erro::conflito(format!("A cópia de {} sumiu.", m.caminho)));
        }
        let novo = conteudo(&m.depois(copias))?;
        let (daqui, para) = if v.refazer {
            (velho, novo)
        } else {
            (novo, velho)
        };
        let atual = match atuais.remove(m.caminho.as_str()) {
            Some(a) => a,
            None => conteudo(p)?,
        };
        if atual != daqui && !mudaram.contains(&m.caminho.as_str()) {
            mudaram.push(&m.caminho);
        }
        atuais.insert(&m.caminho, para.clone());
        passos.push((m, atual, para));
        if !salas.contains(&m.projeto_id) {
            salas.push(m.projeto_id);
        }
    }
    if !mudaram.is_empty() && !v.forcar {
        return Err(Erro {
            codigo: "mudou_depois",
            ..Erro::conflito(format!(
                "Mudou depois do agente: {}. Voltar atrás apaga também essas mudanças.",
                mudaram.join(", ")
            ))
        });
    }
    for (m, atual, para) in passos {
        let p = Path::new(&m.caminho);
        // Guarda o que está saindo, para o caminho de volta trazer exatamente isso.
        if !v.refazer {
            match &atual {
                Some(a) => gravar(&m.depois(copias), a, 0o600)?,
                None => {
                    let _ = fs::remove_file(m.depois(copias));
                }
            }
        }
        match para {
            Some(c) => {
                if let Some(pai) = p.parent() {
                    fs::create_dir_all(pai)?;
                }
                gravar(p, &c, m.modo)?;
            }
            None if atual.is_some() => fs::remove_file(p)?,
            None => {}
        }
        con.execute(
            "UPDATE mudancas SET desfeita = ? WHERE id = ?",
            params![!v.refazer, m.id],
        )?;
    }
    Ok(salas)
}

/// O antes e o depois, linha a linha.
pub fn ver(con: &Connection, id: i64, copias: &Path) -> Resultado<Value> {
    let m = mudanca(con, id)?;
    let velho = if m.novo {
        None
    } else {
        conteudo(&m.antes(copias))?
    };
    let novo = if m.terminada_em.is_some() {
        conteudo(&m.depois(copias))?
    } else {
        conteudo(Path::new(&m.caminho))?
    };
    let mut v = serde_json::to_value(&m).map_err(Erro::interno)?;
    let l = if m.sem_copia {
        json!({"linhas": null, "cortou": false})
    } else {
        linhas(velho.as_deref(), novo.as_deref())
    };
    v["linhas"] = l["linhas"].clone();
    v["cortou"] = l["cortou"].clone();
    Ok(v)
}

/// `linhas` é nulo quando não é texto ou é grande demais para comparar.
pub fn linhas(velho: Option<&[u8]>, novo: Option<&[u8]>) -> Value {
    let linhas = match (texto(velho), texto(novo)) {
        (Some(a), Some(b)) => Some(resumir(&comparar(a, b))),
        _ => None,
    };
    let cortou = linhas.as_ref().is_some_and(|l| l.len() > LINHAS_MOSTRADAS);
    let linhas = linhas.map(|mut l| {
        l.truncate(LINHAS_MOSTRADAS);
        l
    });
    json!({"linhas": linhas, "cortou": cortou})
}

fn texto(b: Option<&[u8]>) -> Option<&str> {
    let t = std::str::from_utf8(b.unwrap_or_default()).ok()?;
    (t.len() <= TEXTO_MAXIMO && !t.contains('\0')).then_some(t)
}

pub fn contar(velho: Option<&[u8]>, novo: Option<&[u8]>) -> (i64, i64) {
    let (Some(a), Some(b)) = (texto(velho), texto(novo)) else {
        return (0, 0);
    };
    let l = comparar(a, b);
    let n = |s| l.iter().filter(|x| x.0 == s).count() as i64;
    (n('+'), n('-'))
}

/// '+' entrou, '-' saiu, ' ' ficou.
fn comparar<'a>(velho: &'a str, novo: &'a str) -> Vec<(char, &'a str)> {
    let (a, b): (Vec<_>, Vec<_>) = (velho.lines().collect(), novo.lines().collect());
    let inicio = a.iter().zip(&b).take_while(|(x, y)| x == y).count();
    let fim = a[inicio..]
        .iter()
        .rev()
        .zip(b[inicio..].iter().rev())
        .take_while(|(x, y)| x == y)
        .count();
    let (ma, mb) = (&a[inicio..a.len() - fim], &b[inicio..b.len() - fim]);
    let mut r: Vec<_> = a[..inicio].iter().map(|l| (' ', *l)).collect();
    if ma.len() * mb.len() > 4_000_000 {
        // Grande demais para alinhar: sai tudo, entra tudo.
        r.extend(ma.iter().map(|l| ('-', *l)));
        r.extend(mb.iter().map(|l| ('+', *l)));
    } else {
        // Maior sequência em comum, de trás para a frente.
        let w = mb.len() + 1;
        let mut t = vec![0_u32; (ma.len() + 1) * w];
        for i in (0..ma.len()).rev() {
            for j in (0..mb.len()).rev() {
                t[i * w + j] = if ma[i] == mb[j] {
                    t[(i + 1) * w + j + 1] + 1
                } else {
                    t[(i + 1) * w + j].max(t[i * w + j + 1])
                };
            }
        }
        let (mut i, mut j) = (0, 0);
        while i < ma.len() || j < mb.len() {
            if i < ma.len() && j < mb.len() && ma[i] == mb[j] {
                r.push((' ', ma[i]));
                (i, j) = (i + 1, j + 1);
            } else if j == mb.len() || (i < ma.len() && t[(i + 1) * w + j] >= t[i * w + j + 1]) {
                r.push(('-', ma[i]));
                i += 1;
            } else {
                r.push(('+', mb[j]));
                j += 1;
            }
        }
    }
    r.extend(a[a.len() - fim..].iter().map(|l| (' ', *l)));
    r
}

/// Só as mudanças e três linhas em volta; "…" no lugar do que foi pulado.
fn resumir(l: &[(char, &str)]) -> Vec<(char, String)> {
    let perto = |i: usize| {
        l[i.saturating_sub(3)..(i + 4).min(l.len())]
            .iter()
            .any(|x| x.0 != ' ')
    };
    let mut r: Vec<(char, String)> = Vec::new();
    for (i, (s, t)) in l.iter().enumerate() {
        if perto(i) {
            r.push((*s, t.chars().take(500).collect()));
        } else if r.last().is_none_or(|u| u.0 != '…') {
            r.push(('…', String::new()));
        }
    }
    r
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn compara_linha_a_linha() {
        let r = comparar("a\nb\nc\nd", "a\nx\nc\nd\ne");
        let s: String = r.iter().map(|x| x.0).collect();
        assert_eq!(s, " -+  +");
        assert_eq!(comparar("", "a\nb").len(), 2);
        assert!(comparar("a", "a").iter().all(|x| x.0 == ' '));
        let longo: String = (0..50).map(|i| format!("{i}\n")).collect();
        let mudado = longo.replace("25\n", "vinte e cinco\n");
        let r = resumir(&comparar(&longo, &mudado));
        assert_eq!(r.len(), 10);
        assert_eq!((r[0].0, r[9].0), ('…', '…'));
    }
}
