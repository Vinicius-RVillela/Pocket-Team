-- O que o usuário deu para a sala consultar, já convertido em texto.
CREATE TABLE materiais (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    projeto_id INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    tipo       TEXT NOT NULL CHECK (tipo IN ('texto', 'arquivo', 'link')),
    titulo     TEXT NOT NULL,
    -- Caminho do arquivo ou endereço. O original não é copiado nem alterado.
    origem     TEXT NOT NULL DEFAULT '',
    estado     TEXT NOT NULL DEFAULT 'lendo' CHECK (estado IN ('lendo', 'pronto', 'erro')),
    -- O que não deu para ler, em linguagem simples.
    aviso      TEXT NOT NULL DEFAULT '',
    texto      TEXT NOT NULL DEFAULT '',
    -- JPEG para os modelos que enxergam: a foto, a capa do PDF ou cenas do vídeo.
    imagem     BLOB,
    criado_em  TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
) STRICT;
CREATE INDEX materiais_por_projeto ON materiais(projeto_id);

-- Cores e formas escolhidas na janela. O back-end só guarda.
ALTER TABLE projetos ADD COLUMN aparencia TEXT NOT NULL DEFAULT '{}';
ALTER TABLE agentes ADD COLUMN aparencia TEXT NOT NULL DEFAULT '{}';
