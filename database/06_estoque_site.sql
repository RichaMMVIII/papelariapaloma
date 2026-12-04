-- Liga o estoque do banco ao site. Pode ser executado mais de uma vez.
-- Banco já instalado:  psql -U postgres -d papelaria -1 -f 06_estoque_site.sql

ALTER TABLE produtos ADD COLUMN IF NOT EXISTS categoria  VARCHAR(20);
ALTER TABLE servicos ADD COLUMN IF NOT EXISTS categoria  VARCHAR(20) NOT NULL DEFAULT 'servicos';
ALTER TABLE servicos ADD COLUMN IF NOT EXISTS imagem_url VARCHAR(500);
ALTER TABLE servicos ALTER COLUMN preco DROP NOT NULL;  -- NULL = "Sob consulta"

-- Desativa somente os itens de exemplo da primeira versão
UPDATE produtos SET ativo = FALSE
WHERE imagem_url IN ('/img/produtos/caderno.jpg','/img/produtos/caneta.jpg','/img/produtos/lapis.jpg');
UPDATE servicos SET ativo = FALSE
WHERE imagem_url IS NULL AND (nome, preco) IN (('Impressão P&B', 0.50), ('Encadernação', 8.00));

-- Produtos do site. AS QUANTIDADES SÃO DE EXEMPLO: ajuste para o estoque real.
INSERT INTO produtos (nome, categoria, preco, quantidade_estoque, descricao, imagem_url)
SELECT v.* FROM (VALUES
    ('Caderno universitário 10 matérias', 'escolar',   24.90, 20, 'Capa dura, 200 folhas, papel pautado.',      'assets/caderno.jpg'),
    ('Estojo escolar duplo',              'escolar',   32.50, 15, 'Dois compartimentos e zíper reforçado.',     'assets/estojo.jpg'),
    ('Lápis de cor 24 cores',             'escolar',   18.90, 30, 'Caixa com cores vivas e ponta resistente.',  'assets/lapis24.jpg'),
    ('Tecido algodão estampado',          'tecidos',   39.90, 25, 'Venda por metro. Várias estampas.',          'assets/tecidoalgodao.jpg'),
    ('Cetim liso',                        'tecidos',   29.90,  0, 'Venda por metro. Outras cores sob encomenda.', 'assets/cetimliso.jpg'),
    ('Cartão para presente',              'presentes',  7.50, 40, 'Modelos para aniversário e datas especiais.', 'assets/cartaopresente.jpg'),
    ('Papel de embrulho',                 'presentes', 12.00, 35, 'Folha decorada, pacote com 5 unidades.',     'assets/embrulho.jpg'),
    ('Kit presente com laço',             'presentes', 45.00,  0, 'Caixa, fita e laço. Montagem sob encomenda.', 'assets/presente.jpg')
) AS v(nome, categoria, preco, qtd, descricao, imagem)
WHERE NOT EXISTS (SELECT 1 FROM produtos p WHERE p.nome = v.nome);

INSERT INTO servicos (nome, preco, descricao, imagem_url)
SELECT v.nome, NULL, v.descricao, v.imagem FROM (VALUES
    ('Encadernação de trabalhos', 'Espiral, wire-o ou capa dura para TCC e apostilas.',          'assets/encardenacao.jpg'),
    ('Impressão e cópias',        'Preto e branco ou colorido. Envie o arquivo pelo WhatsApp.',  'assets/impressao.jpg')
) AS v(nome, descricao, imagem)
WHERE NOT EXISTS (SELECT 1 FROM servicos s WHERE s.nome = v.nome);

-- Novas colunas entram no final das views
CREATE OR REPLACE VIEW vw_produtos_site AS
SELECT id_produto, nome, descricao, preco, imagem_url,
       quantidade_estoque > 0 AS disponivel,
       categoria, quantidade_estoque
FROM produtos
WHERE ativo
ORDER BY nome;

CREATE OR REPLACE VIEW vw_servicos_site AS
SELECT id_servico, nome, descricao, preco, categoria, imagem_url
FROM servicos
WHERE ativo
ORDER BY nome;

-- Baixa 1 unidade. Devolve o estoque restante, ou NULL se não havia o que baixar.
-- O UPDATE único impede estoque negativo mesmo com cliques simultâneos.
CREATE OR REPLACE FUNCTION baixar_estoque_whatsapp(p_id_produto INT) RETURNS INT
LANGUAGE sql SECURITY DEFINER SET search_path = public, pg_temp AS $$
    UPDATE produtos SET quantidade_estoque = quantidade_estoque - 1
    WHERE id_produto = p_id_produto AND ativo AND quantidade_estoque > 0
    RETURNING quantidade_estoque;
$$;

REVOKE EXECUTE ON FUNCTION baixar_estoque_whatsapp(INT) FROM PUBLIC;
GRANT  EXECUTE ON FUNCTION baixar_estoque_whatsapp(INT) TO site_web;
