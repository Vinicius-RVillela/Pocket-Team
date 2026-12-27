//! Editar planilhas e PDFs sem programas de fora: XLSX e CSV aqui mesmo; PDF com o Poppler e o
//! Ghostscript do sistema. O original só é trocado quando o usuário manda, e antes vira uma cópia.

use crate::erro::{Erro, Resultado};
use calamine::{Data, Reader, Sheets, open_workbook_auto};
use quick_xml::events::{BytesEnd, BytesStart, BytesText, Event};
use serde::Deserialize;
use serde_json::{Value, json};
use std::{
    collections::BTreeMap,
    fs::{self, File},
    io::{Read, Write},
    path::{Path, PathBuf},
    process::Command,
};

const LINHAS: usize = 200;
const COLUNAS: usize = 26;
const ARQUIVO_MAXIMO: u64 = 30 * 1024 * 1024;
const PAGINAS_MAXIMO: usize = 200;

#[derive(Deserialize, Clone)]
#[serde(deny_unknown_fields)]
pub struct Mudanca {
    linha: u32,
    coluna: u32,
    valor: String,
}

fn falhou(e: impl std::fmt::Display) -> Erro {
    Erro::conflito(format!("Não consegui mexer no arquivo: {e}"))
}

fn extensao(p: &Path) -> String {
    p.extension()
        .unwrap_or_default()
        .to_string_lossy()
        .to_lowercase()
}

fn conferir(p: &Path) -> Resultado<()> {
    let m = fs::metadata(p).map_err(|_| Erro::conflito("O arquivo não está mais no lugar."))?;
    if !m.is_file() || m.len() > ARQUIVO_MAXIMO {
        return Err(Erro::conflito(
            "O arquivo é grande demais (o máximo é 30 MB).",
        ));
    }
    Ok(())
}

/// "nota (editado).xlsx", e "(editado 2)" se já houver.
fn ao_lado(p: &Path, marca: &str) -> PathBuf {
    let nome = p.file_stem().unwrap_or_default().to_string_lossy();
    let ext = extensao(p);
    (1..)
        .map(|n| {
            let n = if n == 1 {
                String::new()
            } else {
                format!(" {n}")
            };
            p.with_file_name(format!("{nome} ({marca}{n}).{ext}"))
        })
        .find(|c| !c.exists())
        .unwrap_or_else(|| p.to_owned())
}

/// Escreve no destino escolhido. Para trocar o original, ele vira "(antes)" primeiro.
fn entregar(original: &Path, conteudo: &[u8], substituir: bool) -> Resultado<PathBuf> {
    if !substituir {
        let novo = ao_lado(original, "editado");
        fs::write(&novo, conteudo)?;
        return Ok(novo);
    }
    fs::copy(original, ao_lado(original, "antes"))?;
    let tmp = ao_lado(original, "salvando");
    fs::write(&tmp, conteudo)?;
    fs::rename(&tmp, original)?;
    Ok(original.to_owned())
}

// Planilhas

/// Os campos de um CSV como estão, sem interpretar.
struct Csv {
    linhas: Vec<Vec<String>>,
    sep: char,
    cabeca: String,
    fim: &'static str,
    antigo: bool,
    marca: bool,
}

fn ler_csv(p: &Path) -> Resultado<Csv> {
    let bytes = fs::read(p)?;
    let marca = bytes.starts_with(b"\xef\xbb\xbf");
    if bytes.starts_with(b"\xff\xfe") || bytes.starts_with(b"\xfe\xff") {
        return Err(Erro::conflito(
            "Este CSV está em UTF-16. Salve como CSV UTF-8 para editar aqui.",
        ));
    }
    let antigo = !marca && std::str::from_utf8(&bytes).is_err();
    let mut texto = if antigo {
        encoding_rs::WINDOWS_1252.decode(&bytes).0.into_owned()
    } else {
        String::from_utf8_lossy(if marca { &bytes[3..] } else { &bytes }).into_owned()
    };
    let fim = if texto.contains("\r\n") { "\r\n" } else { "\n" };
    let mut cabeca = String::new();
    let mut sep = None;
    if let Some((l, resto)) = texto.split_once('\n')
        && l.trim().len() == 5
        && l.starts_with("sep=")
    {
        sep = l.chars().nth(4);
        cabeca = format!("{}{fim}", l.trim_end());
        texto = resto.to_owned();
    }
    let sep = sep.unwrap_or_else(|| crate::planilha::separador(&texto));
    let linhas = crate::planilha::separar(&texto, sep, usize::MAX);
    Ok(Csv {
        linhas,
        sep,
        cabeca,
        fim,
        antigo,
        marca,
    })
}

