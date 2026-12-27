//! A saúde do notebook, só para olhar. Nada sai daqui e nenhuma IA é usada.

use serde::Serialize;
use std::{
    fs,
    path::{Path, PathBuf},
    process::Stdio,
    time::Duration,
};
use tokio::{
    process::Command,
    time::{sleep, timeout},
};

#[derive(Serialize)]
pub struct Medida {
    chave: &'static str,
    nome: &'static str,
    valor: String,
    /// "bom", "atencao" ou "ruim".
    estado: &'static str,
    /// O que fazer ou o que significa. Vazio: nada a dizer.
    dica: String,
    /// De 0 a 100, para a barrinha.
    parte: Option<f64>,
}

fn nota(v: f64, atencao: f64, ruim: f64) -> &'static str {
    if v >= ruim {
        "ruim"
    } else if v >= atencao {
        "atencao"
    } else {
        "bom"
    }
}

fn ler(p: impl AsRef<Path>) -> String {
    fs::read_to_string(p).unwrap_or_default().trim().to_owned()
}

fn numero(p: impl AsRef<Path>) -> Option<f64> {
    ler(p).parse().ok()
}

async fn saida(programa: &str, args: &[&str], prazo: u64) -> Option<(i32, String)> {
    let s = Command::new(programa)
        .args(args)
        .env("LC_ALL", "C")
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .kill_on_drop(true)
        .output();
    let s = timeout(Duration::from_secs(prazo), s).await.ok()?.ok()?;
    Some((
        s.status.code().unwrap_or(-1),
        String::from_utf8_lossy(&s.stdout).trim().to_owned(),
    ))
}

/// Tempo ocupado e total do processador desde que ligou.
fn relogio_do_processador(stat: &str) -> Option<(f64, f64)> {
    let n: Vec<f64> = stat
        .lines()
        .next()?
        .split_whitespace()
        .skip(1)
        .take(8)
        .filter_map(|x| x.parse().ok())
        .collect();
    let total: f64 = n.iter().sum();
    // Parado e esperando disco não é trabalho.
    (n.len() >= 5).then(|| (total - n[3] - n[4], total))
}

/// Memória usada e total, em KiB.
fn memoria(t: &str) -> Option<(f64, f64)> {
    let v = |nome: &str| -> Option<f64> {
        t.lines()
            .find_map(|l| l.strip_prefix(nome))?
            .split_whitespace()
            .next()?
            .parse()
            .ok()
    };
    let total = v("MemTotal:")?;
    Some((total - v("MemAvailable:")?, total))
}

fn gb(kib: f64) -> String {
    format!("{:.1}", kib / 1_048_576.0).replace('.', ",")
}

fn temperatura() -> Option<f64> {
    let mut achadas = Vec::new();
    for p in fs::read_dir("/sys/class/hwmon").ok()?.flatten() {
        let ordem = match ler(p.path().join("name")).as_str() {
            "k10temp" | "coretemp" => 0,
            "acpitz" => 1,
            _ => continue,
        };
        if let Some(t) = numero(p.path().join("temp1_input")) {
            achadas.push((ordem, t / 1000.0));
        }
    }
    achadas.sort_by(|a, b| a.0.cmp(&b.0).then(b.1.total_cmp(&a.1)));
    achadas.first().map(|a| a.1)
}

fn bateria() -> Option<PathBuf> {
    fs::read_dir("/sys/class/power_supply")
        .ok()?
        .flatten()
        .map(|p| p.path())
        .find(|p| ler(p.join("type")) == "Battery" && ler(p.join("scope")) != "Device")
}

/// Só pergunta à placa se ela já está acordada: medir não pode gastar bateria.
fn nvidia_acordada() -> bool {
    fs::read_dir("/sys/bus/pci/devices")
        .into_iter()
        .flatten()
        .flatten()
        .any(|p| {
            let p = p.path();
            ler(p.join("vendor")) == "0x10de"
                && ler(p.join("class")).starts_with("0x03")
                && ler(p.join("power/runtime_status")) == "active"
        })
}

