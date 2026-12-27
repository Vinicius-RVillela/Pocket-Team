//! Voz: grava enquanto o usuário segura o botão e transcreve neste computador.
//! O áudio fica na pasta privada da sessão, na memória, e é apagado sempre.

use crate::{
    erro::{Erro, Resultado},
    motor::Motor,
};
use rustix::process::{Pid, Signal, kill_process};
use serde::Serialize;
use serde_json::json;
use std::{
    ffi::OsString,
    fs,
    path::{Path, PathBuf},
    process::Stdio,
    sync::{Arc, Mutex, MutexGuard, PoisonError},
    time::Duration,
};
use tokio::{process::Command, sync::watch, time::timeout};

const TAXA: usize = 16_000;
const SEGUNDOS_MAXIMO: usize = 120;
const PRAZO_PARA_SALVAR: Duration = Duration::from_secs(3);
const PRAZO_PARA_TRANSCREVER: Duration = Duration::from_secs(180);
/// Abaixo disso é silêncio, em que o Whisper inventa frases.
const VOLUME_MINIMO: f64 = 100.0;
/// Depois de soltar o botão: a última palavra costuma sair junto com o dedo.
const SOBRA: Duration = Duration::from_millis(350);

#[derive(Clone, Copy, PartialEq)]
enum Ordem {
    Gravar,
    Transcrever,
    Descartar,
}

pub struct Voz {
    /// Onde fica o áudio durante a gravação.
    pasta: PathBuf,
    modelos: PathBuf,
    /// Uma gravação ou transcrição por vez.
    atual: Mutex<Option<(u64, watch::Sender<Ordem>)>>,
    proxima: Mutex<u64>,
}

#[derive(Serialize)]
pub struct Preparo {
    pronta: bool,
    gravador: bool,
    programa: bool,
    modelo: bool,
    pasta_do_modelo: PathBuf,
}

/// Apaga o áudio aconteça o que acontecer.
struct Audio(PathBuf);

impl Drop for Audio {
    fn drop(&mut self) {
        let _ = fs::remove_file(&self.0);
    }
}

pub(crate) fn programa(variavel: &str, padrao: &str) -> Option<OsString> {
    if let Some(p) = std::env::var_os(variavel) {
        return Some(p);
    }
    let caminhos = std::env::var_os("PATH")?;
    std::env::split_paths(&caminhos)
        .map(|p| p.join(padrao))
        .find(|p| p.is_file())
        .map(Into::into)
}

fn gravador() -> Option<OsString> {
    programa("EQUIPE_CLAUDIO_GRAVADOR", "pw-record")
}

/// Tira o ronco grave e iguala o volume: fala baixa ou longe do microfone era o que
/// mais virava outra palavra.
pub const LIMPEZA: &str = "highpass=f=80,dynaudnorm=f=250:g=15";

/// Metade do processador: a sala e os agentes continuam andando.
pub fn nucleos() -> usize {
    std::thread::available_parallelism().map_or(4, |n| (n.get() / 2).clamp(1, 8))
}

pub fn transcritor() -> Option<OsString> {
    programa("EQUIPE_CLAUDIO_WHISPER", "whisper-cli")
}

impl Voz {
    pub fn nova(pasta: &Path, dados: &Path) -> Self {
        let v = Self {
            pasta: pasta.to_owned(),
            modelos: dados.join("voz"),
            atual: Mutex::default(),
            proxima: Mutex::default(),
        };
        // Sobra de um encerramento à força.
        for p in fs::read_dir(pasta).into_iter().flatten().flatten() {
            let nome = p.file_name();
            let nome = nome.to_string_lossy();
            if nome.starts_with("voz-") && nome.ends_with(".wav") {
                let _ = fs::remove_file(p.path());
            }
        }
        v
    }

    fn atual(&self) -> MutexGuard<'_, Option<(u64, watch::Sender<Ordem>)>> {
        self.atual.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// O maior modelo guardado na pasta: é o que entende melhor.
    pub fn modelo(&self) -> Option<PathBuf> {
        fs::read_dir(&self.modelos)
            .ok()?
            .flatten()
            .filter(|p| p.path().extension().is_some_and(|e| e == "bin"))
            .max_by_key(|p| p.metadata().map_or(0, |m| m.len()))
            .map(|p| p.path())
    }

    pub fn preparo(&self) -> Preparo {
        let (g, p, m) = (
            gravador().is_some(),
            transcritor().is_some(),
            self.modelo().is_some(),
        );
        Preparo {
            pronta: g && p && m,
            gravador: g,
            programa: p,
            modelo: m,
            pasta_do_modelo: self.modelos.clone(),
        }
    }

