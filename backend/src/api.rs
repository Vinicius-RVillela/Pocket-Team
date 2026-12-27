//! API HTTP local. Toda rota exige o token.

use crate::{
    atualizacao, avulsos, backup,
    banco::{self, Banco, DadosAgente, DadosAjustes, DadosProjeto, DadosSessao},
    bastao, busca,
    celular::Celular,
    clima, cofres, decisoes,
    desfazer::{self, Voltar},
    detetive, duelo, editar, entrevista,
    equipes::{self, EQUIPES},
    erro::{Erro, Resultado},
    estante, estilo,
    eventos::Assinatura,
    exportar, fila_missoes, git, gosto, gratuitos, ideias, importacao, importar_skill, legendas,
    lixeira, mapa,
    materiais::{self, NovoMaterial},
    mcp, memoria,
    motor::Motor,
    notas, pebolim, perguntas,
    permissoes::{self, NovaPasta, Resposta},
    pesquisa, planilha, plano, previsao, profissoes, protecao, provedor,
    quadro::{self, NovaMissao},
    resumo,
    reuniao::{self, NovaReuniao},
    rotinas, saude, seguranca, skills, testador,
    token::Token,
    trecho, uso,
    vizinhas::{self, Ligar},
    youtube,
};
use axum::{
    Json, Router,
    extract::{
        FromRequest, FromRequestParts, Request, State,
        ws::{Message, WebSocket, WebSocketUpgrade},
    },
    http::{HeaderMap, StatusCode, header},
    middleware::{self, Next},
    response::{
        IntoResponse, Response,
        sse::{Event, KeepAlive, Sse},
    },
    routing::{delete, get, patch, post, put},
};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{
    net::SocketAddr,
    path::PathBuf,
    sync::Arc,
    time::{Duration, Instant},
};

pub struct Estado {
    token: Token,
    host: String,
    inicio: Instant,
    banco: Banco,
    sessoes_claude: PathBuf,
    motor: Arc<Motor>,
    celular: Arc<Celular>,
}

impl Estado {
    pub fn novo(
        token: Token,
        endereco: SocketAddr,
        banco: Banco,
        sessoes_claude: PathBuf,
        motor: Arc<Motor>,
    ) -> Arc<Self> {
        Arc::new(Self {
            token,
            host: endereco.to_string(),
            inicio: Instant::now(),
            banco,
            sessoes_claude,
            celular: Celular::novo(motor.clone()),
            motor,
        })
    }
}

type Comum = State<Arc<Estado>>;

// Iguais aos do axum, mas com os erros no formato da nossa API.
#[derive(FromRequest)]
#[from_request(via(Json), rejection(Erro))]
struct Corpo<T>(T);

#[derive(Deserialize, FromRequestParts)]
#[from_request(via(axum::extract::Path), rejection(Erro))]
struct Id(i64);

#[derive(Deserialize, FromRequestParts)]
#[from_request(via(axum::extract::Path), rejection(Erro))]
struct DoisIds(i64, i64);

#[derive(FromRequestParts)]
#[from_request(via(axum::extract::Query), rejection(Erro))]
struct Filtro<T>(T);

