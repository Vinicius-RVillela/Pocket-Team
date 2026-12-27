-- Cópia de segurança diária. Pasta vazia: ao lado dos dados do programa.
ALTER TABLE ajustes ADD COLUMN backup INTEGER NOT NULL DEFAULT 1 CHECK (backup IN (0, 1));
ALTER TABLE ajustes ADD COLUMN backup_pasta TEXT NOT NULL DEFAULT '';
ALTER TABLE ajustes ADD COLUMN backup_em TEXT;
-- O que deu errado na última vez.
ALTER TABLE ajustes ADD COLUMN backup_erro TEXT NOT NULL DEFAULT '';