    fn mandar(&self, id: Option<u64>, ordem: Ordem) -> bool {
        match &*self.atual() {
            Some((n, canal)) if id.is_none_or(|i| i == *n) => {
                canal.send_replace(ordem);
                true
            }
            _ => false,
        }
    }

    /// Descarta o que estiver sendo gravado ou transcrito.
    pub fn descartar(&self) {
        self.mandar(None, Ordem::Descartar);
    }
}

impl Motor {
    /// `nomes` são as palavras que devem aparecer na fala, como os nomes da equipe.
    pub fn comecar_voz(self: &Arc<Self>, nomes: String) -> Resultado<u64> {
        let (Some(gravador), Some(transcritor), Some(modelo)) =
            (gravador(), transcritor(), self.voz.modelo())
        else {
            return Err(Erro::conflito("A voz ainda não foi preparada."));
        };
        let mut atual = self.voz.atual();
        if atual.is_some() {
            return Err(Erro::conflito("Ainda estou ouvindo a fala anterior."));
        }
        let id = {
            let mut n = self
                .voz
                .proxima
                .lock()
                .unwrap_or_else(PoisonError::into_inner);
            *n += 1;
            *n
        };
        let audio = Audio(self.voz.pasta.join(format!("voz-{id}.wav")));
        let mut filho = Command::new(gravador)
            .args(["--rate", &TAXA.to_string(), "--channels", "1"])
            .args(["--format", "s16", "--container", "wav"])
            .args(["--sample-count", &(TAXA * SEGUNDOS_MAXIMO).to_string()])
            .arg(&audio.0)
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .kill_on_drop(true)
            .spawn()
            .map_err(|_| Erro::conflito("Não consegui usar o microfone."))?;
        let (mandar, mut ordem) = watch::channel(Ordem::Gravar);
        *atual = Some((id, mandar));
        drop(atual);
        let motor = self.clone();
        tokio::spawn(async move {
            // Se o gravador sair sozinho, chegou ao tempo máximo ou o microfone falhou.
            tokio::select! {
                _ = filho.wait() => {}
                _ = async { drop(ordem.wait_for(|o| *o != Ordem::Gravar).await) } => {
                    if *ordem.borrow() == Ordem::Transcrever {
                        tokio::time::sleep(SOBRA).await;
                    }
                    if let Some(p) = filho.id().and_then(|n| Pid::from_raw(n as i32)) {
                        // Com SIGINT, ele fecha o arquivo direito.
                        let _ = kill_process(p, Signal::INT);
                    }
                    if timeout(PRAZO_PARA_SALVAR, filho.wait()).await.is_err() {
                        let _ = filho.kill().await;
                    }
                }
            }
            let resultado = tokio::select! {
                biased;
                _ = async { drop(ordem.wait_for(|o| *o == Ordem::Descartar).await) } => None,
                r = transcrever(&transcritor, &modelo, &audio.0, &nomes) => Some(r),
            };
            drop(audio);
            *motor.voz.atual() = None;
            let mut evento = json!({"tipo": "voz", "id": id});
            match resultado {
                Some(Ok(t)) => evento["texto"] = t.into(),
                Some(Err(m)) => evento["erro"] = m.into(),
                None => {}
            }
            motor.eventos.publicar(evento);
        });
        Ok(id)
    }

    pub fn terminar_voz(&self, id: u64, descartar: bool) -> Resultado<()> {
        let ordem = if descartar {
            Ordem::Descartar
        } else {
            Ordem::Transcrever
        };
        if !self.voz.mandar(Some(id), ordem) {
            return Err(Erro::nao_encontrado("Essa gravação já acabou."));
        }
        Ok(())
    }
}

/// Um áudio mais limpo ao lado do original. Sem `ffmpeg`, vale o original.
async fn limpar(audio: &Path) -> Option<Audio> {
    let limpo = Audio(audio.with_extension("limpo.wav"));
    let r = Command::new("ffmpeg")
        .args(["-v", "error", "-nostdin", "-y", "-i"])
        .arg(audio)
        .args(["-af", LIMPEZA, "-ar", &TAXA.to_string(), "-ac", "1"])
        .args(["-c:a", "pcm_s16le"])
        .arg(&limpo.0)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .kill_on_drop(true)
        .status();
    let certo = timeout(Duration::from_secs(10), r).await.ok()?.ok()?;
    (certo.success() && limpo.0.metadata().is_ok_and(|m| m.len() > 1_000)).then_some(limpo)
}