impl Csv {
    fn bytes(&self) -> Vec<u8> {
        let mut t = self.cabeca.clone();
        for l in &self.linhas {
            let campos: Vec<String> = l
                .iter()
                .map(|c| {
                    if c.contains([self.sep, '"', '\n', '\r']) {
                        format!("\"{}\"", c.replace('"', "\"\""))
                    } else {
                        c.clone()
                    }
                })
                .collect();
            t += &campos.join(&self.sep.to_string());
            t += self.fim;
        }
        if self.antigo {
            return encoding_rs::WINDOWS_1252.encode(&t).0.into_owned();
        }
        let mut b = if self.marca {
            b"\xef\xbb\xbf".to_vec()
        } else {
            Vec::new()
        };
        b.extend(t.into_bytes());
        b
    }
}

fn como_texto(d: &Data) -> String {
    match d {
        Data::Empty => String::new(),
        Data::Float(n) => n.to_string().replace('.', ","),
        Data::DateTime(d) => crate::planilha::escrever_dia(d.as_f64().floor() as i64 - 25_569),
        o => o.to_string(),
    }
}

/// As primeiras linhas e colunas, célula por célula, como se vê numa planilha.
pub fn grade(p: &Path, aba: Option<&str>) -> Resultado<Value> {
    conferir(p)?;
    let ext = extensao(p);
    let mut celulas = vec![vec![json!({"t": ""}); COLUNAS]; LINHAS];
    let (mut linhas, mut colunas) = (0, 0);
    let (abas, nome) = if matches!(ext.as_str(), "csv" | "tsv") {
        let c = ler_csv(p)?;
        linhas = c.linhas.len();
        for (l, linha) in c.linhas.iter().enumerate() {
            colunas = colunas.max(linha.len());
            for (k, v) in linha.iter().take(COLUNAS).enumerate() {
                if l < LINHAS {
                    celulas[l][k] = json!({"t": v});
                }
            }
        }
        (vec!["Planilha".to_owned()], "Planilha".to_owned())
    } else if matches!(ext.as_str(), "xlsx" | "xlsm") {
        let mut livro = open_workbook_auto(p).map_err(falhou)?;
        let abas = livro.sheet_names();
        let nome = aba
            .and_then(|a| abas.iter().find(|x| *x == a))
            .or(abas.first())
            .cloned()
            .ok_or_else(|| Erro::nao_encontrado("Essa aba não existe."))?;
        let Sheets::Xlsx(x) = &mut livro else {
            return Err(Erro::conflito("Este arquivo não é um XLSX."));
        };
        let valores = x.worksheet_range(&nome).map_err(falhou)?;
        let formulas = x.worksheet_formula(&nome).map_err(falhou)?;
        // Uma conta nova ainda não tem resultado: a faixa das contas também conta.
        for (l, c) in [valores.end(), formulas.end()].into_iter().flatten() {
            linhas = linhas.max(l as usize + 1);
            colunas = colunas.max(c as usize + 1);
        }
        for (l, linha) in celulas.iter_mut().enumerate().take(linhas) {
            for (c, celula) in linha.iter_mut().enumerate().take(colunas) {
                let pos = (l as u32, c as u32);
                let t = valores.get_value(pos).map(como_texto).unwrap_or_default();
                let f = formulas.get_value(pos).filter(|f| !f.is_empty());
                *celula = match f {
                    Some(f) => json!({"t": t, "f": f}),
                    None => json!({"t": t}),
                };
            }
        }
        (abas, nome)
    } else {
        return Err(Erro::conflito(
            "Só dá para editar XLSX, XLSM, CSV e TSV. Salve este arquivo como XLSX.",
        ));
    };
    celulas.truncate((linhas + 5).min(LINHAS));
    let largura = (colunas + 2).min(COLUNAS);
    for l in &mut celulas {
        l.truncate(largura);
    }
    Ok(
        json!({"abas": abas, "aba": nome, "celulas": celulas, "linhas": linhas, "colunas": colunas,
        "cortada": linhas > LINHAS || colunas > COLUNAS}),
    )
}

/// "B12" a partir de linha 11, coluna 1.
fn referencia(linha: u32, mut coluna: u32) -> String {
    let mut l = String::new();
    loop {
        l.insert(0, char::from(b'A' + (coluna % 26) as u8));
        if coluna < 26 {
            break;
        }
        coluna = coluna / 26 - 1;
    }
    format!("{l}{}", linha + 1)
}

