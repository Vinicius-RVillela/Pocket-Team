//! As regras de segurança que rodam aqui mesmo, sem IA. Cada uma olha uma linha por vez:
//! apontam onde olhar, e não provam que não há falhas.
use regex::{Regex, RegexSet};
use std::sync::LazyLock;

pub struct Regra {
    pub nome: &'static str,
    pub categoria: &'static str,
    pub gravidade: &'static str,
    /// Extensões separadas por espaço; vazio vale para todas.
    pub onde: &'static str,
    pub procura: &'static str,
    /// Se a linha também tiver isto, está tudo bem.
    pub exceto: &'static str,
    pub titulo: &'static str,
    pub porque: &'static str,
    pub como: &'static str,
}

const WEB: &str = "js jsx ts tsx mjs cjs vue svelte html php";
const TODAS_AS_LINGUAGENS: &str =
    "py js jsx ts tsx mjs cjs vue svelte php java kt go rb cs rs dart scala";

macro_rules! regra {
    ($nome:literal, $cat:literal, $grav:literal, $onde:expr, $procura:literal, $exceto:literal, $titulo:literal, $porque:literal, $como:literal) => {
        Regra {
            nome: $nome,
            categoria: $cat,
            gravidade: $grav,
            onde: $onde,
            procura: $procura,
            exceto: $exceto,
            titulo: $titulo,
            porque: $porque,
            como: $como,
        }
    };
}

