//! Skills nos agentes: instruções prontas para um tipo de trabalho.
//!
//! O agente recebe só o nome e a descrição; o texto inteiro ele lê quando precisa, com
//! `ler_skill`. Valem as do Claude Code e as criadas aqui, e só com modelos do Claude.

use crate::{
    banco,
    erro::{Erro, Resultado},
    provedor,
};
use axum::http::StatusCode;
use rusqlite::{Connection, OptionalExtension, params};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{
    fs,
    path::{Path, PathBuf},
};

pub const FERRAMENTA: &str = "ler_skill";
/// Cada uma gasta um pouco em todo pedido, só com a descrição.
const POR_AGENTE: usize = 8;
const LETRAS_MAXIMO: usize = 60_000;
const DESCRICAO_MAXIMA: usize = 600;

#[derive(Clone, Serialize)]
pub struct Skill {
    /// O nome da pasta.
    pub id: String,
    pub nome: String,
    pub descricao: String,
    /// Criada aqui: pode ser mudada e apagada.
    pub daqui: bool,
    #[serde(skip)]
    pasta: PathBuf,
}

fn raizes() -> Vec<(PathBuf, bool)> {
    let claude = std::env::var_os("EQUIPE_CLAUDIO_SKILLS")
        .map(PathBuf::from)
        .or_else(|| std::env::home_dir().map(|h| h.join(".claude/skills")));
    let daqui = banco::pasta_padrao().ok().map(|p| p.join("skills"));
    daqui
        .map(|p| (p, true))
        .into_iter()
        .chain(claude.map(|p| (p, false)))
        .collect()
}

/// O valor de um campo do cabeçalho, também quando ocupa várias linhas.
fn campo(cabecalho: &str, nome: &str) -> String {
    let mut linhas = cabecalho
        .lines()
        .skip_while(|l| l.split_once(':').is_none_or(|(c, _)| c != nome));
    let Some(primeira) = linhas.next() else {
        return String::new();
    };
    let valor = primeira[nome.len() + 1..].trim();
    let mut partes = Vec::new();
    if !matches!(valor, "" | ">" | "|" | ">-" | "|-") {
        partes.push(valor.trim_matches(['"', '\'']));
    }
    partes.extend(
        linhas
            .take_while(|l| l.starts_with([' ', '\t']))
            .map(str::trim),
    );
    partes.join(" ")
}

/// O cabeçalho e o resto.
fn partes(texto: &str) -> (&str, &str) {
    texto
        .strip_prefix("---")
        .and_then(|t| t.split_once("\n---"))
        .map_or(("", texto), |(c, r)| {
            (c, r.split_once('\n').map_or("", |(_, r)| r))
        })
}

fn ler(pasta: &Path, daqui: bool) -> Option<Skill> {
    let id = pasta.file_name()?.to_str()?.to_owned();
    if id.starts_with('.') {
        return None;
    }
    let pasta = pasta.canonicalize().ok()?;
    let texto = fs::read_to_string(pasta.join("SKILL.md")).ok()?;
    let (cabecalho, _) = partes(&texto);
    let nome = campo(cabecalho, "name");
    Some(Skill {
        nome: if nome.is_empty() { id.clone() } else { nome },
        descricao: campo(cabecalho, "description")
            .chars()
            .take(DESCRICAO_MAXIMA)
            .collect(),
        id,
        daqui,
        pasta,
    })
}

#[derive(Serialize, Default)]
pub struct Rascunho {
    pub nome: String,
    pub descricao: String,
    pub texto: String,
    /// O arquivo inteiro, para salvar.
    pub md: String,
}

