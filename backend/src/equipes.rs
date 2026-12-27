//! Equipes prontas: a ordem em que as profissões entram conforme o tamanho da equipe.

use serde::Serialize;

/// Quantas pessoas cabem numa sala.
pub const MAXIMO: usize = 10;
/// Tamanho da equipe quando só o tipo é pedido.
pub const PADRAO: usize = 4;

#[derive(Serialize)]
pub struct Modelo {
    pub tipo: &'static str,
    pub nome: &'static str,
    pub papeis: [&'static str; MAXIMO],
}

pub const EQUIPES: &[Modelo] = &[
    Modelo {
        tipo: "desenvolvimento",
        nome: "Desenvolvimento",
        papeis: [
            "coordenador",
            "programador",
            "revisor",
            "testador",
            "designer de telas",
            "especialista em segurança",
            "criador de sites",
            "analista de dados",
            "especialista em automação",
            "criador de skills",
        ],
    },
    Modelo {
        tipo: "negocios",
        nome: "Negócios",
        papeis: [
            "coordenador",
            "pesquisador",
            "marketing",
            "financeiro",
            "vendedor",
            "atendimento",
            "redator",
            "analista de dados",
            "estrategista de marca",
            "revisor",
        ],
    },
    Modelo {
        tipo: "marketing",
        nome: "Marketing",
        papeis: [
            "coordenador",
            "marketing",
            "copywriter",
            "social media",
            "designer",
            "gestor de tráfego",
            "especialista em seo",
            "roteirista",
            "e-mail marketing",
            "estrategista de marca",
        ],
    },
    Modelo {
        tipo: "arte",
        nome: "Arte e design",
        papeis: [
            "coordenador",
            "diretor de arte",
            "designer",
            "ilustrador",
            "designer de telas",
            "artista 3d",
            "editor de vídeo",
            "roteirista",
            "estrategista de marca",
            "revisor",
        ],
    },
];