pub async fn medir() -> Vec<Medida> {
    let mut l = Vec::new();
    let antes = relogio_do_processador(&ler("/proc/stat"));
    let (_, disco, falhas, placa) = tokio::join!(
        sleep(Duration::from_millis(400)),
        saida("df", &["-k", "--output=size,avail", "/home"], 3),
        saida("systemctl", &["--failed", "--no-legend", "--plain"], 3),
        async {
            if !nvidia_acordada() {
                return None;
            }
            saida(
                "nvidia-smi",
                &[
                    "--query-gpu=temperature.gpu,utilization.gpu",
                    "--format=csv,noheader,nounits",
                ],
                4,
            )
            .await
        }
    );
    if let (Some(a), Some(d)) = (antes, relogio_do_processador(&ler("/proc/stat")))
        && d.1 > a.1
    {
        let p = (d.0 - a.0) / (d.1 - a.1) * 100.0;
        l.push(Medida {
            chave: "processador",
            nome: "Processador",
            valor: format!("{p:.0}% em uso"),
            estado: nota(p, 75.0, 95.0),
            dica: if p >= 75.0 {
                "Tem bastante coisa rodando agora.".into()
            } else {
                String::new()
            },
            parte: Some(p),
        });
    }
    if let Some(t) = temperatura() {
        l.push(Medida {
            chave: "temperatura",
            nome: "Temperatura",
            valor: format!("{t:.0} °C"),
            estado: nota(t, 80.0, 92.0),
            dica: if t >= 80.0 {
                "Está quente. Veja se a saída de ar está livre.".into()
            } else {
                String::new()
            },
            parte: Some(t.clamp(0.0, 100.0)),
        });
    }
    if let Some((usada, total)) = memoria(&ler("/proc/meminfo")) {
        let p = usada / total * 100.0;
        l.push(Medida {
            chave: "memoria",
            nome: "Memória",
            valor: format!("{} de {} GB", gb(usada), gb(total)),
            estado: nota(p, 80.0, 92.0),
            dica: if p >= 80.0 {
                "Feche o que não estiver usando.".into()
            } else {
                String::new()
            },
            parte: Some(p),
        });
    }
    if let Some((0, t)) = disco {
        let n: Vec<f64> = t
            .lines()
            .last()
            .unwrap_or_default()
            .split_whitespace()
            .filter_map(|x| x.parse().ok())
            .collect();
        if let [total, livre] = n[..]
            && total > 0.0
        {
            let p = 100.0 - livre / total * 100.0;
            l.push(Medida {
                chave: "disco",
                nome: "Disco",
                valor: format!("{:.0} GB livres", livre / 1_048_576.0),
                estado: nota(p, 85.0, 95.0),
                dica: if p >= 85.0 {
                    "Está quase cheio. Vale apagar o que não usa.".into()
                } else {
                    String::new()
                },
                parte: Some(p),
            });
        }
    }
    if let Some(b) = bateria()
        && let Some(carga) = numero(b.join("capacity"))
    {
        let fora = matches!(ler(b.join("status")).as_str(), "Discharging");
        let como = match ler(b.join("status")).as_str() {
            "Charging" => ", carregando",
            "Discharging" => ", fora da tomada",
            _ => ", na tomada",
        };
        l.push(Medida {
            chave: "bateria",
            nome: "Bateria",
            valor: format!("{carga:.0}%{como}"),
            estado: match (fora, carga) {
                (true, c) if c <= 10.0 => "ruim",
                (true, c) if c <= 25.0 => "atencao",
                _ => "bom",
            },
            dica: if fora && carga <= 25.0 {
                "Ligue na tomada.".into()
            } else {
                String::new()
            },
            parte: Some(carga),
        });
        // Conforme o notebook, a carga vem em carga ou em energia.
        let cabe = ["charge", "energy"].iter().find_map(|m| {
            Some(
                numero(b.join(format!("{m}_full")))?
                    / numero(b.join(format!("{m}_full_design"))).filter(|d| *d > 0.0)?
                    * 100.0,
            )
        });
        if let Some(s) = cabe {
            l.push(Medida {
                chave: "vida_da_bateria",
                nome: "Vida da bateria",
                valor: format!("{:.0}% da capacidade de nova", s.min(100.0)),
                estado: nota(100.0 - s, 30.0, 50.0),
                dica: if s < 70.0 {
                    "Ela já segura bem menos do que quando era nova.".into()
                } else {
                    String::new()
                },
                parte: Some(s.min(100.0)),
            });
        }
    }
    if let Some((0, t)) = placa {
        let n: Vec<f64> = t.split(',').filter_map(|x| x.trim().parse().ok()).collect();
        if let [graus, uso] = n[..] {
            l.push(Medida {
                chave: "placa",
                nome: "Placa de vídeo",
                valor: format!("{graus:.0} °C, {uso:.0}% em uso"),
                estado: nota(graus, 80.0, 88.0),
                dica: String::new(),
                parte: Some(uso),
            });
        }
    }
    if let Some((0, t)) = falhas {
        let n = t.lines().filter(|l| !l.trim().is_empty()).count();
        let quais: Vec<_> = t
            .lines()
            .filter_map(|l| l.split_whitespace().next())
            .take(3)
            .collect();
        l.push(Medida {
            chave: "servicos",
            nome: "Serviços do sistema",
            valor: match n {
                0 => "Todos funcionando".into(),
                1 => "1 com falha".into(),
                n => format!("{n} com falha"),
            },
            estado: if n == 0 { "bom" } else { "atencao" },
            dica: quais.join(", "),
            parte: None,
        });
    }
    if let Some(s) = ler("/proc/uptime")
        .split_whitespace()
        .next()
        .and_then(|s| s.parse::<f64>().ok())
    {
        let h = s / 3600.0;
        l.push(Medida {
            chave: "ligado",
            nome: "Ligado há",
            valor: if h < 48.0 {
                format!("{h:.0} h")
            } else {
                format!("{:.0} dias", h / 24.0)
            },
            estado: nota(h, 24.0 * 14.0, f64::INFINITY),
            dica: if h > 24.0 * 14.0 {
                "Reiniciar de vez em quando ajuda.".into()
            } else {
                String::new()
            },
            parte: None,
        });
    }
    l
}