fn coluna_de(r: &str) -> Option<u32> {
    let mut n = 0u32;
    for c in r.chars().take_while(char::is_ascii_alphabetic) {
        n = n.checked_mul(26)? + u32::from(c.to_ascii_uppercase() as u8 - b'A') + 1;
    }
    n.checked_sub(1)
}

/// "1.234,50" e "12.5" são números; "00123" e o resto são texto.
fn numero(t: &str) -> Option<f64> {
    let s = t.trim();
    let d = s.strip_prefix('-').unwrap_or(s);
    if d.is_empty()
        || !d.starts_with(|c: char| c.is_ascii_digit())
        || (d.len() > 1 && d.starts_with('0') && !d[1..].starts_with([',', '.']))
        || !d
            .chars()
            .all(|c| c.is_ascii_digit() || c == '.' || c == ',')
    {
        return None;
    }
    let milhar = d
        .split(',')
        .next()
        .is_some_and(|i| i.contains('.') && i.split('.').skip(1).all(|g| g.len() == 3));
    if d.contains(',') || milhar {
        s.replace('.', "").replace(',', ".").parse().ok()
    } else {
        s.parse().ok()
    }
}

type Escrever<'a> = quick_xml::Writer<&'a mut Vec<u8>>;

fn atributo(e: &BytesStart, nome: &str) -> Option<String> {
    e.attributes()
        .flatten()
        .find(|a| a.key.as_ref() == nome)
        .map(|a| a.value.into_owned())
}

fn celula_nova(
    w: &mut Escrever,
    linha: u32,
    coluna: u32,
    valor: &str,
    estilo: Option<String>,
) -> Resultado<()> {
    let r = referencia(linha, coluna);
    let mut c = BytesStart::new("c");
    c.push_attribute(("r", r.as_str()));
    if let Some(s) = &estilo {
        c.push_attribute(("s", s.as_str()));
    }
    let abre =
        |w: &mut Escrever, n: &str| w.write_event(Event::Start(BytesStart::new(n.to_owned())));
    let fecha = |w: &mut Escrever, n: &str| w.write_event(Event::End(BytesEnd::new(n.to_owned())));
    let dentro = |w: &mut Escrever, n: &str, t: &str| -> Resultado<()> {
        abre(w, n).map_err(falhou)?;
        w.write_event(Event::Text(BytesText::new(t)))
            .map_err(falhou)?;
        fecha(w, n).map_err(falhou)
    };
    if valor.is_empty() {
        return w.write_event(Event::Empty(c)).map_err(falhou);
    }
    if let Some(f) = valor.strip_prefix('=') {
        w.write_event(Event::Start(c)).map_err(falhou)?;
        dentro(w, "f", f)?;
    } else if let Some(n) = numero(valor) {
        w.write_event(Event::Start(c)).map_err(falhou)?;
        dentro(w, "v", &n.to_string())?;
    } else {
        c.push_attribute(("t", "inlineStr"));
        w.write_event(Event::Start(c)).map_err(falhou)?;
        abre(w, "is").map_err(falhou)?;
        let mut t = BytesStart::new("t");
        t.push_attribute(("xml:space", "preserve"));
        w.write_event(Event::Start(t)).map_err(falhou)?;
        w.write_event(Event::Text(BytesText::new(valor)))
            .map_err(falhou)?;
        fecha(w, "t").map_err(falhou)?;
        fecha(w, "is").map_err(falhou)?;
    }
    fecha(w, "c").map_err(falhou)
}

