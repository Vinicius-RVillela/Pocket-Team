-- O que cada agente mudou em arquivos, para poder voltar atrás. As cópias ficam em `copias/`.
CREATE TABLE mudancas (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    execucao_id  INTEGER REFERENCES execucoes(id) ON DELETE SET NULL,
    projeto_id   INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    caminho      TEXT NOT NULL,
    -- O arquivo não existia antes.
    novo         INTEGER NOT NULL CHECK (novo IN (0, 1)),
    modo         INTEGER NOT NULL DEFAULT 420,
    -- Grande demais para guardar: aparece na lista, mas não dá para desfazer.
    sem_copia    INTEGER NOT NULL DEFAULT 0 CHECK (sem_copia IN (0, 1)),
    mais         INTEGER NOT NULL DEFAULT 0,
    menos        INTEGER NOT NULL DEFAULT 0,
    desfeita     INTEGER NOT NULL DEFAULT 0 CHECK (desfeita IN (0, 1)),
    criada_em    TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    -- Vazio enquanto o agente ainda pode mexer.
    terminada_em TEXT,
    UNIQUE (execucao_id, caminho)
) STRICT;
CREATE INDEX mudancas_por_projeto ON mudancas(projeto_id, id);
