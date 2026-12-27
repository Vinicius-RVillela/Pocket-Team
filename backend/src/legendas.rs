//! Legenda para vídeos, feita neste computador. O vídeo original nunca é tocado.

use crate::{
    erro::{Erro, Resultado},
    leitor::{self, Temporaria},
    motor::Motor,
    voz,
};
use serde::Deserialize;
use serde_json::{Value, json};
use std::{
    fs,
    path::{Path, PathBuf},
    process::Stdio,
    sync::Arc,
    time::Duration,
};
use tokio::{
    io::{AsyncBufReadExt, BufReader},
    process::Command,
    sync::watch,
    time::timeout,
};

const HORAS_MAXIMO: f64 = 4.0;
const PRAZO: Duration = Duration::from_secs(6 * 60 * 60);

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Nova {
    caminho: String,
    /// Faz também um vídeo novo com a legenda gravada na imagem.
    #[serde(default)]
    gravar_no_video: bool,
}

/// `vídeo.srt`, ou `vídeo (2).srt` se já existir: nada é sobrescrito.
fn livre(video: &Path, sufixo: &str, extensao: &str) -> PathBuf {
    let nome = video.file_stem().unwrap_or_default().to_string_lossy();
    (1..)
        .map(|n| match n {
            1 => format!("{nome}{sufixo}.{extensao}"),
            n => format!("{nome}{sufixo} ({n}).{extensao}"),
        })
        .map(|n| video.with_file_name(n))
        .find(|p| !p.exists())
        .expect("sempre há um número livre")
}

/// Só as falas de um SRT: sem os números e sem os tempos.
fn corrido(srt: &str) -> String {
    let falas: Vec<&str> = srt
        .lines()
        .map(str::trim)
        .filter(|l| !l.is_empty() && !l.contains("-->") && !l.chars().all(|c| c.is_ascii_digit()))
        .collect();
    falas.join(" ") + "\n"
}

/// Roda sem disputar com a sala e devolve se deu certo. `linha` vê o que ele diz.
async fn rodar(
    mut c: Command,
    parar: &mut watch::Receiver<bool>,
    mut linha: impl FnMut(&str),
) -> Result<(), String> {
    let mut filho = c
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::piped())
        .kill_on_drop(true)
        .spawn()
        .map_err(|_| "Falta o ffmpeg ou o whisper neste computador.".to_owned())?;
    let mut linhas = BufReader::new(filho.stderr.take().expect("configurado")).split(b'\n');
    let trabalho = async {
        let mut ultima = String::new();
        while let Ok(Some(l)) = linhas.next_segment().await {
            let l = String::from_utf8_lossy(&l).trim().to_owned();
            linha(&l);
            if !l.is_empty() {
                ultima = l;
            }
        }
        match filho.wait().await {
            Ok(s) if s.success() => Ok(()),
            _ => Err(ultima),
        }
    };
    tokio::select! {
        r = timeout(PRAZO, trabalho) => r.unwrap_or_else(|_| Err("Demorou demais.".into())),
        _ = async { drop(parar.wait_for(|p| *p).await) } => Err("parada".into()),
    }
}

async fn duracao(video: &Path) -> Option<f64> {
    let tmp = Temporaria::nova().ok()?;
    let mut c = leitor::comando("ffprobe", &[video], &tmp.0, false).ok()?;
    c.args(["-v", "error", "-select_streams", "a:0"])
        .args(["-show_entries", "stream=codec_type:format=duration"])
        .args(["-of", "default=noprint_wrappers=1"])
        .arg(video);
    let (s, _) = leitor::saida(c, Duration::from_secs(20)).await.ok()?;
    let t = String::from_utf8_lossy(&s);
    // Sem faixa de som não há o que legendar.
    if !t.contains("codec_type=audio") {
        return None;
    }
    t.lines()
        .find_map(|l| l.strip_prefix("duration="))?
        .trim()
        .parse()
        .ok()
}