pub const REGRAS: &[Regra] = &[
    // Injeção
    regra!(
        "sql-montado",
        "Injeção de SQL",
        "alta",
        TODAS_AS_LINGUAGENS,
        r#"(?i)["'`][^"'`]*\b(select\s.+\sfrom|insert\s+into|update\s+\S+\s+set|delete\s+from|where\s+\S+\s*(=|like))\b?[^"'`]*(["'`]\s*(\+|\.\s*\$|%\s*[\w(]|\.format\s*\()|\$\{|'?\s*["']\s*\.\s*\$)"#,
        "",
        "Consulta SQL montada juntando texto",
        "Se um pedaço vier de quem usa o sistema, a pessoa pode mudar a consulta e ler, alterar ou apagar o banco (SQL injection).",
        "Use parâmetros: deixe ? ou $1 no texto da consulta e passe os valores separados."
    ),
    regra!(
        "sql-fstring",
        "Injeção de SQL",
        "alta",
        "py",
        r#"(?i)\bf["']{1,3}[^"']*\b(select\s.+\sfrom|insert\s+into|update\s+\S+\s+set|delete\s+from)\b.*\{"#,
        "",
        "Consulta SQL com f-string",
        "O valor entra direto no texto da consulta. Quem controla esse valor controla o banco (SQL injection).",
        "Use cursor.execute(\"... WHERE id = %s\", (valor,)) ou ? conforme o banco."
    ),
    regra!(
        "sql-php",
        "Injeção de SQL",
        "alta",
        "php",
        r#"(?i)(query|mysqli_query|exec)\s*\(.*["'].*\b(select|insert|update|delete)\b.*\$(_(get|post|request|cookie)|\w+)"#,
        "",
        "Consulta SQL com variável dentro do texto",
        "A variável entra direto na consulta e pode mudar o que ela faz (SQL injection).",
        "Use prepare() com bind_param() ou PDO com parâmetros."
    ),
    regra!(
        "sql-rust",
        "Injeção de SQL",
        "alta",
        "rs",
        r#"(?i)format!\s*\(\s*r?#*"[^"]*\b(select\s.+\sfrom|insert\s+into|update\s+\S+\s+set|delete\s+from)\b[^"]*(=|like|values\s*\()\s*\(?'?\{(?-i:[^A-Z])"#,
        "",
        "Consulta SQL com valor dentro do format!",
        "O valor vira parte da consulta em vez de ser só um dado (SQL injection).",
        "Use ? na consulta e passe o valor com params!."
    ),
    regra!(
        "nosql",
        "Injeção de NoSQL",
        "media",
        "js ts mjs cjs",
        r"(?i)\.(find|findOne|updateOne|deleteOne|deleteMany)\s*\(\s*req\.(body|query|params)\b|\$where",
        "",
        "Pedido do usuário usado direto na busca do banco",
        "Quem envia pode mandar operadores como $ne ou $gt e passar por cima do filtro.",
        "Escolha campo por campo e confira se cada um é texto ou número."
    ),
    regra!(
        "comando",
        "Injeção de comando",
        "alta",
        TODAS_AS_LINGUAGENS,
        r#"(?i)(os\.system|os\.popen|subprocess\.\w+\(.*shell\s*=\s*True|(^|[^.\w])exec(Sync)?\s*\(\s*(`[^`]*\$\{|["'][^"']*["']\s*\+)|shell_exec|passthru|Runtime\.getRuntime\(\)\.exec\(.*\+)"#,
        r#"os\.system\(\s*["'][^"'{]*["']\s*\)|require\(|^\s*import|from\s+["']"#,
        "Comando do sistema que pode receber texto de fora",
        "Se alguém controlar esse texto, consegue rodar qualquer comando na máquina.",
        "Chame o programa com uma lista de argumentos, sem passar pelo shell, e aceite só valores conhecidos."
    ),
    regra!(
        "eval",
        "Injeção de código",
        "alta",
        "py js jsx ts tsx mjs cjs php rb",
        r"(^|[^.\w])(eval|exec)\s*\(\s*[^)\s\x22']|new\s+Function\s*\(",
        r"(?i)\.exec\(|def (eval|exec)|function (eval|exec)|literal_eval|\bdb\.|conn|cursor",
        "Texto executado como programa",
        "O que chegar ali roda como código, com os mesmos poderes do seu programa.",
        "Troque por uma leitura segura (JSON.parse, ast.literal_eval) ou por uma lista do que é permitido."
    ),
    regra!(
        "html-cru",
        "XSS",
        "media",
        WEB,
        r"\.(innerHTML|outerHTML)\s*\+?=\s*[^\x22'`\s]|\.(innerHTML|outerHTML)\s*\+?=\s*`[^`]*\$\{|insertAdjacentHTML\s*\(|document\.write\s*\(|dangerouslySetInnerHTML|v-html=|\{@html",
        r"(?i)dompurify|sanitize",
        "Texto colocado na página como HTML",
        "Se esse texto vier de outra pessoa, ela pode rodar scripts no navegador de quem abrir a página (XSS).",
        "Use textContent, ou limpe com DOMPurify antes."
    ),
    regra!(
        "eco-php",
        "XSS",
        "alta",
        "php",
        r"(?i)(echo|print|<\?=)\s*[^;]*\$_(get|post|request|cookie)",
        r"(?i)htmlspecialchars|htmlentities|intval|\(int\)",
        "Dado do visitante escrito direto na página",
        "Um link preparado roda scripts no navegador de quem clicar (XSS).",
        "Passe por htmlspecialchars($valor, ENT_QUOTES)."
    ),
    regra!(
        "template-cru",
        "XSS",
        "media",
        "py html jinja j2 erb ejs hbs",
        r"\|\s*safe\b|mark_safe\s*\(|autoescape\s*(=\s*False|false|off)|<%-|\{\{\{|\.html_safe|render_template_string\s*\(",
        "",
        "Proteção contra scripts desligada no modelo da página",
        "O texto vai para a página sem ser tratado, e pode levar scripts junto (XSS).",
        "Deixe o modelo tratar o texto, e libere só HTML que você mesmo escreveu."
    ),
    regra!(
        "caminho",
        "Acesso a arquivos",
        "alta",
        TODAS_AS_LINGUAGENS,
        r"(?i)(open|readFile(Sync)?|sendFile|createReadStream|file_get_contents|include|require|send_file|unlink(Sync)?)\s*\(?[^;]*(req\.(query|params|body)|request\.(args|form|GET|POST|values)|\$_(get|post|request))",
        r"(?i)basename|secure_filename|realpath",
        "Nome de arquivo escolhido por quem acessa",
        "Com ../ no nome, dá para ler ou apagar arquivos fora da pasta certa.",
        "Use só o nome final do arquivo e confira se o caminho resolvido continua dentro da pasta permitida."
    ),
    regra!(
        "ssrf",
        "Acesso a endereços",
        "media",
        TODAS_AS_LINGUAGENS,
        r"(?i)(requests\.(get|post)|urlopen|fetch|axios(\.\w+)?|curl_init|http\.get)\s*\(\s*(req\.(query|params|body)|request\.(args|form|GET|POST)|\$_(get|post|request))",
        "",
        "O servidor abre um endereço escolhido por quem acessa",
        "Dá para usar o seu servidor para alcançar serviços internos (SSRF).",
        "Aceite só endereços de uma lista conhecida."
    ),
    regra!(
        "redireciona",
        "Redirecionamento",
        "baixa",
        TODAS_AS_LINGUAGENS,
        r"(?i)redirect\s*\(\s*(req\.(query|params|body)|request\.(args|form|GET|POST)|\$_(get|post|request))|header\s*\(\s*[\x22']location:.*\$_(get|post|request)",
        "",
        "Redireciona para onde o link mandar",
        "Um link do seu site pode levar a pessoa a uma página falsa.",
        "Aceite só caminhos do próprio site."
    ),
    regra!(
        "desserializa",
        "Desserialização",
        "alta",
        "py php java rb js ts",
        r"(?i)\bc?pickle\.loads?\s*\(|yaml\.(unsafe_)?load\s*\(|\bunserialize\s*\(|ObjectInputStream\s*\(|Marshal\.load|shelve\.open|node-serialize",
        r"SafeLoader|safe_load|allowed_classes",
        "Dados abertos de um jeito que pode rodar código",
        "Um arquivo ou texto preparado executa comandos ao ser aberto.",
        "Use JSON, ou a versão segura (yaml.safe_load)."
    ),
    regra!(
        "xxe",
        "Leitura de XML",
        "media",
        "py java php cs",
        r"(?i)resolve_entities\s*=\s*True|LIBXML_NOENT|XMLReader\.createXMLReader|DocumentBuilderFactory\.newInstance",
        r"disallow-doctype-decl",
        "Leitor de XML que aceita entidades externas",
        "Um XML preparado pode ler arquivos do servidor (XXE).",
        "Desligue DTD e entidades externas no leitor."
    ),
    // Criptografia
    regra!(
        "hash-fraco",
        "Criptografia",
        "media",
        TODAS_AS_LINGUAGENS,
        r#"(?i)hashlib\.(md5|sha1)\b|createHash\s*\(\s*["'](md5|sha1)["']|\b(md5|sha1)\s*\(\s*\$|MessageDigest\.getInstance\s*\(\s*"(MD5|SHA-?1)"|\b(md5|sha1)\.(New|Sum)\b|(MD5|SHA1)\.Create\s*\(|Digest::(MD5|SHA1)"#,
        r"(?i)usedforsecurity\s*=\s*False|etag|cache",
        "MD5 ou SHA-1",
        "Esses resumos já foram quebrados. Para senha ou assinatura, dá para forjar ou descobrir o original.",
        "Para conferir arquivos, use SHA-256. Para senhas, use Argon2id ou bcrypt."
    ),
    regra!(
        "senha-hash-rapido",
        "Criptografia",
        "alta",
        TODAS_AS_LINGUAGENS,
        r"(?i)(hashlib\.\w+|createHash|\b(md5|sha1|sha256|sha512|hash)\s*\().*(senha|password|passwd|\bpwd\b)|(senha|password|passwd)\w*\s*=\s*.*(hashlib\.\w+|createHash|\b(md5|sha1|sha256|sha512)\s*\()",
        r"(?i)pbkdf2|scrypt|bcrypt|argon",
        "Senha guardada com um resumo rápido",
        "MD5 e SHA são rápidos demais: quem roubar o banco testa bilhões de senhas por segundo.",
        "Use Argon2id, bcrypt ou scrypt, com um sal próprio para cada senha."
    ),
    regra!(
        "cifra-fraca",
        "Criptografia",
        "alta",
        TODAS_AS_LINGUAGENS,
        r#"(?i)\b(DES3?|TripleDES|ARC4|RC4|Blowfish)\.new\b|MODE_ECB|modes\.ECB|["'](aes-\d+-ecb|des(-[\w-]+)?|rc4|bf-\w+)["']|Cipher\.getInstance\s*\(\s*"(DES|AES"|AES/ECB|RC4)|CipherMode\.ECB|createCipher\s*\("#,
        "",
        "Cifra fraca ou no modo ECB",
        "DES e RC4 são quebráveis, e o modo ECB deixa padrões do texto aparecerem.",
        "Use AES-256-GCM ou ChaCha20-Poly1305, de uma biblioteca conhecida."
    ),
    regra!(
        "iv-fixo",
        "Criptografia",
        "alta",
        TODAS_AS_LINGUAGENS,
        r#"(?i)\b(iv|nonce|salt)\b\s*[:=]\s*(b?["'][^"']{4,}["']|Buffer\.(from\s*\(\s*["']|alloc\s*\()|bytes\s*\(\s*\d+\s*\)|b?["']\\x00|\[0(u8)?;)"#,
        "",
        "Número único (IV, nonce ou sal) fixo",
        "Repetir esse valor com a mesma chave revela partes do que foi cifrado.",
        "Sorteie um novo a cada vez com o gerador seguro e guarde junto do texto cifrado."
    ),
    regra!(
        "sorteio-fraco",
        "Criptografia",
        "media",
        TODAS_AS_LINGUAGENS,
        r"(?i)(token|senha|password|secret|segredo|sess|codigo|otp|key|chave|salt|nonce)\w*\s*[:=].*(Math\.random|random\.(random|randint|choice|choices)|\b(mt_)?rand\s*\(|new\s+Random\s*\(|math/rand)",
        r"(?i)SystemRandom|secrets\.",
        "Código secreto feito com sorteio previsível",
        "Esse sorteio não é feito para segredos: dá para adivinhar os próximos.",
        "Use secrets (Python), crypto.randomBytes (Node), random_bytes (PHP) ou equivalente."
    ),
    regra!(
        "tls-desligado",
        "Criptografia",
        "alta",
        "",
        r"(?i)verify\s*=\s*False\b|rejectUnauthorized\s*:\s*false|NODE_TLS_REJECT_UNAUTHORIZED\s*[\]=\x22': ]+\s*0|InsecureSkipVerify\s*:\s*true|CURLOPT_SSL_VERIFY(PEER|HOST)\s*,\s*(false|0)|danger_accept_invalid_certs\s*\(\s*true|check_hostname\s*=\s*False|_create_unverified_context|TrustAllCerts",
        "",
        "Conferência do certificado desligada",
        "Alguém no meio do caminho consegue ler e trocar tudo o que passa.",
        "Deixe a conferência ligada. Em testes, instale o certificado próprio."
    ),
    regra!(
        "tls-velho",
        "Criptografia",
        "media",
        "",
        r"(?i)\b(PROTOCOL_)?(SSLv2|SSLv3|TLSv1(_1|\.1)?)\b(_METHOD)?",
        r"(?i)TLSv1[._][23]|!TLSv1|-TLSv1|minimum",
        "Versão antiga de conexão segura",
        "SSL e TLS 1.0 e 1.1 têm falhas conhecidas.",
        "Exija TLS 1.2 ou mais novo."
    ),
    regra!(
        "jwt-solto",
        "Autenticação",
        "alta",
        TODAS_AS_LINGUAGENS,
        r#"(?i)verify_signature["']?\s*[:=]\s*False|algorithms?\s*[:=]\s*\[?\s*["']none["']|jwt\.decode\s*\([^)]*verify\s*=\s*False|ignoreExpiration\s*:\s*true"#,
        "",
        "Crachá de acesso (JWT) aceito sem conferir",
        "Qualquer pessoa pode inventar um crachá e entrar como outra.",
        "Confira a assinatura sempre, com o algoritmo fixo, e respeite a validade."
    ),
    // Autenticação e configuração
    regra!(
        "compara-senha",
        "Autenticação",
        "media",
        TODAS_AS_LINGUAGENS,
        r"(?i)\b(senha|password|passwd|pwd|token|api_?key)\b\s*(===?|!==?)\s*(req\.|request\.|\$_|\w+\.(senha|password))|(req\.(body|query)\.|request\.(form|args|json)\W+|\$_(post|get)\W+)(senha|password|token)\W*\s*(===?|!==?)",
        r"(?i)confirm|null|undefined|None|\x22\x22|''",
        "Senha comparada direto",
        "Indica senha guardada sem proteção, e a comparação comum vaza informação pelo tempo que leva.",
        "Guarde só o resumo Argon2id ou bcrypt e use a função de conferir da biblioteca."
    ),
    regra!(
        "cookie",
        "Autenticação",
        "media",
        TODAS_AS_LINGUAGENS,
        r"(?i)httponly\s*[:=]\s*false|SESSION_COOKIE_(SECURE|HTTPONLY)\s*=\s*False|session\.cookie_httponly.*(0|off|false)",
        "",
        "Cookie de sessão sem proteção",
        "Um script na página ou uma conexão sem HTTPS consegue roubar a sessão.",
        "Ligue HttpOnly, Secure e SameSite."
    ),
    regra!(
        "csrf",
        "Autenticação",
        "media",
        "py js ts rb php java",
        r"@csrf_exempt|skip_before_action\s+:verify_authenticity_token|WTF_CSRF_ENABLED\s*=\s*False|csrf\(\)\.disable\(\)",
        "",
        "Proteção contra pedidos forjados desligada",
        "Outro site pode fazer ações no lugar de quem está logado (CSRF).",
        "Deixe a proteção ligada, ou exija um token próprio nessas ações."
    ),
    regra!(
        "cors",
        "Configuração",
        "media",
        "",
        r#"(?i)access-control-allow-origin["']?\s*[,:]\s*["']?\*|cors_allow_all_origins\s*=\s*True|origins?\s*[:=]\s*\[?\s*["']\*["']|app\.use\s*\(\s*cors\s*\(\s*\)|AllowAnyOrigin\s*\("#,
        "",
        "Qualquer site pode usar esta API",
        "Páginas de outras pessoas conseguem ler as respostas no navegador do seu usuário.",
        "Liste só os endereços que precisam."
    ),
    regra!(
        "debug",
        "Configuração",
        "media",
        "py php rb js ts env",
        r#"(?i)^\s*DEBUG\s*=\s*(True|1)\b|app\.run\s*\(.*debug\s*=\s*True|APP_DEBUG\s*=\s*true|display_errors["']?\s*[,=]\s*["']?(1|on)"#,
        "",
        "Modo de depuração ligado",
        "Em produção, os erros mostram código, caminhos e às vezes senhas. No Flask, dá até para rodar código.",
        "Ligue só no seu computador, por uma variável de ambiente."
    ),
    regra!(
        "arquivo-aberto",
        "Configuração",
        "baixa",
        "py sh js ts php rb rs go",
        r"(?i)chmod\s*(-R\s*)?\(?.*\b0?o?777\b",
        "",
        "Permissão total para todo mundo",
        "Qualquer usuário ou programa da máquina pode mudar o arquivo.",
        "Use 644 para arquivos e 755 para pastas; 600 para segredos."
    ),
    regra!(
        "http-sem-s",
        "Criptografia",
        "baixa",
        TODAS_AS_LINGUAGENS,
        r#"(?i)["'`]http://[a-z0-9]"#,
        r"(?i)http://(localhost|127\.|0\.0\.0\.0|10\.|192\.168\.|www\.w3\.org|schemas?\.|xmlns|example\.|\[)|xmlns",
        "Endereço sem criptografia",
        "O que passa por http pode ser lido e trocado no caminho.",
        "Use https."
    ),
];

