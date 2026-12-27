//! O tempo na janela da sala. Só consulta depois que o usuário escreve a cidade dele, e para
//! fora vão só o nome que ele digitou e, depois, o lugar arredondado.

use crate::{
    erro::{Erro, Resultado},
    motor::Motor,
};
use rusqlite::{Connection, params};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::time::Duration;

const GEO: &str = "https://geocoding-api.open-meteo.com/v1/search";
const TEMPO: &str = "https://api.open-meteo.com/v1/forecast";
pub const DE_NOVO: Duration = Duration::from_secs(30 * 60);

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Procura {
    nome: String,
}

/// Cidade vazia desliga.
#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Lugar {
    cidade: String,
    #[serde(default)]
    lat: f64,
    #[serde(default)]
    lon: f64,
}

#[derive(Clone, Serialize)]
pub struct Agora {
    graus: f64,
    /// sol, nuvens, neblina, chuva, tempestade ou neve.
    tipo: &'static str,
}

/// Códigos da Organização Meteorológica Mundial.
fn tipo(codigo: i64) -> &'static str {
    match codigo {
        0 | 1 => "sol",
        45 | 48 => "neblina",
        51..=67 | 80..=82 => "chuva",
        71..=77 | 85 | 86 => "neve",
        95..=99 => "tempestade",
        _ => "nuvens",
    }
}

async fn buscar(endereco: &str, consulta: &[(&str, &str)]) -> Resultado<Value> {
    // Nos testes, um servidor daqui mesmo.
    let endereco = std::env::var("EQUIPE_CLAUDIO_CLIMA").unwrap_or_else(|_| endereco.to_owned());
    let falha = |e: reqwest::Error| {
        tracing::warn!("clima: {}", e.without_url());
        Erro::conflito("Não consegui consultar o tempo agora. Confira a internet e tente de novo.")
    };
    let cliente = reqwest::Client::builder()
        .timeout(Duration::from_secs(15))
        .build()
        .map_err(falha)?;
    cliente
        .get(endereco)
        .query(consulta)
        .send()
        .await
        .and_then(|r| r.error_for_status())
        .map_err(falha)?
        .json()
        .await
        .map_err(falha)
}

/// As cidades com esse nome, para o usuário escolher.
pub async fn cidades(p: Procura) -> Resultado<Vec<Value>> {
    let nome = p.nome.trim();
    if !(2..=80).contains(&nome.chars().count()) {
        return Err(Erro::invalido("Escreva o nome da cidade."));
    }
    let v = buscar(
        GEO,
        &[
            ("name", nome),
            ("count", "6"),
            ("language", "pt"),
            ("format", "json"),
        ],
    )
    .await?;
    Ok(v["results"]
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(|c| {
            let partes: Vec<&str> = [&c["name"], &c["admin1"], &c["country"]]
                .into_iter()
                .filter_map(Value::as_str)
                .collect();
            Some(
                json!({"cidade": partes.join(", "), "lat": c["latitude"].as_f64()?,
                "lon": c["longitude"].as_f64()?}),
            )
        })
        .collect())
}

fn lugar(con: &Connection) -> Resultado<Lugar> {
    Ok(con.query_row(
        "SELECT clima_cidade, clima_lat, clima_lon FROM ajustes",
        [],
        |l| {
            Ok(Lugar {
                cidade: l.get(0)?,
                lat: l.get(1)?,
                lon: l.get(2)?,
            })
        },
    )?)
}

impl Motor {
    pub async fn clima(&self) -> Resultado<Value> {
        let l = self.banco.usar(|c| lugar(c)).await?;
        let agora = self.tempo_agora().clone().filter(|_| !l.cidade.is_empty());
        let mut r = json!({"cidade": l.cidade, "agora": agora});
        // A latitude diz o hemisfério, para a sala saber a estação do ano.
        if !l.cidade.is_empty() {
            r["lat"] = json!(l.lat);
        }
        Ok(r)
    }

    pub async fn morar_em(&self, l: Lugar) -> Resultado<Value> {
        let cidade = l.cidade.trim().to_owned();
        let certo = cidade.chars().count() <= 200
            && (-90.0..=90.0).contains(&l.lat)
            && (-180.0..=180.0).contains(&l.lon);
        if !certo {
            return Err(Erro::invalido("Escolha uma cidade da lista."));
        }
        // Uns dez quilômetros bastam para saber se chove.
        let perto = |n: f64| (n * 10.0).round() / 10.0;
        let (lat, lon) = (perto(l.lat), perto(l.lon));
        self.banco
            .usar(move |c| {
                c.execute(
                    "UPDATE ajustes SET clima_cidade = ?, clima_lat = ?, clima_lon = ?",
                    params![cidade, lat, lon],
                )?;
                Ok(())
            })
            .await?;
        *self.tempo_agora() = None;
        self.olhar_o_tempo().await;
        self.clima().await
    }

    /// Sem cidade, não consulta nada. Sem internet, a janela fica com o último que soube.
    pub async fn olhar_o_tempo(&self) {
        let Ok(l) = self.banco.usar(|c| lugar(c)).await else {
            return;
        };
        if l.cidade.is_empty() {
            return;
        }
        let (lat, lon) = (l.lat.to_string(), l.lon.to_string());
        let consulta = [
            ("latitude", lat.as_str()),
            ("longitude", lon.as_str()),
            ("current", "temperature_2m,weather_code"),
        ];
        let Ok(v) = buscar(TEMPO, &consulta).await else {
            return;
        };
        let (Some(graus), Some(codigo)) = (
            v["current"]["temperature_2m"].as_f64(),
            v["current"]["weather_code"].as_i64(),
        ) else {
            return;
        };
        // Enquanto buscava, ele pode ter trocado de cidade ou desligado.
        if !self
            .banco
            .usar(|c| lugar(c))
            .await
            .is_ok_and(|n| n.cidade == l.cidade)
        {
            return;
        }
        *self.tempo_agora() = Some(Agora {
            graus,
            tipo: tipo(codigo),
        });
        if let Ok(c) = self.clima().await {
            self.eventos.publicar(json!({"tipo": "clima", "clima": c}));
        }
    }
}
