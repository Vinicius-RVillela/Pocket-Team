//! Planilhas: lê Excel, LibreOffice e CSV e faz as contas aqui, sem IA. O original nunca muda.
//!
//! Números e datas escritos como texto seguem o padrão brasileiro quando há dúvida, e o
//! que não foi entendido é contado e avisado: soma errada calada é pior que nenhuma soma.
use crate::erro::{Erro, Resultado};
use calamine::{Data, Reader, Sheets, open_workbook_auto};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{
    cmp::Ordering,
    collections::HashMap,
    fs::{self, File},
    path::{Path, PathBuf},
    sync::{Arc, Mutex},
    time::SystemTime,
};

const ARQUIVO_MAXIMO: u64 = 30 * 1024 * 1024;
const ABERTO_MAXIMO: u64 = 400 * 1024 * 1024;
const LINHAS_MAXIMO: usize = 200_000;
const COLUNAS_MAXIMO: usize = 200;
const CELULAS_MAXIMO: usize = 4_000_000;
const AMOSTRA: usize = 100;
pub const EXTENSOES: &[&str] = &["xlsx", "xlsm", "xls", "xlsb", "ods", "csv", "tsv"];

#[derive(Clone, Debug, PartialEq)]
pub enum Celula {
    Vazia,
    Numero(f64),
    /// Dias desde 1/1/1970.
    Dia(i64),
    Texto(String),
    /// Um erro de fórmula, como #DIV/0!.
    Erro,
}

#[derive(Clone, Copy, PartialEq, Eq, Serialize, Debug)]
#[serde(rename_all = "lowercase")]
pub enum Tipo {
    Numero,
    Data,
    Texto,
}

#[derive(Serialize, Clone)]
pub struct Coluna {
    pub nome: String,
    pub tipo: Tipo,
    /// "R$", "%", "US$" ou "€", quando os valores trazem.
    unidade: String,
    preenchidas: usize,
    vazias: usize,
    /// Não deu para ler como número ou data, e ficou fora das contas.
    nao_entendidas: usize,
    #[serde(skip_serializing_if = "Option::is_none")]
    contas: Option<Contas>,
    /// Os textos mais comuns, com quantas vezes aparecem.
    #[serde(skip_serializing_if = "Vec::is_empty")]
    comuns: Vec<(String, usize)>,
    distintos: usize,
}

#[derive(Serialize, Clone, PartialEq, Debug)]
pub struct Contas {
    soma: Value,
    media: Value,
    mediana: Value,
    menor: Value,
    maior: Value,
}

pub struct Tabela {
    pub abas: Vec<String>,
    pub aba: String,
    pub colunas: Vec<Coluna>,
    linhas: Vec<Vec<Celula>>,
    avisos: Vec<String>,
}

#[derive(Deserialize, Clone)]
#[serde(deny_unknown_fields)]
pub struct Filtro {
    coluna: String,
    /// igual, diferente, contem, maior, menor, de (a partir de) ou ate.
    op: String,
    valor: Value,
}

#[derive(Deserialize, Clone, Default)]
#[serde(deny_unknown_fields)]
pub struct Consulta {
    #[serde(default)]
    filtros: Vec<Filtro>,
    /// Coluna que junta as linhas.
    agrupar: Option<String>,
    /// Para datas: dia, mes ou ano.
    por: Option<String>,
    /// soma, media, contagem, menor ou maior.
    conta: Option<String>,
    coluna: Option<String>,
    /// valor (do maior para o menor) ou nome.
    ordem: Option<String>,
    limite: Option<usize>,
}

fn invalido(e: impl std::fmt::Display) -> Erro {
    Erro::conflito(format!("Não consegui abrir a planilha: {e}"))
}

// Datas

fn dia_de(ano: i64, mes: i64, dia: i64) -> Option<i64> {
    let bissexto = ano % 4 == 0 && (ano % 100 != 0 || ano % 400 == 0);
    let no_mes = match mes {
        2 => 28 + i64::from(bissexto),
        4 | 6 | 9 | 11 => 30,
        1..=12 => 31,
        _ => return None,
    };
    if !(1..=no_mes).contains(&dia) || !(1000..=9999).contains(&ano) {
        return None;
    }
    let a = if mes <= 2 { ano - 1 } else { ano };
    let era = a.div_euclid(400);
    let (r, m) = (a - era * 400, (mes + 9) % 12);
    Some(era * 146_097 + r * 365 + r / 4 - r / 100 + (153 * m + 2) / 5 + dia - 1 - 719_468)
}

fn partes_do_dia(d: i64) -> (i64, i64, i64) {
    let z = d + 719_468;
    let era = z.div_euclid(146_097);
    let n = z - era * 146_097;
    let r = (n - n / 1460 + n / 36_524 - n / 146_096) / 365;
    let doy = n - (365 * r + r / 4 - r / 100);
    let m = (5 * doy + 2) / 153;
    let mes = if m < 10 { m + 3 } else { m - 9 };
    (
        r + era * 400 + i64::from(mes <= 2),
        mes,
        doy - (153 * m + 2) / 5 + 1,
    )
}

pub fn escrever_dia(d: i64) -> String {
    let (a, m, d) = partes_do_dia(d);
    format!("{d:02}/{m:02}/{a}")
}

/// `americana` troca dia e mês em datas com barra.
fn ler_dia(t: &str, americana: bool) -> Option<i64> {
    let so_data = t.split([' ', 'T']).next()?;
    let resto = t[so_data.len()..].trim_start_matches(['T', ' ']);
    if !resto
        .chars()
        .all(|c| c.is_ascii_digit() || matches!(c, ':' | '.' | 'Z' | '+' | '-'))
    {
        return None;
    }
    let p: Vec<&str> = so_data.split(['/', '-', '.']).collect();
    let [a, b, c] = p[..] else { return None };
    if ![a, b, c]
        .iter()
        .all(|x| !x.is_empty() && x.len() <= 4 && x.bytes().all(|b| b.is_ascii_digit()))
    {
        return None;
    }
    let n = |x: &str| x.parse::<i64>().ok();
    if a.len() == 4 {
        return dia_de(n(a)?, n(b)?, n(c)?);
    }
    let ano = match c.len() {
        4 => n(c)?,
        2 if n(c)? < 70 => 2000 + n(c)?,
        2 => 1900 + n(c)?,
        _ => return None,
    };
    let (dia, mes) = if americana {
        (n(b)?, n(a)?)
    } else {
        (n(a)?, n(b)?)
    };
    dia_de(ano, mes, dia)
}

