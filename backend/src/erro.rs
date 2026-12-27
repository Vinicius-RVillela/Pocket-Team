//! Formato único de erro da API: `{"erro": {"codigo", "mensagem"}}`.

use axum::{
    Json,
    extract::rejection::{JsonRejection, PathRejection, QueryRejection},
    http::StatusCode,
    response::{IntoResponse, Response},
};

#[derive(Debug)]
pub struct Erro {
    pub status: StatusCode,
    pub codigo: &'static str,
    pub mensagem: String,
}

pub type Resultado<T> = Result<T, Erro>;

impl Erro {
    pub fn novo(status: StatusCode, codigo: &'static str, mensagem: impl Into<String>) -> Self {
        Self {
            status,
            codigo,
            mensagem: mensagem.into(),
        }
    }

    pub fn invalido(mensagem: impl Into<String>) -> Self {
        Self::novo(
            StatusCode::UNPROCESSABLE_ENTITY,
            "dados_invalidos",
            mensagem,
        )
    }

    pub fn nao_encontrado(mensagem: impl Into<String>) -> Self {
        Self::novo(StatusCode::NOT_FOUND, "nao_encontrado", mensagem)
    }

    pub fn conflito(mensagem: impl Into<String>) -> Self {
        Self::novo(StatusCode::CONFLICT, "conflito", mensagem)
    }

    /// O detalhe vai só para o log.
    pub fn interno(detalhe: impl std::fmt::Display) -> Self {
        tracing::error!("{detalhe}");
        Self::novo(
            StatusCode::INTERNAL_SERVER_ERROR,
            "erro_interno",
            "Algo deu errado no back-end. Veja o log.",
        )
    }
}

impl IntoResponse for Erro {
    fn into_response(self) -> Response {
        let corpo =
            serde_json::json!({ "erro": { "codigo": self.codigo, "mensagem": self.mensagem } });
        (self.status, Json(corpo)).into_response()
    }
}

impl From<rusqlite::Error> for Erro {
    fn from(e: rusqlite::Error) -> Self {
        match e {
            rusqlite::Error::QueryReturnedNoRows => Self::nao_encontrado("Item não encontrado."),
            e => Self::interno(format!("banco de dados: {e}")),
        }
    }
}

impl From<std::io::Error> for Erro {
    fn from(e: std::io::Error) -> Self {
        Self::interno(format!("arquivo: {e}"))
    }
}

impl From<JsonRejection> for Erro {
    fn from(e: JsonRejection) -> Self {
        Self::novo(e.status(), "pedido_invalido", e.body_text())
    }
}

impl From<PathRejection> for Erro {
    fn from(e: PathRejection) -> Self {
        Self::novo(e.status(), "pedido_invalido", e.body_text())
    }
}

impl From<QueryRejection> for Erro {
    fn from(e: QueryRejection) -> Self {
        Self::novo(e.status(), "pedido_invalido", e.body_text())
    }
}