pub fn rotas(estado: Arc<Estado>) -> Router {
    let protegidas = Router::new()
        .route("/v1/saude", get(saude))
        .route("/v1/salas", get(panorama_das_salas))
        .route("/v1/salas/vivas", get(salas_vivas))
        .route("/v1/projetos/{id}/mapa", get(mapa_da_memoria))
        .route(
            "/v1/projetos/{id}/tempestades",
            get(listar_ideias).post(nova_tempestade),
        )
        .route("/v1/tempestades/{id}", delete(apagar_tempestade))
        .route("/v1/tempestades/{id}/mais", post(mais_ideias))
        .route("/v1/tempestades/{id}/ideias", post(minha_ideia))
        .route("/v1/ideias/{id}", post(votar_na_ideia).delete(tirar_ideia))
        .route("/v1/missoes/{id}/entrevista", post(responder_entrevista))
        .route(
            "/v1/projetos/{id}/campeonato",
            get(ver_campeonato)
                .post(jogar_pebolim)
                .delete(zerar_campeonato),
        )
        .route("/v1/clima", get(ver_clima).put(morar_em))
        .route("/v1/clima/cidades", post(procurar_cidades))
        .route("/v1/projetos", get(listar_projetos).post(criar_projeto))
        .route(
            "/v1/projetos/{id}",
            get(ver_projeto)
                .patch(editar_projeto)
                .delete(excluir_projeto),
        )
        .route(
            "/v1/projetos/{id}/agentes",
            get(listar_agentes).post(criar_agente),
        )
        .route(
            "/v1/agentes/{id}",
            patch(editar_agente).delete(excluir_agente),
        )
        .route(
            "/v1/projetos/{id}/sessoes",
            get(listar_sessoes).post(criar_sessao),
        )
        .route("/v1/projetos/{id}/importar", post(importar))
        .route(
            "/v1/sessoes/{id}",
            get(ver_sessao).patch(editar_sessao).delete(excluir_sessao),
        )
        .route(
            "/v1/sessoes/{id}/mensagens",
            get(listar_mensagens).post(enviar),
        )
        .route("/v1/sessoes/{id}/execucoes", get(listar_execucoes))
        .route("/v1/sessoes/{id}/copiar", post(copiar_sessao))
        .route("/v1/sessoes/{id}/contextos", get(listar_contextos))
        .route(
            "/v1/sessoes/{id}/contextos/{fonte}",
            put(ligar_contexto).delete(desligar_contexto),
        )
        .route("/v1/execucoes/{id}", get(ver_execucao))
        .route("/v1/execucoes/{id}/parar", post(parar))
        .route("/v1/fila", get(ver_fila))
        .route("/v1/cota_gratis", get(ver_cota))
        .route("/v1/previsao", get(ver_previsao))
        .route("/v1/projetos/{id}/acoes", get(ver_acoes))
        .route("/v1/tarefas/{id}/trocar", post(trocar_tarefa))
        .route("/v1/fila/retomar", post(retomar))
        .route("/v1/projetos/{id}/debates", post(criar_debate))
        .route(
            "/v1/missoes/{id}/trechos",
            post(ajustar_trecho).delete(voltar_trecho),
        )
        .route("/v1/skills", get(listar_skills).post(guardar_skill))
        .route("/v1/skills/{nome}", delete(apagar_skill))
        .route("/v1/skills/{nome}/ativa", put(ativar_skill))
        .route(
            "/v1/skills/{nome}/agentes/{agente}",
            put(por_na_skill).delete(tirar_da_skill),
        )
        .route("/v1/importar-skill", post(importar_skill))
        .route("/v1/rascunho-de-skill", post(rascunho_de_skill))
        .route(
            "/v1/agentes/{id}/skills",
            get(skills_do_agente).put(ligar_skills),
        )
        .route("/v1/notebook", get(ver_notebook))
        .route(
            "/v1/notebook/atualizacoes",
            get(|| async { Json(saude::atualizacoes().await) }),
        )
        .route("/v1/legendas", get(ver_legenda).post(legendar))
        .route("/v1/legendas/parar", post(parar_legenda))
        .route("/v1/youtube", post(ler_youtube))
        .route("/v1/celular", get(ver_celular).post(ligar_celular))
        .route("/v1/celular/codigo", post(codigo_do_celular))
        .route("/v1/celular/{id}", delete(tirar_celular))
        .route("/v1/camera", get(filmar))
        .route("/v1/cofres", get(listar_cofres))
        .route("/v1/projetos/{id}/cofre", post(criar_cofre))
        .route("/v1/cofres/geral", post(criar_cofre_geral))
        .route(
            "/v1/cofres/geral/notas",
            get(notas_do_geral).post(escrever_no_geral),
        )
        .route("/v1/cofres/{id}/nota", get(nota_do_cofre))
        .route("/v1/cofres/{id}/sozinho", post(cofre_sozinho))
        .route("/v1/cofres/{id}/abrir", post(abrir_cofre))
        .route("/v1/cofres/{id}/trancar", post(trancar_cofre))
        .route("/v1/cofres/{id}/senha", post(senha_do_cofre))
        .route("/v1/cofres/{id}/obsidian", post(ver_no_obsidian))
        .route("/v1/cofres/{id}/apagar", post(apagar_cofre))
        .route("/v1/fila/reserva", post(soltar_reserva))
        .route("/v1/projetos/{id}/guardar", post(guardar_sala))
        .route("/v1/fila/parar", post(parar_tudo))
        .route("/v1/salvar", post(salvar_trabalho))
        .route("/v1/projetos/{id}/voltei", post(voltei))
        .route("/v1/ajustes", get(ver_ajustes).patch(mudar_ajustes))
        .route(
            "/v1/whatsapp",
            get(ver_whatsapp)
                .post(ligar_whatsapp)
                .delete(desligar_whatsapp),
        )
        .route("/v1/equipes", get(|| async { Json(EQUIPES) }))
        .route(
            "/v1/profissoes",
            get(|| async { Json(profissoes::PROFISSOES) }),
        )
        .route("/v1/projetos/{id}/equipe", post(criar_equipe))
        .route("/v1/projetos/{id}/consumo", get(consumo))
        .route(
            "/v1/projetos/{id}/missoes",
            get(listar_missoes).post(criar_missao),
        )
        .route("/v1/projetos/{id}/reunioes", post(criar_reuniao))
        .route(
            "/v1/projetos/{id}/estante",
            get(ver_estante).post(arquivar_entregas),
        )
        .route("/v1/detetive", get(ver_detetive).post(examinar))
        .route("/v1/detetive/modo", put(modo_do_detetive))
        .route("/v1/detetive/limpar", post(limpar_casos))
        .route("/v1/detetive/{id}", post(decidir_caso))
        .route("/v1/detetive/{id}/parecer/{sala}", post(pedir_parecer))
        .route("/v1/lixeira", post(jogar_fora))
        .route("/v1/lixeira/abrir", post(abrir_lixeira))
        .route("/v1/lixeira/{id}/voltar", post(tirar_da_lixeira))
        .route("/v1/protecao", get(ver_protecao).post(arrumar_protecao))
        .route(
            "/v1/projetos/{id}/avulsos",
            get(listar_avulsos).post(pedir_avulso),
        )
        .route("/v1/avulsos/{id}", delete(apagar_avulso))
        .route("/v1/arquivos/{id}", delete(tirar_arquivo))
        .route("/v1/projetos/{id}/testes", get(listar_testes).post(testar))
        .route("/v1/projetos/{id}/testes/parar", post(parar_teste))
        .route("/v1/projetos/{id}/testes/sugestoes", get(sugerir_testes))
        .route(
            "/v1/projetos/{id}/vizinhas",
            get(ver_vizinhas).put(ligar_vizinhas),
        )
        .route(
            "/v1/backup",
            get(ver_backup).patch(mudar_backup).post(fazer_backup),
        )
        .route("/v1/noite", get(ver_noite))
        .route("/v1/noite/vista", post(noite_vista))
        .route("/v1/estilos", get(listar_estilos).post(criar_estilo))
        .route(
            "/v1/estilos/{id}",
            patch(editar_estilo).delete(excluir_estilo),
        )
        .route("/v1/estilos/{id}/textos", post(por_texto))
        .route("/v1/estilos/{id}/agentes", post(marcar_estilo))
        .route("/v1/estilos/textos/{id}", delete(tirar_texto))
        .route("/v1/atualizacoes", get(ver_atualizacoes).post(atualizar))
        .route("/v1/contas", get(ver_contas))
        .route("/v1/contas/claude/entrar", post(entrar_no_claude))
        .route("/v1/ias", get(ver_ias))
        .route("/v1/ias/{id}/entrar", post(entrar_na_ia))
        .route("/v1/ias/{id}/desligar", post(desligar_ia))
        .route("/v1/ias/{id}/pagina", post(pagina_da_ia))
        .route("/v1/backup/voltar", post(voltar_backup))
        .route("/v1/missoes/{id}/exportar", post(exportar_missao))
        .route("/v1/exportados/abrir", post(abrir_exportado))
        .route("/v1/projetos/{id}/trazer", post(trazer))
        .route("/v1/projetos/{id}/mudancas", get(listar_mudancas))
        .route("/v1/mudancas/{id}", get(ver_mudanca))
        .route("/v1/mudancas/voltar", post(voltar_mudancas))
        .route("/v1/arquivos/{id}/abrir", post(abrir_arquivo))
        .route("/v1/missoes/{id}", get(ver_missao))
        .route("/v1/missoes/{id}/parar", post(parar_missao))
        .route("/v1/missoes/{id}/plano/aprovar", post(aprovar_plano))
        .route("/v1/missoes/{id}/plano/mudar", post(mudar_plano))
        .route("/v1/projetos/{id}/duelos", post(criar_duelo))
        .route("/v1/missoes/{id}/solucoes", get(ver_solucoes))
        .route(
            "/v1/missoes/{id}/solucoes/{tarefa}",
            post(ver_arquivo_da_solucao),
        )
        .route("/v1/missoes/{id}/escolher", post(escolher_solucao))
        .route("/v1/projetos/{id}/git", get(git_ver).post(git_criar))
        .route("/v1/projetos/{id}/git/salvar", post(git_salvar))
        .route("/v1/projetos/{id}/git/versoes", get(git_versoes))
        .route("/v1/projetos/{id}/git/versoes/{versao}", get(git_versao))
        .route("/v1/projetos/{id}/git/arquivo", post(git_arquivo))
        .route("/v1/projetos/{id}/git/voltar", post(git_voltar))
        .route("/v1/projetos/{id}/site/{largura}", get(foto_do_site))
        .route(
            "/v1/projetos/{id}/seguranca",
            get(ver_seguranca).post(varrer),
        )
        .route(
            "/v1/projetos/{id}/seguranca/revisar",
            post(revisar_seguranca),
        )
        .route(
            "/v1/projetos/{id}/seguranca/consertar",
            post(consertar_seguranca),
        )
        .route("/v1/achados/{id}", patch(marcar_achado))
        .route("/v1/projetos/{id}/rodar", get(ver_rodando).post(rodar))
        .route("/v1/projetos/{id}/rodar/parar", post(parar_de_rodar))
        .route("/v1/projetos/{id}/rodar/abrir", post(abrir_rodando))
        .route("/v1/projetos/{id}/pesquisas", post(pesquisar))
        .route("/v1/materiais/{id}/planilha", post(ver_planilha))
        .route("/v1/materiais/{id}/celulas", post(ver_celulas))
        .route("/v1/materiais/{id}/editar", post(editar_planilha))
        .route("/v1/materiais/{id}/pdf", post(ver_pdf))
        .route("/v1/pdf/montar", post(montar_pdf))
        .route("/v1/perguntas", get(listar_perguntas))
        .route("/v1/perguntas/{id}", post(responder_pergunta))
        .route("/v1/missoes/{id}/retomar", post(retomar_missao))
        .route(
            "/v1/projetos/{id}/pastas",
            get(listar_pastas).post(liberar_pasta),
        )
        .route("/v1/pastas/{id}", delete(excluir_pasta))
        .route("/v1/projetos/{id}/regras", get(listar_regras))
        .route(
            "/v1/projetos/{id}/materiais",
            get(listar_materiais).post(novo_material),
        )
        .route("/v1/materiais/{id}", delete(excluir_material))
        .route("/v1/regras/{id}", delete(excluir_regra))
        .route(
            "/v1/projetos/{id}/memorias",
            get(listar_memorias).post(nova_memoria),
        )
        .route(
            "/v1/memorias/{id}",
            patch(editar_memoria).delete(excluir_memoria),
        )
        .route("/v1/aprovacoes", get(listar_aprovacoes))
        .route("/v1/aprovacoes/{id}", post(responder))
        .route("/v1/modelos", get(modelos))
        .route("/v1/projetos/{id}/resumo", get(ver_resumo))
        .route("/v1/projetos/{id}/semana", get(ver_semana))
        .route(
            "/v1/projetos/{id}/rotinas",
            get(listar_rotinas).post(criar_rotina),
        )
        .route(
            "/v1/rotinas/{id}",
            patch(editar_rotina).delete(excluir_rotina),
        )
        .route("/v1/rotinas/{id}/agora", post(rodar_rotina))
        .route("/v1/voz", get(ver_voz))
        .route("/v1/voz/comecar", post(comecar_voz))
        .route("/v1/voz/{id}/terminar", post(terminar_voz))
        .route("/v1/uso", get(ver_uso))
        .route("/v1/permissoes", get(listar_permissoes))
        .route("/v1/busca", post(buscar))
        .route("/v1/busca/agente", post(buscar_com_agente))
        .route("/v1/mensagens/{id}/em_volta", get(em_volta))
        .route("/v1/mensagens/{id}/passar", post(passar_bastao))
        .route(
            "/v1/projetos/{id}/fila_missoes",
            get(ver_fila_missoes).post(anotar_missao),
        )
        .route(
            "/v1/projetos/{id}/fila_missoes/continuar",
            post(continuar_fila_missoes),
        )
        .route(
            "/v1/fila_missoes/{id}",
            patch(mudar_da_fila).delete(tirar_da_fila),
        )
        .route("/v1/missoes/{id}/nota", put(dar_nota).delete(tirar_nota))
        .route("/v1/projetos/{id}/notas", get(listar_notas))
        .route("/v1/projetos/{id}/passagens", get(listar_passagens))
        .route("/v1/projetos/{id}/estrelas", get(listar_estrelas))
        .route(
            "/v1/mensagens/{id}/estrelas",
            put(dar_estrelas).delete(tirar_estrelas),
        )
        .route(
            "/v1/agentes/{id}/gosto",
            get(ver_gosto).post(escrever_gosto),
        )
        .route("/v1/agentes/{id}/gosto/aprender", post(aprender_gosto))
        .route(
            "/v1/agentes/{id}/estagio",
            get(ver_estagio).post(fazer_prova),
        )
        .route("/v1/gosto/{id}", patch(corrigir_gosto).delete(apagar_gosto))
        .route(
            "/v1/projetos/{id}/decisoes",
            get(listar_decisoes).post(nova_decisao),
        )
        .route(
            "/v1/decisoes/{id}",
            patch(mudar_decisao).delete(excluir_decisao),
        )
        .route("/v1/eventos", get(eventos))
        .route("/v1/claude/sessoes", get(listar_claude))
        .fallback(|| async { Erro::nao_encontrado("Esse endereço não existe.") })
        .method_not_allowed_fallback(|| async {
            Erro::novo(
                StatusCode::METHOD_NOT_ALLOWED,
                "metodo_invalido",
                "Operação não permitida aqui.",
            )
        });
    // As mesmas rotas, sem a chave da janela, atrás do porteiro do celular (lista fechada).
    estado
        .celular
        .preparar(protegidas.clone().with_state(estado.clone()));
    // `layer`, e não `route_layer`: protege também o fallback.
    let protegidas = protegidas.layer(middleware::from_fn_with_state(estado.clone(), exigir_token));
    // Os agentes usam `/mcp` com a chave deles, que não abre mais nada.
    Router::new()
        .route("/mcp", post(atender_mcp))
        .merge(protegidas)
        .layer(middleware::from_fn_with_state(estado.clone(), so_local))
        .with_state(estado)
}

/// Barra sites abertos no navegador: `Origin` e `Host` trocado por DNS.
async fn so_local(State(estado): Comum, req: Request, next: Next) -> Response {
    let cabecalhos = req.headers();
    let host_ok = cabecalhos
        .get(header::HOST)
        .is_some_and(|h| h.as_bytes() == estado.host.as_bytes());
    if !host_ok || cabecalhos.contains_key(header::ORIGIN) {
        return Erro::novo(
            StatusCode::FORBIDDEN,
            "origem_recusada",
            "Acesso permitido só ao aplicativo.",
        )
        .into_response();
    }
    next.run(req).await
}