/// Senhas e chaves escritas no código. O grupo 1 é o pedaço a cobrir.
const SEGREDOS: &[(&str, &str)] = &[
    (
        "Chave privada",
        r"(-----BEGIN (?:RSA |EC |OPENSSH |DSA |PGP )?PRIVATE KEY)",
    ),
    ("Chave da Anthropic", r"\b(sk-ant-[A-Za-z0-9_-]{20,})"),
    ("Chave do OpenRouter", r"\b(sk-or-[A-Za-z0-9_-]{20,})"),
    ("Chave da OpenAI", r"\b(sk-(?:proj-)?[A-Za-z0-9_-]{32,})"),
    ("Chave da AWS", r"\b((?:AKIA|ASIA)[A-Z0-9]{16})\b"),
    ("Chave do Google", r"\b(AIza[A-Za-z0-9_-]{35})"),
    (
        "Token do GitHub",
        r"\b(gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,})",
    ),
    ("Token do Slack", r"\b(xox[abprs]-[A-Za-z0-9-]{10,})"),
    (
        "Chave de pagamento",
        r"\b((?:sk|rk)_live_[A-Za-z0-9]{16,}|APP_USR-[A-Za-z0-9-]{30,})",
    ),
    ("Token do Telegram", r"\b(\d{8,10}:AA[A-Za-z0-9_-]{32,})"),
    (
        "Crachá de acesso (JWT)",
        r"\b(eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,})",
    ),
    (
        "Senha dentro de um endereço",
        r#"\b[a-z][a-z0-9+]{2,}://[^\s:/@"']+:([^\s@/"'${}<>]{3,})@"#,
    ),
    (
        "Senha escrita no código",
        r#"(?i)\b[\w.-]*(?:senha|password|passwd|secret|segredo|api_?key|access_?key|auth_?token|private_?key|client_?secret)[\w-]*["']?\s*(?::=|=>|[:=])\s*["'`]([^"'`\s]{6,})["'`]"#,
    ),
];
/// Valores que só parecem segredo.
const FALSOS: &str = r"(?i)^(x{3,}|\*+|\.{3,}|•+|change_?me.*|your[_-].*|sua?[_-].*|seu[_-].*|example.*|exemplo.*|test(e|ing)?\d*|password\d*|senha\d*|placeholder.*|undefined|null|none|true|false|\$\{.*|\$[a-z_]\w*/.*|\{\{.*|<.*>|process\.env.*|os\.environ.*|env\(.*|https?://.*|/.*|[a-z]+([_-][a-z]+)+)$";

