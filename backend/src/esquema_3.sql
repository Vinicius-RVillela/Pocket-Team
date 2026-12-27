-- Uma missão é um pedido que o coordenador divide em tarefas para a equipe.
CREATE TABLE missoes (
    id             INTEGER PRIMARY KEY AUTOINCREMENT,
    projeto_id     INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    coordenador_id INTEGER REFERENCES agentes(id) ON DELETE SET NULL,
    pedido         TEXT NOT NULL,
    estado         TEXT NOT NULL DEFAULT 'ativa' CHECK (estado IN
                     ('ativa', 'concluida', 'erro', 'parada', 'interrompida')),
    -- Quantas vezes o coordenador já recebeu entregas.
    rodada         INTEGER NOT NULL DEFAULT 0,
    -- Última execução do coordenador.
    execucao_id    INTEGER REFERENCES execucoes(id) ON DELETE SET NULL,
    resultado      TEXT,
    criada_em      TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    terminada_em   TEXT
) STRICT;
CREATE INDEX missoes_por_projeto ON missoes(projeto_id);
CREATE INDEX missoes_por_coordenador ON missoes(coordenador_id);
CREATE INDEX missoes_por_execucao ON missoes(execucao_id);

CREATE TABLE tarefas (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    missao_id    INTEGER NOT NULL REFERENCES missoes(id) ON DELETE CASCADE,
    agente_id    INTEGER REFERENCES agentes(id) ON DELETE SET NULL,
    execucao_id  INTEGER REFERENCES execucoes(id) ON DELETE SET NULL,
    rodada       INTEGER NOT NULL,
    titulo       TEXT NOT NULL,
    descricao    TEXT NOT NULL,
    estado       TEXT NOT NULL DEFAULT 'pendente' CHECK (estado IN
                   ('pendente', 'fazendo', 'entregue', 'falhou')),
    resultado    TEXT,
    criada_em    TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    terminada_em TEXT
) STRICT;
CREATE INDEX tarefas_por_missao ON tarefas(missao_id, id);
CREATE INDEX tarefas_por_agente ON tarefas(agente_id);
CREATE INDEX tarefas_por_execucao ON tarefas(execucao_id);

CREATE TABLE dependencias (
    tarefa_id  INTEGER NOT NULL REFERENCES tarefas(id) ON DELETE CASCADE,
    depende_id INTEGER NOT NULL REFERENCES tarefas(id) ON DELETE CASCADE,
    PRIMARY KEY (tarefa_id, depende_id),
    -- Só depende de tarefas mais antigas: nunca forma um círculo.
    CHECK (depende_id < tarefa_id)
) STRICT, WITHOUT ROWID;
CREATE INDEX dependencias_inversas ON dependencias(depende_id);

CREATE TABLE anotacoes (
    id        INTEGER PRIMARY KEY AUTOINCREMENT,
    missao_id INTEGER NOT NULL REFERENCES missoes(id) ON DELETE CASCADE,
    agente_id INTEGER REFERENCES agentes(id) ON DELETE SET NULL,
    texto     TEXT NOT NULL,
    criada_em TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;
CREATE INDEX anotacoes_por_missao ON anotacoes(missao_id, id);
CREATE INDEX anotacoes_por_agente ON anotacoes(agente_id);

ALTER TABLE sessoes ADD COLUMN missao_id INTEGER REFERENCES missoes(id) ON DELETE SET NULL;
CREATE INDEX sessoes_por_missao ON sessoes(missao_id);
ALTER TABLE execucoes ADD COLUMN missao_id INTEGER REFERENCES missoes(id) ON DELETE SET NULL;
CREATE INDEX execucoes_por_missao ON execucoes(missao_id);
-- 1 quando o texto foi montado pelo aplicativo, e não escrito pelo usuário.
ALTER TABLE execucoes ADD COLUMN automatica INTEGER NOT NULL DEFAULT 0 CHECK (automatica IN (0, 1));
ALTER TABLE mensagens ADD COLUMN automatica INTEGER NOT NULL DEFAULT 0 CHECK (automatica IN (0, 1));