/// Troca só as células pedidas; estilos, larguras e o resto passam como estavam.
fn remendar_aba(xml: &[u8], mut falta: BTreeMap<u32, BTreeMap<u32, String>>) -> Resultado<Vec<u8>> {
    let mut r = quick_xml::Reader::from_reader(xml);
    let mut saida = Vec::new();
    let mut w = quick_xml::Writer::new(&mut saida);
    let mut buf = Vec::new();
    let (mut linha, mut coluna) = (0u32, 0u32);

    fn linhas_ate(
        w: &mut Escrever,
        falta: &mut BTreeMap<u32, BTreeMap<u32, String>>,
        ate: Option<u32>,
    ) -> Resultado<()> {
        while let Some((&l, _)) = falta.first_key_value() {
            if ate.is_some_and(|a| l >= a) {
                break;
            }
            let celulas = falta.remove(&l).unwrap_or_default();
            let mut row = BytesStart::new("row");
            row.push_attribute(("r", (l + 1).to_string().as_str()));
            w.write_event(Event::Start(row)).map_err(falhou)?;
            for (c, v) in celulas {
                celula_nova(w, l, c, &v, None)?;
            }
            w.write_event(Event::End(BytesEnd::new("row")))
                .map_err(falhou)?;
        }
        Ok(())
    }
    fn celulas_ate(
        w: &mut Escrever,
        falta: &mut BTreeMap<u32, BTreeMap<u32, String>>,
        linha: u32,
        ate: Option<u32>,
    ) -> Resultado<()> {
        let Some(m) = falta.get_mut(&linha) else {
            return Ok(());
        };
        while let Some((&c, _)) = m.first_key_value() {
            if ate.is_some_and(|a| c >= a) {
                break;
            }
            let v = m.remove(&c).unwrap_or_default();
            celula_nova(w, linha, c, &v, None)?;
        }
        if m.is_empty() {
            falta.remove(&linha);
        }
        Ok(())
    }

    loop {
        let ev = r.read_event_into(&mut buf).map_err(falhou)?;
        match ev {
            Event::Eof => break,
            Event::Start(ref e) | Event::Empty(ref e) if e.name().as_ref() == "row" => {
                let vazia = matches!(ev, Event::Empty(_));
                linha = atributo(e, "r")
                    .and_then(|v| v.parse::<u32>().ok())
                    .map_or(linha, |n| n.saturating_sub(1));
                coluna = 0;
                linhas_ate(&mut w, &mut falta, Some(linha))?;
                if vazia && falta.contains_key(&linha) {
                    w.write_event(Event::Start(e.borrow())).map_err(falhou)?;
                    celulas_ate(&mut w, &mut falta, linha, None)?;
                    w.write_event(Event::End(BytesEnd::new("row")))
                        .map_err(falhou)?;
                    linha += 1;
                } else {
                    w.write_event(ev.borrow()).map_err(falhou)?;
                    if vazia {
                        linha += 1;
                    }
                }
            }
            Event::End(ref e) if e.name().as_ref() == "row" => {
                celulas_ate(&mut w, &mut falta, linha, None)?;
                w.write_event(ev.borrow()).map_err(falhou)?;
                linha += 1;
            }
            Event::Start(ref e) | Event::Empty(ref e) if e.name().as_ref() == "c" => {
                let k = atributo(e, "r")
                    .and_then(|v| coluna_de(&v))
                    .unwrap_or(coluna);
                coluna = k + 1;
                celulas_ate(&mut w, &mut falta, linha, Some(k))?;
                let nova = falta.get_mut(&linha).and_then(|m| m.remove(&k));
                match nova {
                    Some(v) => {
                        let estilo = atributo(e, "s");
                        if matches!(ev, Event::Start(_)) {
                            let fim = BytesEnd::new(e.name().as_ref().to_owned());
                            let mut pular = Vec::new();
                            r.read_to_end_into(fim.name(), &mut pular).map_err(falhou)?;
                        }
                        celula_nova(&mut w, linha, k, &v, estilo)?;
                    }
                    None => w.write_event(ev.borrow()).map_err(falhou)?,
                }
            }
            Event::Empty(ref e) if e.name().as_ref() == "sheetData" => {
                w.write_event(Event::Start(e.borrow())).map_err(falhou)?;
                linhas_ate(&mut w, &mut falta, None)?;
                w.write_event(Event::End(BytesEnd::new("sheetData")))
                    .map_err(falhou)?;
            }
            Event::End(ref e) if e.name().as_ref() == "sheetData" => {
                linhas_ate(&mut w, &mut falta, None)?;
                w.write_event(ev.borrow()).map_err(falhou)?;
            }
            _ => w.write_event(ev.borrow()).map_err(falhou)?,
        }
        buf.clear();
    }
    Ok(saida)
}

fn parte(z: &mut zip::ZipArchive<File>, nome: &str) -> Resultado<Vec<u8>> {
    let mut b = Vec::new();
    z.by_name(nome)
        .map_err(falhou)?
        .take(200 * 1024 * 1024)
        .read_to_end(&mut b)?;
    Ok(b)
}

