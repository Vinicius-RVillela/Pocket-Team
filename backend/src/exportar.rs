//! Uma missão inteira em um documento do Word ou em PDF, na pasta Documentos.
//!
//! O texto dos agentes vira blocos (títulos, listas, código, tabelas) e daí sai o
//! documento. O Word é montado aqui mesmo; o PDF é impresso pelo Firefox, oculto,
//! com um perfil descartável, sem rede e sem scripts.

use crate::{
    banco::Banco,
    erro::{Erro, Resultado},
    navegador, quadro,
};
use serde::Deserialize;
use serde_json::Value;
use std::{
    fs::{self, DirBuilder, OpenOptions},
    io::Write,
    os::unix::fs::{DirBuilderExt, OpenOptionsExt},
    path::{Path, PathBuf},
};

#[derive(Clone, Copy, Deserialize, PartialEq)]
#[serde(rename_all = "lowercase")]
pub enum Formato {
    Pdf,
    Docx,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Pedido {
    formato: Formato,
}

#[derive(Clone, Debug, Default, PartialEq)]
struct Trecho {
    texto: String,
    negrito: bool,
    italico: bool,
    codigo: bool,
}

#[derive(Debug, PartialEq)]
enum Bloco {
    Titulo(usize, Vec<Trecho>),
    Paragrafo(Vec<Trecho>),
    /// Recuo, marca ("•" ou "1.") e texto.
    Item(usize, String, Vec<Trecho>),
    Codigo(String),
    Tabela(Vec<Vec<Vec<Trecho>>>),
}

fn trechos(t: &str) -> Vec<Trecho> {
    let c: Vec<char> = t.chars().collect();
    let mut r: Vec<Trecho> = Vec::new();
    let mut atual = Trecho::default();
    let tem = |i: usize, m: &str| m.chars().enumerate().all(|(k, x)| c.get(i + k) == Some(&x));
    let fecha = |i: usize, m: &str| (i..c.len()).any(|j| tem(j, m));
    fn soltar(r: &mut Vec<Trecho>, a: &mut Trecho) {
        if !a.texto.is_empty() {
            r.push(a.clone());
            a.texto.clear();
        }
    }
    let mut i = 0;
    while i < c.len() {
        if atual.codigo {
            if c[i] == '`' {
                soltar(&mut r, &mut atual);
                atual.codigo = false;
            } else {
                atual.texto.push(c[i]);
            }
            i += 1;
        } else if c[i] == '`' && fecha(i + 1, "`") {
            soltar(&mut r, &mut atual);
            atual.codigo = true;
            i += 1;
        } else if tem(i, "**") && (atual.negrito || fecha(i + 2, "**")) {
            soltar(&mut r, &mut atual);
            atual.negrito = !atual.negrito;
            i += 2;
        } else if c[i] == '*'
            && if atual.italico {
                i > 0 && !c[i - 1].is_whitespace()
            } else {
                c.get(i + 1)
                    .is_some_and(|x| !x.is_whitespace() && *x != '*')
                    && (i == 0 || !c[i - 1].is_alphanumeric())
                    && fecha(i + 2, "*")
            }
        {
            soltar(&mut r, &mut atual);
            atual.italico = !atual.italico;
            i += 1;
        } else {
            atual.texto.push(c[i]);
            i += 1;
        }
    }
    soltar(&mut r, &mut atual);
    r
}

fn celulas(l: &str) -> Vec<&str> {
    l.trim()
        .trim_matches('|')
        .split('|')
        .map(str::trim)
        .collect()
}

fn divisoria(l: &str) -> bool {
    l.contains('-') && l.contains('|') && l.chars().all(|c| matches!(c, '|' | '-' | ':' | ' '))
}

/// "- x", "* x", "1. x": devolve a marca e o resto.
fn item(l: &str) -> Option<(String, &str)> {
    for m in ["- ", "* ", "+ ", "• "] {
        if let Some(r) = l.strip_prefix(m) {
            return Some(("•".into(), r));
        }
    }
    let n = l.bytes().take_while(u8::is_ascii_digit).count();
    let r = l[n..]
        .strip_prefix(". ")
        .or_else(|| l[n..].strip_prefix(") "))?;
    (1..=3).contains(&n).then(|| (format!("{}.", &l[..n]), r))
}

/// `base` empurra os títulos do texto para baixo dos do documento.
fn blocos(texto: &str, base: usize) -> Vec<Bloco> {
    let linhas: Vec<&str> = texto.lines().collect();
    let (mut r, mut solto) = (Vec::new(), String::new());
    fn fechar(r: &mut Vec<Bloco>, solto: &mut String) {
        if !solto.is_empty() {
            r.push(Bloco::Paragrafo(trechos(solto)));
            solto.clear();
        }
    }
    let mut i = 0;
    while i < linhas.len() {
        let (l, t) = (linhas[i], linhas[i].trim());
        i += 1;
        let sinais = t.bytes().take_while(|b| *b == b'#').count();
        if t.starts_with("```") {
            fechar(&mut r, &mut solto);
            let mut codigo = Vec::new();
            while i < linhas.len() && !linhas[i].trim().starts_with("```") {
                codigo.push(linhas[i]);
                i += 1;
            }
            i += 1;
            r.push(Bloco::Codigo(codigo.join("\n")));
        } else if (1..=6).contains(&sinais) && t[sinais..].starts_with(' ') {
            fechar(&mut r, &mut solto);
            r.push(Bloco::Titulo(
                (base + sinais).min(6),
                trechos(t[sinais..].trim()),
            ));
        } else if t.contains('|') && linhas.get(i).is_some_and(|p| divisoria(p)) {
            fechar(&mut r, &mut solto);
            let mut tabela = vec![celulas(t)];
            i += 1;
            while i < linhas.len() && linhas[i].contains('|') {
                tabela.push(celulas(linhas[i]));
                i += 1;
            }
            let largura = tabela[0].len();
            r.push(Bloco::Tabela(
                tabela
                    .into_iter()
                    .map(|mut l| {
                        l.resize(largura, "");
                        l.into_iter().map(trechos).collect()
                    })
                    .collect(),
            ));
        } else if let Some((marca, resto)) = item(t) {
            fechar(&mut r, &mut solto);
            let recuo = l.len() - l.trim_start().len();
            r.push(Bloco::Item((recuo / 2).min(4), marca, trechos(resto)));
        } else if t.is_empty() || (t.len() > 2 && t.bytes().all(|b| b == b'-')) {
            fechar(&mut r, &mut solto);
        } else {
            if !solto.is_empty() {
                solto.push('\n');
            }
            solto += t;
        }
    }
    fechar(&mut r, &mut solto);
    r
}

fn simples(t: impl Into<String>) -> Vec<Trecho> {
    vec![Trecho {
        texto: t.into(),
        ..Default::default()
    }]
}

fn montar(m: &Value, sala: &str, quando: &str) -> (String, Vec<Bloco>) {
    let s = |v: &Value| v.as_str().unwrap_or_default().to_owned();
    let pedido = s(&m["pedido"]);
    let primeira = pedido
        .lines()
        .find(|l| !l.trim().is_empty())
        .unwrap_or("Missão");
    let mut titulo: String = primeira.trim().chars().take(90).collect();
    if primeira.trim().chars().count() > 90 {
        titulo += "…";
    }
    let estado = match m["estado"].as_str() {
        Some("concluida") => "Pronta",
        Some("ativa") => "Em andamento",
        Some("erro") => "Terminou com erro",
        _ => "Parada",
    };
    let mut b = vec![
        Bloco::Titulo(1, simples(&titulo)),
        Bloco::Paragrafo(simples(format!("Sala {sala} · {quando} · {estado}"))),
        Bloco::Titulo(2, simples("Pedido")),
    ];
    b.extend(blocos(&pedido, 2));
    if let Some(r) = m["resultado"].as_str() {
        b.push(Bloco::Titulo(2, simples("Resultado")));
        b.extend(blocos(r, 2));
    }
    let lista = |c: &str| m[c].as_array().cloned().unwrap_or_default();
    let tarefas = lista("tarefas");
    if !tarefas.is_empty() {
        b.push(Bloco::Titulo(2, simples("O que cada um fez")));
    }
    for t in tarefas {
        b.push(Bloco::Titulo(3, simples(s(&t["titulo"]))));
        let quem = t["agente"].as_str().or(t["sala"].as_str()).unwrap_or("?");
        let como = match (t["estado"].as_str(), t["conferida"].as_str()) {
            (Some("falhou"), _) => " · Não deu certo",
            (_, Some("aprovada")) => " · Conferida por um colega",
            (_, Some("ressalvas")) => " · Conferida, com ressalvas",
            _ => "",
        };
        b.push(Bloco::Paragrafo(simples(format!("{quem}{como}"))));
        b.extend(blocos(&s(&t["resultado"]), 3));
    }
    let notas = lista("anotacoes");
    if !notas.is_empty() {
        b.push(Bloco::Titulo(2, simples("Anotações da equipe")));
        for n in notas {
            let texto = format!(
                "{}: {}",
                n["agente"].as_str().unwrap_or("?"),
                s(&n["texto"])
            );
            b.push(Bloco::Item(0, "•".into(), simples(texto)));
        }
    }
    let testes = lista("testes");
    if !testes.is_empty() {
        b.push(Bloco::Titulo(2, simples("Testes")));
        for t in testes {
            let como = match t["estado"].as_str() {
                Some("passou") => "passou",
                Some("falhou") => "falhou",
                _ => "não rodou",
            };
            let texto = format!("{}: {como}", s(&t["comando"]));
            b.push(Bloco::Item(0, "•".into(), simples(texto)));
        }
    }
    (titulo, b)
}

/// Serve para XML e HTML. Caracteres de controle são proibidos no XML.
fn escapar(t: &str) -> String {
    let mut r = String::with_capacity(t.len());
    for c in t.chars() {
        match c {
            '&' => r += "&amp;",
            '<' => r += "&lt;",
            '>' => r += "&gt;",
            '"' => r += "&quot;",
            '\n' | '\t' => r.push(c),
            c if c.is_control() || matches!(c, '\u{fffe}' | '\u{ffff}') => {}
            c => r.push(c),
        }
    }
    r
}

// PDF

const ESTILO: &str = "@page{size:A4}body{font:11pt/1.5 'Noto Sans','DejaVu Sans',sans-serif;color:#222;\
    overflow-wrap:anywhere}h1{font-size:20pt;line-height:1.25;margin:0 0 4pt}h2{font-size:14pt;\
    border-bottom:1px solid #ccc;padding-bottom:2pt;margin:20pt 0 6pt}h3{font-size:12pt;margin:14pt 0 2pt}\
    h4,h5,h6{font-size:11pt;margin:10pt 0 2pt}h1,h2,h3,h4{break-after:avoid}p{margin:0 0 7pt;white-space:pre-line}\
    pre,code{font-family:'Noto Sans Mono','DejaVu Sans Mono',monospace;font-size:9pt;background:#f3f3f3}\
    pre{padding:7pt;white-space:pre-wrap;border-radius:4pt}.i{display:flex;gap:5pt;margin:0 0 3pt}\
    table{border-collapse:collapse;margin:0 0 8pt;width:100%}td,th{border:1px solid #bbb;padding:3pt 6pt;\
    text-align:left;vertical-align:top}th{background:#f3f3f3}tr{break-inside:avoid}h1+p{color:#666}";

fn html_de(t: &[Trecho]) -> String {
    t.iter()
        .map(|t| {
            let mut x = escapar(&t.texto);
            if t.codigo {
                x = format!("<code>{x}</code>");
            }
            if t.italico {
                x = format!("<i>{x}</i>");
            }
            if t.negrito {
                x = format!("<b>{x}</b>");
            }
            x
        })
        .collect()
}

fn html(titulo: &str, blocos: &[Bloco]) -> String {
    let mut r = format!(
        "<!DOCTYPE html><html lang=\"pt-BR\"><head><meta charset=\"utf-8\"><meta \
         http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; style-src 'unsafe-inline'\">\
         <title>{}</title><style>{ESTILO}</style></head><body>",
        escapar(titulo)
    );
    for b in blocos {
        r += &match b {
            Bloco::Titulo(n, t) => format!("<h{n}>{}</h{n}>", html_de(t)),
            Bloco::Paragrafo(t) => format!("<p>{}</p>", html_de(t)),
            Bloco::Item(recuo, marca, t) => format!(
                "<div class=\"i\" style=\"margin-left:{}pt\"><span>{marca}</span><div>{}</div></div>",
                8 + recuo * 14,
                html_de(t)
            ),
            Bloco::Codigo(c) => format!("<pre>{}</pre>", escapar(c)),
            Bloco::Tabela(linhas) => {
                let mut x = String::from("<table>");
                for (i, l) in linhas.iter().enumerate() {
                    let tag = if i == 0 { "th" } else { "td" };
                    x += "<tr>";
                    for c in l {
                        x += &format!("<{tag}>{}</{tag}>", html_de(c));
                    }
                    x += "</tr>";
                }
                x + "</table>"
            }
        };
    }
    r + "</body></html>"
}

// Word

const TIPOS: &str = r#"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/></Types>"#;
const RAIZ: &str = r#"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="r1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>"#;
const PARTES: &str = r#"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="r1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>"#;
const W: &str = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";

fn estilos() -> String {
    let mut r = format!(
        "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><w:styles xmlns:w=\"{W}\"><w:docDefaults>\
         <w:rPrDefault><w:rPr><w:rFonts w:ascii=\"Calibri\" w:hAnsi=\"Calibri\" w:cs=\"Calibri\"/><w:sz w:val=\"22\"/>\
         <w:lang w:val=\"pt-BR\"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after=\"120\" w:line=\"276\" \
         w:lineRule=\"auto\"/></w:pPr></w:pPrDefault></w:docDefaults><w:style w:type=\"paragraph\" w:default=\"1\" \
         w:styleId=\"Normal\"><w:name w:val=\"Normal\"/></w:style>"
    );
    for (n, tamanho) in [(1, 40), (2, 30), (3, 26), (4, 24), (5, 22), (6, 22)] {
        r += &format!(
            "<w:style w:type=\"paragraph\" w:styleId=\"Heading{n}\"><w:name w:val=\"heading {n}\"/><w:basedOn \
             w:val=\"Normal\"/><w:next w:val=\"Normal\"/><w:qFormat/><w:pPr><w:keepNext/><w:spacing w:before=\"{}\" \
             w:after=\"80\"/><w:outlineLvl w:val=\"{}\"/></w:pPr><w:rPr><w:b/><w:sz w:val=\"{tamanho}\"/></w:rPr></w:style>",
            if n == 1 { 0 } else { 280 },
            n - 1
        );
    }
    r + "</w:styles>"
}

fn word_de(t: &[Trecho]) -> String {
    t.iter()
        .map(|t| {
            let mut p = String::new();
            if t.codigo {
                p += "<w:rFonts w:ascii=\"Consolas\" w:hAnsi=\"Consolas\" w:cs=\"Consolas\"/>";
            }
            if t.negrito {
                p += "<w:b/>";
            }
            if t.italico {
                p += "<w:i/>";
            }
            let texto = t
                .texto
                .split('\n')
                .map(|l| format!("<w:t xml:space=\"preserve\">{}</w:t>", escapar(l)))
                .collect::<Vec<_>>()
                .join("<w:br/>");
            format!("<w:r><w:rPr>{p}</w:rPr>{texto}</w:r>")
        })
        .collect()
}

fn word(blocos: &[Bloco]) -> String {
    let mut r = format!(
        "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><w:document xmlns:w=\"{W}\"><w:body>"
    );
    for b in blocos {
        r += &match b {
            Bloco::Titulo(n, t) => format!(
                "<w:p><w:pPr><w:pStyle w:val=\"Heading{n}\"/></w:pPr>{}</w:p>",
                word_de(t)
            ),
            Bloco::Paragrafo(t) => format!("<w:p>{}</w:p>", word_de(t)),
            Bloco::Item(recuo, marca, t) => {
                let e = 360 * (recuo + 1);
                format!(
                    "<w:p><w:pPr><w:tabs><w:tab w:val=\"left\" w:pos=\"{e}\"/></w:tabs><w:spacing w:after=\"60\"/>\
                     <w:ind w:left=\"{e}\" w:hanging=\"360\"/></w:pPr><w:r><w:t>{marca}</w:t><w:tab/></w:r>{}</w:p>",
                    word_de(t)
                )
            }
            Bloco::Codigo(c) => format!(
                "<w:p><w:pPr><w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"F3F3F3\"/></w:pPr>{}</w:p>",
                word_de(&[Trecho {
                    texto: c.clone(),
                    codigo: true,
                    ..Default::default()
                }])
            ),
            Bloco::Tabela(linhas) => {
                let bordas: String = ["top", "left", "bottom", "right", "insideH", "insideV"]
                    .iter()
                    .map(|l| {
                        format!(
                            "<w:{l} w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"BBBBBB\"/>"
                        )
                    })
                    .collect();
                let mut x = format!(
                    "<w:tbl><w:tblPr><w:tblW w:w=\"5000\" w:type=\"pct\"/><w:tblBorders>{bordas}</w:tblBorders></w:tblPr>\
                     <w:tblGrid>{}</w:tblGrid>",
                    "<w:gridCol/>".repeat(linhas[0].len())
                );
                for (i, l) in linhas.iter().enumerate() {
                    x += "<w:tr>";
                    for c in l {
                        let mut c = c.clone();
                        c.iter_mut().for_each(|t| t.negrito |= i == 0);
                        x += &format!(
                            "<w:tc><w:tcPr><w:tcW w:w=\"0\" w:type=\"auto\"/></w:tcPr><w:p>{}</w:p></w:tc>",
                            word_de(&c)
                        );
                    }
                    x += "</w:tr>";
                }
                x + "</w:tbl><w:p/>"
            }
        };
    }
    r + "<w:sectPr><w:pgSz w:w=\"11906\" w:h=\"16838\"/><w:pgMar w:top=\"1134\" w:right=\"1134\" w:bottom=\"1134\" \
         w:left=\"1134\" w:header=\"567\" w:footer=\"567\" w:gutter=\"0\"/></w:sectPr></w:body></w:document>"
}

fn crc(dados: &[u8]) -> u32 {
    !dados.iter().fold(!0_u32, |c, b| {
        (0..8).fold(c ^ u32::from(*b), |c, _| {
            (c >> 1) ^ (0xEDB8_8320 & (c & 1).wrapping_neg())
        })
    })
}

/// Um zip sem compressão, que é o que um .docx é por fora.
fn zip(arquivos: &[(&str, &[u8])]) -> Vec<u8> {
    let (mut r, mut indice) = (Vec::new(), Vec::new());
    for (nome, dados) in arquivos {
        let mut cabeca = Vec::new();
        // Versão 2.0, nomes em UTF-8, sem compressão, 1º de janeiro de 1980.
        for n in [20_u16, 0x0800, 0, 0, 0x0021] {
            cabeca.extend(n.to_le_bytes());
        }
        let tamanho = dados.len() as u32;
        for n in [crc(dados), tamanho, tamanho] {
            cabeca.extend(n.to_le_bytes());
        }
        cabeca.extend((nome.len() as u16).to_le_bytes());
        cabeca.extend([0, 0]);
        let onde = r.len() as u32;
        r.extend(b"PK\x03\x04");
        r.extend(&cabeca);
        r.extend(nome.as_bytes());
        r.extend(*dados);
        indice.extend(b"PK\x01\x02\x14\x00");
        indice.extend(&cabeca);
        indice.extend([0; 10]);
        indice.extend(onde.to_le_bytes());
        indice.extend(nome.as_bytes());
    }
    let (onde, n) = (r.len() as u32, arquivos.len() as u16);
    r.extend(&indice);
    r.extend(b"PK\x05\x06\0\0\0\0");
    r.extend(n.to_le_bytes());
    r.extend(n.to_le_bytes());
    r.extend((indice.len() as u32).to_le_bytes());
    r.extend(onde.to_le_bytes());
    r.extend([0, 0]);
    r
}

// Arquivo

pub fn documentos() -> PathBuf {
    if let Some(p) = std::env::var_os("EQUIPE_CLAUDIO_DOCUMENTOS") {
        return p.into();
    }
    let casa = std::env::home_dir().unwrap_or_default();
    std::process::Command::new("xdg-user-dir")
        .arg("DOCUMENTS")
        .output()
        .ok()
        .and_then(|s| String::from_utf8(s.stdout).ok())
        .map(|s| PathBuf::from(s.trim()))
        .filter(|p| p.is_absolute() && *p != casa)
        .unwrap_or_else(|| casa.join("Documentos"))
        .join("Pocket Team")
}

fn nome_de_arquivo(t: &str) -> String {
    let limpo: String = t
        .chars()
        .map(|c| {
            if c.is_alphanumeric() || matches!(c, ' ' | '-' | '_' | ',') {
                c
            } else {
                ' '
            }
        })
        .collect();
    let junto = limpo.split_whitespace().collect::<Vec<_>>().join(" ");
    let curto: String = junto.chars().take(60).collect();
    let curto = curto.trim().to_owned();
    if curto.is_empty() {
        "Missão".into()
    } else {
        curto
    }
}

/// Nunca escreve por cima: "nome", "nome (2)", "nome (3)"...
fn guardar(pasta: &Path, nome: &str, fim: &str, dados: &[u8]) -> Resultado<PathBuf> {
    fs::create_dir_all(pasta)?;
    for n in 1..1_000 {
        let p = pasta.join(if n == 1 {
            format!("{nome}.{fim}")
        } else {
            format!("{nome} ({n}).{fim}")
        });
        match OpenOptions::new()
            .write(true)
            .create_new(true)
            .mode(0o600)
            .open(&p)
        {
            Ok(mut a) => {
                a.write_all(dados)?;
                return Ok(p);
            }
            Err(e) if e.kind() == std::io::ErrorKind::AlreadyExists => {}
            Err(e) => return Err(e.into()),
        }
    }
    Err(Erro::conflito("Há documentos demais com esse nome."))
}

pub async fn exportar(banco: &Banco, sessao: &Path, missao: i64, p: &Pedido) -> Resultado<PathBuf> {
    let formato = p.formato;
    if formato == Formato::Pdf && !navegador::Navegador::disponivel() {
        return Err(Erro::conflito(
            "O PDF precisa do Firefox e do geckodriver. Use o formato do Word.",
        ));
    }
    let (m, sala, quando) = banco
        .usar(move |c| {
            let d = quadro::detalhe(c, missao)?;
            let (sala, quando): (String, String) = c.query_row(
                "SELECT p.nome, strftime('%d/%m/%Y às %H:%M', m.criada_em, 'localtime')
                 FROM missoes m JOIN projetos p ON p.id = m.projeto_id WHERE m.id = ?",
                [missao],
                |l| Ok((l.get(0)?, l.get(1)?)),
            )?;
            Ok((
                serde_json::to_value(d).map_err(Erro::interno)?,
                sala,
                quando,
            ))
        })
        .await?;
    let (titulo, b) = montar(&m, &sala, &quando);
    let (fim, dados) = match formato {
        Formato::Docx => {
            let (estilos, texto) = (estilos(), word(&b));
            let partes: [(&str, &[u8]); 5] = [
                ("[Content_Types].xml", TIPOS.as_bytes()),
                ("_rels/.rels", RAIZ.as_bytes()),
                ("word/_rels/document.xml.rels", PARTES.as_bytes()),
                ("word/styles.xml", estilos.as_bytes()),
                ("word/document.xml", texto.as_bytes()),
            ];
            ("docx", zip(&partes))
        }
        Formato::Pdf => {
            let pasta = sessao.join(format!("pdf-{missao}-{}", std::process::id()));
            let _ = fs::remove_dir_all(&pasta);
            DirBuilder::new()
                .recursive(true)
                .mode(0o700)
                .create(&pasta)?;
            fs::write(pasta.join("missao.html"), html(&titulo, &b))?;
            let r = navegador::imprimir(&pasta.join("missao.html"), pasta.join("perfil")).await;
            let _ = fs::remove_dir_all(&pasta);
            ("pdf", r.map_err(Erro::conflito)?)
        }
    };
    let nome = nome_de_arquivo(&titulo);
    tokio::task::spawn_blocking(move || guardar(&documentos(), &nome, fim, &dados))
        .await
        .map_err(Erro::interno)?
}

/// Só abre o que saiu daqui.
pub fn achar(caminho: &str) -> Resultado<PathBuf> {
    let p = PathBuf::from(caminho);
    let certo = p.parent() == Some(&documentos())
        && p.extension().is_some_and(|e| e == "pdf" || e == "docx");
    certo
        .then_some(p)
        .ok_or_else(|| Erro::invalido("Esse arquivo não foi exportado por aqui."))
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn entende_o_texto_dos_agentes() {
        let t = "# Oi\nUm **forte** e *leve* com `x*y`.\n- a\n  - b\n1. c\n\n|A|B|\n|-|-|\n|1|\n```rs\nlet a;\n```\n2 * 3 * 4";
        let b = blocos(t, 1);
        assert_eq!(b[0], Bloco::Titulo(2, simples("Oi")));
        let Bloco::Paragrafo(p) = &b[1] else {
            panic!("{b:?}")
        };
        assert!(p[1].negrito && p[3].italico && p[5].codigo && p[5].texto == "x*y");
        assert_eq!(b[3], Bloco::Item(1, "•".into(), simples("b")));
        assert_eq!(b[4], Bloco::Item(0, "1.".into(), simples("c")));
        let Bloco::Tabela(l) = &b[5] else {
            panic!("{b:?}")
        };
        assert_eq!((l.len(), l[1].len()), (2, 2));
        assert_eq!(b[6], Bloco::Codigo("let a;".into()));
        assert_eq!(b[7], Bloco::Paragrafo(simples("2 * 3 * 4")));
        assert!(html("a", &blocos("<script>x</script>", 0)).contains("&lt;script&gt;"));
    }

    #[test]
    fn nomes_e_soma_do_zip() {
        assert_eq!(crc(b"123456789"), 0xCBF4_3926);
        assert_eq!(nome_de_arquivo("../a/b: \"c\"?"), "a b c");
        assert_eq!(nome_de_arquivo("///"), "Missão");
    }
}
