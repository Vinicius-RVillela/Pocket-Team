//! De quem é o modelo de um agente. É a única resposta para "este pode ver isto?".
//!
//! O Claude fica com o que é sensível: cofres, estilo, skills e salas privadas. Tudo o que não for
//! claramente dele cai no lado restrito, para uma IA nova nunca herdar esse acesso por esquecimento.
use crate::gratuitos;

/// Como o programa de uma IA entrega o que faz.
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Formato {
    Codex,
    Antigravity,
    /// Só o texto da resposta; o código de saída diz se deu certo.
    Texto,
}

/// Uma IA com conta própria, usada pelo programa oficial dela, sem mudança.
pub struct Ia {
    pub id: &'static str,
    pub nome: &'static str,
    /// Quem faz, para o usuário saber para onde vai o que ele manda.
    pub empresa: &'static str,
    pub programa: &'static str,
    /// Comando que abre a entrada oficial no navegador.
    pub entrar: &'static [&'static str],
    /// Comando que sai com 0 se a conta estiver ligada, quando existe um que não gasta nada.
    pub conferir: &'static [&'static str],
    /// Onde o programa guarda o login e a configuração, dentro da pasta pessoal.
    pub pastas: &'static [&'static str],
    /// O login fica na carteira de senhas do sistema.
    pub carteira: bool,
    pub formato: Formato,
    /// Como instalar, segundo a página oficial.
    pub instalar: &'static str,
    pub pagina: &'static str,
    pub conta: &'static str,
    pub aviso: &'static str,
}

pub const IAS: &[Ia] = &[
    Ia {
        id: "codex",
        nome: "ChatGPT",
        empresa: "OpenAI",
        programa: "codex",
        entrar: &["login"],
        conferir: &["login", "status"],
        pastas: &[".codex"],
        carteira: false,
        formato: Formato::Codex,
        instalar: "curl -fsSL https://chatgpt.com/codex/install.sh | sh",
        pagina: "https://learn.chatgpt.com/docs/auth",
        conta: "A sua conta do ChatGPT.",
        aviso: "Usa o limite do Codex do seu plano do ChatGPT.",
    },
    Ia {
        id: "gemini",
        nome: "Gemini",
        empresa: "Google",
        programa: "agy",
        entrar: &["login"],
        conferir: &["login", "--status"],
        pastas: &[".gemini"],
        carteira: true,
        formato: Formato::Antigravity,
        instalar: "curl -fsSL https://antigravity.google/cli/install.sh | bash",
        pagina: "https://antigravity.google/docs/cli/install",
        conta: "A sua conta pessoal do Google.",
        aviso: "O Gemini funciona pelo Antigravity, o programa oficial do Google. É só para maiores de 18 anos.",
    },
    Ia {
        id: "grok",
        nome: "Grok",
        empresa: "xAI",
        programa: "grok",
        entrar: &["login"],
        conferir: &[],
        pastas: &[".grok"],
        carteira: false,
        formato: Formato::Texto,
        instalar: "curl -fsSL https://x.ai/cli/unified/install.sh | bash",
        pagina: "https://docs.x.ai/build/overview",
        conta: "A sua conta do Grok ou do X.",
        aviso: "Pode pedir um plano pago do Grok ou do X.",
    },
    Ia {
        id: "muse",
        nome: "Muse",
        empresa: "Meta",
        programa: "muse",
        entrar: &["login"],
        conferir: &[],
        pastas: &[
            ".config/muse",
            ".local/share/muse",
            ".local/state/muse",
            ".cache/muse",
        ],
        carteira: false,
        formato: Formato::Texto,
        instalar: "curl -fsSL https://dev.meta.ai/install.sh | bash",
        pagina: "https://dev.meta.ai/docs/muse-code/auth",
        conta: "A sua Conta Meta, a mesma que reúne Instagram e Facebook. Se a página oferecer, entre pelo Instagram.",
        aviso: "Pede assinatura ou uso pago da Meta, e pode não estar liberado no seu país. O programa desliga o modo em que a Meta treina com o que você manda.",
    },
];

pub fn externa(modelo: &str) -> Option<&'static Ia> {
    let (id, _) = modelo.split_once(':')?;
    IAS.iter().find(|i| i.id == id)
}

pub fn ia(id: &str) -> Option<&'static Ia> {
    IAS.iter().find(|i| i.id == id)
}

/// Os começos de modelo dos serviços grátis.
fn prefixos_gratis() -> impl Iterator<Item = &'static str> {
    std::iter::once(gratuitos::PREFIXO).chain(gratuitos::EXTRAS.iter().map(|x| x.prefixo))
}

pub fn gratuito(modelo: &str) -> bool {
    prefixos_gratis().any(|p| modelo.starts_with(p))
}

/// O mesmo que [`gratuito`], dentro de uma consulta.
pub fn sql_gratuito(coluna: &str) -> String {
    let todos: Vec<_> = prefixos_gratis()
        .map(|p| format!("{coluna} LIKE '{p}%'"))
        .collect();
    format!("({})", todos.join(" OR "))
}

pub fn claude(modelo: &str) -> bool {
    !gratuito(modelo) && valido(modelo) && externa(modelo).is_none()
}

/// Um começo desconhecido, como `outra:modelo`, não passa. O final `:0` de alguns
/// nomes do Claude é uma versão, e não um começo.
pub fn valido(modelo: &str) -> bool {
    let Some((antes, depois)) = modelo.split_once(':') else {
        return true;
    };
    if gratuito(modelo) {
        return gratuitos::modelo_valido(modelo);
    }
    if externa(modelo).is_some() {
        return depois.starts_with(|c: char| c.is_ascii_alphanumeric()) && !depois.contains(':');
    }
    antes.contains("claude") && depois.bytes().all(|b| b.is_ascii_digit())
}

/// O mesmo que [`claude`], dentro de uma consulta.
pub fn sql_claude(coluna: &str) -> String {
    let externas = IAS.iter().map(|i| format!("{}:", i.id));
    let todos: Vec<_> = prefixos_gratis()
        .map(str::to_owned)
        .chain(externas)
        .map(|p| format!("{coluna} NOT LIKE '{p}%'"))
        .collect();
    format!("({})", todos.join(" AND "))
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn so_o_claude_fica_do_lado_livre() {
        for m in [
            "opus",
            "sonnet",
            "haiku",
            "claude-sonnet-5-6",
            "us.anthropic.claude-x-v1:0",
        ] {
            assert!(claude(m) && valido(m), "{m}");
        }
        for m in [
            "openrouter:z-ai/glm-5.3:free",
            "groq:openai/gpt-oss-20b",
            "googleai:gemini-3.6-flash",
            "codex:padrao",
            "gemini:padrao",
            "grok:padrao",
            "muse:padrao",
            "gemini:claude-opus",
        ] {
            assert!(!claude(m) && valido(m), "{m}");
        }
        for m in [
            "outra:padrao",
            "codex:",
            "codex:-x",
            "codex:a:b",
            ":x",
            "Codex:padrao",
        ] {
            assert!(!claude(m) && !valido(m), "{m}");
        }
    }
}
