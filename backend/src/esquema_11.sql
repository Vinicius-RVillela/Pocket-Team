-- O comando que o usuário escolheu para testar o projeto da sala. Vazio: não testa.
ALTER TABLE projetos ADD COLUMN teste_comando TEXT NOT NULL DEFAULT '';
-- Tarefas que o motor criou por causa de um teste que falhou.
ALTER TABLE tarefas ADD COLUMN papel TEXT CHECK (papel IN ('diagnostico', 'conserto'));
ALTER TABLE tarefas ADD COLUMN teste_id INTEGER;

CREATE TABLE testes (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    projeto_id   INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    -- NULL quando foi o usuário que pediu.
    missao_id    INTEGER REFERENCES missoes(id) ON DELETE CASCADE,
    comando      TEXT NOT NULL,
    -- "erro" é não ter conseguido rodar, o que não diz nada sobre o projeto.
    estado       TEXT NOT NULL DEFAULT 'pendente' CHECK (estado IN
                 ('pendente', 'rodando', 'passou', 'falhou', 'erro', 'parado')),
    codigo       INTEGER,
    saida        TEXT NOT NULL DEFAULT '',
    criada_em    TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    iniciada_em  TEXT,
    terminada_em TEXT
) STRICT;
CREATE INDEX testes_por_missao ON testes(missao_id, id);
CREATE INDEX testes_por_projeto ON testes(projeto_id, id);