/// Uma pasta de trabalho que some no fim.
struct Oficina(PathBuf);

impl Drop for Oficina {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

impl Motor {
    pub async fn legendar(self: &Arc<Self>, n: Nova) -> Resultado<()> {
        let video = PathBuf::from(&n.caminho)
            .canonicalize()
            .ok()
            .filter(|p| p.is_file())
            .ok_or_else(|| Erro::invalido("Esse vídeo não existe mais."))?;
        let modelo = self
            .voz
            .modelo()
            .ok_or_else(|| Erro::conflito("A voz ainda não foi preparada."))?;
        let programa = voz::transcritor()
            .ok_or_else(|| Erro::conflito("Falta o whisper neste computador."))?;
        let segundos = duracao(&video)
            .await
            .ok_or_else(|| Erro::invalido("Esse arquivo não tem som para legendar."))?;
        if segundos > HORAS_MAXIMO * 3600.0 {
            return Err(Erro::invalido("Escolha um vídeo de até 4 horas."));
        }
        let (parar, mut aviso) = watch::channel(false);
        {
            let mut l = self.legenda();
            if l.parar.is_some() {
                return Err(Erro::conflito("Já há uma legenda sendo feita."));
            }
            l.parar = Some(parar);
        }
        let m = self.clone();
        let nome = video
            .file_name()
            .unwrap_or_default()
            .to_string_lossy()
            .into_owned();
        self.dizer_legenda(
            json!({"estado": "fazendo", "video": nome, "passo": "Separando o som", "parte": 0}),
        );
        tokio::spawn(async move {
            let r = m
                .fazer_legenda(
                    &video,
                    &nome,
                    &modelo,
                    &programa,
                    n.gravar_no_video,
                    &mut aviso,
                )
                .await;
            m.legenda().parar = None;
            m.dizer_legenda(match r {
                Ok((srt, filme, aviso)) => {
                    json!({"estado": "pronta", "video": nome, "arquivo": srt,
                    "filme": filme, "aviso": aviso})
                }
                Err(e) if e == "parada" => json!({"estado": "parada", "video": nome}),
                Err(e) => {
                    tracing::error!("legenda: {e}");
                    json!({"estado": "erro", "video": nome, "erro": e})
                }
            });
        });
        Ok(())
    }

    fn dizer_legenda(&self, v: Value) {
        self.legenda().ultima = v.clone();
        self.eventos
            .publicar(json!({"tipo": "legenda", "legenda": v}));
    }

    pub fn parar_legenda(&self) -> Resultado<()> {
        match &self.legenda().parar {
            Some(p) => {
                p.send_replace(true);
                Ok(())
            }
            None => Err(Erro::conflito("Nenhuma legenda está sendo feita.")),
        }
    }

    pub fn ver_legenda(&self) -> Value {
        self.legenda().ultima.clone()
    }