fn chave_recebida(cabecalhos: &HeaderMap) -> Option<&str> {
    let v = cabecalhos.get(header::AUTHORIZATION)?.to_str().ok()?;
    v.strip_prefix("Bearer ")
}

fn chave_recusada() -> Erro {
    Erro::novo(
        StatusCode::UNAUTHORIZED,
        "token_invalido",
        "Token ausente ou inválido.",
    )
}

async fn exigir_token(State(estado): Comum, req: Request, next: Next) -> Response {
    if chave_recebida(req.headers()).is_some_and(|t| estado.token.confere(t)) {
        return next.run(req).await;
    }
    chave_recusada().into_response()
}

#[derive(Serialize)]
struct Saude {
    estado: &'static str,
    versao: &'static str,
    pid: u32,
    ativo_ha_segundos: u64,
}

async fn saude(State(e): Comum) -> Json<Saude> {
    Json(Saude {
        estado: "ok",
        versao: env!("CARGO_PKG_VERSION"),
        pid: std::process::id(),
        ativo_ha_segundos: e.inicio.elapsed().as_secs(),
    })
}

// Projetos

async fn listar_projetos(State(e): Comum) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(|c| banco::projetos(c)).await?))
}

async fn panorama_das_salas(State(e): Comum) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(|c| crate::panorama::salas(c)).await?))
}

async fn criar_projeto(
    State(e): Comum,
    Corpo(d): Corpo<DadosProjeto>,
) -> Resultado<impl IntoResponse> {
    let novo = e.banco.usar(|c| banco::criar_projeto(c, d)).await?;
    Ok((StatusCode::CREATED, Json(novo)))
}

async fn ver_projeto(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| banco::projeto(c, id)).await?))
}

async fn editar_projeto(
    State(e): Comum,
    Id(id): Id,
    Corpo(d): Corpo<DadosProjeto>,
) -> Resultado<impl IntoResponse> {
    let p = e
        .banco
        .usar(move |c| banco::editar_projeto(c, id, d))
        .await?;
    // O teto pode ter mudado.
    e.motor.arrumar().await;
    Ok(Json(p))
}

async fn excluir_projeto(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.motor.trancar_da_sala(id).await?;
    e.banco.usar(move |c| banco::excluir_projeto(c, id)).await?;
    e.motor.rodador.parar(id).await;
    Ok(StatusCode::NO_CONTENT)
}

// Agentes

async fn listar_agentes(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| banco::agentes(c, id)).await?))
}

async fn criar_agente(
    State(e): Comum,
    Id(id): Id,
    Corpo(d): Corpo<DadosAgente>,
) -> Resultado<impl IntoResponse> {
    let novo = e.banco.usar(move |c| banco::criar_agente(c, id, d)).await?;
    Ok((StatusCode::CREATED, Json(novo)))
}

async fn editar_agente(
    State(e): Comum,
    Id(id): Id,
    Corpo(d): Corpo<DadosAgente>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(
        e.banco
            .usar(move |c| banco::editar_agente(c, id, d))
            .await?,
    ))
}

async fn excluir_agente(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.banco.usar(move |c| banco::excluir_agente(c, id)).await?;
    Ok(StatusCode::NO_CONTENT)
}

// Sessões

async fn listar_sessoes(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| banco::sessoes(c, id)).await?))
}

async fn criar_sessao(
    State(e): Comum,
    Id(id): Id,
    Corpo(d): Corpo<DadosSessao>,
) -> Resultado<impl IntoResponse> {
    let nova = e.banco.usar(move |c| banco::criar_sessao(c, id, d)).await?;
    Ok((StatusCode::CREATED, Json(nova)))
}

async fn ver_sessao(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| banco::sessao(c, id)).await?))
}

async fn editar_sessao(
    State(e): Comum,
    Id(id): Id,
    Corpo(d): Corpo<DadosSessao>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(
        e.banco
            .usar(move |c| banco::editar_sessao(c, id, d))
            .await?,
    ))
}

async fn excluir_sessao(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.banco.usar(move |c| banco::excluir_sessao(c, id)).await?;
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Deserialize)]
struct Pagina {
    #[serde(default)]
    apos: i64,
    limite: Option<u32>,
}

async fn listar_mensagens(
    State(e): Comum,
    Id(id): Id,
    Filtro(p): Filtro<Pagina>,
) -> Resultado<impl IntoResponse> {
    let limite = p.limite.unwrap_or(200).clamp(1, 1000);
    let lista = e
        .banco
        .usar(move |c| banco::mensagens(c, id, p.apos, limite));
    Ok(Json(lista.await?))
}

// Sessões do Claude Code

#[derive(Deserialize)]
struct Busca {
    #[serde(default)]
    busca: String,
}

async fn listar_claude(State(e): Comum, Filtro(f): Filtro<Busca>) -> Resultado<impl IntoResponse> {
    // As sessões criadas por este aplicativo já estão nele.
    let proprias = e.banco.usar(|c| banco::proprias(c)).await?;
    let mut lista =
        tokio::task::spawn_blocking(move || importacao::listar(&e.sessoes_claude, &f.busca))
            .await
            .map_err(Erro::interno)??;
    lista.retain(|r| !proprias.contains(&r.id));
    Ok(Json(lista))
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct PedidoImportar {
    claude_sessao_id: String,
}

async fn importar(
    State(e): Comum,
    Id(id): Id,
    Corpo(p): Corpo<PedidoImportar>,
) -> Resultado<impl IntoResponse> {
    // Falha antes de ler um arquivo grande à toa.
    e.banco.usar(move |c| banco::projeto(c, id)).await?;
    let raiz = e.sessoes_claude.clone();
    // A leitura acontece sem segurar o banco.
    let conversa = tokio::task::spawn_blocking(move || importacao::ler(&raiz, &p.claude_sessao_id))
        .await
        .map_err(Erro::interno)??;
    Ok(Json(
        e.banco
            .usar(move |c| banco::importar(c, id, conversa))
            .await?,
    ))
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct PedidoTrazer {
    claude_sessao_id: String,
    agente_id: Option<i64>,
    #[serde(default)]
    completa: bool,
}

async fn trazer(
    State(e): Comum,
    Id(id): Id,
    Corpo(p): Corpo<PedidoTrazer>,
) -> Resultado<impl IntoResponse> {
    e.banco.usar(move |c| banco::projeto(c, id)).await?;
    let raiz = e.sessoes_claude.clone();
    let conversa = tokio::task::spawn_blocking(move || importacao::ler(&raiz, &p.claude_sessao_id))
        .await
        .map_err(Erro::interno)??;
    let s = e
        .banco
        .usar(move |c| banco::trazer(c, id, conversa, p.agente_id, p.completa))
        .await?;
    Ok((StatusCode::CREATED, Json(s)))
}

// Trabalho dos agentes

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct NovaMensagem {
    texto: String,
}

async fn enviar(
    State(e): Comum,
    Id(id): Id,
    Corpo(m): Corpo<NovaMensagem>,
) -> Resultado<impl IntoResponse> {
    Ok((
        StatusCode::ACCEPTED,
        Json(e.motor.enviar(id, m.texto).await?),
    ))
}

async fn listar_execucoes(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| banco::execucoes(c, id)).await?))
}

async fn ver_execucao(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| banco::execucao(c, id)).await?))
}

async fn parar(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok((StatusCode::ACCEPTED, Json(e.motor.parar(id).await?)))
}

async fn parar_tudo(State(e): Comum) -> Resultado<Json<Value>> {
    let paradas = e.motor.parar_tudo().await?;
    // O botão para tudo mesmo: também os testes e os projetos rodando.
    e.motor.parar_testes(None, None).await?;
    e.motor.rodador.parar_todos().await;
    Ok(Json(json!({ "paradas": paradas })))
}

async fn ver_fila(State(e): Comum) -> Resultado<Json<Value>> {
    let ativas = e.banco.usar(|c| banco::ativas(c)).await?;
    Ok(Json(json!({
        "pausa": e.motor.pausa(), "limites": e.motor.limites(), "execucoes": ativas,
        "no_teto": e.motor.no_teto(), "reserva": e.motor.reserva()
    })))
}

/// Nulo sem a chave ou sem resposta.
async fn ver_cota() -> Json<Value> {
    Json(gratuitos::cota().await.unwrap_or_default())
}

async fn ver_previsao(State(e): Comum) -> Resultado<Json<Value>> {
    Ok(Json(e.banco.usar(|c| previsao::ver(c)).await?))
}

async fn ver_acoes(State(e): Comum, Id(id): Id) -> Resultado<Json<Vec<Value>>> {
    Ok(Json(e.motor.acoes(id).await?))
}

#[derive(Deserialize)]
struct OutroAgente {
    agente_id: i64,
}

