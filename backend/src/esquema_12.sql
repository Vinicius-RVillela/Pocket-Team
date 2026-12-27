-- Quem pode pedir ajuda a quem. Só o usuário libera, e só num sentido.
CREATE TABLE ligacoes (
    de_id   INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    para_id INTEGER NOT NULL REFERENCES projetos(id) ON DELETE CASCADE,
    PRIMARY KEY (de_id, para_id),
    CHECK (de_id <> para_id)
) STRICT, WITHOUT ROWID;
CREATE INDEX ligacoes_por_para ON ligacoes(para_id);
-- Uma tarefa entregue por outra sala, e a missão que ela virou lá.
ALTER TABLE tarefas ADD COLUMN sala_id INTEGER REFERENCES projetos(id) ON DELETE SET NULL;
ALTER TABLE tarefas ADD COLUMN filha_id INTEGER REFERENCES missoes(id) ON DELETE SET NULL;
ALTER TABLE missoes ADD COLUMN mae_id INTEGER REFERENCES missoes(id) ON DELETE SET NULL;
CREATE INDEX missoes_por_mae ON missoes(mae_id);
CREATE INDEX tarefas_por_filha ON tarefas(filha_id);
CREATE INDEX tarefas_por_sala ON tarefas(sala_id);
-- Leva algo de uma sala privada: nada dela vai para modelos gratuitos.
ALTER TABLE missoes ADD COLUMN sigilo INTEGER NOT NULL DEFAULT 0 CHECK (sigilo IN (0, 1));
ALTER TABLE fila_missoes ADD COLUMN sigilo INTEGER NOT NULL DEFAULT 0 CHECK (sigilo IN (0, 1));