async fn transcrever(
    programa: &OsString,
    modelo: &Path,
    audio: &Path,
    nomes: &str,
) -> Result<String, String> {
    let bytes = fs::read(audio).unwrap_or_default();
    let som = amostras(&bytes);
    if som.is_empty() {
        return Err("Não consegui usar o microfone.".into());
    }
    if som.len() < TAXA / 2 {
        return Err("Segure o botão enquanto fala.".into());
    }
    if volume(&som) < VOLUME_MINIMO {
        return Err("Não ouvi nada. Confira se o microfone está ligado.".into());
    }
    let tratado = limpar(audio).await;
    let audio = tratado.as_ref().map_or(audio, |a| a.0.as_path());
    // O texto de abertura mostra o idioma, a pontuação e os nomes que ele não conhece.
    let abertura = format!(
        "Pedido falado em português do Brasil, com pontuação correta. Palavras comuns: {nomes}."
    );
    let saida = Command::new(programa)
        .args(["--language", "pt", "--no-timestamps", "--no-prints"])
        .args(["--suppress-nst", "--no-gpu"])
        .args(["--beam-size", "8", "--best-of", "8"])
        .args(["--threads", &nucleos().to_string()])
        .arg("--prompt")
        .arg(abertura)
        .arg("--model")
        .arg(modelo)
        .arg("--file")
        .arg(audio)
        .stdin(Stdio::null())
        .stderr(Stdio::piped())
        .kill_on_drop(true)
        .output();
    let falhou = "Não consegui transcrever a fala.";
    let saida = timeout(PRAZO_PARA_TRANSCREVER, saida)
        .await
        .map_err(|_| "A transcrição demorou demais.".to_owned())?
        .map_err(|_| falhou.to_owned())?;
    if !saida.status.success() {
        tracing::error!("voz: {}", String::from_utf8_lossy(&saida.stderr).trim());
        return Err(falhou.into());
    }
    let texto = limpo(&String::from_utf8_lossy(&saida.stdout));
    if texto.is_empty() {
        return Err("Não entendi nenhuma palavra.".into());
    }
    Ok(texto)
}

/// Junta as linhas e tira marcas como `[Música]` e `(risos)`.
fn limpo(saida: &str) -> String {
    let marca = |l: &str| {
        (l.starts_with('[') && l.ends_with(']'))
            || (l.starts_with('(') && l.ends_with(')'))
            || (l.starts_with('*') && l.ends_with('*'))
    };
    saida
        .lines()
        .map(str::trim)
        .filter(|l| !l.is_empty() && !marca(l))
        .collect::<Vec<_>>()
        .join(" ")
}

/// As amostras de um WAV de 16 bits.
fn amostras(wav: &[u8]) -> Vec<i16> {
    let mut resto = wav.get(12..).unwrap_or_default();
    while let Some((cabeca, corpo)) = resto.split_at_checked(8) {
        let n = u32::from_le_bytes(cabeca[4..8].try_into().expect("quatro bytes")) as usize;
        if &cabeca[..4] == b"data" {
            let dados = &corpo[..n.min(corpo.len())];
            return dados
                .as_chunks::<2>()
                .0
                .iter()
                .map(|b| i16::from_le_bytes(*b))
                .collect();
        }
        resto = corpo.get(n + (n & 1)..).unwrap_or_default();
    }
    Vec::new()
}

/// O volume do décimo de segundo mais alto.
fn volume(som: &[i16]) -> f64 {
    som.chunks(TAXA / 10)
        .map(|p| {
            let soma: f64 = p.iter().map(|a| f64::from(*a).powi(2)).sum();
            (soma / p.len() as f64).sqrt()
        })
        .fold(0.0, f64::max)
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn le_o_som_e_ignora_marcas() {
        let mut wav = b"RIFF\0\0\0\0WAVEfmt \x02\0\0\0\0\0data\x04\0\0\0".to_vec();
        wav.extend([1, 0, 0xff, 0xff]);
        assert_eq!(amostras(&wav), [1, -1]);
        assert!(amostras(b"RIFF").is_empty() && amostras(&[]).is_empty());
        assert!(volume(&[0; 3200]) < VOLUME_MINIMO && volume(&[900; 3200]) > VOLUME_MINIMO);
        assert_eq!(
            limpo("\n [Música]\n Oi, tudo\n bem?\n(risos)\n"),
            "Oi, tudo bem?"
        );
    }
}
