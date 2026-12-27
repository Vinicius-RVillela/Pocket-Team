-- O plano da missão espera o usuário aprovar antes de alguém começar.
ALTER TABLE projetos ADD COLUMN plano_antes INTEGER NOT NULL DEFAULT 0 CHECK (plano_antes IN (0, 1));
ALTER TABLE missoes ADD COLUMN plano TEXT NOT NULL DEFAULT 'nao'
    CHECK (plano IN ('nao', 'pedir', 'esperando', 'aprovado'));

-- Dúvida de um agente, que espera a resposta sem encerrar a vez.
CREATE TABLE perguntas (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    execucao_id   INTEGER NOT NULL REFERENCES execucoes(id) ON DELETE CASCADE,
    texto         TEXT NOT NULL,
    -- Lista em JSON, de zero a quatro.
    opcoes        TEXT NOT NULL DEFAULT '[]',
    estado        TEXT NOT NULL DEFAULT 'pendente' CHECK (estado IN ('pendente', 'respondida', 'expirada')),
    resposta      TEXT,
    criada_em     TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    respondida_em TEXT
) STRICT;
CREATE INDEX perguntas_por_execucao ON perguntas(execucao_id);

-- '': missão comum. 'duelo': dois agentes fazem o mesmo pedido e o usuário escolhe.
ALTER TABLE missoes ADD COLUMN forma TEXT NOT NULL DEFAULT '' CHECK (forma IN ('', 'duelo', 'seguranca', 'pesquisa'));
-- No duelo, cada um mexe só na sua cópia da pasta da sala.
ALTER TABLE tarefas ADD COLUMN copia TEXT;
ALTER TABLE tarefas ADD COLUMN escolhida INTEGER NOT NULL DEFAULT 0 CHECK (escolhida IN (0, 1));

-- Falhas de segurança achadas no projeto, por regra ou por um agente.
CREATE TABLE achados (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    projeto_id INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    -- Nome da regra, ou 'agente'.
    regra      TEXT NOT NULL,
    categoria  TEXT NOT NULL,
    gravidade  TEXT NOT NULL CHECK (gravidade IN ('alta', 'media', 'baixa')),
    arquivo    TEXT NOT NULL,
    linha      INTEGER NOT NULL,
    -- Nunca traz senha ou chave: elas são cobertas antes de guardar.
    trecho     TEXT NOT NULL DEFAULT '',
    titulo     TEXT NOT NULL,
    porque     TEXT NOT NULL,
    como       TEXT NOT NULL,
    estado     TEXT NOT NULL DEFAULT 'aberto' CHECK (estado IN ('aberto', 'ignorado', 'resolvido')),
    -- O que o agente que revisou achou: '', 'real' ou 'falso'.
    parecer    TEXT NOT NULL DEFAULT '' CHECK (parecer IN ('', 'real', 'falso')),
    motivo     TEXT NOT NULL DEFAULT '',
    criado_em  TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;
CREATE INDEX achados_por_projeto ON achados(projeto_id);
ALTER TABLE projetos ADD COLUMN seguranca_em TEXT;

-- O que abre o projeto para o usuário ver. Só ele escreve isto.
ALTER TABLE projetos ADD COLUMN rodar_comando TEXT NOT NULL DEFAULT '';

-- As páginas que o programa viu o agente achar ou abrir. Só elas podem ser citadas.
CREATE TABLE fontes (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    missao_id  INTEGER NOT NULL REFERENCES missoes(id) ON DELETE CASCADE,
    url        TEXT NOT NULL,
    titulo     TEXT NOT NULL DEFAULT '',
    aberta     INTEGER NOT NULL DEFAULT 0 CHECK (aberta IN (0, 1)),
    -- Número da citação no texto; nulo se não foi usada.
    numero     INTEGER,
    trecho     TEXT NOT NULL DEFAULT '',
    publicada  TEXT NOT NULL DEFAULT '',
    vista_em   TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    UNIQUE (missao_id, url)
) STRICT;
-- O usuário liberou a leitura da web só para esta pesquisa.
ALTER TABLE missoes ADD COLUMN web_livre INTEGER NOT NULL DEFAULT 0 CHECK (web_livre IN (0, 1));

-- Modelo automático: por que este foi o escolhido. Vazio: o agente tem modelo fixo.
ALTER TABLE execucoes ADD COLUMN escolha TEXT NOT NULL DEFAULT '';
-- O que o coordenador disse da tarefa. Vazio ou nulo: não disse.
ALTER TABLE tarefas ADD COLUMN dificuldade TEXT NOT NULL DEFAULT ''
    CHECK (dificuldade IN ('', 'facil', 'media', 'dificil'));
ALTER TABLE tarefas ADD COLUMN arquivos INTEGER CHECK (arquivos IN (0, 1));
