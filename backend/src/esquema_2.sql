-- 1 quando a próxima mensagem deve criar uma cópia da sessão no Claude Code,
-- em vez de continuar a original.
ALTER TABLE sessoes ADD COLUMN bifurcar INTEGER NOT NULL DEFAULT 0 CHECK (bifurcar IN (0, 1));

CREATE TABLE execucoes (
    id                  INTEGER PRIMARY KEY AUTOINCREMENT,
    sessao_id           INTEGER NOT NULL REFERENCES sessoes(id) ON DELETE CASCADE,
    agente_id           INTEGER REFERENCES agentes(id) ON DELETE SET NULL,
    pedido              TEXT NOT NULL,
    modelo              TEXT NOT NULL,
    estado              TEXT NOT NULL DEFAULT 'fila' CHECK (estado IN
                          ('fila', 'rodando', 'concluida', 'erro', 'parada', 'interrompida')),
    erro_codigo         TEXT,
    erro_mensagem       TEXT,
    tokens_entrada      INTEGER NOT NULL DEFAULT 0,
    tokens_cache        INTEGER NOT NULL DEFAULT 0,
    tokens_saida        INTEGER NOT NULL DEFAULT 0,
    -- Quanto custaria pela API. No plano Pro não é cobrado.
    custo_estimado_usd  REAL NOT NULL DEFAULT 0,
    criada_em           TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    iniciada_em         TEXT,
    terminada_em        TEXT
) STRICT;
CREATE INDEX execucoes_por_sessao ON execucoes(sessao_id, id);
CREATE INDEX execucoes_por_agente ON execucoes(agente_id);
CREATE INDEX execucoes_ativas ON execucoes(estado, id) WHERE estado IN ('fila', 'rodando');

-- A sessão recebe as falas novas da fonte antes de cada pedido.
CREATE TABLE contextos (
    sessao_id       INTEGER NOT NULL REFERENCES sessoes(id) ON DELETE CASCADE,
    fonte_id        INTEGER NOT NULL REFERENCES sessoes(id) ON DELETE CASCADE,
    ate_mensagem_id INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (sessao_id, fonte_id),
    CHECK (sessao_id <> fonte_id)
) STRICT, WITHOUT ROWID;
CREATE INDEX contextos_por_fonte ON contextos(fonte_id);

CREATE TABLE ajustes (
    id           INTEGER PRIMARY KEY CHECK (id = 1),
    simultaneos  INTEGER NOT NULL DEFAULT 2 CHECK (simultaneos BETWEEN 1 AND 3),
    turnos_max   INTEGER NOT NULL DEFAULT 20 CHECK (turnos_max BETWEEN 1 AND 100)
) STRICT;
INSERT INTO ajustes (id) VALUES (1);