/// O caminho, dentro do arquivo, da aba com este nome.
fn arquivo_da_aba(z: &mut zip::ZipArchive<File>, aba: &str) -> Resultado<String> {
    let procurar = |xml: &[u8], elemento: &str, chave: &str, valor: &str, pegar: &str| {
        let mut r = quick_xml::Reader::from_reader(xml);
        let mut buf = Vec::new();
        loop {
            match r.read_event_into(&mut buf) {
                Ok(Event::Start(e) | Event::Empty(e)) if e.local_name().as_ref() == elemento => {
                    let v = atributo(&e, chave)
                        .and_then(|v| quick_xml::escape::unescape(&v).ok().map(|x| x.into_owned()));
                    if v.as_deref() == Some(valor) {
                        return atributo(&e, pegar);
                    }
                }
                Ok(Event::Eof) | Err(_) => return None,
                _ => {}
            }
            buf.clear();
        }
    };
    let nao = || Erro::nao_encontrado("Essa aba não existe.");
    let livro = parte(z, "xl/workbook.xml")?;
    let id = procurar(&livro, "sheet", "name", aba, "r:id").ok_or_else(nao)?;
    let rels = parte(z, "xl/_rels/workbook.xml.rels")?;
    let alvo = procurar(&rels, "Relationship", "Id", &id, "Target").ok_or_else(nao)?;
    Ok(match alvo.strip_prefix('/') {
        Some(a) => a.to_owned(),
        None => format!("xl/{alvo}"),
    })
}

/// Manda o Excel refazer as contas ao abrir: os resultados guardados ficaram velhos.
fn refazer_contas(livro: &str) -> String {
    let pedido = "fullCalcOnLoad=\"1\"";
    if livro.contains(pedido) {
        return livro.to_owned();
    }
    if livro.contains("<calcPr") {
        return livro.replacen("<calcPr", &format!("<calcPr {pedido}"), 1);
    }
    for depois in ["</definedNames>", "</sheets>"] {
        if livro.contains(depois) {
            return livro.replacen(depois, &format!("{depois}<calcPr {pedido}/>"), 1);
        }
    }
    livro.to_owned()
}

pub fn salvar(
    p: &Path,
    aba: Option<&str>,
    mudancas: &[Mudanca],
    substituir: bool,
) -> Resultado<PathBuf> {
    conferir(p)?;
    if mudancas.is_empty() || mudancas.len() > 5_000 {
        return Err(Erro::invalido(
            "Nada para salvar, ou mudanças demais de uma vez.",
        ));
    }
    if mudancas
        .iter()
        .any(|m| m.linha >= 100_000 || m.coluna >= 1_000 || m.valor.len() > 30_000)
    {
        return Err(Erro::invalido("Célula fora do limite."));
    }
    let ext = extensao(p);
    if matches!(ext.as_str(), "csv" | "tsv") {
        let mut c = ler_csv(p)?;
        for m in mudancas {
            let (l, k) = (m.linha as usize, m.coluna as usize);
            if c.linhas.len() <= l {
                c.linhas.resize(l + 1, Vec::new());
            }
            if c.linhas[l].len() <= k {
                c.linhas[l].resize(k + 1, String::new());
            }
            c.linhas[l][k] = m.valor.clone();
        }
        return entregar(p, &c.bytes(), substituir);
    }
    let atual = grade(p, aba)?;
    let aba = atual["aba"].as_str().unwrap_or_default().to_owned();
    let mut falta: BTreeMap<u32, BTreeMap<u32, String>> = BTreeMap::new();
    for m in mudancas {
        if atual["celulas"][m.linha as usize][m.coluna as usize]["f"].is_string() {
            return Err(Erro::conflito(format!(
                "{} tem uma conta. Mude as células que ela usa.",
                referencia(m.linha, m.coluna)
            )));
        }
        falta
            .entry(m.linha)
            .or_default()
            .insert(m.coluna, m.valor.clone());
    }
    let mut z = zip::ZipArchive::new(File::open(p)?).map_err(falhou)?;
    let folha = arquivo_da_aba(&mut z, &aba)?;
    let nova = remendar_aba(&parte(&mut z, &folha)?, falta)?;
    let livro = refazer_contas(&String::from_utf8_lossy(&parte(&mut z, "xl/workbook.xml")?));
    let mut saida = zip::ZipWriter::new(std::io::Cursor::new(Vec::new()));
    let jeito = zip::write::SimpleFileOptions::default()
        .compression_method(zip::CompressionMethod::Deflated);
    for i in 0..z.len() {
        let f = z.by_index_raw(i).map_err(falhou)?;
        let nome = f.name().map_err(falhou)?.into_owned();
        let trocado: Option<&[u8]> = if nome == folha {
            Some(&nova)
        } else if nome == "xl/workbook.xml" {
            Some(livro.as_bytes())
        } else {
            None
        };
        match trocado {
            Some(b) => {
                drop(f);
                saida.start_file(nome, jeito).map_err(falhou)?;
                saida.write_all(b)?;
            }
            None => saida.raw_copy_file(f).map_err(falhou)?,
        }
    }
    let bytes = saida.finish().map_err(falhou)?.into_inner();
    entregar(p, &bytes, substituir)
}

