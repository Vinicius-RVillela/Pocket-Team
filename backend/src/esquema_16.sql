-- Quanto do limite do Claude fica guardado para o usuário, em por cento do que falta para o fim.
ALTER TABLE ajustes ADD COLUMN reserva INTEGER NOT NULL DEFAULT 1 CHECK (reserva IN (0, 1));
ALTER TABLE ajustes ADD COLUMN reserva_janela INTEGER NOT NULL DEFAULT 40 CHECK (reserva_janela BETWEEN 0 AND 90);
ALTER TABLE ajustes ADD COLUMN reserva_semana INTEGER NOT NULL DEFAULT 20 CHECK (reserva_semana BETWEEN 0 AND 90);
-- Até quando o usuário deixou gastar a reserva, em segundos desde 1970.
ALTER TABLE ajustes ADD COLUMN solta_janela INTEGER NOT NULL DEFAULT 0;
ALTER TABLE ajustes ADD COLUMN solta_semana INTEGER NOT NULL DEFAULT 0;
-- O último limite que o Claude informou: reabrir o programa não pode esquecer a reserva.
ALTER TABLE ajustes ADD COLUMN limites TEXT NOT NULL DEFAULT '';
-- Agentes ao mesmo tempo somando as salas. `simultaneos` passa a valer por sala.
ALTER TABLE ajustes ADD COLUMN paralelos INTEGER NOT NULL DEFAULT 5 CHECK (paralelos BETWEEN 1 AND 6);

-- Sala guardada: fica tudo salvo, e nada dela roda.
ALTER TABLE projetos ADD COLUMN guardada INTEGER NOT NULL DEFAULT 0 CHECK (guardada IN (0, 1));

-- Uma missão da fila que usa o resultado de outra: a que está na fila, ou a que já começou.
ALTER TABLE fila_missoes ADD COLUMN apos_item INTEGER REFERENCES fila_missoes(id) ON DELETE SET NULL;
ALTER TABLE fila_missoes ADD COLUMN apos_missao INTEGER REFERENCES missoes(id) ON DELETE SET NULL;

-- Substituto: quem começou e o que deixou.
ALTER TABLE tarefas ADD COLUMN trocou_de TEXT NOT NULL DEFAULT '';
ALTER TABLE tarefas ADD COLUMN herdou TEXT NOT NULL DEFAULT '';

ALTER TABLE missoes ADD COLUMN debate INTEGER NOT NULL DEFAULT 0 CHECK (debate IN (0, 1));

CREATE TABLE agente_skills (
    agente_id INTEGER NOT NULL REFERENCES agentes(id) ON DELETE CASCADE,
    skill     TEXT NOT NULL,
    PRIMARY KEY (agente_id, skill)
) STRICT, WITHOUT ROWID;

-- Ajustes num pedaço do resultado de uma missão. Posições em letras, não em bytes.
CREATE TABLE trechos (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    missao_id   INTEGER NOT NULL REFERENCES missoes(id) ON DELETE CASCADE,
    execucao_id INTEGER REFERENCES execucoes(id) ON DELETE SET NULL,
    de          INTEGER NOT NULL,
    ate         INTEGER NOT NULL,
    pedido      TEXT NOT NULL,
    -- O texto inteiro como era: serve para conferir e para voltar.
    antes       TEXT NOT NULL,
    estado      TEXT NOT NULL DEFAULT 'fazendo' CHECK (estado IN ('fazendo', 'feito', 'falhou', 'desfeito')),
    aviso       TEXT NOT NULL DEFAULT '',
    criado_em   TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;
CREATE INDEX trechos_por_missao ON trechos(missao_id);

-- Cofres do Obsidian. A senha não fica em lugar nenhum daqui.
CREATE TABLE cofres (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    -- Sem sala, o cofre continua existindo.
    projeto_id INTEGER UNIQUE REFERENCES projetos(id) ON DELETE SET NULL,
    nome       TEXT NOT NULL,
    -- A senha está na carteira do sistema.
    lembrada   INTEGER NOT NULL DEFAULT 0 CHECK (lembrada IN (0, 1)),
    criado_em  TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;
-- Missões que já viraram nota.
CREATE TABLE cofre_entregas (
    cofre_id  INTEGER NOT NULL REFERENCES cofres(id) ON DELETE CASCADE,
    missao_id INTEGER NOT NULL REFERENCES missoes(id) ON DELETE CASCADE,
    PRIMARY KEY (cofre_id, missao_id)
) STRICT, WITHOUT ROWID;
-- O que já foi igualado entre a memória e as notas.
CREATE TABLE cofre_notas (
    cofre_id   INTEGER NOT NULL REFERENCES cofres(id) ON DELETE CASCADE,
    memoria_id INTEGER NOT NULL,
    arquivo    TEXT NOT NULL,
    texto      TEXT NOT NULL,
    PRIMARY KEY (cofre_id, memoria_id)
) STRICT, WITHOUT ROWID;