async fn trocar_tarefa(
    State(e): Comum,
    Id(id): Id,
    Corpo(d): Corpo<OutroAgente>,
) -> Resultado<StatusCode> {
    e.motor.trocar_tarefa(id, d.agente_id).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn retomar(State(e): Comum) -> StatusCode {
    e.motor.retomar();
    e.motor.arrumar().await;
    StatusCode::NO_CONTENT
}

async fn soltar_reserva(State(e): Comum) -> Resultado<StatusCode> {
    e.motor.soltar_reserva().await?;
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Guardar {
    guardada: bool,
}

async fn guardar_sala(
    State(e): Comum,
    Id(id): Id,
    Corpo(g): Corpo<Guardar>,
) -> Resultado<impl IntoResponse> {
    let p = e
        .banco
        .usar(move |c| banco::guardar_sala(c, id, g.guardada))
        .await?;
    if g.guardada {
        e.motor.rodador.parar(id).await;
    }
    e.motor.arrumar().await;
    Ok(Json(p))
}

async fn ver_ajustes(State(e): Comum) -> Resultado<impl IntoResponse> {
    let nada = DadosAjustes::default();
    Ok(Json(e.banco.usar(|c| banco::ajustar(c, nada)).await?))
}

async fn mudar_ajustes(
    State(e): Comum,
    Corpo(d): Corpo<DadosAjustes>,
) -> Resultado<impl IntoResponse> {
    let novos = e.banco.usar(|c| banco::ajustar(c, d)).await?;
    // Pode ter aberto uma vaga ou mudado a reserva.
    e.motor.conferir_reserva().await?;
    e.motor.acordar();
    Ok(Json(novos))
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct PedidoEquipe {
    /// Uma equipe pronta, no tamanho padrão.
    tipo: Option<String>,
    /// Ou a profissão de cada um.
    pessoas: Option<Vec<banco::Pessoa>>,
}

async fn criar_equipe(
    State(e): Comum,
    Id(id): Id,
    Corpo(p): Corpo<PedidoEquipe>,
) -> Resultado<impl IntoResponse> {
    let pessoas = match (p.tipo, p.pessoas) {
        (Some(tipo), None) => EQUIPES
            .iter()
            .find(|m| m.tipo == tipo)
            .ok_or_else(|| Erro::invalido("Esse tipo de equipe não existe."))?
            .papeis[..equipes::PADRAO]
            .iter()
            .map(|papel| banco::Pessoa::de(papel))
            .collect(),
        (None, Some(pessoas)) => pessoas,
        _ => return Err(Erro::invalido("Informe o tipo ou as pessoas.")),
    };
    let agentes = e.banco.usar(move |c| banco::criar_equipe(c, id, &pessoas));
    Ok((StatusCode::CREATED, Json(agentes.await?)))
}

async fn consumo(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| banco::consumo(c, id)).await?))
}

async fn copiar_sessao(
    State(e): Comum,
    Id(id): Id,
    Corpo(d): Corpo<DadosSessao>,
) -> Resultado<impl IntoResponse> {
    let copia = e
        .banco
        .usar(move |c| banco::copiar_sessao(c, id, d))
        .await?;
    Ok((StatusCode::CREATED, Json(copia)))
}

async fn listar_contextos(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| banco::contextos(c, id)).await?))
}

async fn ligar_contexto(State(e): Comum, ids: DoisIds) -> Resultado<StatusCode> {
    e.banco
        .usar(move |c| banco::ligar_contexto(c, ids.0, ids.1))
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn desligar_contexto(State(e): Comum, ids: DoisIds) -> Resultado<StatusCode> {
    e.banco
        .usar(move |c| banco::desligar_contexto(c, ids.0, ids.1))
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

// Missões

async fn listar_missoes(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| quadro::missoes(c, id)).await?))
}

async fn ver_whatsapp(State(e): Comum) -> impl IntoResponse {
    Json(e.motor.whatsapp.situacao())
}

async fn ligar_whatsapp(
    State(e): Comum,
    Corpo(l): Corpo<crate::whatsapp::Ligar>,
) -> Resultado<StatusCode> {
    e.motor.ligar_whatsapp(l).await?;
    Ok(StatusCode::ACCEPTED)
}

async fn desligar_whatsapp(State(e): Comum) -> StatusCode {
    e.motor.whatsapp.desligar().await;
    StatusCode::NO_CONTENT
}

async fn salvar_trabalho(State(e): Comum) -> Resultado<impl IntoResponse> {
    Ok(Json(json!({"guardados": e.motor.salvar().await?})))
}

async fn voltei(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(
        json!({"voltaram": e.motor.voltar_ao_trabalho(id).await?}),
    ))
}

async fn criar_missao(
    State(e): Comum,
    Id(id): Id,
    Corpo(n): Corpo<NovaMissao>,
) -> Resultado<impl IntoResponse> {
    Ok((
        StatusCode::ACCEPTED,
        Json(e.motor.criar_missao(id, n).await?),
    ))
}

async fn responder_entrevista(
    State(e): Comum,
    Id(id): Id,
    Corpo(r): Corpo<entrevista::Respostas>,
) -> Resultado<StatusCode> {
    e.motor.responder_entrevista(id, r).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn salas_vivas(State(e): Comum) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(|c| crate::panorama::vivas(c)).await?))
}

async fn mapa_da_memoria(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    let dados = e.motor.dados().to_owned();
    Ok(Json(e.banco.usar(move |c| mapa::ver(c, &dados, id)).await?))
}

async fn listar_ideias(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| ideias::listar(c, id)).await?))
}

async fn nova_tempestade(
    State(e): Comum,
    Id(id): Id,
    Corpo(n): Corpo<ideias::Nova>,
) -> Resultado<StatusCode> {
    e.motor.tempestade(id, n).await?;
    Ok(StatusCode::ACCEPTED)
}

async fn mais_ideias(
    State(e): Comum,
    Id(id): Id,
    Corpo(n): Corpo<ideias::Mais>,
) -> Resultado<StatusCode> {
    e.motor.mais_ideias(id, n).await?;
    Ok(StatusCode::ACCEPTED)
}

async fn minha_ideia(
    State(e): Comum,
    Id(id): Id,
    Corpo(n): Corpo<ideias::Minha>,
) -> Resultado<StatusCode> {
    let p = e.banco.usar(move |c| ideias::minha(c, id, &n)).await?;
    e.motor.avisar_ideias(p);
    Ok(StatusCode::CREATED)
}

async fn votar_na_ideia(
    State(e): Comum,
    Id(id): Id,
    Corpo(v): Corpo<ideias::Voto>,
) -> Resultado<StatusCode> {
    let p = e.banco.usar(move |c| ideias::votar(c, id, &v)).await?;
    e.motor.avisar_ideias(p);
    Ok(StatusCode::NO_CONTENT)
}

async fn tirar_ideia(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    let p = e.banco.usar(move |c| ideias::tirar(c, id)).await?;
    e.motor.avisar_ideias(p);
    Ok(StatusCode::NO_CONTENT)
}

async fn apagar_tempestade(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    let p = e.banco.usar(move |c| ideias::apagar(c, id)).await?;
    e.motor.avisar_ideias(p);
    Ok(StatusCode::NO_CONTENT)
}

async fn ver_campeonato(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| pebolim::ver(c, id)).await?))
}

async fn jogar_pebolim(
    State(e): Comum,
    Id(id): Id,
    Corpo(p): Corpo<pebolim::Partida>,
) -> Resultado<impl IntoResponse> {
    let c = e.banco.usar(move |c| pebolim::jogar(c, id, &p)).await?;
    Ok((StatusCode::CREATED, Json(c)))
}

async fn zerar_campeonato(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.banco.usar(move |c| pebolim::zerar(c, id)).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn ver_clima(State(e): Comum) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.clima().await?))
}

async fn morar_em(State(e): Comum, Corpo(l): Corpo<clima::Lugar>) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.morar_em(l).await?))
}

async fn procurar_cidades(Corpo(p): Corpo<clima::Procura>) -> Resultado<impl IntoResponse> {
    Ok(Json(clima::cidades(p).await?))
}

async fn aprovar_plano(
    State(e): Comum,
    Id(id): Id,
    Corpo(a): Corpo<plano::Aprovar>,
) -> Resultado<StatusCode> {
    e.motor.aprovar_plano(id, a).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn mudar_plano(
    State(e): Comum,
    Id(id): Id,
    Corpo(p): Corpo<plano::Mudar>,
) -> Resultado<StatusCode> {
    e.motor.mudar_plano(id, p).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn criar_duelo(
    State(e): Comum,
    Id(id): Id,
    Corpo(n): Corpo<duelo::Novo>,
) -> Resultado<impl IntoResponse> {
    Ok((
        StatusCode::ACCEPTED,
        Json(e.motor.criar_duelo(id, n).await?),
    ))
}

async fn ver_solucoes(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.comparar_duelo(id).await?))
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct ArquivoDaSolucao {
    caminho: String,
}

async fn ver_arquivo_da_solucao(
    State(e): Comum,
    axum::extract::Path((id, tarefa)): axum::extract::Path<(i64, i64)>,
    Corpo(q): Corpo<ArquivoDaSolucao>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.arquivo_do_duelo(id, tarefa, q.caminho).await?))
}

async fn escolher_solucao(
    State(e): Comum,
    Id(id): Id,
    Corpo(x): Corpo<duelo::Escolha>,
) -> Resultado<StatusCode> {
    e.motor.escolher(id, x).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn git_ver(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.git_ver(id).await?))
}

async fn git_criar(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.motor.git_criar(id).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn git_salvar(
    State(e): Comum,
    Id(id): Id,
    Corpo(s): Corpo<git::Salvar>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(json!({"versao": e.motor.git_salvar(id, s).await?})))
}

#[derive(Deserialize)]
struct Pular {
    #[serde(default)]
    pular: u32,
}

async fn git_versoes(
    State(e): Comum,
    Id(id): Id,
    axum::extract::Query(p): axum::extract::Query<Pular>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.git_versoes(id, p.pular).await?))
}

async fn git_versao(
    State(e): Comum,
    axum::extract::Path((id, versao)): axum::extract::Path<(i64, String)>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.git_versao(id, &versao).await?))
}

async fn git_arquivo(
    State(e): Comum,
    Id(id): Id,
    Corpo(a): Corpo<git::VerArquivo>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.git_arquivo(id, a).await?))
}

async fn git_voltar(
    State(e): Comum,
    Id(id): Id,
    Corpo(v): Corpo<git::Voltar>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(json!({"versao": e.motor.git_voltar(id, v).await?})))
}

async fn ver_seguranca(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| seguranca::listar(c, id)).await?))
}

async fn varrer(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.varrer(id).await?))
}

async fn revisar_seguranca(
    State(e): Comum,
    Id(id): Id,
    Corpo(r): Corpo<seguranca::Revisar>,
) -> Resultado<impl IntoResponse> {
    let m = e.motor.revisar_seguranca(id, r).await?;
    Ok((StatusCode::ACCEPTED, Json(json!({"missao_id": m}))))
}