// Números

/// Tira moeda, sinal e espaços. Devolve os algarismos com pontos e vírgulas, se é negativo e a unidade.
fn despir(t: &str) -> Option<(String, bool, &'static str)> {
    let mut s: String = t
        .chars()
        .filter(|c| !c.is_whitespace() && *c != '\u{a0}' && *c != '\u{202f}')
        .collect();
    let mut unidade = "";
    for (marca, u) in [
        ("R$", "R$"),
        ("US$", "US$"),
        ("$", "US$"),
        ("€", "€"),
        ("%", "%"),
    ] {
        if s.contains(marca) {
            unidade = u;
            s = s.replacen(marca, "", 1);
            break;
        }
    }
    let mut negativo = false;
    if let Some(d) = s.strip_prefix('(').and_then(|x| x.strip_suffix(')')) {
        (s, negativo) = (d.to_owned(), true);
    }
    for sinal in ['-', '−'] {
        if let Some(d) = s.strip_prefix(sinal).or_else(|| s.strip_suffix(sinal)) {
            (s, negativo) = (d.to_owned(), true);
            break;
        }
    }
    let s = s.strip_prefix('+').unwrap_or(&s).to_owned();
    let certo = s.bytes().any(|b| b.is_ascii_digit())
        && s.bytes()
            .all(|b| b.is_ascii_digit() || b == b'.' || b == b',');
    // "00123" é código, não quantidade.
    let codigo = s.len() > 1 && s.starts_with('0') && !s[1..].starts_with(['.', ',']);
    (certo && !codigo).then_some((s, negativo, unidade))
}

#[derive(PartialEq, Clone, Copy, Debug)]
enum Jeito {
    /// 1.234,56
    Brasil,
    /// 1,234.56
    Fora,
    Tanto,
    /// 1.234 ou 1,234: depende de quem escreveu.
    Duvida,
}

fn jeito(s: &str) -> Jeito {
    match (s.rfind('.'), s.rfind(',')) {
        (None, None) => Jeito::Tanto,
        (Some(p), Some(v)) => {
            if v > p {
                Jeito::Brasil
            } else {
                Jeito::Fora
            }
        }
        (Some(p), None) if s.matches('.').count() > 1 => {
            let _ = p;
            Jeito::Brasil
        }
        (None, Some(_)) if s.matches(',').count() > 1 => Jeito::Fora,
        (Some(p), None) => {
            if s.len() - p == 4 {
                Jeito::Duvida
            } else {
                Jeito::Fora
            }
        }
        (None, Some(v)) => {
            if s.len() - v == 4 {
                Jeito::Duvida
            } else {
                Jeito::Brasil
            }
        }
    }
}

fn numero(s: &str, brasil: bool) -> Option<f64> {
    let (milhar, decimal) = if brasil { ('.', ',') } else { (',', '.') };
    let (inteiro, resto) = s.split_once(decimal).unwrap_or((s, ""));
    if resto.contains([milhar, decimal]) {
        return None;
    }
    let grupos: Vec<&str> = inteiro.split(milhar).collect();
    let certo = grupos.len() == 1
        || (grupos[0].len() <= 3
            && !grupos[0].is_empty()
            && grupos[1..].iter().all(|g| g.len() == 3));
    if !certo {
        return None;
    }
    format!(
        "{}.{}",
        if grupos.concat().is_empty() {
            "0".into()
        } else {
            grupos.concat()
        },
        if resto.is_empty() { "0" } else { resto }
    )
    .parse()
    .ok()
}

// Leitura

fn decodificar(b: &[u8]) -> String {
    if let Some((c, _)) = encoding_rs::Encoding::for_bom(b) {
        return c.decode(b).0.into_owned();
    }
    match std::str::from_utf8(b) {
        Ok(t) => t.to_owned(),
        // O Excel brasileiro salva CSV assim.
        Err(_) => encoding_rs::WINDOWS_1252.decode(b).0.into_owned(),
    }
}

pub(crate) fn separar(texto: &str, sep: char, maximo: usize) -> Vec<Vec<String>> {
    let (mut linhas, mut linha, mut campo) = (Vec::new(), Vec::new(), String::new());
    let mut aspas = false;
    let mut l = texto.chars().peekable();
    while let Some(c) = l.next() {
        match c {
            '"' if aspas && l.peek() == Some(&'"') => {
                campo.push('"');
                l.next();
            }
            '"' if aspas => aspas = false,
            '"' if campo.trim().is_empty() => {
                campo.clear();
                aspas = true;
            }
            c if c == sep && !aspas => linha.push(std::mem::take(&mut campo)),
            '\n' if !aspas => {
                linha.push(std::mem::take(&mut campo));
                linhas.push(std::mem::take(&mut linha));
                if linhas.len() >= maximo {
                    return linhas;
                }
            }
            '\r' if !aspas => {}
            c => campo.push(c),
        }
    }
    if !campo.is_empty() || !linha.is_empty() {
        linha.push(campo);
        linhas.push(linha);
    }
    linhas
}

/// O que divide mais linhas do mesmo jeito.
pub(crate) fn separador(texto: &str) -> char {
    [';', '\t', ',', '|']
        .into_iter()
        .max_by_key(|s| {
            let l = separar(texto, *s, 30);
            let mut vezes: HashMap<usize, usize> = HashMap::new();
            for x in l.iter().filter(|x| x.len() > 1) {
                *vezes.entry(x.len()).or_default() += 1;
            }
            // No empate vale o primeiro da lista, que `max_by_key` deixaria por último.
            let ordem = [',', '|', '\t', ';'].iter().position(|x| x == s);
            (vezes.values().max().copied().unwrap_or(0), ordem)
        })
        .unwrap_or(';')
}

