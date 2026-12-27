-- Missões da fila que só começam no horário da noite.
ALTER TABLE fila_missoes ADD COLUMN noite INTEGER NOT NULL DEFAULT 0 CHECK (noite IN (0, 1));
ALTER TABLE missoes ADD COLUMN noturna INTEGER NOT NULL DEFAULT 0 CHECK (noturna IN (0, 1));
-- Hora do relógio deste computador.
ALTER TABLE ajustes ADD COLUMN noite_de TEXT NOT NULL DEFAULT '23:00';
ALTER TABLE ajustes ADD COLUMN noite_ate TEXT NOT NULL DEFAULT '07:00';
-- Até quando o usuário já viu o que ficou pronto de noite.
ALTER TABLE ajustes ADD COLUMN noite_vista TEXT NOT NULL DEFAULT '';

-- Jeito de escrever do usuário, tirado de textos dele.
CREATE TABLE estilos (
    id        INTEGER PRIMARY KEY AUTOINCREMENT,
    nome      TEXT NOT NULL,
    -- O que ele mesmo disse sobre o jeito dele.
    regras    TEXT NOT NULL DEFAULT '',
    criado_em TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;
CREATE TABLE estilo_textos (
    id        INTEGER PRIMARY KEY AUTOINCREMENT,
    estilo_id INTEGER NOT NULL REFERENCES estilos(id) ON DELETE CASCADE,
    nome      TEXT NOT NULL,
    texto     TEXT NOT NULL
) STRICT;
CREATE INDEX estilo_textos_por_estilo ON estilo_textos(estilo_id);
ALTER TABLE agentes ADD COLUMN estilo_id INTEGER REFERENCES estilos(id) ON DELETE SET NULL;