static CONJUNTO: LazyLock<RegexSet> =
    LazyLock::new(|| RegexSet::new(REGRAS.iter().map(|r| r.procura)).expect("regras válidas"));
static EXCETO: LazyLock<Vec<Option<Regex>>> = LazyLock::new(|| {
    REGRAS
        .iter()
        .map(|r| (!r.exceto.is_empty()).then(|| Regex::new(r.exceto).expect("exceção válida")))
        .collect()
});
static CHAVES: LazyLock<Vec<(&str, Regex)>> = LazyLock::new(|| {
    SEGREDOS
        .iter()
        .map(|(n, r)| (*n, Regex::new(r).expect("segredo válido")))
        .collect()
});
static FALSO: LazyLock<Regex> = LazyLock::new(|| Regex::new(FALSOS).expect("válida"));

/// As regras que batem nesta linha.
pub fn da_linha(linha: &str, extensao: &str) -> Vec<&'static Regra> {
    CONJUNTO
        .matches(linha)
        .into_iter()
        .filter(|i| {
            let r = &REGRAS[*i];
            (r.onde.is_empty() || r.onde.split(' ').any(|e| e == extensao))
                && EXCETO[*i].as_ref().is_none_or(|x| !x.is_match(linha))
        })
        .map(|i| &REGRAS[i])
        .collect()
}