fn da_planilha(d: &Data) -> Celula {
    match d {
        Data::Int(n) => Celula::Numero(*n as f64),
        Data::Float(n) if n.is_finite() => Celula::Numero(*n),
        Data::Bool(b) => Celula::Texto(if *b { "Sim" } else { "Não" }.into()),
        Data::DateTime(t) if t.is_duration() => Celula::Numero(t.as_f64()),
        Data::DateTime(t) => {
            let (a, m, d, ..) = t.to_ymd_hms_milli();
            dia_de(a.into(), m.into(), d.into()).map_or(Celula::Erro, Celula::Dia)
        }
        Data::DateTimeIso(t) => {
            ler_dia(t, false).map_or_else(|| Celula::Texto(t.clone()), Celula::Dia)
        }
        Data::DurationIso(t) => Celula::Texto(t.clone()),
        Data::String(t) if t.trim().is_empty() => Celula::Vazia,
        Data::String(t) => Celula::Texto(t.trim().to_owned()),
        Data::Empty => Celula::Vazia,
        Data::Error(_) | Data::Float(_) => Celula::Erro,
    }
}

struct Crua {
    abas: Vec<String>,
    aba: String,
    linhas: Vec<Vec<Celula>>,
    cortou: bool,
    /// Texto separado por vírgula: provavelmente veio de fora do Brasil.
    de_fora: bool,
}

fn abrir_crua(p: &Path, aba: Option<&str>) -> Resultado<Crua> {
    let meta = fs::metadata(p).map_err(|_| Erro::conflito("A planilha não está mais no lugar."))?;
    if !meta.is_file() || meta.len() > ARQUIVO_MAXIMO {
        return Err(Erro::conflito(
            "A planilha é grande demais (o máximo é 30 MB).",
        ));
    }
    let ext = p
        .extension()
        .unwrap_or_default()
        .to_string_lossy()
        .to_lowercase();
    if matches!(ext.as_str(), "csv" | "tsv" | "txt") {
        let texto = decodificar(&fs::read(p)?);
        // O Excel deixa às vezes o separador escrito na primeira linha.
        let (texto, sep) = match texto.split_once('\n') {
            Some((l, resto)) if l.trim().len() == 5 && l.starts_with("sep=") => {
                (resto.to_owned(), l.chars().nth(4).unwrap_or(';'))
            }
            _ => {
                let s = separador(&texto);
                (texto, s)
            }
        };
        let mut l = separar(&texto, sep, LINHAS_MAXIMO + 1);
        let cortou = l.len() > LINHAS_MAXIMO;
        l.truncate(LINHAS_MAXIMO);
        let linhas = l
            .into_iter()
            .map(|l| {
                l.into_iter()
                    .take(COLUNAS_MAXIMO)
                    .map(|c| {
                        if c.trim().is_empty() {
                            Celula::Vazia
                        } else {
                            Celula::Texto(c.trim().to_owned())
                        }
                    })
                    .collect()
            })
            .collect();
        return Ok(Crua {
            abas: vec!["Planilha".into()],
            aba: "Planilha".into(),
            linhas,
            cortou,
            de_fora: sep == ',',
        });
    }
    if ext != "xls" {
        // Um arquivo pequeno pode abrir em muitos gigas.
        let mut z = zip::ZipArchive::new(File::open(p)?).map_err(invalido)?;
        let mut soma = 0_u64;
        for i in 0..z.len() {
            soma = soma.saturating_add(z.by_index_raw(i).map_err(invalido)?.size());
        }
        if soma > ABERTO_MAXIMO {
            return Err(Erro::conflito("A planilha é grande demais para abrir."));
        }
    }
    let mut livro = open_workbook_auto(p).map_err(invalido)?;
    let abas = livro.sheet_names();
    let nome = match aba {
        Some(a) => abas.iter().find(|x| *x == a).cloned(),
        None => abas.first().cloned(),
    };
    let nome = nome.ok_or_else(|| Erro::nao_encontrado("Essa aba não existe."))?;
    let mut linhas: Vec<Vec<Celula>> = Vec::new();
    let (mut cortou, mut celulas) = (false, 0);
    let mut por = |l: usize, c: usize, v: Celula| {
        if l >= LINHAS_MAXIMO || c >= COLUNAS_MAXIMO || celulas >= CELULAS_MAXIMO {
            cortou |= v != Celula::Vazia;
            return;
        }
        if v == Celula::Vazia {
            return;
        }
        if linhas.len() <= l {
            linhas.resize(l + 1, Vec::new());
        }
        if linhas[l].len() <= c {
            celulas += c + 1 - linhas[l].len();
            linhas[l].resize(c + 1, Celula::Vazia);
        }
        linhas[l][c] = v;
    };
    if let Sheets::Xlsx(x) = &mut livro {
        // Célula por célula: uma perdida na última linha não reserva a planilha inteira.
        let mut r = x.worksheet_cells_reader(&nome).map_err(invalido)?;
        while let Some(c) = r.next_cell().map_err(invalido)? {
            let (l, k) = c.get_position();
            por(
                l as usize,
                k as usize,
                da_planilha(&Data::from(c.get_value().clone())),
            );
        }
    } else {
        let faixa = livro.worksheet_range(&nome).map_err(invalido)?;
        let (l0, c0) = faixa.start().unwrap_or((0, 0));
        for (l, c, v) in faixa.used_cells() {
            por(l0 as usize + l, c0 as usize + c, da_planilha(v));
        }
    }
    Ok(Crua {
        abas,
        aba: nome,
        linhas,
        cortou,
        de_fora: false,
    })
}

fn parece_valor(c: &Celula) -> bool {
    match c {
        Celula::Texto(t) => {
            despir(t).is_some() || ler_dia(t, false).is_some() || ler_dia(t, true).is_some()
        }
        Celula::Vazia => false,
        _ => true,
    }
}

/// A linha com os nomes das colunas: a primeira bem preenchida e só com textos.
fn cabecalho(linhas: &[Vec<Celula>]) -> Option<usize> {
    let cheias = |l: &Vec<Celula>| l.iter().filter(|c| **c != Celula::Vazia).count();
    let largura = linhas.iter().take(50).map(cheias).max()?;
    let i = linhas
        .iter()
        .take(30)
        .position(|l| cheias(l) * 10 >= largura * 6 && cheias(l) > 0)?;
    let so_texto = !linhas[i].iter().any(parece_valor);
    (so_texto && linhas.len() > i + 1).then_some(i)
}

fn letra(mut i: usize) -> String {
    let mut s = String::new();
    loop {
        s.insert(0, (b'A' + (i % 26) as u8) as char);
        if i < 26 {
            return s;
        }
        i = i / 26 - 1;
    }
}

