-- Passar o trabalho com resumo: quem estava escreve, e o colega recebe quando fica pronto.
CREATE TABLE passagens (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    projeto_id  INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    mensagem_id INTEGER NOT NULL REFERENCES mensagens(id) ON DELETE CASCADE,
    -- O pedido do resumo.
    execucao_id INTEGER REFERENCES execucoes(id) ON DELETE SET NULL,
    para        INTEGER REFERENCES agentes(id) ON DELETE SET NULL,
    de_nome     TEXT NOT NULL,
    para_nome   TEXT NOT NULL,
    recado      TEXT NOT NULL DEFAULT '',
    resumo      TEXT NOT NULL DEFAULT '',
    estado      TEXT NOT NULL DEFAULT 'resumindo' CHECK (estado IN ('resumindo', 'passada', 'parada', 'falhou')),
    motivo      TEXT NOT NULL DEFAULT '',
    criada_em   TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;
CREATE INDEX passagens_por_execucao ON passagens(execucao_id);
CREATE INDEX passagens_por_projeto ON passagens(projeto_id, id);
CREATE INDEX passagens_por_mensagem ON passagens(mensagem_id);
CREATE INDEX passagens_por_agente ON passagens(para);

-- Vazio nas notas de antes, que só diziam se ele gostou.
ALTER TABLE notas ADD COLUMN estrelas INTEGER CHECK (estrelas BETWEEN 1 AND 5);

-- A nota de uma resposta é de quem a escreveu.
CREATE TABLE estrelas (
    mensagem_id INTEGER PRIMARY KEY REFERENCES mensagens(id) ON DELETE CASCADE,
    projeto_id  INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    agente_id   INTEGER NOT NULL REFERENCES agentes(id) ON DELETE CASCADE,
    estrelas    INTEGER NOT NULL CHECK (estrelas BETWEEN 1 AND 5),
    texto       TEXT NOT NULL DEFAULT '',
    criada_em   TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;
CREATE INDEX estrelas_por_agente ON estrelas(agente_id, criada_em);
CREATE INDEX estrelas_por_projeto ON estrelas(projeto_id);

-- O gosto do usuário, em regras curtas. As que ele escreveu ou corrigiu, aprender não troca.
CREATE TABLE gostos (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    agente_id  INTEGER NOT NULL REFERENCES agentes(id) ON DELETE CASCADE,
    texto      TEXT NOT NULL,
    do_usuario INTEGER NOT NULL DEFAULT 0 CHECK (do_usuario IN (0, 1))
) STRICT;
CREATE INDEX gostos_por_agente ON gostos(agente_id, id);
-- Até qual nota ele já aprendeu.
ALTER TABLE agentes ADD COLUMN aprendeu_em TEXT NOT NULL DEFAULT '';

CREATE TABLE decisoes (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    projeto_id  INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    agente_id   INTEGER REFERENCES agentes(id) ON DELETE SET NULL,
    -- 1 quando o usuário escreveu ou corrigiu: os agentes não podem mais trocar.
    do_usuario  INTEGER NOT NULL DEFAULT 0 CHECK (do_usuario IN (0, 1)),
    decisao     TEXT NOT NULL,
    motivo      TEXT NOT NULL,
    descartado  TEXT NOT NULL DEFAULT '',
    assunto     TEXT NOT NULL DEFAULT '',
    valendo     INTEGER NOT NULL DEFAULT 1 CHECK (valendo IN (0, 1)),
    trocada_por INTEGER REFERENCES decisoes(id) ON DELETE SET NULL,
    criada_em   TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;
CREATE INDEX decisoes_por_projeto ON decisoes(projeto_id, id);
CREATE INDEX decisoes_por_agente ON decisoes(agente_id);
CREATE INDEX decisoes_por_troca ON decisoes(trocada_por);
-- O que o programa escreveu no cofre: se o arquivo está diferente, o usuário mexeu nele.
CREATE TABLE cofre_decisoes (
    cofre_id   INTEGER NOT NULL REFERENCES cofres(id) ON DELETE CASCADE,
    decisao_id INTEGER NOT NULL,
    arquivo    TEXT NOT NULL,
    escrito    TEXT NOT NULL,
    PRIMARY KEY (cofre_id, decisao_id)
) STRICT, WITHOUT ROWID;
