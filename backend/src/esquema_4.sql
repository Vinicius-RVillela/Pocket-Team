-- Pastas liberadas além da pasta do projeto.
CREATE TABLE pastas (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    projeto_id INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    caminho    TEXT NOT NULL,
    UNIQUE (projeto_id, caminho)
) STRICT;

-- O que o usuário mandou permitir sempre, por projeto.
CREATE TABLE regras (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    projeto_id INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    acao       TEXT NOT NULL,
    alvo       TEXT NOT NULL,
    criada_em  TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    UNIQUE (projeto_id, acao, alvo)
) STRICT;

-- Pedidos de permissão. Ficam guardados como histórico.
CREATE TABLE aprovacoes (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    execucao_id   INTEGER NOT NULL REFERENCES execucoes(id) ON DELETE CASCADE,
    ferramenta    TEXT NOT NULL,
    detalhe       TEXT NOT NULL,
    -- Regra criada se o usuário escolher "permitir sempre". Sem ela, não há essa opção.
    acao          TEXT,
    alvo          TEXT,
    estado        TEXT NOT NULL DEFAULT 'pendente' CHECK (estado IN
                    ('pendente', 'permitida', 'negada', 'expirada')),
    mensagem      TEXT,
    criada_em     TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    respondida_em TEXT
) STRICT;
CREATE INDEX aprovacoes_por_execucao ON aprovacoes(execucao_id);
CREATE INDEX aprovacoes_pendentes ON aprovacoes(id) WHERE estado = 'pendente';
