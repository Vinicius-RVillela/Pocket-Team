-- Plano B: com o limite do Claude no fim, as salas abertas seguem com um agente gratuito.
ALTER TABLE ajustes ADD COLUMN plano_b INTEGER NOT NULL DEFAULT 1 CHECK (plano_b IN (0, 1));
-- 1: rodou com um gratuito no lugar do Claude. 2: precisa do Claude e espera por ele.
ALTER TABLE execucoes ADD COLUMN plano_b INTEGER NOT NULL DEFAULT 0 CHECK (plano_b IN (0, 1, 2));
