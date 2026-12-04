-- Executa todos os arquivos na ordem correta.
-- 1) Crie o banco:   createdb -U postgres papelaria
-- 2) Nesta pasta:    psql -U postgres -d papelaria -f 00_executar_tudo.sql

\set ON_ERROR_STOP on
\encoding UTF8

BEGIN;
\ir 01_tabelas.sql
\ir 02_funcoes_triggers.sql
\ir 03_views.sql
\ir 04_permissoes.sql
\ir 05_dados_iniciais.sql
\ir 06_estoque_site.sql
COMMIT;
