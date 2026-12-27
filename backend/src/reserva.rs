//! A parte do limite do Claude que fica guardada para o usuário usar fora daqui.
//!
//! O Claude informa duas janelas: a de 5 horas e a da semana. Perto do fim de uma
//! delas, nada novo começa com o Claude; quem já começou termina, e o plano B cobre.

use crate::erro::{Erro, Resultado};
use rusqlite::Connection;
use serde::Serialize;
use serde_json::Value;

#[derive(Clone, PartialEq, Serialize)]
pub struct Segura {
    /// "janela" ou "semana".
    pub qual: &'static str,
    pub usado: f64,
    pub volta_em: i64,
    /// Por cento guardados.
    pub guardado: u32,
}

/// Guarda o que o Claude disse por último, sem perder uma janela que faltou desta vez.
pub fn juntar(velho: Option<&Value>, mut novo: Value) -> Value {
    if let Some(Value::Object(antes)) = velho.map(|v| &v["unifiedWindows"]) {
        if !novo["unifiedWindows"].is_object() {
            novo["unifiedWindows"] = serde_json::json!({});
        }
        for (qual, v) in antes {
            if novo["unifiedWindows"][qual]["utilization"].is_null() {
                novo["unifiedWindows"][qual] = v.clone();
            }
        }
    }
    novo
}

pub fn lembrar(con: &Connection, limites: &Value) -> Resultado<()> {
    con.execute("UPDATE ajustes SET limites = ?", [limites.to_string()])?;
    Ok(())
}

pub fn lembrados(con: &Connection) -> Resultado<Option<Value>> {
    let t: String = con.query_row("SELECT limites FROM ajustes", [], |l| l.get(0))?;
    Ok(serde_json::from_str(&t).ok())
}

/// `gasto` diz a parte usada de uma janela, de 0 a 1, e quando ela renova.
pub fn segura(
    con: &Connection,
    janela: Option<(f64, i64)>,
    semana: Option<(f64, i64)>,
) -> Resultado<Option<Segura>> {
    let (ligada, j, s, sj, ss): (bool, u32, u32, i64, i64) = con.query_row(
        "SELECT reserva, reserva_janela, reserva_semana, solta_janela, solta_semana FROM ajustes",
        [],
        |l| Ok((l.get(0)?, l.get(1)?, l.get(2)?, l.get(3)?, l.get(4)?)),
    )?;
    if !ligada {
        return Ok(None);
    }
    // A da semana primeiro: é a que demora mais para voltar.
    for (qual, gasto, guardado, solta) in [("semana", semana, s, ss), ("janela", janela, j, sj)] {
        if let Some((usado, volta_em)) = gasto
            && guardado > 0
            && usado * 100.0 + 0.001 >= f64::from(100 - guardado)
            && solta < volta_em
        {
            return Ok(Some(Segura {
                qual,
                usado,
                volta_em,
                guardado,
            }));
        }
    }
    Ok(None)
}

/// O usuário deixa gastar a reserva até aquela janela renovar.
pub fn soltar(con: &Connection, s: Option<&Segura>) -> Resultado<()> {
    let s = s.ok_or_else(|| Erro::conflito("A reserva não está segurando nada agora."))?;
    let coluna = if s.qual == "semana" {
        "solta_semana"
    } else {
        "solta_janela"
    };
    con.execute(&format!("UPDATE ajustes SET {coluna} = ?"), [s.volta_em])?;
    Ok(())
}

#[cfg(test)]
mod testes {
    use super::*;
    use serde_json::json;

    #[test]
    fn uma_janela_que_faltou_nao_e_esquecida() {
        let velho = json!({"unifiedWindows": {"five_hour": {"utilization": 0.1}, "seven_day": {"utilization": 0.8}}});
        let novo = juntar(
            Some(&velho),
            json!({"unifiedWindows": {"five_hour": {"utilization": 0.2}}}),
        );
        assert_eq!(novo["unifiedWindows"]["five_hour"]["utilization"], 0.2);
        assert_eq!(novo["unifiedWindows"]["seven_day"]["utilization"], 0.8);
        let so_status = juntar(Some(&velho), json!({"status": "allowed"}));
        assert_eq!(so_status["unifiedWindows"], velho["unifiedWindows"]);
    }
}