fn redondo(n: f64) -> Value {
    let r = (n * 1e6).round() / 1e6;
    if r.fract() == 0.0 && r.abs() < 9e15 {
        json!(r as i64)
    } else {
        json!(r)
    }
}

/// Soma sem o erro que se acumula em listas longas de centavos.
fn somar(v: impl Iterator<Item = f64>) -> f64 {
    let (mut soma, mut resto) = (0.0_f64, 0.0);
    for x in v {
        let t = soma + x;
        resto += if soma.abs() >= x.abs() {
            (soma - t) + x
        } else {
            (x - t) + soma
        };
        soma = t;
    }
    soma + resto
}

fn entender(crua: Crua) -> Tabela {
    let mut avisos = Vec::new();
    if crua.cortou {
        avisos.push(format!("A planilha é maior que o limite: só as primeiras {LINHAS_MAXIMO} linhas e {COLUNAS_MAXIMO} colunas entraram."));
    }
    let mut linhas = crua.linhas;
    let topo = cabecalho(&linhas);
    let nomes = topo.map(|i| linhas[i].clone());
    linhas.drain(..topo.map_or(0, |i| i + 1));
    linhas.retain(|l| l.iter().any(|c| *c != Celula::Vazia));
    if topo.is_none() && !linhas.is_empty() {
        avisos.push("Não achei uma linha com os nomes das colunas: usei as letras.".into());
    }
    // Linha de total somaria tudo duas vezes.
    let antes = linhas.len();
    linhas.retain(|l| {
        let primeira = l.iter().find(|c| **c != Celula::Vazia);
        !matches!(primeira, Some(Celula::Texto(t)) if {
            let t = t.to_lowercase();
            let t = t.trim_end_matches([':', ' ']);
            matches!(t, "total" | "totais" | "subtotal" | "sub-total" | "total geral" | "soma" | "média" | "media")
                || t.starts_with("total geral") || t.starts_with("subtotal ")
        })
    });
    if linhas.len() < antes {
        avisos.push(format!(
            "{} linha(s) de total ficaram fora das contas, para não somar em dobro.",
            antes - linhas.len()
        ));
    }
    let largura = linhas
        .iter()
        .map(Vec::len)
        .max()
        .unwrap_or(0)
        .max(nomes.as_ref().map_or(0, Vec::len));
    let mut usados: HashMap<String, usize> = HashMap::new();
    let mut colunas = Vec::new();
    for c in 0..largura {
        let nome = match nomes.as_ref().and_then(|n| n.get(c)) {
            Some(Celula::Texto(t)) => t
                .split_whitespace()
                .collect::<Vec<_>>()
                .join(" ")
                .chars()
                .take(80)
                .collect(),
            _ => format!("Coluna {}", letra(c)),
        };
        let vez = usados.entry(nome.clone()).or_default();
        *vez += 1;
        let nome = if *vez > 1 {
            format!("{nome} ({vez})")
        } else {
            nome
        };
        colunas.push(coluna(nome, c, &mut linhas, crua.de_fora, &mut avisos));
    }
    Tabela {
        abas: crua.abas,
        aba: crua.aba,
        colunas,
        linhas,
        avisos,
    }
}

/// Decide o tipo da coluna, troca os textos pelos valores e faz as contas.
fn coluna(
    nome: String,
    c: usize,
    linhas: &mut [Vec<Celula>],
    de_fora: bool,
    avisos: &mut Vec<String>,
) -> Coluna {
    let (mut numeros, mut dias, mut cheias) = (0, 0, 0);
    let (mut brasil, mut fora, mut duvida) = (false, false, false);
    let (mut dia_primeiro, mut mes_primeiro, mut com_barra) = (false, false, false);
    let mut unidades: HashMap<&str, usize> = HashMap::new();
    for v in linhas.iter().filter_map(|l| l.get(c)) {
        match v {
            Celula::Vazia => continue,
            Celula::Numero(_) => numeros += 1,
            Celula::Dia(_) => dias += 1,
            Celula::Erro => {}
            Celula::Texto(t) => {
                if let Some((s, _, u)) = despir(t) {
                    numeros += 1;
                    match jeito(&s) {
                        Jeito::Brasil => brasil = true,
                        Jeito::Fora => fora = true,
                        Jeito::Duvida => duvida = true,
                        Jeito::Tanto => {}
                    }
                    if !u.is_empty() {
                        *unidades.entry(u).or_default() += 1;
                    }
                } else if ler_dia(t, false).is_some() || ler_dia(t, true).is_some() {
                    dias += 1;
                    if t.find(['/', '-', '.']).is_some_and(|p| p <= 2) {
                        com_barra = true;
                        dia_primeiro |= ler_dia(t, true).is_none();
                        mes_primeiro |= ler_dia(t, false).is_none();
                    }
                }
            }
        }
        cheias += 1;
    }
    let tipo = if cheias > 0 && numeros * 10 >= cheias * 8 {
        Tipo::Numero
    } else if cheias > 0 && dias * 10 >= cheias * 8 {
        Tipo::Data
    } else {
        Tipo::Texto
    };
    let a_brasileira = if brasil != fora { brasil } else { !de_fora };
    let americana = mes_primeiro && !dia_primeiro;
    if tipo == Tipo::Numero {
        if brasil && fora {
            avisos.push(format!(
                "\"{nome}\" mistura 1.234,56 e 1,234.56: confira os valores."
            ));
        } else if duvida && !brasil && !fora {
            let lido = if a_brasileira {
                "como milhar no padrão brasileiro (1.234 é mil duzentos e trinta e quatro)"
            } else {
                "no padrão americano"
            };
            avisos.push(format!(
                "\"{nome}\" tem números que dão margem a dúvida; li {lido}."
            ));
        }
        if unidades.len() > 1 {
            avisos.push(format!(
                "\"{nome}\" mistura moedas ou porcentagem: a soma pode não fazer sentido."
            ));
        }
    }
    if tipo == Tipo::Data && dia_primeiro && mes_primeiro {
        avisos.push(format!(
            "\"{nome}\" mistura datas com o dia e com o mês na frente."
        ));
    } else if tipo == Tipo::Data && com_barra && americana {
        avisos.push(format!(
            "\"{nome}\" está com o mês na frente do dia; li assim."
        ));
    }
    let mut nao_entendidas = 0;
    for l in linhas.iter_mut() {
        let Some(v) = l.get_mut(c) else { continue };
        let novo = match (&*v, tipo) {
            (Celula::Vazia, _) => continue,
            (Celula::Erro, _) => None,
            (Celula::Texto(t), Tipo::Numero) => despir(t).and_then(|(s, neg, _)| {
                numero(&s, a_brasileira).map(|n| Celula::Numero(if neg { -n } else { n }))
            }),
            (Celula::Texto(t), Tipo::Data) => ler_dia(t, americana).map(Celula::Dia),
            (Celula::Dia(_), Tipo::Numero) | (Celula::Numero(_), Tipo::Data) => None,
            (Celula::Numero(n), Tipo::Texto) => Some(Celula::Texto(redondo(*n).to_string())),
            (Celula::Dia(d), Tipo::Texto) => Some(Celula::Texto(escrever_dia(*d))),
            (v, _) => Some(v.clone()),
        };
        match novo {
            Some(n) => *v = n,
            None => nao_entendidas += 1,
        }
    }
    if nao_entendidas > 0 {
        avisos.push(format!(
            "Na coluna \"{nome}\", {nao_entendidas} {} fora das contas porque não consegui ler.",
            if nao_entendidas == 1 {
                "valor ficou"
            } else {
                "valores ficaram"
            }
        ));
    }
    let valores = linhas.iter().filter_map(|l| l.get(c));
    let (mut comuns, mut distintos) = (Vec::new(), 0);
    let contas = if tipo == Tipo::Texto {
        let mut vezes: HashMap<&str, usize> = HashMap::new();
        for v in valores {
            if let Celula::Texto(t) = v {
                *vezes.entry(t).or_default() += 1;
            }
        }
        distintos = vezes.len();
        let mut l: Vec<_> = vezes.into_iter().collect();
        l.sort_by(|a, b| b.1.cmp(&a.1).then(a.0.cmp(b.0)));
        comuns = l
            .into_iter()
            .take(5)
            .map(|(t, n)| (t.chars().take(80).collect(), n))
            .collect();
        None
    } else {
        let n: Vec<f64> = valores
            .filter_map(|v| match (v, tipo) {
                (Celula::Numero(n), Tipo::Numero) => Some(*n),
                (Celula::Dia(d), Tipo::Data) => Some(*d as f64),
                _ => None,
            })
            .collect();
        fazer_contas(n, tipo)
    };
    Coluna {
        nome,
        tipo,
        unidade: unidades
            .into_iter()
            .max_by_key(|u| u.1)
            .map_or("", |u| u.0)
            .to_owned(),
        preenchidas: cheias,
        vazias: linhas.len() - cheias,
        nao_entendidas,
        contas,
        comuns,
        distintos,
    }
}

