-- Liga e desliga, por sala.
ALTER TABLE projetos ADD COLUMN memoria INTEGER NOT NULL DEFAULT 1 CHECK (memoria IN (0, 1));
ALTER TABLE projetos ADD COLUMN revisao INTEGER NOT NULL DEFAULT 1 CHECK (revisao IN (0, 1));
-- Revisões e reuniões com modelos gratuitos. Sem efeito em projeto privado.
ALTER TABLE projetos ADD COLUMN ajuda_gratuita INTEGER NOT NULL DEFAULT 0 CHECK (ajuda_gratuita IN (0, 1));

-- O que a equipe aprendeu e leva para os próximos pedidos.
CREATE TABLE memorias (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    projeto_id INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    -- Quem anotou. NULL quando foi o usuário ou o agente saiu.
    agente_id  INTEGER REFERENCES agentes(id) ON DELETE SET NULL,
    texto      TEXT NOT NULL,
    -- 1 quando o usuário escreveu ou corrigiu: os agentes não podem mais trocar.
    do_usuario INTEGER NOT NULL DEFAULT 0 CHECK (do_usuario IN (0, 1)),
    criada_em  TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;
CREATE INDEX memorias_por_projeto ON memorias(projeto_id, id);
CREATE INDEX memorias_por_agente ON memorias(agente_id);

-- Uma reunião é uma missão em que cada tarefa é uma fala, na ordem.
ALTER TABLE missoes ADD COLUMN tipo TEXT NOT NULL DEFAULT 'missao' CHECK (tipo IN ('missao', 'reuniao'));

-- Dentro de "fazendo": `execucao_id` é de quem está com a tarefa agora.
ALTER TABLE tarefas ADD COLUMN fase TEXT NOT NULL DEFAULT 'trabalho' CHECK (fase IN
    ('trabalho', 'revisao', 'correcao'));
-- Como a conferência terminou. NULL quando não houve.
ALTER TABLE tarefas ADD COLUMN conferida TEXT CHECK (conferida IN
    ('aprovada', 'ressalvas', 'nao_conferida'));

CREATE TABLE revisoes (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    tarefa_id   INTEGER NOT NULL REFERENCES tarefas(id) ON DELETE CASCADE,
    revisor_id  INTEGER REFERENCES agentes(id) ON DELETE SET NULL,
    execucao_id INTEGER REFERENCES execucoes(id) ON DELETE SET NULL,
    -- A versão conferida: a correção não apaga a anterior.
    entrega     TEXT NOT NULL,
    aprovado    INTEGER CHECK (aprovado IN (0, 1)),
    motivo      TEXT NOT NULL DEFAULT '',
    criada_em   TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;
CREATE INDEX revisoes_por_tarefa ON revisoes(tarefa_id, id);
CREATE INDEX revisoes_por_revisor ON revisoes(revisor_id);
CREATE INDEX revisoes_por_execucao ON revisoes(execucao_id);

-- Arquivos que a equipe criou ou alterou. O arquivo continua onde está.
CREATE TABLE arquivos (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    projeto_id    INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    agente_id     INTEGER REFERENCES agentes(id) ON DELETE SET NULL,
    caminho       TEXT NOT NULL,
    atualizado_em TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    UNIQUE (projeto_id, caminho)
) STRICT;
CREATE INDEX arquivos_por_agente ON arquivos(agente_id);
