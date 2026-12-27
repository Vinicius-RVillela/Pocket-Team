CREATE TABLE projetos (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    nome          TEXT NOT NULL,
    pasta         TEXT,
    objetivo      TEXT NOT NULL DEFAULT '',
    -- Projetos privados nunca vão para modelos gratuitos.
    privado       INTEGER NOT NULL DEFAULT 1 CHECK (privado IN (0, 1)),
    criado_em     TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    atualizado_em TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;

CREATE TABLE agentes (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    projeto_id    INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    nome          TEXT NOT NULL,
    papel         TEXT NOT NULL DEFAULT '',
    modelo        TEXT NOT NULL,
    instrucoes    TEXT NOT NULL DEFAULT '',
    criado_em     TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    atualizado_em TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;
CREATE INDEX agentes_por_projeto ON agentes(projeto_id);

CREATE TABLE sessoes (
    id               INTEGER PRIMARY KEY AUTOINCREMENT,
    projeto_id       INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    agente_id        INTEGER REFERENCES agentes(id) ON DELETE SET NULL,
    titulo           TEXT NOT NULL,
    origem           TEXT NOT NULL DEFAULT 'app' CHECK (origem IN ('app', 'importada')),
    -- Identificador e pasta da sessão no Claude Code, usados para continuá-la.
    claude_sessao_id TEXT,
    claude_pasta     TEXT,
    criado_em        TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    atualizado_em    TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;
CREATE INDEX sessoes_por_projeto ON sessoes(projeto_id);
CREATE INDEX sessoes_por_agente ON sessoes(agente_id);
CREATE UNIQUE INDEX sessao_importada_uma_vez
    ON sessoes(projeto_id, claude_sessao_id) WHERE origem = 'importada';

CREATE TABLE mensagens (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    sessao_id   INTEGER NOT NULL REFERENCES sessoes(id) ON DELETE CASCADE,
    autor       TEXT NOT NULL CHECK (autor IN ('usuario', 'agente', 'resumo')),
    texto       TEXT NOT NULL,
    criada_em   TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    -- Evita repetir mensagens ao importar de novo.
    origem_uuid TEXT,
    UNIQUE (sessao_id, origem_uuid)
) STRICT;
CREATE INDEX mensagens_por_sessao ON mensagens(sessao_id, id);
