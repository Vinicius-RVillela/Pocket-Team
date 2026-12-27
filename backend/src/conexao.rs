//! Pasta privada de execução: trava de instância única e arquivo que diz ao
//! front-end em qual porta e com qual token falar.

use crate::token::Token;
use serde::{Deserialize, Serialize};
use std::{
    fs::{self, DirBuilder, File, OpenOptions, TryLockError},
    io::{self, Write},
    net::SocketAddr,
    os::unix::fs::{DirBuilderExt, OpenOptionsExt, PermissionsExt},
    path::{Path, PathBuf},
};

const ARQUIVO: &str = "conexao.json";
const TRAVA: &str = "daemon.lock";

#[derive(Serialize, Deserialize)]
pub struct DadosConexao {
    pub url: String,
    pub token: String,
    pub pid: u32,
    pub versao: String,
}

/// `$EQUIPE_CLAUDIO_RUNTIME_DIR` ou `$XDG_RUNTIME_DIR/equipe-claudio`.
pub fn pasta_padrao() -> io::Result<PathBuf> {
    if let Some(p) = std::env::var_os("EQUIPE_CLAUDIO_RUNTIME_DIR") {
        return Ok(p.into());
    }
    std::env::var_os("XDG_RUNTIME_DIR")
        .map(|p| PathBuf::from(p).join("equipe-claudio"))
        .ok_or_else(|| io::Error::new(io::ErrorKind::NotFound, "XDG_RUNTIME_DIR não está definido"))
}

/// Enquanto existir, nenhum outro daemon inicia na mesma pasta. O sistema
/// libera a trava mesmo se o processo for morto.
pub struct Instancia {
    pasta: PathBuf,
    _trava: File,
}

impl Instancia {
    pub fn iniciar(pasta: &Path) -> io::Result<Self> {
        DirBuilder::new()
            .recursive(true)
            .mode(0o700)
            .create(pasta)?;
        // A pasta pode já existir com permissões mais abertas.
        fs::set_permissions(pasta, fs::Permissions::from_mode(0o700))?;
        let trava = OpenOptions::new()
            .create(true)
            .truncate(false)
            .write(true)
            .mode(0o600)
            .open(pasta.join(TRAVA))?;
        match trava.try_lock() {
            Ok(()) => {}
            Err(TryLockError::WouldBlock) => {
                return Err(io::Error::new(
                    io::ErrorKind::AlreadyExists,
                    "o Pocket Team já está em execução",
                ));
            }
            Err(TryLockError::Error(e)) => return Err(e),
        }
        Ok(Self {
            pasta: pasta.to_owned(),
            _trava: trava,
        })
    }

    /// Grava em arquivo temporário e renomeia, para o front-end nunca ler um
    /// arquivo pela metade.
    pub fn publicar(&self, endereco: SocketAddr, token: &Token) -> io::Result<PathBuf> {
        let dados = DadosConexao {
            url: format!("http://{endereco}"),
            token: token.expor().to_owned(),
            pid: std::process::id(),
            versao: env!("CARGO_PKG_VERSION").to_owned(),
        };
        let temporario = self.pasta.join("conexao.json.tmp");
        // Uma sobra de queda anterior poderia ter outras permissões.
        match fs::remove_file(&temporario) {
            Err(e) if e.kind() != io::ErrorKind::NotFound => return Err(e),
            _ => {}
        }
        let mut arquivo = OpenOptions::new()
            .create_new(true)
            .write(true)
            .mode(0o600)
            .open(&temporario)?;
        arquivo.write_all(&serde_json::to_vec_pretty(&dados)?)?;
        let destino = self.pasta.join(ARQUIVO);
        fs::rename(&temporario, &destino)?;
        Ok(destino)
    }
}

impl Drop for Instancia {
    fn drop(&mut self) {
        let _ = fs::remove_file(self.pasta.join(ARQUIVO));
    }
}
