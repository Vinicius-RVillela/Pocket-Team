//! A legenda de um vídeo do YouTube, em texto corrido, para um agente resumir. Usa o `yt-dlp`,
//! sem baixar o vídeo e sem a configuração nem os cookies de quem usa.

use crate::{
    erro::{Erro, Resultado},
    motor::Motor,
    voz,
};
use serde::{Deserialize, Serialize};
use std::{fs, path::Path, process::Stdio, time::Duration};
use tokio::{process::Command, time::timeout};

const PRAZO: Duration = Duration::from_secs(90);
/// Cabe numa mensagem; um vídeo de umas duas horas fica abaixo disso.
const LETRAS_MAXIMO: usize = 60_000;

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Pedido {
    url: String,
}

#[derive(Serialize)]
pub struct Video {
    titulo: String,
    texto: String,
    /// A legenda era maior do que cabe e foi cortada.
    cortada: bool,
}

/// Só endereço de vídeo do YouTube, sem espaço: nada vira opção do programa.
fn do_youtube(url: &str) -> bool {
    !url.chars().any(|c| c.is_whitespace() || c.is_control())
        && url.len() < 300
        && [
            "https://www.youtube.com/watch?",
            "https://youtube.com/watch?",
            "https://m.youtube.com/watch?",
            "https://www.youtube.com/shorts/",
            "https://youtu.be/",
        ]
        .iter()
        .any(|p| url.starts_with(p))
}

/// Tira os tempos e as marcas de um VTT. As legendas automáticas repetem cada linha.
fn corrido(vtt: &str) -> String {
    let mut linhas: Vec<String> = Vec::new();
    let mut comecou = false;
    for l in vtt.lines() {
        if l.contains("-->") {
            comecou = true;
            continue;
        }
        if !comecou {
            continue;
        }
        let mut limpa = String::new();
        let mut marca = false;
        for c in l.chars() {
            match c {
                '<' => marca = true,
                '>' => marca = false,
                c if !marca => limpa.push(c),
                _ => {}
            }
        }
        let limpa = limpa.trim();
        if !limpa.is_empty()
            && !limpa.chars().all(|c| c.is_ascii_digit())
            && linhas.last().is_none_or(|u| u != limpa)
        {
            linhas.push(limpa.to_owned());
        }
    }
    linhas.join(" ")
}

impl Motor {
    pub async fn youtube(&self, p: Pedido) -> Resultado<Video> {
        let url = p.url.trim();
        if !do_youtube(url) {
            return Err(Erro::invalido("Cole o endereço de um vídeo do YouTube."));
        }
        let programa = voz::programa("EQUIPE_CLAUDIO_YTDLP", "yt-dlp").ok_or_else(|| {
            let como = crate::leitor::como_instalar("yt-dlp", "yt-dlp");
            Erro::conflito(format!("Falta o programa yt-dlp. Instale com: {como}"))
        })?;
        static VEZ: tokio::sync::Mutex<()> = tokio::sync::Mutex::const_new(());
        let _vez = VEZ.lock().await;
        let pasta = self.pasta_de_trabalho("youtube");
        let _ = fs::remove_dir_all(&pasta);
        fs::create_dir_all(&pasta).map_err(|_| Erro::conflito("Não consegui criar a pasta."))?;
        let r = baixar(&programa, url, &pasta).await;
        let _ = fs::remove_dir_all(&pasta);
        r
    }
}

async fn baixar(programa: &std::ffi::OsStr, url: &str, pasta: &Path) -> Resultado<Video> {
    let mut c = Command::new(programa);
    c.args(["--ignore-config", "--no-playlist", "--skip-download"])
        .args(["--write-subs", "--write-auto-subs", "--sub-format", "vtt"])
        .args(["--sub-langs", "pt.*,en", "--no-simulate"])
        .args(["--print", "%(title)s", "--output", "v.%(ext)s", "--"])
        .arg(url)
        .current_dir(pasta)
        .stdin(Stdio::null())
        .kill_on_drop(true);
    let saida = timeout(PRAZO, c.output())
        .await
        .map_err(|_| Erro::conflito("O YouTube demorou demais para responder."))?
        .map_err(|_| Erro::conflito("Não consegui rodar o yt-dlp."))?;
    // Uma língua pode falhar e a outra vir: vale o que chegou.
    let mut legendas: Vec<_> = fs::read_dir(pasta)
        .into_iter()
        .flatten()
        .flatten()
        .map(|e| e.path())
        .filter(|p| p.extension().is_some_and(|e| e == "vtt"))
        .collect();
    legendas.sort_by_key(|p| (!p.to_string_lossy().contains(".pt"), p.clone()));
    let texto = legendas
        .first()
        .and_then(|p| fs::read_to_string(p).ok())
        .map(|t| corrido(&t))
        .unwrap_or_default();
    if texto.is_empty() {
        return Err(Erro::conflito(if saida.status.success() {
            "Esse vídeo não tem legenda, nem automática."
        } else {
            "Não consegui ler esse vídeo. Ele é público?"
        }));
    }
    let titulo = String::from_utf8_lossy(&saida.stdout)
        .lines()
        .next()
        .unwrap_or_default()
        .chars()
        .take(200)
        .collect();
    Ok(Video {
        titulo,
        cortada: texto.chars().count() > LETRAS_MAXIMO,
        texto: texto.chars().take(LETRAS_MAXIMO).collect(),
    })
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn so_youtube_e_texto_sem_tempos() {
        assert!(do_youtube("https://youtu.be/abc"));
        assert!(!do_youtube("--exec=ls"));
        assert!(!do_youtube("https://youtu.be/a b"));
        assert!(!do_youtube("https://exemplo.com/watch?v=1"));
        let v = "WEBVTT\nKind: captions\n\n00:01.000 --> 00:02.000\n<c>oi</c> gente\n\n00:02.000 --> 00:03.000\noi gente\ntudo bem\n";
        assert_eq!(corrido(v), "oi gente tudo bem");
    }
}