async fn consertar_seguranca(
    State(e): Comum,
    Id(id): Id,
    Corpo(x): Corpo<seguranca::Consertar>,
) -> Resultado<impl IntoResponse> {
    Ok((
        StatusCode::ACCEPTED,
        Json(e.motor.consertar_seguranca(id, x).await?),
    ))
}

async fn marcar_achado(
    State(e): Comum,
    Id(id): Id,
    Corpo(m): Corpo<seguranca::Marcar>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(
        e.banco.usar(move |c| seguranca::marcar(c, id, &m)).await?,
    ))
}

async fn ver_rodando(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.rodador.ver(id).await?))
}

async fn rodar(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.motor.rodador.comecar(id).await?;
    Ok(StatusCode::ACCEPTED)
}

async fn parar_de_rodar(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.motor.rodador.parar(id).await;
    Ok(StatusCode::NO_CONTENT)
}

async fn abrir_rodando(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    estante::abrir_endereco(&e.motor.rodador.url(id)?)?;
    Ok(StatusCode::NO_CONTENT)
}

async fn pesquisar(
    State(e): Comum,
    Id(id): Id,
    Corpo(n): Corpo<pesquisa::Nova>,
) -> Resultado<impl IntoResponse> {
    Ok((StatusCode::ACCEPTED, Json(e.motor.pesquisar(id, n).await?)))
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct VerPlanilha {
    aba: Option<String>,
    consulta: Option<planilha::Consulta>,
}

async fn ver_planilha(
    State(e): Comum,
    Id(id): Id,
    Corpo(v): Corpo<VerPlanilha>,
) -> Resultado<impl IntoResponse> {
    let p = e
        .banco
        .usar(move |c| materiais::planilha(c, id, None))
        .await?;
    let r = tokio::task::spawn_blocking(move || {
        let t = planilha::abrir(&p, v.aba.as_deref())?;
        match v.consulta {
            Some(q) => t.consultar(&q),
            None => Ok(t.resumo()),
        }
    });
    Ok(Json(r.await.map_err(Erro::interno)??))
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct VerCelulas {
    aba: Option<String>,
}

async fn ver_celulas(
    State(e): Comum,
    Id(id): Id,
    Corpo(v): Corpo<VerCelulas>,
) -> Resultado<Json<Value>> {
    let p = e
        .banco
        .usar(move |c| materiais::planilha(c, id, None))
        .await?;
    let r = tokio::task::spawn_blocking(move || editar::grade(&p, v.aba.as_deref()));
    Ok(Json(r.await.map_err(Erro::interno)??))
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct EditarPlanilha {
    aba: Option<String>,
    mudancas: Vec<editar::Mudanca>,
    #[serde(default)]
    substituir: bool,
}

async fn editar_planilha(
    State(e): Comum,
    Id(id): Id,
    Corpo(d): Corpo<EditarPlanilha>,
) -> Resultado<Json<Value>> {
    let p = e
        .banco
        .usar(move |c| materiais::planilha(c, id, None))
        .await?;
    let r = tokio::task::spawn_blocking(move || {
        editar::salvar(&p, d.aba.as_deref(), &d.mudancas, d.substituir)
    });
    Ok(Json(json!({"caminho": r.await.map_err(Erro::interno)??})))
}

/// Onde ficam as fotos das páginas e os pedaços de um PDF sendo montado.
fn oficina(nome: &str) -> PathBuf {
    std::env::var_os("EQUIPE_CLAUDIO_RUNTIME_DIR")
        .map(PathBuf::from)
        .or_else(|| {
            std::env::var_os("XDG_RUNTIME_DIR").map(|d| PathBuf::from(d).join("equipe-claudio"))
        })
        .unwrap_or_else(std::env::temp_dir)
        .join(nome)
}

async fn ver_pdf(State(e): Comum, Id(id): Id) -> Resultado<Json<Value>> {
    let p = e.banco.usar(move |c| materiais::pdf(c, id)).await?;
    let r =
        tokio::task::spawn_blocking(move || editar::miniaturas(&p, &oficina(&format!("pdf-{id}"))));
    Ok(Json(r.await.map_err(Erro::interno)??))
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct MontarPdf {
    paginas: Vec<editar::Pagina>,
    #[serde(default)]
    substituir: bool,
}

async fn montar_pdf(State(e): Comum, Corpo(d): Corpo<MontarPdf>) -> Resultado<Json<Value>> {
    let ids: std::collections::BTreeSet<i64> = d.paginas.iter().map(|p| p.material).collect();
    let mut origens = std::collections::BTreeMap::new();
    for id in ids.into_iter().take(20) {
        origens.insert(id, e.banco.usar(move |c| materiais::pdf(c, id)).await?);
    }
    let r = tokio::task::spawn_blocking(move || {
        editar::montar(&origens, &d.paginas, &oficina("pdf-montar"), d.substituir)
    });
    Ok(Json(json!({"caminho": r.await.map_err(Erro::interno)??})))
}

async fn listar_perguntas(State(e): Comum) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(|c| perguntas::pendentes(c)).await?))
}

async fn responder_pergunta(
    State(e): Comum,
    Id(id): Id,
    Corpo(r): Corpo<perguntas::Resposta>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.responder_pergunta(id, r).await?))
}

async fn criar_reuniao(
    State(e): Comum,
    Id(id): Id,
    Corpo(n): Corpo<NovaReuniao>,
) -> Resultado<impl IntoResponse> {
    Ok((
        StatusCode::ACCEPTED,
        Json(e.motor.criar_reuniao(id, n).await?),
    ))
}

async fn criar_debate(
    State(e): Comum,
    Id(id): Id,
    Corpo(n): Corpo<reuniao::NovoDebate>,
) -> Resultado<impl IntoResponse> {
    Ok((
        StatusCode::ACCEPTED,
        Json(e.motor.criar_debate(id, n).await?),
    ))
}

async fn ajustar_trecho(
    State(e): Comum,
    Id(id): Id,
    Corpo(n): Corpo<trecho::Novo>,
) -> Resultado<StatusCode> {
    e.motor.ajustar_trecho(id, n).await?;
    Ok(StatusCode::ACCEPTED)
}

async fn voltar_trecho(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.banco.usar(move |c| trecho::voltar(c, id)).await?;
    e.motor.avisar_quadro(id);
    Ok(StatusCode::NO_CONTENT)
}

async fn ver_notebook() -> impl IntoResponse {
    Json(saude::medir().await)
}

async fn ver_legenda(State(e): Comum) -> Json<Value> {
    Json(e.motor.ver_legenda())
}

async fn legendar(State(e): Comum, Corpo(n): Corpo<legendas::Nova>) -> Resultado<StatusCode> {
    e.motor.legendar(n).await?;
    Ok(StatusCode::ACCEPTED)
}

async fn ver_celular(State(e): Comum) -> Json<serde_json::Value> {
    Json(e.celular.ver())
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct LigarCelular {
    ligado: bool,
    porta: Option<u16>,
}

async fn ligar_celular(
    State(e): Comum,
    Corpo(d): Corpo<LigarCelular>,
) -> Resultado<Json<serde_json::Value>> {
    Ok(Json(e.celular.ligar(d.ligado, d.porta).await?))
}

async fn codigo_do_celular(State(e): Comum) -> Resultado<Json<serde_json::Value>> {
    Ok(Json(e.celular.codigo()?))
}

async fn tirar_celular(State(e): Comum, Id(id): Id) -> Resultado<Json<serde_json::Value>> {
    let id = u64::try_from(id).unwrap_or_default();
    Ok(Json(e.celular.revogar(id)?))
}

/// A janela liga a mini câmera da sala.
async fn filmar(State(e): Comum, ws: WebSocketUpgrade) -> Response {
    let filme = e.celular.filme.clone();
    ws.max_message_size(crate::camera::QUADRO_MAXIMO)
        .on_upgrade(move |janela| filme.da_janela(janela))
}

async fn ler_youtube(
    State(e): Comum,
    Corpo(p): Corpo<youtube::Pedido>,
) -> Resultado<Json<youtube::Video>> {
    Ok(Json(e.motor.youtube(p).await?))
}

async fn parar_legenda(State(e): Comum) -> Resultado<StatusCode> {
    e.motor.parar_legenda()?;
    Ok(StatusCode::NO_CONTENT)
}

async fn listar_cofres(State(e): Comum) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.cofres().await?))
}

async fn criar_cofre(
    State(e): Comum,
    Id(id): Id,
    Corpo(n): Corpo<cofres::Novo>,
) -> Resultado<impl IntoResponse> {
    let c = e.motor.criar_cofre(Some(id), n).await?;
    Ok((StatusCode::CREATED, Json(c)))
}

async fn criar_cofre_geral(
    State(e): Comum,
    Corpo(n): Corpo<cofres::Novo>,
) -> Resultado<impl IntoResponse> {
    let c = e.motor.criar_cofre(None, n).await?;
    Ok((StatusCode::CREATED, Json(c)))
}

async fn notas_do_geral(State(e): Comum) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.notas_do_geral().await?))
}

async fn escrever_no_geral(
    State(e): Comum,
    Corpo(n): Corpo<cofres::NotaGeral>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.escrever_no_geral(n).await?))
}

#[derive(Deserialize)]
struct QualNota {
    caminho: String,
}

async fn nota_do_cofre(
    State(e): Comum,
    Id(id): Id,
    Filtro(q): Filtro<QualNota>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.nota(id, q.caminho).await?))
}

async fn cofre_sozinho(
    State(e): Comum,
    Id(id): Id,
    Corpo(s): Corpo<cofres::Sozinho>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.cofre_sozinho(id, s).await?))
}

async fn abrir_cofre(
    State(e): Comum,
    Id(id): Id,
    Corpo(a): Corpo<cofres::Abrir>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.abrir_cofre(id, a).await?))
}

