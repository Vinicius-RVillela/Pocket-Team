-- Acesso a tudo da máquina: os agentes do Claude criam, mudam e rodam sem perguntar.
ALTER TABLE ajustes ADD COLUMN acesso_total INTEGER NOT NULL DEFAULT 0;
-- O que "Salvar e sair" pausou, para a pessoa retomar com "voltei".
CREATE TABLE salvos (
    id          INTEGER PRIMARY KEY,
    projeto_id  INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    missao_id   INTEGER UNIQUE REFERENCES missoes(id) ON DELETE CASCADE,
    execucao_id INTEGER UNIQUE REFERENCES execucoes(id) ON DELETE CASCADE
) STRICT;