/// O tipo do primeiro segredo da linha, se houver.
pub fn segredo(linha: &str) -> Option<&'static str> {
    CHAVES.iter().find_map(|(nome, r)| {
        r.captures_iter(linha)
            .any(|c| c.get(1).is_some_and(|v| !FALSO.is_match(v.as_str())))
            .then_some(*nome)
    })
}

/// Cobre tudo o que parecer senha ou chave.
pub fn cobrir(texto: &str) -> String {
    let mut t = texto.to_owned();
    for (_, r) in CHAVES.iter() {
        let mut novo = String::with_capacity(t.len());
        let mut ate = 0;
        for c in r.captures_iter(&t) {
            let Some(v) = c.get(1).filter(|v| !v.as_str().starts_with("-----")) else {
                continue;
            };
            novo += &t[ate..v.start()];
            novo.extend(v.as_str().chars().take(3));
            novo += "••••••";
            ate = v.end();
        }
        novo += &t[ate..];
        t = novo;
    }
    t
}

#[cfg(test)]
mod testes {
    use super::*;

    fn nomes(linha: &str, e: &str) -> Vec<&'static str> {
        da_linha(linha, e).iter().map(|r| r.nome).collect()
    }

    #[test]
    fn acha_o_que_e_perigoso() {
        for (regra, e, linha) in [
            (
                "sql-montado",
                "js",
                r#"db.query("SELECT * FROM users WHERE id = " + req.query.id)"#,
            ),
            (
                "sql-montado",
                "js",
                "db.query(`SELECT * FROM users WHERE id = ${id}`)",
            ),
            (
                "sql-montado",
                "py",
                r#"cur.execute("SELECT * FROM users WHERE nome = '%s'" % nome)"#,
            ),
            (
                "sql-montado",
                "java",
                r#"st.executeQuery("DELETE FROM conta WHERE id=" + id);"#,
            ),
            (
                "sql-fstring",
                "py",
                r#"cur.execute(f"SELECT * FROM users WHERE id = {id}")"#,
            ),
            (
                "sql-php",
                "php",
                r#"mysqli_query($c, "SELECT * FROM u WHERE id = $id");"#,
            ),
            (
                "sql-rust",
                "rs",
                r#"let q = format!("SELECT * FROM u WHERE id = {id}");"#,
            ),
            ("nosql", "js", "User.findOne(req.body)"),
            ("comando", "py", r#"os.system("ping " + host)"#),
            ("comando", "py", "subprocess.run(cmd, shell=True)"),
            ("comando", "js", "exec(`ls ${pasta}`)"),
            ("eval", "py", "x = eval(texto)"),
            ("html-cru", "js", "el.innerHTML = nome"),
            ("eco-php", "php", r#"echo "Olá " . $_GET['nome'];"#),
            ("caminho", "js", "fs.readFile(req.query.nome, cb)"),
            ("desserializa", "py", "d = pickle.loads(corpo)"),
            ("desserializa", "py", "yaml.load(texto)"),
            ("hash-fraco", "py", "h = hashlib.md5(x)"),
            (
                "senha-hash-rapido",
                "py",
                "h = hashlib.sha256(senha.encode()).hexdigest()",
            ),
            ("cifra-fraca", "py", "c = AES.new(chave, AES.MODE_ECB)"),
            (
                "cifra-fraca",
                "js",
                "crypto.createCipheriv('aes-128-ecb', k, null)",
            ),
            ("iv-fixo", "py", r#"iv = b"1234567890123456""#),
            (
                "sorteio-fraco",
                "js",
                "const token = Math.random().toString(36)",
            ),
            ("tls-desligado", "py", "requests.get(u, verify=False)"),
            ("tls-desligado", "js", "rejectUnauthorized: false"),
            (
                "jwt-solto",
                "py",
                r#"jwt.decode(t, options={"verify_signature": False})"#,
            ),
            ("compara-senha", "js", "if (req.body.senha === user.senha)"),
            ("cors", "js", "app.use(cors())"),
            ("debug", "py", "app.run(debug=True)"),
        ] {
            assert!(
                nomes(linha, e).contains(&regra),
                "{regra}: {linha} -> {:?}",
                nomes(linha, e)
            );
        }
    }

    #[test]
    fn deixa_em_paz_o_que_esta_certo() {
        for (e, linha) in [
            (
                "py",
                r#"cur.execute("SELECT * FROM users WHERE id = %s", (id,))"#,
            ),
            (
                "js",
                r#"db.query("SELECT * FROM users WHERE id = $1", [id])"#,
            ),
            ("rs", r#"con.execute("DELETE FROM x WHERE id = ?", [id])?;"#),
            // Em maiúsculas é constante do programa, não vem de fora.
            (
                "rs",
                r#"&format!("UPDATE x SET em = {AGORA} WHERE id = ?"),"#,
            ),
            ("sh", r#"export MEU_SECRET_TOOL="$b/segredo""#),
            ("js", r#"const t = "Selecione um item da lista" + nome"#),
            ("js", "const m = /a/.exec(texto)"),
            ("py", r#"subprocess.run(["ls", pasta])"#),
            ("py", "yaml.safe_load(texto)"),
            ("py", "yaml.load(texto, Loader=yaml.SafeLoader)"),
            ("js", "el.textContent = nome"),
            ("js", "el.innerHTML = ''"),
            ("py", "h = hashlib.sha256(dados).hexdigest()"),
            ("py", "h = bcrypt.hashpw(senha.encode(), bcrypt.gensalt())"),
            ("py", "token = secrets.token_urlsafe(32)"),
            ("js", "const cor = Math.random()"),
            ("js", "fetch('http://localhost:3000/a')"),
            ("js", "if (senha === null) return"),
        ] {
            assert_eq!(nomes(linha, e), Vec::<&str>::new(), "{linha}");
        }
    }

    #[test]
    fn acha_e_cobre_segredos() {
        let chave = format!("sk-ant-{}", "a1B2".repeat(8));
        for (linha, some) in [
            (format!("KEY = {chave}"), chave.as_str()),
            (r#"password = "Xk29!mfp0""#.to_owned(), "Xk29!mfp0"),
            ("DB=postgres://ana:h7Gt2kk9@db/x".to_owned(), "h7Gt2kk9"),
        ] {
            assert!(segredo(&linha).is_some(), "{linha}");
            assert!(!cobrir(&linha).contains(some), "{}", cobrir(&linha));
        }
        for linha in [
            "password = os.environ['X']",
            r#"password = "changeme""#,
            r#"senha: "${SENHA}""#,
            r#"label_password = "digite_sua_senha""#,
            "https://site.com/a:b@c",
        ] {
            assert_eq!(segredo(linha), None, "{linha}");
        }
    }
}