/// Separa um `.md` em nome, quando usar e instruções, para a pessoa conferir.
pub fn rascunho(texto: &str) -> Rascunho {
    let texto = texto.replace("\r\n", "\n");
    let mut t = texto.trim_start_matches('\u{feff}').trim();
    // Uma IA costuma cumprimentar antes e pôr o arquivo dentro de uma caixa de código.
    if !t.starts_with("---")
        && let Some(i) = t.find("---\nname:")
    {
        let caixa = t[..i].trim_end_matches(' ').ends_with('\n')
            && t[..i]
                .lines()
                .last()
                .is_some_and(|l| l.trim().starts_with("```"));
        t = &t[i..];
        if caixa && let Some(f) = t.rfind("\n```") {
            t = &t[..f];
        }
    }
    let (c, resto) = partes(t);
    let nome = campo(c, "name");
    let descricao: String = campo(c, "description")
        .chars()
        .take(DESCRICAO_MAXIMA)
        .collect();
    Rascunho {
        md: montar(&nome, &descricao, resto),
        nome,
        descricao,
        texto: resto.trim().to_owned(),
    }
}

/// Todas as que existem. Se duas têm a mesma pasta, vale a criada aqui.
pub fn listar() -> Vec<Skill> {
    let mut l: Vec<Skill> = Vec::new();
    for (raiz, daqui) in raizes() {
        for p in fs::read_dir(raiz).into_iter().flatten().flatten() {
            if let Some(s) = ler(&p.path(), daqui)
                && !l.iter().any(|o| o.id == s.id)
            {
                l.push(s);
            }
        }
    }
    l.sort_by_key(|s| s.nome.to_lowercase());
    l
}

pub fn do_agente(con: &Connection, agente: i64) -> Resultado<Vec<String>> {
    let mut c =
        con.prepare_cached("SELECT skill FROM agente_skills WHERE agente_id = ? ORDER BY skill")?;
    Ok(c.query_map([agente], |l| l.get(0))?
        .collect::<Result<_, _>>()?)
}

fn desativadas(con: &Connection) -> Resultado<Vec<String>> {
    let mut c = con.prepare_cached("SELECT skill FROM skills_desativadas")?;
    Ok(c.query_map([], |l| l.get(0))?.collect::<Result<_, _>>()?)
}

