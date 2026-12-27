//! A mini câmera da sala: a janela filma e manda quadros, os celulares assistem.
//! Só o quadro mais novo fica guardado (e só na memória): quem está atrasado pula para ele,
//! e nada é gravado.

use axum::{
    body::Bytes,
    extract::ws::{Message, WebSocket},
};
use serde_json::json;
use std::sync::Arc;
use tokio::sync::watch;

const ESPECTADORES_MAXIMO: usize = 3;
/// Um quadro de 960×540 passa longe disto.
pub const QUADRO_MAXIMO: usize = 1024 * 1024;

pub struct Filme {
    quadro: watch::Sender<Bytes>,
    vendo: watch::Sender<usize>,
}

/// Um celular assistindo. Ao sair de cena, deixa de contar.
pub struct Espectador {
    pub quadros: watch::Receiver<Bytes>,
    filme: Arc<Filme>,
}

impl Drop for Espectador {
    fn drop(&mut self) {
        self.filme.vendo.send_modify(|n| *n = n.saturating_sub(1));
    }
}

impl Filme {
    pub fn novo() -> Arc<Self> {
        Arc::new(Self {
            quadro: watch::Sender::new(Bytes::new()),
            vendo: watch::Sender::new(0),
        })
    }

    pub fn assistir(self: &Arc<Self>) -> Option<Espectador> {
        // Antes de contar: o que sobrou de outra vez não é "ao vivo".
        if *self.vendo.borrow() == 0 {
            self.quadro.send_replace(Bytes::new());
        }
        let coube = self.vendo.send_if_modified(|n| {
            let cabe = *n < ESPECTADORES_MAXIMO;
            if cabe {
                *n += 1;
            }
            cabe
        });
        coube.then(|| Espectador {
            quadros: self.quadro.subscribe(),
            filme: self.clone(),
        })
    }

    /// A ligação da janela: ela ouve quantos assistem e manda os quadros.
    pub async fn da_janela(self: Arc<Self>, mut janela: WebSocket) {
        let mut vendo = self.vendo.subscribe();
        vendo.mark_changed();
        loop {
            tokio::select! {
                mudou = vendo.changed() => {
                    if mudou.is_err() {
                        break;
                    }
                    let n = *vendo.borrow_and_update();
                    let aviso = json!({"vendo": n}).to_string();
                    if janela.send(Message::Text(aviso.into())).await.is_err() {
                        break;
                    }
                }
                chegou = janela.recv() => match chegou {
                    Some(Ok(Message::Binary(b))) if b.len() <= QUADRO_MAXIMO => {
                        self.quadro.send_replace(b);
                    }
                    Some(Ok(_)) => {}
                    _ => break,
                }
            }
        }
        self.quadro.send_replace(Bytes::new());
    }
}
