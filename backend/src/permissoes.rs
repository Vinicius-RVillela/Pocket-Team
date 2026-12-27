//! O que cada agente pode fazer sem perguntar, o que precisa do usuário e o que
//! nunca pode.

use crate::{
    banco::{self, AGORA},
    conexao, duelo,
    erro::{Erro, Resultado},
    perigo,
};
use rusqlite::{Connection, Row, params};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::path::{Component, Path, PathBuf};

/// Senhas, chaves e sessões. Nem com aprovação os agentes abrem por aqui.
const PROTEGIDAS: &[&str] = &[
    ".ssh",
    ".gnupg",
    ".claude",
    ".claude.json",
    ".mozilla",
    ".config/mozilla",
    ".config/google-chrome",
    ".config/chromium",
    ".config/Claude/Cookies",
    ".config/Claude/Cookies-journal",
    ".config/Claude/config.json",
    ".config/Claude/claude_desktop_config.json",
    ".config/Claude/buddy-tokens.json",
    ".config/Claude/Local State",
    ".config/Claude/Local Storage",
    ".config/Claude/Session Storage",
    ".config/Claude/IndexedDB",
    ".config/gh",
    ".aws",
    ".netrc",
    ".git-credentials",
    ".password-store",
    ".local/share/keyrings",
    ".local/share/kwalletd",
    ".npmrc",
    ".pypirc",
    ".docker/config.json",
    ".cargo/credentials.toml",
    // Outros navegadores, com as contas abertas neles.
    ".config/BraveSoftware",
    ".config/microsoft-edge",
    ".config/vivaldi",
    ".config/opera",
    ".zen",
    ".librewolf",
    ".thunderbird",
    ".config/thunderbird",
    ".var/app/org.mozilla.firefox",
    ".var/app/org.mozilla.Thunderbird",
    ".var/app/com.google.Chrome",
    ".var/app/org.chromium.Chromium",
    ".var/app/com.brave.Browser",
    ".var/app/com.microsoft.Edge",
    // Acessos a servidores, nuvens e cofres de senhas.
    ".kube",
    ".azure",
    ".config/gcloud",
    ".config/rclone",
    ".config/op",
    ".config/1Password",
    ".config/Bitwarden",
    ".config/keepassxc",
    ".config/filezilla",
    ".config/remmina",
    ".pki",
    ".config/kwalletrc",
    ".local/share/TelegramDesktop",
    ".config/discord",
    // Senhas digitadas por engano costumam ficar aqui.
    ".bash_history",
    ".zsh_history",
    ".local/share/fish/fish_history",
    ".psql_history",
    ".mysql_history",
];

/// Uma ação que pode virar regra de "permitir sempre".
#[derive(Clone, Debug, PartialEq)]
pub struct Regra {
    pub acao: &'static str,
    pub alvo: String,
}

impl Regra {
    pub fn nova(acao: &'static str, alvo: impl Into<String>) -> Self {
        Self {
            acao,
            alvo: alvo.into(),
        }
    }
}

