ALTER TABLE ajustes ADD COLUMN avisos INTEGER NOT NULL DEFAULT 1 CHECK (avisos IN (0, 1));

-- Pedidos com hora marcada. Hora e dias valem no relógio do computador.
CREATE TABLE rotinas (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    projeto_id INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    -- "equipe" vira missão; "agente" vira mensagem na conversa dele.
    tipo       TEXT NOT NULL CHECK (tipo IN ('equipe', 'agente')),
    agente_id  INTEGER REFERENCES agentes(id) ON DELETE SET NULL,
    pedido     TEXT NOT NULL,
    hora       TEXT NOT NULL CHECK (hora GLOB '[0-2][0-9]:[0-5][0-9]' AND hora < '24:00'),
    -- Um bit por dia, a partir do domingo.
    dias       INTEGER NOT NULL CHECK (dias BETWEEN 1 AND 127),
    ativa      INTEGER NOT NULL DEFAULT 1 CHECK (ativa IN (0, 1)),
    -- NULL quando desligada.
    proxima_em TEXT,
    ultima_em  TEXT,
    -- A hora marcada que passou sem rodar, até a próxima vez que rodar.
    perdida_em TEXT,
    aviso      TEXT NOT NULL DEFAULT '',
    criada_em  TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;
CREATE INDEX rotinas_por_projeto ON rotinas(projeto_id, id);
CREATE INDEX rotinas_por_agente ON rotinas(agente_id);
CREATE INDEX rotinas_por_hora ON rotinas(proxima_em) WHERE ativa = 1;

ALTER TABLE missoes ADD COLUMN rotina_id INTEGER REFERENCES rotinas(id) ON DELETE SET NULL;
ALTER TABLE execucoes ADD COLUMN rotina_id INTEGER REFERENCES rotinas(id) ON DELETE SET NULL;
CREATE INDEX missoes_por_rotina ON missoes(rotina_id);
CREATE INDEX execucoes_por_rotina ON execucoes(rotina_id);

-- Para o resumo do dia.
CREATE INDEX execucoes_por_fim ON execucoes(terminada_em);
