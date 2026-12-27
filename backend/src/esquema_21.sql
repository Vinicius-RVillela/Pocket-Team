-- Pedido de um agente gratuito que parou num limite: a conversa até ali e quando tentar de novo.
CREATE TABLE retomadas (
    execucao_id INTEGER PRIMARY KEY REFERENCES execucoes(id) ON DELETE CASCADE,
    -- A conversa em JSON, com o que já foi feito, para não repetir.
    conversa    TEXT NOT NULL,
    -- Segundos desde 1970.
    nao_antes   INTEGER NOT NULL,
    tentativas  INTEGER NOT NULL DEFAULT 1
) STRICT;
-- Uso do limite de 5 horas, de 0 a 1, no começo e no fim da missão, para prever a próxima.
ALTER TABLE missoes ADD COLUMN gasto_antes REAL;
ALTER TABLE missoes ADD COLUMN gasto_depois REAL;