// PDF

#[derive(Deserialize, Clone)]
#[serde(deny_unknown_fields)]
pub struct Pagina {
    pub material: i64,
    pagina: u32,
    #[serde(default)]
    giro: u32,
    #[serde(default)]
    texto: String,
    #[serde(default)]
    onde: String,
}

fn rodar(programa: &str, c: &mut Command) -> Resultado<Vec<u8>> {
    let s = c.output().map_err(|_| {
        Erro::conflito(format!(
            "Falta o programa {programa}. Instale os pacotes poppler e ghostscript."
        ))
    })?;
    if !s.status.success() {
        let e = String::from_utf8_lossy(&s.stderr);
        return Err(falhou(e.lines().next().unwrap_or(programa)));
    }
    Ok(s.stdout)
}

fn contar(p: &Path) -> Resultado<usize> {
    let t = rodar("pdfinfo", Command::new("pdfinfo").arg(p))?;
    String::from_utf8_lossy(&t)
        .lines()
        .find_map(|l| l.strip_prefix("Pages:")?.trim().parse().ok())
        .ok_or_else(|| Erro::conflito("Não consegui ler as páginas deste PDF."))
}

/// Quantas páginas tem, com uma foto pequena de cada uma em `pasta`.
pub fn miniaturas(p: &Path, pasta: &Path) -> Resultado<Value> {
    conferir(p)?;
    let total = contar(p)?;
    if total > PAGINAS_MAXIMO {
        return Err(Erro::conflito(
            "O PDF é grande demais (o máximo é 200 páginas).",
        ));
    }
    let _ = fs::remove_dir_all(pasta);
    fs::create_dir_all(pasta)?;
    rodar(
        "pdftoppm",
        Command::new("pdftoppm")
            .args(["-png", "-scale-to", "240"])
            .arg(p)
            .arg(pasta.join("p")),
    )?;
    let mut fotos: Vec<PathBuf> = fs::read_dir(pasta)?.flatten().map(|f| f.path()).collect();
    fotos.sort();
    Ok(json!({"paginas": total, "miniaturas": fotos}))
}

/// O texto como o PostScript entende: Latin-1, com o que não for letra comum em código.
fn em_postscript(t: &str) -> String {
    t.chars()
        .take(200)
        .map(|c| match u32::from(c) {
            n @ (0x28 | 0x29 | 0x5c) => format!("\\{n:03o}"),
            n @ 0x20..0x7f => char::from(n as u8).to_string(),
            n @ 0xa0..=0xff => format!("\\{n:03o}"),
            0x2013 | 0x2014 => "-".into(),
            0x201c | 0x201d => "\"".into(),
            _ => "?".into(),
        })
        .collect()
}

fn carimbar(entrada: &Path, saida: &Path, giro: u32, texto: &str, onde: &str) -> Resultado<()> {
    let info = rodar("pdfinfo", Command::new("pdfinfo").arg(entrada))?;
    let ja: u32 = String::from_utf8_lossy(&info)
        .lines()
        .find_map(|l| l.strip_prefix("Page rot:")?.trim().parse().ok())
        .unwrap_or(0);
    let mut fazer = String::new();
    if !texto.is_empty() {
        let y = match onde {
            "topo" => "h 40 sub",
            "meio" => "h 2 div",
            _ => "28",
        };
        fazer += &format!(
            "gsave /Helvetica findfont dup length dict begin {{1 index /FID ne {{def}} {{pop pop}} ifelse}} forall \
             /Encoding ISOLatin1Encoding def currentdict end /PocketF exch definefont pop /PocketF 16 selectfont 0 setgray \
             currentpagedevice /PageSize get aload pop /h exch def /w exch def \
             ({}) dup stringwidth pop w exch sub 2 div {y} moveto show grestore ",
            em_postscript(texto)
        );
    }
    if giro != 0 {
        fazer += &format!(
            "[ {{ThisPage}} << /Rotate {} >> /PUT pdfmark ",
            (ja + giro) % 360
        );
    }
    let ps = format!(
        "<< /EndPage {{ exch pop 2 ne {{ {fazer} true }} {{ false }} ifelse }} >> setpagedevice"
    );
    rodar(
        "gs",
        Command::new("gs")
            .args([
                "-q",
                "-dNOPAUSE",
                "-dBATCH",
                "-dSAFER",
                "-dAutoRotatePages=/None",
            ])
            .args(["-sDEVICE=pdfwrite", "-o"])
            .arg(saida)
            .args(["-c", &ps, "-f"])
            .arg(entrada),
    )?;
    Ok(())
}

