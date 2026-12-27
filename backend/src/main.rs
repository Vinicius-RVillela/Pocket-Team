use equipe_claudio::{
    api::{self, Estado},
    backup,
    banco::{self, Banco},
    cofres,
    conexao::{self, Instancia},
    eventos::Eventos,
    importacao,
    motor::Motor,
    token::Token,
};
use std::{error::Error, net::Ipv4Addr, process::ExitCode, time::Duration};
use tokio::{
    net::TcpListener,
    signal::unix::{SignalKind, signal},
};
use tracing_subscriber::EnvFilter;

/// Tempo para as conexões abertas terminarem ao fechar.
const PRAZO_PARA_FECHAR: Duration = Duration::from_secs(5);

#[tokio::main]
async fn main() -> ExitCode {
    tracing_subscriber::fmt()
        .with_env_filter(
            EnvFilter::try_from_env("EQUIPE_CLAUDIO_LOG")
                .unwrap_or_else(|_| EnvFilter::new("info")),
        )
        .with_writer(std::io::stderr)
        .init();
    match executar().await {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            tracing::error!("{e}");
            ExitCode::FAILURE
        }
    }
}

async fn executar() -> Result<(), Box<dyn Error>> {
    // Registrados antes de publicar a conexão, para um sinal precoce também
    // fechar de forma limpa.
    let mut interromper = signal(SignalKind::interrupt())?;
    let mut terminar = signal(SignalKind::terminate())?;

    let pasta = conexao::pasta_padrao()?;
    let instancia = Instancia::iniciar(&pasta)?;
    let dados = banco::pasta_padrao()?;
    // Uma queda pode ter deixado cofres destrancados.
    cofres::trancar_todos(&dados);
    // Só depois da trava de instância: ninguém mais está com o banco aberto.
    let volta = backup::aplicar_pedido(&dados);
    let banco = Banco::abrir(&dados)?;
    match volta {
        Ok(true) => tracing::info!("voltou a uma cópia de segurança"),
        Ok(false) => {}
        Err(e) => {
            tracing::error!("a cópia de segurança não foi usada: {e}");
            let motivo = e.to_string();
            banco
                .usar(move |c| backup::avisar_falha(c, &motivo))
                .await
                .map_err(|e| e.mensagem)?;
        }
    }
    // Porta 0: o sistema escolhe uma livre.
    let ouvinte = TcpListener::bind((Ipv4Addr::LOCALHOST, 0)).await?;
    let endereco = ouvinte.local_addr()?;
    let epoca = Token::gerar()?.expor()[..16].to_owned();
    let motor = Motor::iniciar(
        banco.clone(),
        Eventos::novo(epoca),
        &dados,
        &pasta,
        format!("http://{endereco}/mcp"),
    )
    .await
    .map_err(|e| e.mensagem)?;
    let token = Token::gerar()?;
    let app = api::rotas(Estado::novo(
        token.clone(),
        endereco,
        banco,
        importacao::pasta_padrao()?,
        motor.clone(),
    ));
    let arquivo = instancia.publicar(endereco, &token)?;
    tracing::info!(%endereco, arquivo = %arquivo.display(), "back-end pronto");

    let (avisar, mut fechar) = tokio::sync::watch::channel(false);
    let mut fechar_servidor = fechar.clone();
    let servidor = axum::serve(ouvinte, app)
        .with_graceful_shutdown(async move {
            let _ = fechar_servidor.wait_for(|f| *f).await;
        })
        .into_future();
    tokio::spawn(async move {
        tokio::select! {
            _ = interromper.recv() => {}
            _ = terminar.recv() => {}
        }
        tracing::info!("encerrando");
        motor.encerrar().await;
        motor.encerrar_cofres().await;
        let _ = avisar.send(true);
    });
    tokio::select! {
        r = servidor => r?,
        _ = async {
            let _ = fechar.wait_for(|f| *f).await;
            tokio::time::sleep(PRAZO_PARA_FECHAR).await;
        } => tracing::warn!("conexões ainda abertas foram cortadas"),
    }
    drop(instancia);
    Ok(())
}