#[derive(Debug, PartialEq)]
pub enum Decisao {
    Negar(&'static str),
    Perguntar(Option<Regra>),
}

pub fn protegidas() -> Vec<PathBuf> {
    let casa = std::env::home_dir().unwrap_or_default();
    let mut lista: Vec<_> = PROTEGIDAS.iter().map(|p| casa.join(p)).collect();
    if let Some(p) = std::env::var_os("CLAUDE_CONFIG_DIR") {
        lista.push(p.into());
    }
    // Com o token daqui, um agente aprovaria os próprios pedidos.
    if let Ok(p) = conexao::pasta_padrao() {
        lista.push(p.join("conexao.json"));
    }
    // Só estes itens: as áreas dos projetos sem pasta ficam ao lado deles.
    if let Ok(p) = banco::pasta_padrao() {
        lista.extend(
            [
                "equipe.db",
                "equipe.db-wal",
                "equipe.db-shm",
                "firefox",
                "backups",
                "copias",
                "cofres",
            ]
            .map(|n| p.join(n)),
        );
    }
    // As notas passam pelas ferramentas do cofre, que sabem de quem é cada uma.
    lista.push(crate::cofres::base().to_owned());
    lista.extend(crate::atualizacao::protegidas());
    lista
}

/// Resolve atalhos e `..`, mesmo que o final do caminho ainda não exista.
/// `None` se não der para ter certeza de onde ele cai.
pub fn resolver(caminho: &Path) -> Option<PathBuf> {
    if !caminho.is_absolute() {
        return None;
    }
    let mut falta = Vec::new();
    let mut atual = caminho;
    loop {
        if let Ok(real) = atual.canonicalize() {
            return Some(falta.iter().rev().fold(real, |p, f| p.join(f)));
        }
        // Um atalho quebrado apontaria para um lugar que não vemos.
        if atual.is_symlink() {
            return None;
        }
        match atual.components().next_back()? {
            Component::Normal(nome) => falta.push(nome.to_owned()),
            _ => return None,
        }
        atual = atual.parent()?;
    }
}

pub fn dentro(caminho: &Path, pastas: &[PathBuf]) -> bool {
    pastas
        .iter()
        .any(|p| caminho.starts_with(p.canonicalize().as_deref().unwrap_or(p)))
}

pub fn protegida(caminho: &Path) -> bool {
    dentro(caminho, &protegidas())
}

/// Host de um endereço `http(s)`, sem usuário, porta nem `www.`.
pub fn site(url: &str) -> Option<String> {
    let u: axum::http::Uri = url.trim().parse().ok()?;
    if !matches!(u.scheme_str(), Some("http" | "https")) {
        return None;
    }
    let host = u.host()?.trim_end_matches('.').to_lowercase();
    let host = host.strip_prefix("www.").unwrap_or(&host);
    (!host.is_empty()).then(|| host.to_owned())
}

/// Decide sobre uma ferramenta do Claude Code que ele não liberou sozinho.
/// Ler dentro das pastas permitidas não chega aqui.
pub fn avaliar(ferramenta: &str, entrada: &Value, pastas: &[PathBuf]) -> Decisao {
    let campo = |c: &str| entrada[c].as_str();
    let caminho = campo("file_path")
        .or(campo("notebook_path"))
        .or(campo("path"));
    if let Some(c) = caminho {
        let Some(real) = resolver(Path::new(c)) else {
            return Decisao::Perguntar(None);
        };
        if protegida(&real) {
            return Decisao::Negar(
                "Essa pasta é fechada para os agentes: tem senhas, acessos ou o próprio programa.",
            );
        }
        let edita = matches!(ferramenta, "Edit" | "Write" | "NotebookEdit");
        // Arquivos ocultos costumam ser configurações que executam coisas.
        let relativo = pastas
            .iter()
            .filter_map(|p| real.strip_prefix(p.canonicalize().ok()?).ok())
            .next();
        let comum = relativo.is_some_and(|r| {
            !r.components()
                .any(|c| c.as_os_str().to_string_lossy().starts_with('.'))
        });
        return Decisao::Perguntar((edita && comum).then(|| Regra::nova("editar", "*")));
    }
    if ferramenta == "Bash"
        && let Some(c) = campo("command")
    {
        if perigo::manda_como_usuario(c) {
            return Decisao::Negar(
                "O comando `pocket` é da pessoa: um agente não dá ordens à equipe por ele.",
            );
        }
        if perigo::quer_senhas(c) {
            return Decisao::Negar(
                "Esse comando mexe em senhas ou acessos, e isso é fechado para os agentes.",
            );
        }
        // Um comando arriscado pergunta toda vez, mesmo que já tenha sido liberado antes.
        if perigo::do_comando(c).is_some() {
            return Decisao::Perguntar(None);
        }
    }
    let regra = match ferramenta {
        "Bash" => campo("command").map(|c| Regra::nova("comando", c)),
        "WebFetch" => campo("url").and_then(site).map(|s| Regra::nova("site", s)),
        "WebSearch" => Some(Regra::nova("busca", "*")),
        _ => None,
    };
    Decisao::Perguntar(regra)
}

// Banco

#[derive(Clone, Serialize)]
pub struct Aprovacao {
    pub id: i64,
    execucao_id: i64,
    sessao_id: i64,
    projeto_id: i64,
    agente: Option<String>,
    ferramenta: String,
    detalhe: Value,
    /// Por que olhar com calma antes de permitir.
    perigo: Option<&'static str>,
    /// O que o comando faz, em português, uma frase por parte.
    explicacao: Vec<String>,
    pode_lembrar: bool,
    estado: String,
    mensagem: Option<String>,
    criada_em: String,
    respondida_em: Option<String>,
}

const CONSULTA: &str = "SELECT p.*, e.sessao_id, s.projeto_id, a.nome AS agente
    FROM aprovacoes p JOIN execucoes e ON e.id = p.execucao_id
    JOIN sessoes s ON s.id = e.sessao_id LEFT JOIN agentes a ON a.id = e.agente_id";

impl Aprovacao {
    pub fn pendente(&self) -> bool {
        self.estado == "pendente"
    }

