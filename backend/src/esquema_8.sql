-- Gasto estimado que cada sala pode ter no período. Zero é sem teto.
ALTER TABLE projetos ADD COLUMN teto_usd REAL NOT NULL DEFAULT 0 CHECK (teto_usd >= 0);
ALTER TABLE projetos ADD COLUMN teto_periodo TEXT NOT NULL DEFAULT 'dia' CHECK (teto_periodo IN ('dia', 'semana'));

-- Perto do fim do limite de 5 horas, tarefas simples usam um modelo mais leve.
ALTER TABLE ajustes ADD COLUMN economico INTEGER NOT NULL DEFAULT 1 CHECK (economico IN (0, 1));
ALTER TABLE ajustes ADD COLUMN economico_em INTEGER NOT NULL DEFAULT 80 CHECK (economico_em BETWEEN 50 AND 99);
-- Som, câmera e outras preferências que só a janela entende.
ALTER TABLE ajustes ADD COLUMN janela TEXT NOT NULL DEFAULT '{}';
-- O modelo do agente, quando o modo econômico usou outro.
ALTER TABLE execucoes ADD COLUMN modelo_pedido TEXT;
-- Quanto o agente pensa antes de responder. Vazio é o normal do modelo.
ALTER TABLE agentes ADD COLUMN esforco TEXT NOT NULL DEFAULT '' CHECK (esforco IN ('', 'low', 'medium', 'high'));
ALTER TABLE tarefas ADD COLUMN simples INTEGER NOT NULL DEFAULT 0 CHECK (simples IN (0, 1));

-- Missões que esperam a anterior terminar.
CREATE TABLE fila_missoes (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    projeto_id INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    pedido     TEXT NOT NULL,
    ordem      INTEGER NOT NULL,
    criada_em  TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;
CREATE INDEX fila_missoes_por_projeto ON fila_missoes(projeto_id, ordem);
-- Por que a fila da sala espera o usuário. Vazio é andando.
ALTER TABLE projetos ADD COLUMN fila_motivo TEXT NOT NULL DEFAULT '';
-- Uma missão que não deu certo depois disto também segura a fila.
ALTER TABLE projetos ADD COLUMN fila_desde TEXT NOT NULL DEFAULT '';

-- O que o usuário achou de cada entrega.
CREATE TABLE notas (
    missao_id INTEGER PRIMARY KEY REFERENCES missoes(id) ON DELETE CASCADE,
    gostou    INTEGER NOT NULL CHECK (gostou IN (0, 1)),
    texto     TEXT NOT NULL DEFAULT '',
    criada_em TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;