/// Quantos pacotes têm versão nova. Usa a internet e demora, por isso vem à parte.
pub async fn atualizacoes() -> Medida {
    let programa = std::env::var("EQUIPE_CLAUDIO_ATUALIZACOES");
    let r = saida(programa.as_deref().unwrap_or("checkupdates"), &[], 60).await;
    let (valor, estado, dica) = match r {
        // Dois quer dizer que não há nada novo.
        Some((2, _)) => ("Tudo em dia".to_owned(), "bom", ""),
        Some((0, t)) => {
            let n = t.lines().filter(|l| !l.trim().is_empty()).count();
            (
                format!("{n} para instalar"),
                if n >= 100 { "atencao" } else { "bom" },
                "Eu só aviso. Quem atualiza é você.",
            )
        }
        _ => (
            "Não consegui conferir".to_owned(),
            "atencao",
            "Veja a internet.",
        ),
    };
    Medida {
        chave: "atualizacoes",
        nome: "Atualizações do Arch",
        valor,
        estado,
        dica: dica.into(),
        parte: None,
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn entende_o_que_o_sistema_diz() {
        assert_eq!(
            relogio_do_processador("cpu  10 0 10 70 10 0 0 0 0 0\ncpu0 1"),
            Some((20.0, 100.0))
        );
        assert_eq!(
            memoria("MemTotal: 100 kB\nMemFree: 1 kB\nMemAvailable: 40 kB\n"),
            Some((60.0, 100.0))
        );
        assert!(relogio_do_processador("").is_none() && memoria("").is_none());
        assert_eq!((nota(1.0, 2.0, 3.0), nota(3.0, 2.0, 3.0)), ("bom", "ruim"));
    }
}
