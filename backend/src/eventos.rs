//! Eventos ao vivo. Guarda os últimos para quem cair e voltar não perder nada.

use serde_json::{Value, json};
use std::{
    collections::{BTreeMap, VecDeque},
    sync::{Arc, Mutex, PoisonError},
};
use tokio::sync::broadcast;

const HISTORICO: usize = 4096;

/// Número de sequência e texto JSON do evento.
pub type Evento = (u64, Arc<str>);

#[derive(Default)]
struct Memoria {
    seq: u64,
    ultimos: VecDeque<Evento>,
    /// Texto ainda incompleto de cada execução.
    parciais: BTreeMap<i64, String>,
}

pub struct Eventos {
    /// Muda a cada execução do daemon: a sequência recomeça do zero.
    epoca: String,
    memoria: Mutex<Memoria>,
    canal: broadcast::Sender<Evento>,
}

pub struct Assinatura {
    pub inicio: String,
    pub atrasados: Vec<Evento>,
    pub canal: broadcast::Receiver<Evento>,
}

impl Eventos {
    pub fn novo(epoca: String) -> Self {
        Self {
            epoca,
            memoria: Mutex::default(),
            canal: broadcast::channel(1024).0,
        }
    }

    fn memoria(&self) -> std::sync::MutexGuard<'_, Memoria> {
        self.memoria.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn enviar(&self, m: &mut Memoria, mut evento: Value) {
        m.seq += 1;
        evento["seq"] = m.seq.into();
        let evento = (m.seq, Arc::from(evento.to_string()));
        if m.ultimos.len() == HISTORICO {
            m.ultimos.pop_front();
        }
        m.ultimos.push_back(evento.clone());
        // Erro aqui só significa que ninguém está ouvindo.
        let _ = self.canal.send(evento);
    }

    pub fn publicar(&self, evento: Value) {
        self.enviar(&mut self.memoria(), evento);
    }

    pub fn texto(&self, execucao: i64, sessao: i64, pedaco: &str) {
        let mut m = self.memoria();
        m.parciais.entry(execucao).or_default().push_str(pedaco);
        let e =
            json!({"tipo": "texto", "execucao_id": execucao, "sessao_id": sessao, "texto": pedaco});
        self.enviar(&mut m, e);
    }

    /// Retira o texto incompleto, porque virou mensagem ou a execução acabou.
    pub fn tirar_parcial(&self, execucao: i64) -> Option<String> {
        self.memoria().parciais.remove(&execucao)
    }

    /// `epoca` e `apos` vêm do último evento que o cliente recebeu. Se não der
    /// para repor o que faltou, `perdeu` avisa que ele deve recarregar tudo.
    pub fn assinar(&self, epoca: &str, apos: u64) -> Assinatura {
        let m = self.memoria();
        let primeiro = m.ultimos.front().map_or(m.seq + 1, |e| e.0);
        let completo = epoca == self.epoca && apos <= m.seq && apos + 1 >= primeiro;
        let atrasados = if completo {
            m.ultimos.iter().filter(|e| e.0 > apos).cloned().collect()
        } else {
            Vec::new()
        };
        let parciais: Vec<_> = (!completo)
            .then_some(&m.parciais)
            .into_iter()
            .flatten()
            .map(|(id, t)| json!({"execucao_id": id, "texto": t}))
            .collect();
        Assinatura {
            inicio: json!({"tipo": "inicio", "epoca": self.epoca, "seq": m.seq,
                "perdeu": !completo, "parciais": parciais})
            .to_string(),
            atrasados,
            canal: self.canal.subscribe(),
        }
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn repoe_o_que_faltou_ou_avisa_que_perdeu() {
        let e = Eventos::novo("x".into());
        for _ in 0..HISTORICO + 10 {
            e.publicar(json!({}));
        }
        let ultimo = (HISTORICO + 10) as u64;
        assert_eq!(e.assinar("x", ultimo - 3).atrasados.len(), 3);
        assert_eq!(e.assinar("x", 10).atrasados.len(), HISTORICO);
        for (epoca, apos) in [("x", 9), ("y", ultimo), ("x", ultimo + 1)] {
            assert!(e.assinar(epoca, apos).inicio.contains(r#""perdeu":true"#));
        }
    }
}