/// Todas, com quem usa cada uma em todas as salas.
pub fn painel(con: &Connection) -> Resultado<Vec<Value>> {
    let paradas = desativadas(con)?;
    let mut c = con.prepare_cached(
        "SELECT s.skill, a.id, a.nome, a.projeto_id, p.nome, a.modelo FROM agente_skills s
         JOIN agentes a ON a.id = s.agente_id JOIN projetos p ON p.id = a.projeto_id ORDER BY a.id",
    )?;
    let usos = c
        .query_map([], |l| {
            let (skill, id, nome): (String, i64, String) = (l.get(0)?, l.get(1)?, l.get(2)?);
            let (projeto, sala, modelo): (i64, String, String) = (l.get(3)?, l.get(4)?, l.get(5)?);
            // Quem trocou o Claude por outra IA continua marcado, mas não usa.
            let usa = provedor::claude(&modelo);
            Ok((
                skill,
                json!({"id": id, "nome": nome, "projeto_id": projeto, "sala": sala, "usa": usa}),
            ))
        })?
        .collect::<Result<Vec<_>, _>>()?;
    Ok(listar()
        .into_iter()
        .map(|s| {
            let quem: Vec<&Value> = usos
                .iter()
                .filter(|(k, _)| *k == s.id)
                .map(|(_, a)| a)
                .collect();
            json!({"id": s.id, "nome": s.nome, "descricao": s.descricao, "daqui": s.daqui,
                "ativa": !paradas.contains(&s.id), "agentes": quem})
        })
        .collect())
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Ativar {
    ativa: bool,
}

/// Desativada, ela não vale para ninguém, mas as ligações ficam.
pub fn ativar(con: &Connection, id: &str, n: &Ativar) -> Resultado<()> {
    if !listar().iter().any(|s| s.id == id) {
        return Err(Erro::nao_encontrado("Essa skill não existe mais."));
    }
    con.execute(
        if n.ativa {
            "DELETE FROM skills_desativadas WHERE skill = ?"
        } else {
            "INSERT OR IGNORE INTO skills_desativadas VALUES (?)"
        },
        [id],
    )?;
    Ok(())
}

fn so_claude(con: &Connection, agente: i64) -> Resultado<String> {
    let (nome, modelo) = con
        .query_row(
            "SELECT nome, modelo FROM agentes WHERE id = ?",
            [agente],
            |l| Ok((l.get::<_, String>(0)?, l.get::<_, String>(1)?)),
        )
        .optional()?
        .ok_or_else(|| Erro::nao_encontrado("Esse agente não existe."))?;
    if !provedor::claude(&modelo) {
        return Err(Erro::conflito(format!(
            "{nome} não usa o Claude, e só agentes do Claude usam skills."
        )));
    }
    Ok(nome)
}

/// Põe ou tira um agente de uma skill, sem mexer nas outras dele.
pub fn por(con: &mut Connection, id: &str, agente: i64, sim: bool) -> Resultado<()> {
    if !sim {
        con.execute(
            "DELETE FROM agente_skills WHERE agente_id = ? AND skill = ?",
            params![agente, id],
        )?;
        return Ok(());
    }
    if !listar().iter().any(|s| s.id == id) {
        return Err(Erro::nao_encontrado("Essa skill não existe mais."));
    }
    let tx = con.transaction()?;
    let nome = so_claude(&tx, agente)?;
    let tem = do_agente(&tx, agente)?;
    // As desativadas também contam: elas podem voltar.
    if tem.len() >= POR_AGENTE && !tem.iter().any(|s| s == id) {
        return Err(Erro::invalido(format!(
            "{nome} já tem {POR_AGENTE} skills, que é o máximo. Tire uma antes."
        )));
    }
    tx.execute(
        "INSERT OR IGNORE INTO agente_skills VALUES (?, ?)",
        params![agente, id],
    )?;
    tx.commit()?;
    Ok(())
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Ligar {
    skills: Vec<String>,
}

pub fn ligar(con: &mut Connection, agente: i64, n: &Ligar) -> Resultado<Vec<String>> {
    if n.skills.len() > POR_AGENTE {
        return Err(Erro::invalido(format!(
            "Cada agente usa até {POR_AGENTE} skills."
        )));
    }
    let existem = listar();
    let tx = con.transaction()?;
    let antes = do_agente(&tx, agente)?;
    // Uma que sumiu do computador pode continuar marcada, mas não ser marcada agora.
    if n.skills
        .iter()
        .any(|s| !existem.iter().any(|e| e.id == *s) && !antes.contains(s))
    {
        return Err(Erro::nao_encontrado("Essa skill não existe mais."));
    }
    let existe: bool = tx.query_row(
        "SELECT EXISTS (SELECT 1 FROM agentes WHERE id = ?)",
        [agente],
        |l| l.get(0),
    )?;
    if !existe {
        return Err(Erro::nao_encontrado("Esse agente não existe."));
    }
    if n.skills.iter().any(|s| !antes.contains(s)) {
        so_claude(&tx, agente)?;
    }
    tx.execute("DELETE FROM agente_skills WHERE agente_id = ?", [agente])?;
    for s in &n.skills {
        tx.execute(
            "INSERT OR IGNORE INTO agente_skills VALUES (?, ?)",
            params![agente, s],
        )?;
    }
    let agora = do_agente(&tx, agente)?;
    tx.commit()?;
    Ok(agora)
}

fn ligadas(con: &Connection, agente: i64) -> Resultado<Vec<Skill>> {
    let ids = do_agente(con, agente)?;
    if ids.is_empty() {
        return Ok(Vec::new());
    }
    let paradas = desativadas(con)?;
    Ok(listar()
        .into_iter()
        .filter(|s| ids.contains(&s.id) && !paradas.contains(&s.id))
        .collect())
}

/// Somado às instruções do agente.
pub fn contexto(con: &Connection, agente: i64) -> Resultado<String> {
    let l = ligadas(con, agente)?;
    if l.is_empty() {
        return Ok(String::new());
    }
    let mut t = format!(
        "\n\nVocê tem estas skills, escolhidas pelo usuário. Quando o pedido for do assunto de uma \
         delas, leia primeiro com `{FERRAMENTA}` e siga o que ela diz. Fora do assunto, não leia: gasta à toa."
    );
    for s in l {
        t += &format!("\n- {}: {}", s.id, s.descricao);
    }
    Ok(t)
}

fn agente_da(con: &Connection, execucao: i64) -> Resultado<Option<i64>> {
    let e = banco::execucao(con, execucao)?;
    Ok(e.agente_id.filter(|_| provedor::claude(&e.modelo)))
}

pub fn ferramenta(con: &Connection, execucao: i64) -> Resultado<Option<Value>> {
    let Some(a) = agente_da(con, execucao)? else {
        return Ok(None);
    };
    if ligadas(con, a)?.is_empty() {
        return Ok(None);
    }
    Ok(Some(json!({"name": FERRAMENTA,
        "description": "Lê uma das suas skills. Sem `arquivo`, devolve as instruções dela e a lista dos outros arquivos.",
        "inputSchema": {"type": "object", "properties": {"skill": {"type": "string"},
            "arquivo": {"type": "string", "description": "Caminho dentro da skill, como references/exemplo.md"}},
            "required": ["skill"], "additionalProperties": false}})))
}

fn arquivos(raiz: &Path, pasta: &Path, l: &mut Vec<String>, fundo: u8) {
    let mut itens: Vec<_> = fs::read_dir(pasta)
        .into_iter()
        .flatten()
        .flatten()
        .collect();
    itens.sort_by_key(|p| p.file_name());
    for p in itens {
        if l.len() >= 80 || p.file_name().to_string_lossy().starts_with('.') {
            continue;
        }
        match p.file_type() {
            Ok(t) if t.is_dir() && fundo > 0 => arquivos(raiz, &p.path(), l, fundo - 1),
            Ok(t) if t.is_file() => l.extend(
                p.path()
                    .strip_prefix(raiz)
                    .ok()
                    .map(|c| c.display().to_string())
                    .filter(|c| c != "SKILL.md"),
            ),
            _ => {}
        }
    }
}

pub fn usar(con: &Connection, execucao: i64, a: &Value) -> Resultado<String> {
    let id = a["skill"].as_str().unwrap_or_default();
    let agente = agente_da(con, execucao)?
        .ok_or_else(|| Erro::conflito("As skills são só para quem usa o Claude."))?;
    let s = ligadas(con, agente)?
        .into_iter()
        .find(|s| s.id == id)
        .ok_or_else(|| Erro::nao_encontrado("Você não tem essa skill."))?;
    let pedido = a["arquivo"].as_str().unwrap_or("SKILL.md");
    let fora = || Erro::invalido("Esse arquivo não faz parte da skill.");
    let arquivo = s.pasta.join(pedido).canonicalize().map_err(|_| fora())?;
    let dentro = arquivo.strip_prefix(&s.pasta).map_err(|_| fora())?;
    // Nem links para fora, nem arquivos escondidos, como um `.env`.
    if dentro
        .components()
        .any(|c| c.as_os_str().to_string_lossy().starts_with('.'))
    {
        return Err(fora());
    }
    let texto =
        fs::read_to_string(&arquivo).map_err(|_| Erro::invalido("Esse arquivo não é de texto."))?;
    let mut t: String = texto.chars().take(LETRAS_MAXIMO).collect();
    if t.len() < texto.len() {
        t += "\n[cortado]";
    }
    if pedido == "SKILL.md" {
        let mut l = Vec::new();
        arquivos(&s.pasta, &s.pasta, &mut l, 3);
        if !l.is_empty() {
            t += &format!("\n\nOutros arquivos desta skill:\n- {}", l.join("\n- "));
        }
    }
    Ok(t)
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Nova {
    nome: String,
    descricao: String,
    texto: String,
    /// Pode ficar no lugar de outra com o mesmo nome.
    #[serde(default)]
    trocar: bool,
}

/// O nome da pasta: sem acentos, espaços nem sinais.
fn id_de(nome: &str) -> String {
    let id: String = nome
        .to_lowercase()
        .chars()
        .map(|c| match c {
            'á' | 'à' | 'ã' | 'â' => 'a',
            'é' | 'ê' => 'e',
            'í' => 'i',
            'ó' | 'õ' | 'ô' => 'o',
            'ú' => 'u',
            'ç' => 'c',
            c if c.is_ascii_alphanumeric() => c,
            _ => '-',
        })
        .collect();
    id.split('-')
        .filter(|p| !p.is_empty())
        .collect::<Vec<_>>()
        .join("-")
}

/// Põe a pasta pronta no lugar dela. Não mexe nas do Claude Code.
fn instalar(meio: &Path, id: &str, trocar: bool) -> Resultado<Skill> {
    let raiz = banco::pasta_padrao()?.join("skills");
    match listar().into_iter().find(|s| s.id == id) {
        Some(s) if !s.daqui => {
            return Err(Erro::conflito(format!(
                "\"{}\" já está nas suas skills do Claude Code e já aparece na lista. Para ter outra, mude o nome.",
                s.nome
            )));
        }
        Some(s) if !trocar => {
            return Err(Erro::novo(
                StatusCode::CONFLICT,
                "skill_existe",
                format!("Já existe uma skill chamada \"{}\".", s.nome),
            ));
        }
        _ => {}
    }
    let (alvo, velha) = (raiz.join(id), raiz.join(format!(".velha-{id}")));
    let _ = fs::remove_dir_all(&velha);
    let tinha = alvo.exists();
    if tinha {
        fs::rename(&alvo, &velha)?;
    }
    if let Err(e) = fs::rename(meio, &alvo) {
        if tinha {
            let _ = fs::rename(&velha, &alvo);
        }
        return Err(e.into());
    }
    let _ = fs::remove_dir_all(&velha);
    ler(&alvo, true).ok_or_else(|| Erro::interno("skill não gravada"))
}

/// Uma skill que veio pronta, já examinada. `reserva`: o nome, se ela não disser.
pub fn receber(meio: &Path, reserva: &str, trocar: bool) -> Resultado<Skill> {
    let texto = fs::read_to_string(meio.join("SKILL.md"))?;
    let (c, resto) = partes(&texto);
    if campo(c, "description").is_empty() {
        return Err(Erro::invalido(
            "Essa skill não diz quando deve ser usada. Escolha só o arquivo SKILL.md dela para completar aqui.",
        ));
    }
    if resto.trim().is_empty() {
        return Err(Erro::invalido("Essa skill está sem instruções."));
    }
    let id = [campo(c, "name").as_str(), reserva]
        .into_iter()
        .map(id_de)
        .find(|i| !i.is_empty() && i.len() <= 60)
        .ok_or_else(|| Erro::invalido("Essa skill não tem um nome que dê para usar."))?;
    instalar(meio, &id, trocar)
}

/// Sem aspas, `Um: dois` quebraria o cabeçalho em outros programas.
fn citado(v: &str) -> String {
    let especial = v.contains(": ")
        || v.contains(" #")
        || v.ends_with(':')
        || v.starts_with(|c: char| !c.is_alphanumeric());
    if especial {
        format!("\"{}\"", v.replace('\\', "/").replace('"', "'"))
    } else {
        v.to_owned()
    }
}

fn montar(nome: &str, descricao: &str, texto: &str) -> String {
    format!(
        "---\nname: {}\ndescription: {}\n---\n\n{}\n",
        citado(nome),
        citado(descricao),
        texto.trim()
    )
}

/// Cria ou troca uma skill do programa.
pub fn guardar(n: &Nova) -> Resultado<Skill> {
    let nome = n.nome.trim();
    let id = id_de(nome);
    let descricao = n.descricao.split_whitespace().collect::<Vec<_>>().join(" ");
    if id.is_empty() || id.len() > 60 || nome.contains('\n') {
        return Err(Erro::invalido("Dê um nome curto para a skill."));
    }
    if descricao.is_empty() || descricao.chars().count() > DESCRICAO_MAXIMA {
        return Err(Erro::invalido(
            "Diga em uma ou duas frases quando usar a skill.",
        ));
    }
    if n.texto.trim().is_empty() || n.texto.chars().count() > LETRAS_MAXIMO {
        return Err(Erro::invalido("Escreva as instruções da skill."));
    }
    let chave = crate::token::Token::gerar().map_err(Erro::interno)?;
    let raiz = banco::pasta_padrao()?.join("skills");
    let meio = raiz.join(format!(".nova-{}", &chave.expor()[..12]));
    fs::create_dir_all(&meio)?;
    let corpo = montar(nome, &descricao, &n.texto);
    let r = fs::write(meio.join("SKILL.md"), corpo)
        .map_err(Erro::from)
        .and_then(|()| instalar(&meio, &id, n.trocar));
    let _ = fs::remove_dir_all(&meio);
    r
}

pub fn apagar(con: &Connection, id: &str) -> Resultado<()> {
    let s = listar()
        .into_iter()
        .find(|s| s.id == id && s.daqui)
        .ok_or_else(|| Erro::nao_encontrado("Só dá para apagar as skills criadas aqui."))?;
    con.execute("DELETE FROM agente_skills WHERE skill = ?", [id])?;
    con.execute("DELETE FROM skills_desativadas WHERE skill = ?", [id])?;
    fs::remove_dir_all(s.pasta)?;
    Ok(())
}

#[cfg(test)]
mod testes {
    use super::{campo, citado, rascunho};

    #[test]
    fn le_o_cabecalho_de_uma_ou_varias_linhas() {
        let c = "\nname: slides\ndescription: >-\n  Faz slides\n  bonitos\nlicense: MIT";
        assert_eq!(campo(c, "name"), "slides");
        assert_eq!(campo(c, "description"), "Faz slides bonitos");
        assert_eq!(
            campo("description: \"Um: dois\"", "description"),
            "Um: dois"
        );
        assert_eq!(campo(c, "nada"), "");
    }

    #[test]
    fn separa_o_que_a_ia_escreveu() {
        let r = rascunho(
            "Aqui está!\r\n```markdown\r\n---\r\nname: Legenda\r\ndescription: \"Um: dois\"\r\n---\r\n\r\n1. Faça\r\n```sh\r\nls\r\n```\r\n```\r\nGostou?",
        );
        assert_eq!((&*r.nome, &*r.descricao), ("Legenda", "Um: dois"));
        assert_eq!(r.texto, "1. Faça\n```sh\nls\n```");
        let r = rascunho("\u{feff}---\nname: a\n---\nCorpo\n```\nx\n```");
        assert_eq!(r.texto, "Corpo\n```\nx\n```");
        let r = rascunho("# Só texto\n\n---\n\nmais");
        assert_eq!((&*r.nome, &*r.texto), ("", "# Só texto\n\n---\n\nmais"));
    }

    #[test]
    fn cabecalho_vai_e_volta() {
        for v in ["Simples", "Um: dois", "- traço", "com # sinal"] {
            assert_eq!(campo(&format!("name: {}", citado(v)), "name"), v);
        }
    }
}