fn fazer_contas(mut n: Vec<f64>, tipo: Tipo) -> Option<Contas> {
    n.sort_by(f64::total_cmp);
    let (menor, maior) = (*n.first()?, *n.last()?);
    if tipo == Tipo::Data {
        return Some(Contas {
            soma: Value::Null,
            media: Value::Null,
            mediana: Value::Null,
            menor: json!(escrever_dia(menor as i64)),
            maior: json!(escrever_dia(maior as i64)),
        });
    }
    let soma = somar(n.iter().copied());
    let meio = n.len() / 2;
    let mediana = if n.len() % 2 == 1 {
        n[meio]
    } else {
        f64::midpoint(n[meio - 1], n[meio])
    };
    Some(Contas {
        soma: redondo(soma),
        media: redondo(soma / n.len() as f64),
        mediana: redondo(mediana),
        menor: redondo(menor),
        maior: redondo(maior),
    })
}

type Guardada = (PathBuf, SystemTime, u64, Option<String>, Arc<Tabela>);
/// A última aberta: mexer nos filtros não relê o arquivo.
static ULTIMA: Mutex<Option<Guardada>> = Mutex::new(None);

pub fn abrir(p: &Path, aba: Option<&str>) -> Resultado<Arc<Tabela>> {
    let meta = fs::metadata(p).map_err(|_| Erro::conflito("A planilha não está mais no lugar."))?;
    let (quando, tamanho) = (meta.modified()?, meta.len());
    let chave = aba.map(str::to_owned);
    if let Some((p2, q, t, a, tabela)) = &*ULTIMA.lock().unwrap_or_else(|e| e.into_inner())
        && p2 == p
        && *q == quando
        && *t == tamanho
        && *a == chave
    {
        return Ok(tabela.clone());
    }
    // Um arquivo estragado não pode derrubar o programa.
    let lida = std::panic::catch_unwind(|| abrir_crua(p, aba).map(entender)).map_err(|_| {
        Erro::conflito("Não consegui abrir a planilha: o arquivo está estragado.")
    })??;
    let t = Arc::new(lida);
    *ULTIMA.lock().unwrap_or_else(|e| e.into_inner()) =
        Some((p.to_owned(), quando, tamanho, chave, t.clone()));
    Ok(t)
}

fn mostrar(c: Option<&Celula>) -> Value {
    match c {
        None | Some(Celula::Vazia) => Value::Null,
        Some(Celula::Numero(n)) => redondo(*n),
        Some(Celula::Dia(d)) => json!(escrever_dia(*d)),
        Some(Celula::Texto(t)) => json!(t.chars().take(300).collect::<String>()),
        Some(Celula::Erro) => json!("#ERRO"),
    }
}

impl Tabela {
    fn indice(&self, nome: &str) -> Resultado<usize> {
        let n = nome.trim().to_lowercase();
        self.colunas
            .iter()
            .position(|c| c.nome.to_lowercase() == n)
            .ok_or_else(|| {
                let nomes: Vec<_> = self.colunas.iter().map(|c| c.nome.as_str()).collect();
                Erro::invalido(format!(
                    "Não há a coluna \"{nome}\". As que existem: {}.",
                    nomes.join(", ")
                ))
            })
    }

    pub fn resumo(&self) -> Value {
        json!({"abas": self.abas, "aba": self.aba, "linhas_total": self.linhas.len(),
            "colunas": self.colunas, "avisos": self.avisos,
            "amostra": self.linhas.iter().take(AMOSTRA).map(|l| self.mostrar_linha(l)).collect::<Vec<_>>()})
    }

