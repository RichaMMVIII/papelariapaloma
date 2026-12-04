-- O site NÃO deve se conectar como "postgres".
-- Este papel só lê o catálogo e cria pedidos.
-- Depois da instalação, crie o usuário do back-end (com a sua senha):
--   CREATE ROLE app_papelaria LOGIN PASSWORD 'sua_senha_forte' IN ROLE site_web;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'site_web') THEN
        CREATE ROLE site_web NOLOGIN;
    END IF;
END $$;

GRANT USAGE ON SCHEMA public TO site_web;
GRANT SELECT ON vw_carrossel, vw_produtos_site, vw_servicos_site, vw_papelaria_site TO site_web;

REVOKE EXECUTE ON FUNCTION criar_pedido(JSONB) FROM PUBLIC;
GRANT  EXECUTE ON FUNCTION criar_pedido(JSONB) TO site_web;
