-- O que o detetive examinou. Quem está 'examinando' ainda espera a vez.
CREATE TABLE casos (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    nome        TEXT NOT NULL,
    caminho     TEXT NOT NULL,
    tamanho     INTEGER NOT NULL DEFAULT 0,
    -- Disco, número, tamanho e hora: diz se ainda é o mesmo arquivo na hora de agir.
    marca       TEXT NOT NULL DEFAULT '',
    veredito    TEXT NOT NULL DEFAULT 'examinando'
        CHECK (veredito IN ('examinando', 'limpo', 'suspeito', 'perigoso', 'sem_exame')),
    ameaca      TEXT NOT NULL DEFAULT '',
    motivos     TEXT NOT NULL DEFAULT '[]',
    -- '' (nada feito), 'lixeira', 'liberado', 'falhou' ou 'mudou'.
    destino     TEXT NOT NULL DEFAULT '',
    -- O programa decidiu sozinho.
    sozinho     INTEGER NOT NULL DEFAULT 0 CHECK (sozinho IN (0, 1)),
    material_id INTEGER REFERENCES materiais(id) ON DELETE SET NULL,
    projeto_id  INTEGER REFERENCES projetos(id) ON DELETE SET NULL,
    criado_em   TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    decidido_em TEXT
) STRICT;
CREATE INDEX casos_por_material ON casos(material_id);

-- O detetive manda para a lixeira sem perguntar o que o antivírus confirmou.
ALTER TABLE ajustes ADD COLUMN detetive_sozinho INTEGER NOT NULL DEFAULT 1 CHECK (detetive_sozinho IN (0, 1));

-- O que este programa pôs na lixeira do sistema.
CREATE TABLE lixeira (
    id        INTEGER PRIMARY KEY AUTOINCREMENT,
    nome      TEXT NOT NULL,
    caminho   TEXT NOT NULL,
    quem      TEXT NOT NULL DEFAULT 'voce' CHECK (quem IN ('voce', 'detetive')),
    voltou    INTEGER NOT NULL DEFAULT 0 CHECK (voltou IN (0, 1)),
    criado_em TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;

-- Arquivo morto: fora da estante, mas ainda na busca.
ALTER TABLE arquivos ADD COLUMN arquivado_em TEXT;
ALTER TABLE missoes ADD COLUMN arquivada_em TEXT;

-- Conversas que não aparecem na lista de ninguém.
ALTER TABLE sessoes ADD COLUMN oculta INTEGER NOT NULL DEFAULT 0 CHECK (oculta IN (0, 1));

-- Pedidos avulsos, sem ferramentas: o texto copiado e o parecer do detetive.
CREATE TABLE avulsos (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    projeto_id  INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    execucao_id INTEGER REFERENCES execucoes(id) ON DELETE SET NULL,
    agente      TEXT NOT NULL DEFAULT '',
    caso_id     INTEGER REFERENCES casos(id) ON DELETE CASCADE,
    acao        TEXT NOT NULL,
    origem      TEXT NOT NULL,
    estado      TEXT NOT NULL DEFAULT 'fazendo' CHECK (estado IN ('fazendo', 'pronto', 'falhou')),
    resultado   TEXT NOT NULL DEFAULT '',
    criado_em   TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;
CREATE INDEX avulsos_por_execucao ON avulsos(execucao_id);
CREATE INDEX avulsos_por_projeto ON avulsos(projeto_id, id);