/// Monta um PDF novo com as páginas na ordem pedida. `origens` diz onde está cada material.
pub fn montar(
    origens: &BTreeMap<i64, PathBuf>,
    paginas: &[Pagina],
    pasta: &Path,
    substituir: bool,
) -> Resultado<PathBuf> {
    if paginas.is_empty() || paginas.len() > PAGINAS_MAXIMO {
        return Err(Erro::invalido("Escolha de 1 a 200 páginas."));
    }
    let _ = fs::remove_dir_all(pasta);
    fs::create_dir_all(pasta)?;
    let mut partes = Vec::new();
    for (i, p) in paginas.iter().enumerate() {
        let origem = origens
            .get(&p.material)
            .ok_or_else(|| Erro::nao_encontrado("Falta um dos PDFs."))?;
        conferir(origem)?;
        if p.giro % 90 != 0 || p.giro >= 360 || p.pagina == 0 {
            return Err(Erro::invalido("Página ou giro inválido."));
        }
        let n = p.pagina.to_string();
        let mut saida = pasta.join(format!("{i:04}.pdf"));
        rodar(
            "pdfseparate",
            Command::new("pdfseparate")
                .args(["-f", &n, "-l", &n])
                .arg(origem)
                .arg(&saida),
        )?;
        if p.giro != 0 || !p.texto.trim().is_empty() {
            let outra = pasta.join(format!("{i:04}c.pdf"));
            carimbar(&saida, &outra, p.giro, p.texto.trim(), &p.onde)?;
            saida = outra;
        }
        partes.push(saida);
    }
    let junto = if partes.len() == 1 {
        partes[0].clone()
    } else {
        let j = pasta.join("junto.pdf");
        rodar("pdfunite", Command::new("pdfunite").args(&partes).arg(&j))?;
        j
    };
    let base = &origens[&paginas[0].material];
    let r = entregar(base, &fs::read(junto)?, substituir);
    let _ = fs::remove_dir_all(pasta);
    r
}

#[cfg(test)]
mod testes {
    use super::*;

    fn pasta(nome: &str) -> PathBuf {
        let d = std::env::temp_dir().join(format!("pocket-editar-{nome}-{}", std::process::id()));
        let _ = fs::remove_dir_all(&d);
        fs::create_dir_all(&d).unwrap();
        d
    }

    fn muda(linha: u32, coluna: u32, valor: &str) -> Mudanca {
        Mudanca {
            linha,
            coluna,
            valor: valor.into(),
        }
    }

    #[test]
    fn numeros_do_jeito_brasileiro() {
        assert_eq!(numero("1.234,50"), Some(1234.5));
        assert_eq!(numero("12.5"), Some(12.5));
        assert_eq!(numero("-3"), Some(-3.0));
        assert_eq!(numero("1.000"), Some(1000.0));
        assert_eq!(numero("00123"), None);
        assert_eq!(numero("12 reais"), None);
        assert_eq!(referencia(0, 27), "AB1");
        assert_eq!(coluna_de("AB12"), Some(27));
    }

    #[test]
    fn pdf_junta_gira_e_escreve() {
        let d = pasta("pdf");
        let p = d.join("a.pdf");
        let feito = Command::new("gs")
            .args(["-q", "-dNOPAUSE", "-dBATCH", "-sDEVICE=pdfwrite", "-o"])
            .arg(&p)
            .args(["-c", "/Helvetica 20 selectfont 72 700 moveto (um) show showpage 72 700 moveto (dois) show showpage", "-f"])
            .status();
        // Sem o Ghostscript não há o que testar.
        if !feito.is_ok_and(|s| s.success()) {
            return;
        }
        assert_eq!(miniaturas(&p, &d.join("m")).unwrap()["paginas"], 2);
        let origens = BTreeMap::from([(1, p.clone())]);
        let pag = |pagina, giro, texto: &str| Pagina {
            material: 1,
            pagina,
            giro,
            texto: texto.into(),
            onde: "rodape".into(),
        };
        let novo = montar(
            &origens,
            &[pag(2, 90, ""), pag(1, 0, "Aprovado (ação)")],
            &d.join("o"),
            false,
        )
        .unwrap();
        assert_eq!(contar(&novo).unwrap(), 2);
        let texto = String::from_utf8(
            rodar("pdftotext", Command::new("pdftotext").arg(&novo).arg("-")).unwrap(),
        )
        .unwrap();
        assert!(
            texto.find("dois").unwrap() < texto.find("um").unwrap(),
            "{texto}"
        );
        assert!(texto.contains("Aprovado (ação)"), "{texto}");
        let info = rodar(
            "pdfinfo",
            Command::new("pdfinfo")
                .args(["-f", "1", "-l", "1"])
                .arg(&novo),
        )
        .unwrap();
        let info = String::from_utf8_lossy(&info);
        assert!(
            info.lines()
                .any(|l| l.contains("rot:") && l.trim().ends_with("90")),
            "{info}"
        );
        assert_eq!(contar(&p).unwrap(), 2);
        fs::remove_dir_all(d).unwrap();
    }