    async fn fazer_legenda(
        &self,
        video: &Path,
        nome: &str,
        modelo: &Path,
        programa: &std::ffi::OsStr,
        gravar: bool,
        aviso: &mut watch::Receiver<bool>,
    ) -> Result<(PathBuf, Option<PathBuf>, String), String> {
        let oficina = Oficina(self.pasta_de_trabalho("legendas"));
        let _ = fs::remove_dir_all(&oficina.0);
        fs::create_dir_all(&oficina.0).map_err(|e| e.to_string())?;
        let som = oficina.0.join("som.wav");
        let mut c = leitor::comando("ffmpeg", &[video], &oficina.0, false)?;
        c.args(["-v", "error", "-nostdin", "-y", "-i"])
            .arg(video)
            .args(["-map", "0:a:0", "-vn", "-ac", "1", "-ar", "16000"])
            .args(["-af", voz::LIMPEZA, "-c:a", "pcm_s16le"])
            .arg(&som);
        rodar(c, aviso, |_| {}).await?;
        let mut c = Command::new("nice");
        c.args(["-n", "12"])
            .arg(programa)
            .args(["--language", "auto", "--no-prints", "--print-progress"])
            .args(["--suppress-nst", "--no-gpu", "--output-srt"])
            .args(["--max-len", "42", "--split-on-word"])
            .args(["--threads", &voz::nucleos().to_string()])
            .arg("--output-file")
            .arg(oficina.0.join("legenda"))
            .arg("--model")
            .arg(modelo)
            .arg("--file")
            .arg(&som);
        rodar(c, aviso, |l| {
            // "whisper_print_progress_callback: progress =  35%"
            if let Some(p) = l
                .rsplit_once("progress =")
                .and_then(|(_, p)| p.trim().trim_end_matches('%').parse::<u32>().ok())
            {
                self.dizer_legenda(json!({"estado": "fazendo", "video": nome,
                    "passo": "Escrevendo o que foi dito", "parte": p}));
            }
        })
        .await?;
        let pronta = oficina.0.join("legenda.srt");
        let texto = fs::read_to_string(&pronta).unwrap_or_default();
        if !texto.contains("-->") {
            return Err("Não ouvi nenhuma fala nesse vídeo.".into());
        }
        let srt = livre(video, "", "srt");
        fs::write(&srt, &texto).map_err(|_| {
            "Não consegui salvar ao lado do vídeo. A pasta permite gravar?".to_owned()
        })?;
        // E o que foi dito em texto corrido, para ler ou mandar a um agente.
        let _ = fs::write(livre(video, "", "txt"), corrido(&texto));
        if !gravar {
            return Ok((srt, None, String::new()));
        }
        self.dizer_legenda(json!({"estado": "fazendo", "video": nome,
            "passo": "Gravando a legenda no vídeo"}));
        let filme = livre(video, " com legenda", "mp4");
        let provisorio = oficina.0.join("filme.mp4");
        // O leitor já roda na pasta: um caminho com aspas ou vírgula confundiria o filtro.
        let mut c = leitor::comando("ffmpeg", &[video], &oficina.0, false)?;
        c.args(["-v", "error", "-nostdin", "-y", "-i"])
            .arg(video)
            .args([
                "-vf",
                "subtitles=legenda.srt:force_style='Fontsize=20,Outline=2'",
            ])
            .args(["-c:v", "libx264", "-preset", "veryfast", "-crf", "20"])
            .args(["-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "160k"])
            .arg(&provisorio);
        match rodar(c, aviso, |_| {}).await {
            Ok(()) => {
                // A pasta do vídeo pode estar em outro disco.
                fs::copy(&provisorio, &filme).map_err(|e| e.to_string())?;
                Ok((srt, Some(filme), String::new()))
            }
            Err(e) if e == "parada" => Err(e),
            // A legenda em si já está salva.
            Err(e) => Ok((
                srt,
                None,
                format!("A legenda está pronta, mas não consegui gravá-la no vídeo: {e}"),
            )),
        }
    }
}

#[cfg(test)]
mod testes {
    use super::{corrido, livre};

    #[test]
    fn texto_sem_tempos() {
        let srt = "1\n00:00:01,000 --> 00:00:02,000\n bom dia\n\n2\n00:00:02,000 --> 00:00:03,000\na todos\n";
        assert_eq!(corrido(srt), "bom dia a todos\n");
    }

    #[test]
    fn nunca_escreve_por_cima() {
        let p = std::env::temp_dir().join(format!("legendas-{}", std::process::id()));
        std::fs::create_dir_all(&p).unwrap();
        let v = p.join("meu.filme.mp4");
        assert_eq!(livre(&v, "", "srt"), p.join("meu.filme.srt"));
        std::fs::write(p.join("meu.filme.srt"), "x").unwrap();
        assert_eq!(livre(&v, "", "srt"), p.join("meu.filme (2).srt"));
        std::fs::remove_dir_all(p).unwrap();
    }
}