async fn trancar_cofre(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.trancar_cofre(id).await?))
}

async fn senha_do_cofre(
    State(e): Comum,
    Id(id): Id,
    Corpo(t): Corpo<cofres::Trocar>,
) -> Resultado<StatusCode> {
    e.motor.trocar_senha_do_cofre(id, t).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn ver_no_obsidian(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.motor.ver_no_obsidian(id).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn apagar_cofre(
    State(e): Comum,
    Id(id): Id,
    Corpo(a): Corpo<cofres::Apagar>,
) -> Resultado<StatusCode> {
    e.motor.apagar_cofre(id, a).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn listar_skills(State(e): Comum) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(|c| skills::painel(c)).await?))
}

async fn ativar_skill(
    State(e): Comum,
    axum::extract::Path(nome): axum::extract::Path<String>,
    Corpo(n): Corpo<skills::Ativar>,
) -> Resultado<StatusCode> {
    e.banco.usar(move |c| skills::ativar(c, &nome, &n)).await?;
    Ok(StatusCode::NO_CONTENT)
}

type SkillEAgente =
    Result<axum::extract::Path<(String, i64)>, axum::extract::rejection::PathRejection>;

async fn mudar_na_skill(e: &Estado, p: SkillEAgente, sim: bool) -> Resultado<StatusCode> {
    let axum::extract::Path((nome, agente)) =
        p.map_err(|_| Erro::nao_encontrado("Esse agente não existe."))?;
    e.banco
        .usar(move |c| skills::por(c, &nome, agente, sim))
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn por_na_skill(State(e): Comum, p: SkillEAgente) -> Resultado<StatusCode> {
    mudar_na_skill(&e, p, true).await
}

async fn tirar_da_skill(State(e): Comum, p: SkillEAgente) -> Resultado<StatusCode> {
    mudar_na_skill(&e, p, false).await
}

async fn importar_skill(Corpo(n): Corpo<importar_skill::Importar>) -> Resultado<impl IntoResponse> {
    Ok(Json(importar_skill::importar(n).await?))
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct TextoDaSkill {
    texto: String,
}

async fn rascunho_de_skill(Corpo(t): Corpo<TextoDaSkill>) -> impl IntoResponse {
    Json(skills::rascunho(&t.texto))
}

async fn guardar_skill(Corpo(n): Corpo<skills::Nova>) -> Resultado<impl IntoResponse> {
    let s = tokio::task::spawn_blocking(move || skills::guardar(&n)).await;
    Ok((StatusCode::CREATED, Json(s.map_err(Erro::interno)??)))
}

async fn apagar_skill(
    State(e): Comum,
    axum::extract::Path(nome): axum::extract::Path<String>,
) -> Resultado<StatusCode> {
    e.banco.usar(move |c| skills::apagar(c, &nome)).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn skills_do_agente(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| skills::do_agente(c, id)).await?))
}

async fn ligar_skills(
    State(e): Comum,
    Id(id): Id,
    Corpo(n): Corpo<skills::Ligar>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| skills::ligar(c, id, &n)).await?))
}

async fn ver_estante(
    State(e): Comum,
    Id(id): Id,
    Filtro(q): Filtro<estante::Quais>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(
        e.banco.usar(move |c| estante::listar(c, id, &q)).await?,
    ))
}

async fn arquivar_entregas(
    State(e): Comum,
    Id(id): Id,
    Corpo(a): Corpo<estante::Arquivar>,
) -> Resultado<impl IntoResponse> {
    let n = e.banco.usar(move |c| estante::arquivar(c, id, &a)).await?;
    Ok(Json(json!({"mudaram": n})))
}

async fn ver_detetive(State(e): Comum) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(|c| detetive::painel(c)).await?))
}

async fn examinar(
    State(e): Comum,
    Corpo(x): Corpo<detetive::Examinar>,
) -> Resultado<impl IntoResponse> {
    let n = e.motor.examinar(x).await?;
    Ok((StatusCode::ACCEPTED, Json(json!({"arquivos": n}))))
}

async fn modo_do_detetive(
    State(e): Comum,
    Corpo(m): Corpo<detetive::Modo>,
) -> Resultado<StatusCode> {
    e.banco.usar(move |c| detetive::mudar_modo(c, &m)).await?;
    e.motor.avisar_detetive();
    Ok(StatusCode::NO_CONTENT)
}

async fn limpar_casos(State(e): Comum) -> Resultado<StatusCode> {
    e.banco.usar(|c| detetive::limpar(c)).await?;
    e.motor.avisar_detetive();
    Ok(StatusCode::NO_CONTENT)
}

async fn decidir_caso(
    State(e): Comum,
    Id(id): Id,
    Corpo(d): Corpo<detetive::Decisao>,
) -> Resultado<StatusCode> {
    e.motor.decidir_caso(id, d).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn pedir_parecer(State(e): Comum, DoisIds(id, sala): DoisIds) -> Resultado<StatusCode> {
    e.motor.pedir_parecer(id, sala).await?;
    Ok(StatusCode::ACCEPTED)
}

async fn jogar_fora(
    State(e): Comum,
    Corpo(j): Corpo<lixeira::Jogar>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.jogar_fora(j).await?))
}

async fn abrir_lixeira() -> Resultado<StatusCode> {
    lixeira::abrir()?;
    Ok(StatusCode::NO_CONTENT)
}

async fn tirar_da_lixeira(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.motor.tirar_da_lixeira(id).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn ver_protecao(State(e): Comum) -> Resultado<impl IntoResponse> {
    let m = e.motor.clone();
    Ok(Json(
        e.banco
            .usar(move |c| protecao::conferir(c, m.dados()))
            .await?,
    ))
}

async fn arrumar_protecao(State(e): Comum) -> Resultado<impl IntoResponse> {
    let m = e.motor.clone();
    Ok(Json(
        e.banco
            .usar(move |c| {
                protecao::arrumar(c, m.dados())?;
                protecao::conferir(c, m.dados())
            })
            .await?,
    ))
}

async fn listar_avulsos(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| avulsos::listar(c, id)).await?))
}

async fn pedir_avulso(
    State(e): Comum,
    Id(id): Id,
    Corpo(n): Corpo<avulsos::Novo>,
) -> Resultado<impl IntoResponse> {
    let execucao = e.motor.pedir_avulso(id, n).await?;
    Ok((
        StatusCode::ACCEPTED,
        Json(json!({ "execucao_id": execucao })),
    ))
}

async fn apagar_avulso(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.banco.usar(move |c| avulsos::excluir(c, id)).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn tirar_arquivo(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.banco.usar(move |c| estante::tirar(c, id)).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn abrir_arquivo(
    State(e): Comum,
    Id(id): Id,
    Corpo(a): Corpo<estante::Abrir>,
) -> Resultado<impl IntoResponse> {
    let p = e.banco.usar(move |c| estante::caminho(c, id)).await?;
    Ok(Json(json!({"aberto": estante::abrir(&p, &a)?})))
}

async fn ver_missao(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| quadro::detalhe(c, id)).await?))
}

async fn parar_missao(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.motor.parar_missao(id).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn retomar_missao(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.motor.retomar_missao(id).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn atender_mcp(
    State(e): Comum,
    cabecalhos: HeaderMap,
    Corpo(pedido): Corpo<Value>,
) -> Resultado<Response> {
    let execucao = chave_recebida(&cabecalhos)
        .and_then(|c| e.motor.dono_da_chave(c))
        .ok_or_else(chave_recusada)?;
    if pedido.get("id").is_none() {
        return Ok(StatusCode::ACCEPTED.into_response());
    }
    // Uma ferramenta pode esperar minutos pelo usuário. O fluxo começa na hora e
    // manda sinais de vida, para o Claude não desistir da conexão. Se ele fechar,
    // a espera é cancelada junto.
    let resposta = futures_util::stream::once(async move {
        let r = mcp::atender(&e.motor, execucao, pedido).await;
        Event::default().event("message").json_data(r)
    });
    Ok(Sse::new(resposta)
        .keep_alive(KeepAlive::default())
        .into_response())
}

/// Sem internet, a lista do Claude continua servindo.
async fn ver_backup(State(e): Comum) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.ver_backup().await?))
}

async fn mudar_backup(
    State(e): Comum,
    Corpo(m): Corpo<backup::Mudar>,
) -> Resultado<impl IntoResponse> {
    e.banco.usar(move |c| backup::mudar(c, &m)).await?;
    Ok(Json(e.motor.ver_backup().await?))
}

async fn fazer_backup(State(e): Comum) -> Resultado<impl IntoResponse> {
    e.motor.fazer_backup().await?;
    Ok(Json(e.motor.ver_backup().await?))
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct QualCopia {
    nome: String,
}

/// Vale quando o programa abrir de novo.
async fn voltar_backup(
    State(e): Comum,
    Corpo(q): Corpo<QualCopia>,
) -> Resultado<impl IntoResponse> {
    e.motor.voltar_backup(q.nome).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn ver_noite(State(e): Comum) -> Resultado<Json<Value>> {
    Ok(Json(e.motor.ver_noite().await?))
}

async fn noite_vista(State(e): Comum) -> Resultado<Json<Value>> {
    Ok(Json(e.motor.noite_vista().await?))
}

async fn listar_estilos(State(e): Comum) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(|c| estilo::listar(c)).await?))
}

async fn criar_estilo(
    State(e): Comum,
    Corpo(d): Corpo<estilo::Dados>,
) -> Resultado<impl IntoResponse> {
    let r = e.banco.usar(move |c| estilo::criar(c, &d)).await?;
    Ok((StatusCode::CREATED, Json(r)))
}

async fn editar_estilo(
    State(e): Comum,
    Id(id): Id,
    Corpo(d): Corpo<estilo::Dados>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(
        e.banco.usar(move |c| estilo::editar(c, id, &d)).await?,
    ))
}