    #[test]
    fn csv_guarda_separador_e_copia() {
        let d = pasta("csv");
        let p = d.join("contas.csv");
        fs::write(&p, "nome;valor\r\n\"a; b\";1,5\r\n").unwrap();
        let novo = salvar(&p, None, &[muda(1, 1, "2"), muda(2, 0, "novo")], false).unwrap();
        assert_ne!(novo, p);
        assert_eq!(
            fs::read_to_string(&novo).unwrap(),
            "nome;valor\r\n\"a; b\";2\r\nnovo\r\n"
        );
        assert_eq!(
            fs::read_to_string(&p).unwrap(),
            "nome;valor\r\n\"a; b\";1,5\r\n"
        );
        salvar(&p, None, &[muda(0, 0, "x")], true).unwrap();
        assert!(d.join("contas (antes).csv").exists());
        assert!(fs::read_to_string(&p).unwrap().starts_with("x;valor"));
        fs::remove_dir_all(d).unwrap();
    }

    #[test]
    fn xlsx_troca_so_a_celula_e_protege_a_conta() {
        let d = pasta("xlsx");
        let p = d.join("a.xlsx");
        let mut z = zip::ZipWriter::new(File::create(&p).unwrap());
        for (nome, texto) in [
            (
                "[Content_Types].xml",
                r#"<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"/>"#,
            ),
            (
                "_rels/.rels",
                r#"<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>"#,
            ),
            (
                "xl/workbook.xml",
                r#"<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Contas" sheetId="1" r:id="rId1"/></sheets></workbook>"#,
            ),
            (
                "xl/_rels/workbook.xml.rels",
                r#"<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/></Relationships>"#,
            ),
            (
                "xl/worksheets/sheet1.xml",
                r#"<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData><row r="1"><c r="A1" s="3"><v>10</v></c><c r="C1"><f>A1*2</f><v>20</v></c></row><row r="4"/></sheetData></worksheet>"#,
            ),
        ] {
            z.start_file(nome, zip::write::SimpleFileOptions::default())
                .unwrap();
            z.write_all(texto.as_bytes()).unwrap();
        }
        z.finish().unwrap();
        assert!(salvar(&p, None, &[muda(0, 2, "1")], false).is_err());
        let novo = salvar(
            &p,
            Some("Contas"),
            &[
                muda(0, 0, "12,5"),
                muda(0, 1, "a < b"),
                muda(2, 0, "meio"),
                muda(3, 1, "7"),
                muda(5, 0, "=A1+1"),
            ],
            false,
        )
        .unwrap();
        let g = grade(&novo, None).unwrap();
        let c = &g["celulas"];
        assert_eq!(c[0][0]["t"], "12,5", "{g}");
        assert_eq!(c[0][1]["t"], "a < b");
        assert_eq!(c[0][2]["f"], "A1*2");
        assert_eq!(c[2][0]["t"], "meio");
        assert_eq!(c[3][1]["t"], "7");
        assert_eq!(c[5][0]["f"], "A1+1");
        let mut z = zip::ZipArchive::new(File::open(&novo).unwrap()).unwrap();
        let folha = String::from_utf8(parte(&mut z, "xl/worksheets/sheet1.xml").unwrap()).unwrap();
        assert!(
            folha.contains(r#"<c r="A1" s="3"><v>12.5</v></c>"#),
            "{folha}"
        );
        let livro = String::from_utf8(parte(&mut z, "xl/workbook.xml").unwrap()).unwrap();
        assert!(livro.contains("fullCalcOnLoad"), "{livro}");
        fs::remove_dir_all(d).unwrap();
    }
}