    pub fn permitida(&self) -> bool {
        self.estado == "permitida"
    }

    pub fn mensagem(&self) -> Option<&str> {
        self.mensagem.as_deref()
    }

    fn ler(l: &Row) -> rusqlite::Result<Self> {
        let detalhe: String = l.get("detalhe")?;
        let detalhe = serde_json::from_str(&detalhe).unwrap_or(Value::String(detalhe));
        let perigo = detalhe["command"].as_str().and_then(perigo::do_comando);
        let explicacao = detalhe["command"]
            .as_str()
            .map(crate::explicar::comando)
            .unwrap_or_default();
        Ok(Self {
            id: l.get("id")?,
            execucao_id: l.get("execucao_id")?,
            sessao_id: l.get("sessao_id")?,
            projeto_id: l.get("projeto_id")?,
            agente: l.get("agente")?,
            ferramenta: l.get("ferramenta")?,
            detalhe,
            perigo,
            explicacao,
            pode_lembrar: l.get::<_, Option<String>>("acao")?.is_some(),
            estado: l.get("estado")?,
            mensagem: l.get("mensagem")?,
            criada_em: l.get("criada_em")?,
            respondida_em: l.get("respondida_em")?,
        })
    }
}

pub fn aprovacao(con: &Connection, id: i64) -> Resultado<Aprovacao> {
    Ok(con.query_row(&format!("{CONSULTA} WHERE p.id = ?"), [id], Aprovacao::ler)?)
}

pub fn aprovacoes(con: &Connection, todas: bool) -> Resultado<Vec<Aprovacao>> {
    let filtro = if todas {
        ""
    } else {
        "WHERE p.estado = 'pendente'"
    };
    let mut c = con.prepare(&format!("{CONSULTA} {filtro} ORDER BY p.id DESC LIMIT 500"))?;
    Ok(c.query_map([], Aprovacao::ler)?.collect::<Result<_, _>>()?)
}

fn projeto_da(con: &Connection, execucao_id: i64) -> Resultado<i64> {
    Ok(con.query_row(
        "SELECT s.projeto_id FROM execucoes e JOIN sessoes s ON s.id = e.sessao_id WHERE e.id = ?",
        [execucao_id],
        |l| l.get(0),
    )?)
}

/// Pastas liberadas para a execução; `area` vale quando o projeto não tem pasta.
pub fn pastas_da(con: &Connection, execucao_id: i64, areas: &Path) -> Resultado<Vec<PathBuf>> {
    if let Some((copia, _)) = duelo::lugar(con, execucao_id)? {
        return Ok(vec![copia]);
    }
    let projeto = projeto_da(con, execucao_id)?;
    let mut lista = vec![areas.join(projeto.to_string())];
    let mut c = con.prepare_cached(
        "SELECT pasta FROM projetos WHERE id = ?1 AND pasta IS NOT NULL
         UNION ALL SELECT caminho FROM pastas WHERE projeto_id = ?1",
    )?;
    for p in c.query_map([projeto], |l| l.get::<_, String>(0))? {
        lista.push(p?.into());
    }
    Ok(lista)
}

/// `None` se uma regra já permite; senão registra o pedido ao usuário.
pub fn pedir(
    con: &Connection,
    execucao_id: i64,
    ferramenta: &str,
    detalhe: &Value,
    regra: Option<&Regra>,
) -> Resultado<Option<Aprovacao>> {
    if let Some(r) = regra
        && permitida(con, projeto_da(con, execucao_id)?, r)?
    {
        return Ok(None);
    }
    let id = con.query_row(
        "INSERT INTO aprovacoes (execucao_id, ferramenta, detalhe, acao, alvo)
         SELECT id, ?2, ?3, ?4, ?5 FROM execucoes WHERE id = ?1 AND estado = 'rodando'
         RETURNING id",
        params![
            execucao_id,
            ferramenta,
            detalhe.to_string(),
            regra.map(|r| r.acao),
            regra.map(|r| &r.alvo)
        ],
        |l| l.get(0),
    )?;
    aprovacao(con, id).map(Some)
}

/// Um site liberado vale também para os subdomínios dele.
fn permitida(con: &Connection, projeto_id: i64, r: &Regra) -> Resultado<bool> {
    let mut c = con.prepare_cached("SELECT alvo FROM regras WHERE projeto_id = ? AND acao = ?")?;
    let alvos = c
        .query_map(params![projeto_id, r.acao], |l| l.get::<_, String>(0))?
        .collect::<Result<Vec<_>, _>>()?;
    Ok(alvos
        .iter()
        .any(|a| *a == r.alvo || (r.acao == "site" && r.alvo.ends_with(&format!(".{a}")))))
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Resposta {
    pub permitir: bool,
    #[serde(default)]
    pub lembrar: bool,
    pub mensagem: Option<String>,
}

impl Aprovacao {
    /// O pedido por inteiro numa linha, quando dá para decidir só por ela. Comando arriscado,
    /// longo ou de várias linhas, e qualquer outro tipo de pedido, só se decide na janela.
    pub fn para_o_aviso(&self) -> Option<String> {
        // Só comando que poderia virar regra: os delicados e os arriscados ficam na janela.
        if self.ferramenta != "Bash" || !self.pode_lembrar || self.perigo.is_some() {
            return None;
        }
        let c = self.detalhe["command"].as_str()?;
        Some(format!("Rodar: {c}"))
    }
}

pub fn responder(con: &mut Connection, id: i64, r: &Resposta) -> Resultado<Aprovacao> {
    let tx = con.transaction()?;
    let a = aprovacao(&tx, id)?;
    if !a.pendente() {
        return Err(Erro::conflito(
            "Esse pedido já foi respondido ou perdeu a validade.",
        ));
    }
    if r.permitir && r.lembrar {
        let n = tx.execute(
            "INSERT INTO regras (projeto_id, acao, alvo)
             SELECT ?2, acao, alvo FROM aprovacoes WHERE id = ?1 AND acao IS NOT NULL
             ON CONFLICT DO UPDATE SET alvo = excluded.alvo",
            [id, a.projeto_id],
        )?;
        if n == 0 {
            return Err(Erro::invalido(
                "Esse tipo de pedido só pode ser permitido uma vez.",
            ));
        }
    }
    fechar(
        &tx,
        id,
        if r.permitir { "permitida" } else { "negada" },
        r.mensagem.as_deref(),
    )?;
    let a = aprovacao(&tx, id)?;
    tx.commit()?;
    Ok(a)
}

fn fechar(con: &Connection, id: i64, estado: &str, mensagem: Option<&str>) -> Resultado<()> {
    con.execute(
        &format!(
            "UPDATE aprovacoes SET estado = ?, mensagem = ?, respondida_em = {AGORA}
             WHERE id = ? AND estado = 'pendente'"
        ),
        params![estado, mensagem, id],
    )?;
    Ok(())
}

pub fn expirar(con: &Connection, id: i64) -> Resultado<Aprovacao> {
    fechar(con, id, "expirada", None)?;
    aprovacao(con, id)
}

/// Quando uma execução acaba, ninguém mais espera pelas respostas dela.
pub fn expirar_orfas(con: &Connection) -> Resultado<()> {
    con.execute(
        "UPDATE aprovacoes SET estado = 'expirada' WHERE estado = 'pendente'
           AND execucao_id NOT IN (SELECT id FROM execucoes WHERE estado = 'rodando')",
        [],
    )?;
    Ok(())
}

#[derive(Serialize)]
pub struct Pasta {
    id: i64,
    pub caminho: String,
}

pub fn pastas(con: &Connection, projeto_id: i64) -> Resultado<Vec<Pasta>> {
    banco::projeto(con, projeto_id)?;
    let mut c = con.prepare_cached("SELECT * FROM pastas WHERE projeto_id = ? ORDER BY caminho")?;
    Ok(c.query_map([projeto_id], |l| {
        Ok(Pasta {
            id: l.get("id")?,
            caminho: l.get("caminho")?,
        })
    })?
    .collect::<Result<_, _>>()?)
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct NovaPasta {
    caminho: String,
}

pub fn liberar_pasta(con: &Connection, projeto_id: i64, n: &NovaPasta) -> Resultado<Pasta> {
    banco::projeto(con, projeto_id)?;
    let caminho = banco::pasta_valida(&n.caminho)?;
    Ok(con.query_row(
        "INSERT INTO pastas (projeto_id, caminho) VALUES (?, ?)
         ON CONFLICT DO UPDATE SET caminho = excluded.caminho RETURNING *",
        params![projeto_id, caminho],
        |l| {
            Ok(Pasta {
                id: l.get("id")?,
                caminho: l.get("caminho")?,
            })
        },
    )?)
}

#[derive(Serialize)]
pub struct RegraSalva {
    id: i64,
    acao: String,
    alvo: String,
    criada_em: String,
}

pub fn regras(con: &Connection, projeto_id: i64) -> Resultado<Vec<RegraSalva>> {
    banco::projeto(con, projeto_id)?;
    let mut c = con.prepare_cached("SELECT * FROM regras WHERE projeto_id = ? ORDER BY id")?;
    Ok(c.query_map([projeto_id], |l| {
        Ok(RegraSalva {
            id: l.get("id")?,
            acao: l.get("acao")?,
            alvo: l.get("alvo")?,
            criada_em: l.get("criada_em")?,
        })
    })?
    .collect::<Result<_, _>>()?)
}

/// Tudo o que está liberado, em todas as salas.
pub fn todas(con: &Connection) -> Resultado<Vec<Value>> {
    let mut lista = Vec::new();
    let mut c = con.prepare_cached("SELECT id, nome FROM projetos ORDER BY id")?;
    let salas = c
        .query_map([], |l| Ok((l.get(0)?, l.get(1)?)))?
        .collect::<Result<Vec<(i64, String)>, _>>()?;
    for (id, nome) in salas {
        let (regras, pastas) = (regras(con, id)?, pastas(con, id)?);
        if !regras.is_empty() || !pastas.is_empty() {
            lista.push(json!({"projeto_id": id, "sala": nome, "regras": regras, "pastas": pastas}));
        }
    }
    Ok(lista)
}

pub fn excluir_pasta(con: &Connection, id: i64) -> Resultado<()> {
    banco::removido(con.execute("DELETE FROM pastas WHERE id = ?", [id])?)
}

pub fn excluir_regra(con: &Connection, id: i64) -> Resultado<()> {
    banco::removido(con.execute("DELETE FROM regras WHERE id = ?", [id])?)
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn so_edicao_comum_dentro_da_pasta_pode_ser_lembrada() {
        let raiz = std::env::temp_dir().join(format!("equipe-perm-{}", std::process::id()));
        let (dentro, fora) = (raiz.join("projeto"), raiz.join("fora"));
        std::fs::create_dir_all(dentro.join("sub")).unwrap();
        std::fs::create_dir_all(&fora).unwrap();
        std::os::unix::fs::symlink(&fora, dentro.join("atalho")).unwrap();
        std::os::unix::fs::symlink(fora.join("nada"), dentro.join("quebrado")).unwrap();
        let editar = |c: PathBuf| {
            avaliar(
                "Write",
                &json!({"file_path": c}),
                std::slice::from_ref(&dentro),
            )
        };
        let lembra = Decisao::Perguntar(Some(Regra::nova("editar", "*")));
        let nunca = Decisao::Perguntar(None);
        assert_eq!(editar(dentro.join("novo/a.txt")), lembra);
        for c in [
            fora.join("a.txt"),
            dentro.join("../fora/a.txt"),
            dentro.join("novo/../../fora/a.txt"),
            dentro.join("atalho/a.txt"),
            dentro.join("quebrado"),
            dentro.join(".git/hooks/pre-commit"),
            raiz.join("projeto-parecido/a.txt"),
            "relativo.txt".into(),
        ] {
            assert_eq!(editar(c.clone()), nunca, "{c:?}");
        }
        let chave = std::env::home_dir().unwrap().join(".ssh/id_ed25519");
        let ler = |c: &Path| {
            avaliar(
                "Read",
                &json!({"file_path": c}),
                std::slice::from_ref(&dentro),
            )
        };
        assert!(matches!(ler(&chave), Decisao::Negar(_)));
        assert_eq!(ler(&fora.join("a.txt")), nunca);
        std::fs::remove_dir_all(raiz).unwrap();
    }

    #[test]
    fn site_ignora_disfarces() {
        assert_eq!(
            site("https://www.YouTube.com/watch?v=1").as_deref(),
            Some("youtube.com")
        );
        assert_eq!(
            site("https://youtube.com@mal.example/").as_deref(),
            Some("mal.example")
        );
        assert_eq!(site("http://a.example:8080").as_deref(), Some("a.example"));
        for ruim in [
            "file:///etc/passwd",
            "about:config",
            "javascript:alert(1)",
            "youtube.com",
        ] {
            assert_eq!(site(ruim), None, "{ruim}");
        }
    }
}
