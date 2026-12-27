//! "Salvar e sair": anota o que a equipe está fazendo, para tudo, e "voltei" retoma.

use std::time::{Duration, Instant};

use tokio::time::sleep;

use crate::{erro::Resultado, motor::Motor};

impl Motor {
    /// Devolve quantos trabalhos ficaram guardados.
    pub async fn salvar(&self) -> Resultado<usize> {
        let guardados = self
            .banco
            .usar(|c| {
                // A missão que ajuda outra sala volta junto com a mãe.
                let missoes = c.execute(
                    "INSERT OR IGNORE INTO salvos (projeto_id, missao_id)
                     SELECT projeto_id, id FROM missoes WHERE estado = 'ativa' AND mae_id IS NULL",
                    [],
                )?;
                let conversas = c.execute(
                    "INSERT OR IGNORE INTO salvos (projeto_id, execucao_id)
                     SELECT s.projeto_id, e.id FROM execucoes e JOIN sessoes s ON s.id = e.sessao_id
                     WHERE e.estado IN ('fila', 'rodando') AND e.missao_id IS NULL
                       AND e.agente_id IS NOT NULL
                       AND e.id NOT IN (SELECT execucao_id FROM avulsos
                         WHERE execucao_id IS NOT NULL)",
                    [],
                )?;
                Ok(missoes + conversas)
            })
            .await?;
        self.parar_tudo().await?;
        // Só responde quando pararam de verdade: a janela fecha em seguida.
        let limite = Instant::now() + Duration::from_secs(8);
        while self.ha_quem_trabalhe() && Instant::now() < limite {
            sleep(Duration::from_millis(50)).await;
        }
        Ok(guardados)
    }

    /// Retoma o que foi guardado nesta sala. Devolve quantos voltaram.
    pub async fn voltar_ao_trabalho(&self, projeto: i64) -> Resultado<usize> {
        type Salvo = (i64, Option<i64>, Option<(i64, String)>);
        let salvos: Vec<Salvo> = self
            .banco
            .usar(move |c| {
                let mut q = c.prepare(
                    "SELECT g.id, g.missao_id, e.sessao_id, e.pedido FROM salvos g
                     LEFT JOIN execucoes e ON e.id = g.execucao_id
                     WHERE g.projeto_id = ? ORDER BY g.id",
                )?;
                let linhas = q.query_map([projeto], |l| {
                    let sessao: Option<i64> = l.get(2)?;
                    let conversa = sessao.zip(l.get::<_, Option<String>>(3)?);
                    Ok((l.get(0)?, l.get(1)?, conversa))
                })?;
                Ok(linhas.collect::<Result<_, _>>()?)
            })
            .await?;
        let mut voltaram = 0;
        let mut falha = None;
        for (id, missao, conversa) in salvos {
            let r = if let Some(m) = missao {
                self.retomar_missao(m).await
            } else if let Some((sessao, pedido)) = conversa {
                let texto = format!("Voltei. Continue de onde parou. O pedido era: {pedido}");
                self.enviar(sessao, texto).await.map(drop)
            } else {
                Ok(())
            };
            match r {
                Ok(()) => {
                    voltaram += 1;
                    self.banco
                        .usar(move |c| Ok(c.execute("DELETE FROM salvos WHERE id = ?", [id])?))
                        .await?;
                }
                // Fica guardado, para tentar outra vez.
                Err(e) => falha = Some(e),
            }
        }
        if voltaram > 0 {
            self.retomar();
        }
        match falha {
            Some(e) if voltaram == 0 => Err(e),
            _ => Ok(voltaram),
        }
    }
}