    fn mostrar_linha(&self, l: &[Celula]) -> Vec<Value> {
        (0..self.colunas.len()).map(|c| mostrar(l.get(c))).collect()
    }

    fn passa(&self, l: &[Celula], c: usize, f: &Filtro) -> Resultado<bool> {
        let v = l.get(c).unwrap_or(&Celula::Vazia);
        let texto = f
            .valor
            .as_str()
            .map_or_else(|| f.valor.to_string(), str::to_owned);
        let ordem = match (v, self.colunas[c].tipo) {
            (Celula::Numero(n), Tipo::Numero) => {
                let alvo = f.valor.as_f64().or_else(|| {
                    despir(&texto).and_then(|(s, neg, _)| {
                        let n = numero(&s, jeito(&s) != Jeito::Fora)?;
                        Some(if neg { -n } else { n })
                    })
                });
                n.partial_cmp(
                    &alvo.ok_or_else(|| Erro::invalido(format!("\"{texto}\" não é um número.")))?,
                )
            }
            (Celula::Dia(d), Tipo::Data) => {
                let alvo = ler_dia(texto.trim(), false).ok_or_else(|| {
                    Erro::invalido(format!("\"{texto}\" não é uma data. Use 31/12/2026."))
                })?;
                Some(d.cmp(&alvo))
            }
            (Celula::Texto(t), _) => Some(t.to_lowercase().cmp(&texto.trim().to_lowercase())),
            _ => None,
        };
        Ok(match f.op.as_str() {
            "igual" => ordem == Some(Ordering::Equal),
            "diferente" => ordem != Some(Ordering::Equal),
            "maior" => ordem == Some(Ordering::Greater),
            "menor" => ordem == Some(Ordering::Less),
            "de" => matches!(ordem, Some(Ordering::Greater | Ordering::Equal)),
            "ate" => matches!(ordem, Some(Ordering::Less | Ordering::Equal)),
            "contem" => mostrar(Some(v))
                .to_string()
                .to_lowercase()
                .contains(&texto.trim().to_lowercase()),
            _ => {
                return Err(Erro::invalido(
                    "Use igual, diferente, contem, maior, menor, de ou ate.",
                ));
            }
        })
    }

    /// Filtra, junta e calcula. `grupos` já vem pronto para um gráfico.
    pub fn consultar(&self, q: &Consulta) -> Resultado<Value> {
        let filtros = q
            .filtros
            .iter()
            .map(|f| Ok((self.indice(&f.coluna)?, f)))
            .collect::<Resultado<Vec<_>>>()?;
        let mut linhas = Vec::new();
        for l in &self.linhas {
            let mut passa = true;
            for (c, f) in &filtros {
                passa = passa && self.passa(l, *c, f)?;
            }
            if passa {
                linhas.push(l);
            }
        }
        let limite = q.limite.unwrap_or(50).clamp(1, 500);
        let conta = q.conta.as_deref().unwrap_or("contagem");
        if !["soma", "media", "contagem", "menor", "maior"].contains(&conta) {
            return Err(Erro::invalido("Use soma, media, contagem, menor ou maior."));
        }
        let alvo = q.coluna.as_deref().map(|c| self.indice(c)).transpose()?;
        if conta != "contagem" {
            let c = alvo.ok_or_else(|| Erro::invalido("Diga em qual coluna fazer a conta."))?;
            if self.colunas[c].tipo != Tipo::Numero {
                return Err(Erro::invalido(format!(
                    "\"{}\" não é uma coluna de números.",
                    self.colunas[c].nome
                )));
            }
        }
        // Quantas entraram na conta, para uma célula perdida não passar calada.
        let calcular = |ls: &[&Vec<Celula>]| -> (Value, usize) {
            if conta == "contagem" {
                let n = ls
                    .iter()
                    .filter(|l| alvo.is_none_or(|c| l.get(c).is_some_and(|v| *v != Celula::Vazia)))
                    .count();
                return (json!(n), n);
            }
            let n: Vec<f64> = ls
                .iter()
                .filter_map(|l| match l.get(alvo?)? {
                    Celula::Numero(n) => Some(*n),
                    _ => None,
                })
                .collect();
            let v = match conta {
                _ if n.is_empty() => Value::Null,
                "soma" => redondo(somar(n.iter().copied())),
                "media" => redondo(somar(n.iter().copied()) / n.len() as f64),
                "menor" => redondo(n.iter().copied().fold(f64::INFINITY, f64::min)),
                _ => redondo(n.iter().copied().fold(f64::NEG_INFINITY, f64::max)),
            };
            (v, n.len())
        };
        let (total, usadas) = calcular(&linhas);
        let mut r = json!({"linhas": linhas.len(), "conta": conta, "coluna": q.coluna, "total": total, "usadas": usadas,
            "unidade": alvo.filter(|_| conta != "contagem").map(|c| &self.colunas[c].unidade)});
        let Some(g) = &q.agrupar else {
            r["amostra"] = linhas
                .iter()
                .take(limite)
                .map(|l| self.mostrar_linha(l))
                .collect();
            return Ok(r);
        };
        let g = self.indice(g)?;
        let mut grupos: HashMap<(i64, String), Vec<&Vec<Celula>>> = HashMap::new();
        for l in &linhas {
            let chave = match l.get(g) {
                Some(Celula::Dia(d)) => {
                    let (a, m, _) = partes_do_dia(*d);
                    match q.por.as_deref() {
                        Some("ano") => (a, a.to_string()),
                        Some("dia") => (*d, escrever_dia(*d)),
                        None | Some("mes") => (a * 12 + m, format!("{m:02}/{a}")),
                        _ => return Err(Erro::invalido("Agrupe datas por dia, mes ou ano.")),
                    }
                }
                Some(Celula::Vazia) | None => (i64::MAX, "(vazio)".into()),
                Some(c) => {
                    let v = mostrar(Some(c));
                    (0, v.as_str().map_or_else(|| v.to_string(), str::to_owned))
                }
            };
            grupos.entry(chave).or_default().push(l);
        }
        let quantos = grupos.len();
        let mut lista: Vec<_> = grupos
            .into_iter()
            .map(|(k, ls)| (k, ls.len(), calcular(&ls).0))
            .collect();
        let data = self.colunas[g].tipo == Tipo::Data;
        let por_nome = q.ordem.as_deref().map_or(data, |o| o == "nome");
        lista.sort_by(|a, b| {
            let valor = |v: &Value| v.as_f64().unwrap_or(f64::NEG_INFINITY);
            if por_nome {
                a.0.cmp(&b.0)
            } else {
                valor(&b.2).total_cmp(&valor(&a.2)).then(a.0.cmp(&b.0))
            }
        });
        r["grupos_total"] = json!(quantos);
        r["grupos"] = lista
            .into_iter()
            .take(limite)
            .map(|((_, nome), n, v)| json!({"nome": nome, "linhas": n, "valor": v}))
            .collect();
        Ok(r)
    }