async fn excluir_estilo(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.banco.usar(move |c| estilo::excluir(c, id)).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn por_texto(
    State(e): Comum,
    Id(id): Id,
    Corpo(n): Corpo<estilo::NovoTexto>,
) -> Resultado<impl IntoResponse> {
    let (nome, texto) = estilo::ler(&e.motor, n).await?;
    let r = e
        .banco
        .usar(move |c| estilo::guardar(c, id, &nome, &texto))
        .await?;
    Ok((StatusCode::CREATED, Json(r)))
}

async fn marcar_estilo(
    State(e): Comum,
    Id(id): Id,
    Corpo(q): Corpo<estilo::Quem>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(
        e.banco.usar(move |c| estilo::marcar(c, id, &q)).await?,
    ))
}

async fn tirar_texto(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.banco.usar(move |c| estilo::tirar_texto(c, id)).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn ver_atualizacoes(State(e): Comum) -> Json<Value> {
    Json(e.motor.ver_atualizacoes())
}

async fn atualizar(
    State(e): Comum,
    Corpo(i): Corpo<atualizacao::Instalar>,
) -> Resultado<impl IntoResponse> {
    e.motor.atualizar(&i).await?;
    Ok((StatusCode::ACCEPTED, Json(e.motor.ver_atualizacoes())))
}

async fn ver_contas(State(e): Comum) -> Json<Value> {
    Json(e.motor.ver_contas())
}

async fn entrar_no_claude(State(e): Comum) -> Resultado<impl IntoResponse> {
    e.motor.entrar_no_claude()?;
    Ok(StatusCode::ACCEPTED)
}

async fn ver_ias(State(e): Comum) -> Json<Value> {
    Json(e.motor.ver_ias())
}

async fn entrar_na_ia(
    State(e): Comum,
    axum::extract::Path(id): axum::extract::Path<String>,
) -> Resultado<impl IntoResponse> {
    e.motor.entrar_na_ia(&id)?;
    Ok(StatusCode::ACCEPTED)
}

/// Só abre os endereços que já vêm no programa.
async fn pagina_da_ia(
    axum::extract::Path(id): axum::extract::Path<String>,
) -> Resultado<impl IntoResponse> {
    let ia = provedor::ia(&id).ok_or_else(|| Erro::nao_encontrado("Essa IA não é conhecida."))?;
    estante::abrir_endereco(ia.pagina)?;
    Ok(StatusCode::NO_CONTENT)
}

async fn desligar_ia(
    State(e): Comum,
    axum::extract::Path(id): axum::extract::Path<String>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.desligar_ia(&id)?))
}

async fn exportar_missao(
    State(e): Comum,
    Id(id): Id,
    Corpo(p): Corpo<exportar::Pedido>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(json!({"caminho": e.motor.exportar(id, p).await?})))
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct QualArquivo {
    caminho: String,
    #[serde(default)]
    pasta: bool,
}

async fn abrir_exportado(Corpo(q): Corpo<QualArquivo>) -> Resultado<impl IntoResponse> {
    let p = exportar::achar(&q.caminho)?;
    Ok(Json(
        json!({"abriu": estante::abrir(&p, &estante::Abrir { pasta: q.pasta })?}),
    ))
}

async fn ver_vizinhas(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    let v = e.banco.usar(move |c| {
        banco::projeto(c, id)?;
        Ok(json!({"ajudam": vizinhas::ajudam(c, id)?, "pedem": vizinhas::pedem(c, id)?}))
    });
    Ok(Json(v.await?))
}

async fn ligar_vizinhas(
    State(e): Comum,
    Id(id): Id,
    Corpo(l): Corpo<Ligar>,
) -> Resultado<impl IntoResponse> {
    e.banco.usar(move |c| vizinhas::ligar(c, id, &l)).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn listar_testes(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(
        e.banco.usar(move |c| testador::do_projeto(c, id)).await?,
    ))
}

async fn testar(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok((StatusCode::ACCEPTED, Json(e.motor.testar(id).await?)))
}

async fn parar_teste(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    e.motor.parar_testes(Some(id), None).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn sugerir_testes(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.sugerir_testes(id).await?))
}

async fn listar_mudancas(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| desfazer::listar(c, id)).await?))
}

async fn ver_mudanca(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.ver_mudanca(id).await?))
}

async fn voltar_mudancas(State(e): Comum, Corpo(v): Corpo<Voltar>) -> Resultado<impl IntoResponse> {
    e.motor.voltar(v).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn modelos(State(e): Comum) -> Json<Value> {
    let (gratuitos, erro) = match gratuitos::modelos().await {
        Ok(m) => (m, None),
        Err(x) => (Vec::new(), Some(x)),
    };
    let mut gratuitos = gratuitos;
    gratuitos.extend(gratuitos::modelos_extras());
    Json(
        json!({"claude": ["opus", "sonnet", "haiku"], "gratuitos": gratuitos,
        "ias": e.motor.ver_ias(), "erro": erro}),
    )
}

// Permissões

async fn listar_pastas(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(
        e.banco.usar(move |c| permissoes::pastas(c, id)).await?,
    ))
}

async fn liberar_pasta(
    State(e): Comum,
    Id(id): Id,
    Corpo(n): Corpo<NovaPasta>,
) -> Resultado<impl IntoResponse> {
    let nova = e
        .banco
        .usar(move |c| permissoes::liberar_pasta(c, id, &n))
        .await?;
    Ok((StatusCode::CREATED, Json(nova)))
}

async fn excluir_pasta(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.banco
        .usar(move |c| permissoes::excluir_pasta(c, id))
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn listar_materiais(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| materiais::listar(c, id)).await?))
}

async fn novo_material(
    State(e): Comum,
    Id(id): Id,
    Corpo(n): Corpo<NovoMaterial>,
) -> Resultado<impl IntoResponse> {
    let novo = materiais::adicionar(e.motor.clone(), id, n).await?;
    Ok((StatusCode::CREATED, Json(novo)))
}

async fn excluir_material(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.banco.usar(move |c| materiais::excluir(c, id)).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn listar_memorias(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| memoria::listar(c, id)).await?))
}

async fn nova_memoria(
    State(e): Comum,
    Id(id): Id,
    Corpo(t): Corpo<memoria::Texto>,
) -> Resultado<impl IntoResponse> {
    let m = e.banco.usar(move |c| memoria::criar(c, id, &t)).await?;
    Ok((StatusCode::CREATED, Json(m)))
}

async fn editar_memoria(
    State(e): Comum,
    Id(id): Id,
    Corpo(t): Corpo<memoria::Texto>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(
        e.banco.usar(move |c| memoria::editar(c, id, &t)).await?,
    ))
}

async fn excluir_memoria(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.banco.usar(move |c| memoria::excluir(c, id)).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn listar_regras(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(
        e.banco.usar(move |c| permissoes::regras(c, id)).await?,
    ))
}

async fn excluir_regra(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.banco
        .usar(move |c| permissoes::excluir_regra(c, id))
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Deserialize)]
struct Historico {
    #[serde(default)]
    todas: bool,
}

async fn listar_aprovacoes(
    State(e): Comum,
    Filtro(h): Filtro<Historico>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(
        e.banco
            .usar(move |c| permissoes::aprovacoes(c, h.todas))
            .await?,
    ))
}

async fn responder(
    State(e): Comum,
    Id(id): Id,
    Corpo(r): Corpo<Resposta>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(e.motor.responder(id, r).await?))
}

// Resumo e rotinas

#[derive(Deserialize)]
struct Dia {
    dia: Option<String>,
}

async fn ver_resumo(
    State(e): Comum,
    Id(id): Id,
    Filtro(f): Filtro<Dia>,
) -> Resultado<impl IntoResponse> {
    let r = e
        .banco
        .usar(move |c| resumo::ver(c, id, f.dia.as_deref()))
        .await?;
    Ok(Json(r))
}

#[derive(Deserialize)]
struct Atras {
    atras: Option<i64>,
}

async fn ver_semana(
    State(e): Comum,
    Id(id): Id,
    Filtro(f): Filtro<Atras>,
) -> Resultado<impl IntoResponse> {
    let r = e
        .banco
        .usar(move |c| resumo::semana(c, id, f.atras.unwrap_or(0)))
        .await?;
    Ok(Json(r))
}

async fn listar_rotinas(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| rotinas::listar(c, id)).await?))
}

async fn criar_rotina(
    State(e): Comum,
    Id(id): Id,
    Corpo(d): Corpo<rotinas::DadosRotina>,
) -> Resultado<impl IntoResponse> {
    let r = e
        .banco
        .usar(move |c| rotinas::salvar(c, id, None, d))
        .await?;
    Ok((StatusCode::CREATED, Json(r)))
}

async fn editar_rotina(
    State(e): Comum,
    Id(id): Id,
    Corpo(d): Corpo<rotinas::DadosRotina>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(
        e.banco
            .usar(move |c| rotinas::salvar(c, 0, Some(id), d))
            .await?,
    ))
}

async fn excluir_rotina(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.banco.usar(move |c| rotinas::excluir(c, id)).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn rodar_rotina(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    if !e.motor.disparar(id).await? {
        return Err(Erro::conflito(
            "A equipe está ocupada. Tente de novo quando ela terminar.",
        ));
    }
    Ok(StatusCode::ACCEPTED)
}

// Uso, busca, permissões, fila de missões e notas

#[derive(Deserialize)]
struct Dias {
    dias: Option<i64>,
}

async fn ver_uso(State(e): Comum, Filtro(d): Filtro<Dias>) -> Resultado<Json<Value>> {
    let dias = d.dias.unwrap_or(7);
    let mut v = e.banco.usar(move |c| uso::ver(c, dias)).await?;
    v["limites"] = json!(e.motor.limites());
    Ok(Json(v))
}

async fn listar_permissoes(State(e): Comum) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(|c| permissoes::todas(c)).await?))
}

