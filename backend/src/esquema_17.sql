-- Cada anotação pode ter um assunto, que junta as parecidas no mapa e no Obsidian.
ALTER TABLE memorias ADD COLUMN assunto TEXT NOT NULL DEFAULT '';
ALTER TABLE cofre_notas ADD COLUMN assunto TEXT NOT NULL DEFAULT '';

-- O cofre geral vale para todas as salas. Um cofre sem sala e sem isto é de uma sala excluída.
ALTER TABLE cofres ADD COLUMN geral INTEGER NOT NULL DEFAULT 0 CHECK (geral IN (0, 1));
ALTER TABLE cofres ADD COLUMN abre_sozinho INTEGER NOT NULL DEFAULT 0 CHECK (abre_sozinho IN (0, 1));

-- Notas do cofre que esta conversa já recebeu, para não repetir.
CREATE TABLE lembretes (
    sessao_id INTEGER NOT NULL REFERENCES sessoes(id) ON DELETE CASCADE,
    chave     TEXT NOT NULL,
    PRIMARY KEY (sessao_id, chave)
) STRICT, WITHOUT ROWID;

-- Entrevista antes da missão: nao, fazendo, esperando (o usuário) ou feita.
ALTER TABLE missoes ADD COLUMN entrevista TEXT NOT NULL DEFAULT 'nao'
    CHECK (entrevista IN ('nao', 'fazendo', 'esperando', 'feita'));
CREATE TABLE entrevistas (
    missao_id INTEGER NOT NULL REFERENCES missoes(id) ON DELETE CASCADE,
    ordem     INTEGER NOT NULL,
    pergunta  TEXT NOT NULL,
    opcoes    TEXT NOT NULL DEFAULT '[]',
    resposta  TEXT NOT NULL DEFAULT '',
    PRIMARY KEY (missao_id, ordem)
) STRICT, WITHOUT ROWID;

-- Tempestade de ideias: um tema no quadro branco, com as ideias coladas nele.
CREATE TABLE tempestades (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    projeto_id INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    tema       TEXT NOT NULL,
    criada_em  TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;
CREATE INDEX tempestades_por_projeto ON tempestades(projeto_id, id);
CREATE TABLE ideias (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    tempestade_id INTEGER NOT NULL REFERENCES tempestades(id) ON DELETE CASCADE,
    -- Sem agente e sem nome, a ideia é do usuário.
    agente_id     INTEGER REFERENCES agentes(id) ON DELETE SET NULL,
    autor         TEXT NOT NULL DEFAULT '',
    titulo        TEXT NOT NULL,
    detalhe       TEXT NOT NULL DEFAULT '',
    votos         INTEGER NOT NULL DEFAULT 0 CHECK (votos BETWEEN 0 AND 3)
) STRICT;
CREATE INDEX ideias_por_tempestade ON ideias(tempestade_id, id);
ALTER TABLE missoes ADD COLUMN tempestade_id INTEGER REFERENCES tempestades(id) ON DELETE CASCADE;

-- Campeonato de pebolim. O nome fica, mesmo que a pessoa saia da sala.
CREATE TABLE partidas (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    projeto_id  INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    vencedor_id INTEGER REFERENCES agentes(id) ON DELETE SET NULL,
    perdedor_id INTEGER REFERENCES agentes(id) ON DELETE SET NULL,
    vencedor    TEXT NOT NULL,
    perdedor    TEXT NOT NULL,
    gols        INTEGER NOT NULL,
    sofridos    INTEGER NOT NULL,
    jogada_em   TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;
CREATE INDEX partidas_por_projeto ON partidas(projeto_id, jogada_em);

-- A cidade que o usuário escreveu, para o tempo na janela. Vazia: ninguém consulta nada.
ALTER TABLE ajustes ADD COLUMN clima_cidade TEXT NOT NULL DEFAULT '';
ALTER TABLE ajustes ADD COLUMN clima_lat REAL NOT NULL DEFAULT 0;
ALTER TABLE ajustes ADD COLUMN clima_lon REAL NOT NULL DEFAULT 0;
