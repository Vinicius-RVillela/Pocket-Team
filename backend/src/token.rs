//! Token aleatório, trocado a cada execução do daemon.

use std::{fs::File, io::Read};

#[derive(Clone)]
pub struct Token(String);

impl Token {
    /// Gera 256 bits com o gerador aleatório do sistema.
    pub fn gerar() -> std::io::Result<Self> {
        let mut bytes = [0u8; 32];
        File::open("/dev/urandom")?.read_exact(&mut bytes)?;
        Ok(Self(bytes.iter().map(|b| format!("{b:02x}")).collect()))
    }

    pub fn expor(&self) -> &str {
        &self.0
    }

    /// Compara sem parar no primeiro byte diferente, para o tempo de resposta
    /// não revelar quanto do token está certo.
    pub fn confere(&self, recebido: &str) -> bool {
        let (a, b) = (self.0.as_bytes(), recebido.as_bytes());
        a.len() == b.len() && a.iter().zip(b).fold(0u8, |dif, (x, y)| dif | (x ^ y)) == 0
    }
}

/// Impede que o token apareça em logs por engano.
impl std::fmt::Debug for Token {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str("Token(***)")
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn gera_tokens_longos_e_diferentes() {
        let (a, b) = (Token::gerar().unwrap(), Token::gerar().unwrap());
        assert_eq!(a.expor().len(), 64);
        assert_ne!(a.expor(), b.expor());
    }

    #[test]
    fn confere_apenas_o_token_exato() {
        let t = Token::gerar().unwrap();
        assert!(t.confere(t.expor()));
        assert!(!t.confere(""));
        assert!(!t.confere(&t.expor()[..63]));
        assert!(!t.confere(&"0".repeat(64)));
    }

    #[test]
    fn nao_aparece_no_debug() {
        let t = Token::gerar().unwrap();
        assert!(!format!("{t:?}").contains(t.expor()));
    }
}