async fn buscar(State(e): Comum, Corpo(p): Corpo<busca::Pergunta>) -> Resultado<impl IntoResponse> {
    Ok(Json(busca::local(&e.motor, p).await?))
}

async fn buscar_com_agente(
    State(e): Comum,
    Corpo(p): Corpo<busca::Pergunta>,
) -> Resultado<Json<Value>> {
    Ok(Json(busca::com_agente(&e.motor, p).await?))
}

async fn em_volta(State(e): Comum, Id(id): Id) -> Resultado<Json<Value>> {
    Ok(Json(e.banco.usar(move |c| busca::em_volta(c, id)).await?))
}

async fn passar_bastao(
    State(e): Comum,
    Id(id): Id,
    Corpo(p): Corpo<bastao::Passar>,
) -> Resultado<impl IntoResponse> {
    Ok((
        StatusCode::ACCEPTED,
        Json(e.motor.passar_bastao(id, p).await?),
    ))
}

async fn ver_fila_missoes(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| fila_missoes::ver(c, id)).await?))
}

async fn anotar_missao(
    State(e): Comum,
    Id(id): Id,
    Corpo(a): Corpo<fila_missoes::Anotar>,
) -> Resultado<StatusCode> {
    e.banco
        .usar(move |c| fila_missoes::anotar(c, id, &a))
        .await?;
    e.motor.avisar_fila_missoes(id);
    e.motor.arrumar().await;
    Ok(StatusCode::CREATED)
}

async fn continuar_fila_missoes(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.banco
        .usar(move |c| fila_missoes::continuar(c, id))
        .await?;
    e.motor.avisar_fila_missoes(id);
    e.motor.arrumar().await;
    Ok(StatusCode::NO_CONTENT)
}

async fn mudar_da_fila(
    State(e): Comum,
    Id(id): Id,
    Corpo(m): Corpo<fila_missoes::Mudar>,
) -> Resultado<StatusCode> {
    let sala = e.banco.usar(move |c| fila_missoes::mudar(c, id, m)).await?;
    e.motor.avisar_fila_missoes(sala);
    Ok(StatusCode::NO_CONTENT)
}

async fn tirar_da_fila(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    let sala = e.banco.usar(move |c| fila_missoes::tirar(c, id)).await?;
    e.motor.avisar_fila_missoes(sala);
    Ok(StatusCode::NO_CONTENT)
}

async fn dar_nota(
    State(e): Comum,
    Id(id): Id,
    Corpo(n): Corpo<notas::NovaNota>,
) -> Resultado<Json<Value>> {
    Ok(Json(json!({ "refazendo": e.motor.dar_nota(id, n).await? })))
}

async fn tirar_nota(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    e.banco.usar(move |c| notas::tirar(c, id)).await?;
    e.motor.avisar_quadro(id);
    Ok(StatusCode::NO_CONTENT)
}

async fn listar_notas(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| notas::listar(c, id)).await?))
}

async fn listar_passagens(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| bastao::listar(c, id)).await?))
}

// O gosto do usuário

async fn listar_estrelas(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| gosto::da_sala(c, id)).await?))
}

async fn dar_estrelas(
    State(e): Comum,
    Id(id): Id,
    Corpo(n): Corpo<gosto::NovaNota>,
) -> Resultado<StatusCode> {
    let (sala, agente) = e.banco.usar(move |c| gosto::dar(c, id, &n)).await?;
    e.motor.avisar_gosto(sala, agente);
    Ok(StatusCode::NO_CONTENT)
}

async fn tirar_estrelas(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    let (sala, agente) = e.banco.usar(move |c| gosto::tirar(c, id)).await?;
    e.motor.avisar_gosto(sala, agente);
    Ok(StatusCode::NO_CONTENT)
}

async fn ver_gosto(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| gosto::ver(c, id)).await?))
}

async fn escrever_gosto(
    State(e): Comum,
    Id(id): Id,
    Corpo(t): Corpo<gosto::Texto>,
) -> Resultado<StatusCode> {
    let sala = e
        .banco
        .usar(move |c| gosto::escrever(c, id, &t).and_then(|()| gosto::sala_do(c, id)))
        .await?;
    e.motor.avisar_gosto(sala, id);
    Ok(StatusCode::CREATED)
}

async fn corrigir_gosto(
    State(e): Comum,
    Id(id): Id,
    Corpo(t): Corpo<gosto::Texto>,
) -> Resultado<StatusCode> {
    let (sala, agente) = e
        .banco
        .usar(move |c| {
            let a = gosto::corrigir(c, id, &t)?;
            Ok((gosto::sala_do(c, a)?, a))
        })
        .await?;
    e.motor.avisar_gosto(sala, agente);
    Ok(StatusCode::NO_CONTENT)
}

async fn apagar_gosto(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    let (sala, agente) = e
        .banco
        .usar(move |c| {
            let a = gosto::apagar(c, id)?;
            Ok((gosto::sala_do(c, a)?, a))
        })
        .await?;
    e.motor.avisar_gosto(sala, agente);
    Ok(StatusCode::NO_CONTENT)
}

async fn ver_estagio(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(
        e.banco.usar(move |c| crate::estagio::ver(c, id)).await?,
    ))
}

async fn fazer_prova(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok((
        StatusCode::ACCEPTED,
        Json(e.motor.prova_do_estagio(id).await?),
    ))
}

async fn foto_do_site(
    State(e): Comum,
    axum::extract::Path((id, largura)): axum::extract::Path<(i64, u32)>,
) -> Resultado<impl IntoResponse> {
    Ok(Json(
        json!({"foto": e.motor.foto_do_site(id, largura).await?}),
    ))
}

async fn aprender_gosto(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok((
        StatusCode::ACCEPTED,
        Json(e.motor.aprender_gosto(id).await?),
    ))
}

// Decisões

async fn listar_decisoes(State(e): Comum, Id(id): Id) -> Resultado<impl IntoResponse> {
    Ok(Json(e.banco.usar(move |c| decisoes::listar(c, id)).await?))
}

async fn nova_decisao(
    State(e): Comum,
    Id(id): Id,
    Corpo(n): Corpo<decisoes::Nova>,
) -> Resultado<impl IntoResponse> {
    let d = e.banco.usar(move |c| decisoes::criar(c, id, &n)).await?;
    e.motor.avisar_decisao(id);
    Ok((StatusCode::CREATED, Json(d)))
}

async fn mudar_decisao(
    State(e): Comum,
    Id(id): Id,
    Corpo(m): Corpo<decisoes::Mudar>,
) -> Resultado<impl IntoResponse> {
    let d = e.banco.usar(move |c| decisoes::mudar(c, id, &m)).await?;
    e.motor.avisar_decisao(d.projeto_id);
    Ok(Json(d))
}

async fn excluir_decisao(State(e): Comum, Id(id): Id) -> Resultado<StatusCode> {
    let sala = e.banco.usar(move |c| decisoes::excluir(c, id)).await?;
    e.motor.avisar_decisao(sala);
    Ok(StatusCode::NO_CONTENT)
}

// Voz

async fn ver_voz(State(e): Comum) -> Json<crate::voz::Preparo> {
    Json(e.motor.voz.preparo())
}

async fn comecar_voz(State(e): Comum) -> Resultado<Json<Value>> {
    let nomes = e.banco.usar(|c| banco::nomes_para_a_voz(c)).await?;
    Ok(Json(json!({ "id": e.motor.comecar_voz(nomes)? })))
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct FimDaVoz {
    #[serde(default)]
    descartar: bool,
}

/// O texto chega como evento: a transcrição pode demorar mais que um pedido.
async fn terminar_voz(
    State(e): Comum,
    Id(id): Id,
    Corpo(f): Corpo<FimDaVoz>,
) -> Resultado<StatusCode> {
    e.motor
        .terminar_voz(id.try_into().unwrap_or_default(), f.descartar)?;
    Ok(StatusCode::ACCEPTED)
}

// Eventos ao vivo

#[derive(Deserialize)]
struct Retorno {
    #[serde(default)]
    epoca: String,
    #[serde(default)]
    apos: u64,
}

async fn eventos(State(e): Comum, Filtro(r): Filtro<Retorno>, ws: WebSocketUpgrade) -> Response {
    ws.on_upgrade(move |s| async move {
        let assinatura = e.motor.eventos.assinar(&r.epoca, r.apos);
        // Erro aqui é o cliente que saiu; ao voltar, ele pede o que faltou.
        let janela = e.motor.avisos.entrou();
        let _ = transmitir(s, assinatura, &e.motor, janela).await;
        // Sem janela aberta, o microfone não pode continuar ligado.
        if e.motor.avisos.saiu(janela) {
            e.motor.voz.descartar();
        }
    })
}

/// O que a janela conta pelo mesmo canal.
#[derive(Deserialize)]
struct Recado {
    foco: bool,
}

async fn transmitir(
    mut s: WebSocket,
    mut a: Assinatura,
    motor: &Motor,
    janela: u64,
) -> Result<(), axum::Error> {
    s.send(Message::text(a.inicio)).await?;
    for (_, evento) in a.atrasados {
        s.send(Message::text(&*evento)).await?;
    }
    let mut pulso = tokio::time::interval(Duration::from_secs(30));
    loop {
        tokio::select! {
            evento = a.canal.recv() => {
                // Cliente lento demais: fecha, e ele se recupera ao reconectar.
                let Ok((_, evento)) = evento else { break };
                s.send(Message::text(&*evento)).await?;
                if evento.contains(r#""tipo":"encerrando""#) {
                    break;
                }
            }
            recebido = s.recv() => match recebido {
                Some(Ok(Message::Close(_))) | None => break,
                Some(Ok(Message::Text(t))) => {
                    if let Ok(r) = serde_json::from_str::<Recado>(&t) {
                        motor.avisos.foco(janela, r.foco);
                    }
                }
                Some(r) => { r?; }
            },
            _ = pulso.tick() => s.send(Message::Ping(Default::default())).await?,
        }
    }
    s.send(Message::Close(None)).await
}