    /// O que os agentes leem no lugar da planilha inteira.
    pub fn em_texto(&self) -> String {
        let mut t = format!(
            "Planilha com {} linhas. Abas: {}. Aberta: {}.\nPara somar, filtrar ou agrupar, use `consultar_planilha`: não \
             faça contas de cabeça.\n\nColunas:\n",
            self.linhas.len(),
            self.abas.join(", "),
            self.aba
        );
        for c in &self.colunas {
            t += &format!(
                "- {} ({:?}{}{}), {} preenchidas",
                c.nome,
                c.tipo,
                if c.unidade.is_empty() { "" } else { ", " },
                c.unidade,
                c.preenchidas
            );
            if let Some(k) = &c.contas {
                t += &format!("; menor {}, maior {}", k.menor, k.maior);
                if c.tipo == Tipo::Numero {
                    t += &format!(", soma {}, média {}", k.soma, k.media);
                }
            }
            if !c.comuns.is_empty() {
                t += &format!(
                    "; {} diferentes, como {}",
                    c.distintos,
                    c.comuns
                        .iter()
                        .map(|x| x.0.as_str())
                        .collect::<Vec<_>>()
                        .join(", ")
                );
            }
            t += "\n";
        }
        for a in &self.avisos {
            t += &format!("Atenção: {a}\n");
        }
        t += "\nPrimeiras linhas:\n";
        for l in self.linhas.iter().take(20) {
            t += &(self
                .mostrar_linha(l)
                .iter()
                .map(|v| {
                    v.as_str().map_or_else(
                        || {
                            if v.is_null() {
                                String::new()
                            } else {
                                v.to_string()
                            }
                        },
                        str::to_owned,
                    )
                })
                .collect::<Vec<_>>()
                .join(" | ")
                + "\n");
        }
        t
    }
}

pub fn e_planilha(p: &Path) -> bool {
    let e = p
        .extension()
        .unwrap_or_default()
        .to_string_lossy()
        .to_lowercase();
    EXTENSOES.contains(&e.as_str())
}

pub fn ferramenta() -> Value {
    json!({"name": "consultar_planilha",
        "description": "Filtra, agrupa e calcula numa planilha dos materiais da sala. As contas são feitas pelo programa.",
        "inputSchema": {"type": "object", "properties": {
            "material_id": {"type": "integer"}, "aba": {"type": "string"},
            "filtros": {"type": "array", "items": {"type": "object", "properties": {"coluna": {"type": "string"},
                "op": {"type": "string", "enum": ["igual", "diferente", "contem", "maior", "menor", "de", "ate"]},
                "valor": {"type": ["string", "number"]}}, "required": ["coluna", "op", "valor"]}},
            "agrupar": {"type": "string"}, "por": {"type": "string", "enum": ["dia", "mes", "ano"]},
            "conta": {"type": "string", "enum": ["soma", "media", "contagem", "menor", "maior"]},
            "coluna": {"type": "string", "description": "Coluna da conta."},
            "ordem": {"type": "string", "enum": ["valor", "nome"]}, "limite": {"type": "integer"}},
            "required": ["material_id"]}})
}

#[cfg(test)]
mod testes {
    use super::*;

    fn de(texto: &str) -> Tabela {
        let sep = separador(texto);
        entender(Crua {
            abas: vec![],
            aba: String::new(),
            cortou: false,
            de_fora: sep == ',',
            linhas: separar(texto, sep, 5000)
                .into_iter()
                .map(|l| {
                    l.into_iter()
                        .map(|c| {
                            if c.trim().is_empty() {
                                Celula::Vazia
                            } else {
                                Celula::Texto(c.trim().into())
                            }
                        })
                        .collect()
                })
                .collect(),
        })
    }

    fn soma(t: &Tabela, c: usize) -> Value {
        t.colunas[c].contas.as_ref().unwrap().soma.clone()
    }

    #[test]
    fn soma_no_padrao_brasileiro() {
        let t = de(
            "Relatório de vendas\n\nData;Loja;Valor;CPF\n03/01/2026;Centro;R$ 1.234,56;01234567890\n15/01/2026;\"Sul; anexo\";(34,56);11122233344\n01/02/2026;Centro;R$ 1.000;00000000001\nTOTAL;;2.200,00;\n",
        );
        let tipos: Vec<_> = t.colunas.iter().map(|c| c.tipo).collect();
        assert_eq!(tipos[..3], [Tipo::Data, Tipo::Texto, Tipo::Numero]);
        assert_eq!(
            (t.linhas.len(), soma(&t, 2), t.colunas[2].unidade.as_str()),
            (3, json!(2200), "R$")
        );
        assert!(t.avisos.iter().any(|a| a.contains("total")));
        assert_eq!(t.colunas[0].contas.as_ref().unwrap().menor, "03/01/2026");
        let q = |v: Value| t.consultar(&serde_json::from_value(v).unwrap()).unwrap();
        let r = q(json!({"agrupar": "data", "conta": "soma", "coluna": "valor"}));
        assert_eq!(
            r["grupos"],
            json!([{"nome": "01/2026", "linhas": 2, "valor": 1200}, {"nome": "02/2026", "linhas": 1, "valor": 1000}])
        );
        let r = q(
            json!({"filtros": [{"coluna": "Loja", "op": "igual", "valor": "centro"}, {"coluna": "Data", "op": "ate", "valor": "31/01/2026"}],
            "conta": "soma", "coluna": "Valor"}),
        );
        assert_eq!((&r["total"], &r["linhas"]), (&json!(1234.56), &json!(1)));
        assert_eq!(
            q(json!({"filtros": [{"coluna": "Valor", "op": "maior", "valor": "1.000,50"}]}))["linhas"],
            1
        );
        assert!(
            t.consultar(&serde_json::from_value(json!({"agrupar": "nada"})).unwrap())
                .is_err()
        );
    }

    #[test]
    fn entende_outros_padroes_e_avisa_na_duvida() {
        let t = de("Date,Amount\n01/25/2026,\"1,234.50\"\n02/03/2026,10.5\n");
        assert_eq!(
            (
                soma(&t, 1),
                t.colunas[0].contas.as_ref().unwrap().maior.clone()
            ),
            (json!(1245), json!("03/02/2026"))
        );
        assert!(t.avisos.iter().any(|a| a.contains("mês na frente")));
        let t = de("a;b\nx;1.234\ny;2.500\n");
        assert_eq!(soma(&t, 1), json!(3734));
        assert!(
            t.avisos.iter().any(|a| a.contains("dúvida")),
            "{:?}",
            t.avisos
        );
        let t = de("a;b\nx;10,5\ny;20\nz;30\nw;40\nv;n/d\n");
        assert_eq!(
            (soma(&t, 1), t.colunas[1].nao_entendidas),
            (json!(100.5), 1)
        );
        let centavos = format!("a;b\n{}", "x;0,10\n".repeat(1000).trim_end());
        assert_eq!(soma(&de(&centavos), 1), json!(100));
    }

    fn zipar(nome: &str, partes: &[(&str, &str)]) -> PathBuf {
        use std::io::Write;
        let p = std::env::temp_dir().join(format!("equipe-{}-{nome}", std::process::id()));
        let mut z = zip::ZipWriter::new(File::create(&p).unwrap());
        for (n, t) in partes {
            z.start_file(*n, zip::write::SimpleFileOptions::default())
                .unwrap();
            z.write_all(t.as_bytes()).unwrap();
        }
        z.finish().unwrap();
        p
    }

    #[test]
    fn abre_excel_e_libreoffice() {
        let x = zipar(
            "a.xlsx",
            &[
                (
                    "[Content_Types].xml",
                    r#"<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"/>"#,
                ),
                (
                    "_rels/.rels",
                    r#"<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="r" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>"#,
                ),
                (
                    "xl/workbook.xml",
                    r#"<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Vendas" sheetId="1" r:id="rId1"/><sheet name="Outra" sheetId="2" r:id="rId2"/></sheets></workbook>"#,
                ),
                (
                    "xl/_rels/workbook.xml.rels",
                    r#"<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/><Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>"#,
                ),
                (
                    "xl/styles.xml",
                    r#"<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><cellXfs count="2"><xf numFmtId="0"/><xf numFmtId="14"/></cellXfs></styleSheet>"#,
                ),
                // A célula solta na última linha possível não pode reservar a planilha inteira.
                (
                    "xl/worksheets/sheet1.xml",
                    r#"<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData><row r="1"><c r="A1" t="inlineStr"><is><t>Dia</t></is></c><c r="B1" t="inlineStr"><is><t>Valor</t></is></c></row><row r="2"><c r="A2" s="1"><v>46023</v></c><c r="B2"><v>10.5</v></c></row><row r="3"><c r="A3" s="1"><v>46024</v></c><c r="B3"><v>4</v></c></row><row r="4"><c r="A4" s="1"><v>46025</v></c><c r="B4" t="e"><v>#DIV/0!</v></c></row><row r="1048576"><c r="XFD1048576"><v>1</v></c></row></sheetData></worksheet>"#,
                ),
                (
                    "xl/worksheets/sheet2.xml",
                    r#"<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData/></worksheet>"#,
                ),
            ],
        );
        let t = abrir(&x, None).unwrap();
        assert_eq!((t.abas.len(), t.linhas.len(), t.colunas.len()), (2, 3, 2));
        assert_eq!(t.colunas[0].contas.as_ref().unwrap().menor, "01/01/2026");
        assert_eq!(
            (t.colunas[1].nao_entendidas, t.avisos.len()),
            (1, 2),
            "{:?}",
            t.avisos
        );
        assert!(abrir(&x, Some("Outra")).unwrap().linhas.is_empty());
        assert!(abrir(&x, Some("Nenhuma")).is_err());
        let o = zipar(
            "a.ods",
            &[
                ("mimetype", "application/vnd.oasis.opendocument.spreadsheet"),
                ("META-INF/manifest.xml", "<manifest/>"),
                (
                    "content.xml",
                    r#"<office:document-content xmlns:office="o" xmlns:table="t" xmlns:text="x"><office:body><office:spreadsheet><table:table table:name="P1"><table:table-row><table:table-cell office:value-type="string"><text:p>Dia</text:p></table:table-cell><table:table-cell office:value-type="string"><text:p>Valor</text:p></table:table-cell></table:table-row><table:table-row><table:table-cell office:value-type="date" office:date-value="2026-03-05"><text:p>05/03/26</text:p></table:table-cell><table:table-cell office:value-type="float" office:value="7.5"><text:p>7,5</text:p></table:table-cell></table:table-row></table:table></office:spreadsheet></office:body></office:document-content>"#,
                ),
            ],
        );
        let t = abrir(&o, None).unwrap();
        assert_eq!(t.colunas[0].contas.as_ref().unwrap().maior, "05/03/2026");
        assert_eq!(soma(&t, 1), json!(7.5));
        fs::write(&o, "lixo").unwrap();
        assert!(abrir(&o, None).is_err());
        for p in [x, o] {
            fs::remove_file(p).unwrap();
        }
    }

    #[test]
    fn datas_vao_e_voltam() {
        for (t, d) in [("01/01/1970", 0), ("29/02/2024", 19782), ("31/12/1969", -1)] {
            assert_eq!(ler_dia(t, false), Some(d), "{t}");
            assert_eq!(escrever_dia(d), t);
        }
        for t in ["31/02/2026", "1.234,56", "10/2026", "2026", "1.2.3"] {
            assert_eq!(ler_dia(t, false), None, "{t}");
        }
        assert_eq!(decodificar(b"pre\xe7o"), "preço");
    }
}
