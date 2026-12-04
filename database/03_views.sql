-- ============ CONSULTAS DO SITE ============
CREATE VIEW vw_carrossel AS
SELECT id_imagem, titulo, imagem_url, texto_alternativo, link_destino, ordem
FROM carrossel_imagens
WHERE ativo
ORDER BY ordem, id_imagem;

CREATE VIEW vw_produtos_site AS
SELECT id_produto, nome, descricao, preco, imagem_url,
       quantidade_estoque > 0 AS disponivel
FROM produtos
WHERE ativo
ORDER BY nome;

CREATE VIEW vw_servicos_site AS
SELECT id_servico, nome, descricao, preco
FROM servicos
WHERE ativo
ORDER BY nome;

CREATE VIEW vw_papelaria_site AS
SELECT id_papelaria, nome_fantasia, telefone, email, endereco, cidade, estado
FROM papelaria
WHERE ativo;

-- ============ CONSULTAS DO ADMINISTRADOR ============
CREATE VIEW vw_estoque_baixo AS
SELECT id_produto, nome, quantidade_estoque, estoque_minimo
FROM produtos
WHERE ativo AND quantidade_estoque <= estoque_minimo
ORDER BY quantidade_estoque;

CREATE VIEW vw_itens_pedido AS
SELECT vp.id_venda, 'produto' AS tipo, p.nome, vp.quantidade, vp.preco_unitario,
       vp.quantidade * vp.preco_unitario AS subtotal
FROM venda_produtos vp JOIN produtos p USING (id_produto)
UNION ALL
SELECT vs.id_venda, 'servico', s.nome, vs.quantidade, vs.preco_unitario,
       vs.quantidade * vs.preco_unitario
FROM venda_servicos vs JOIN servicos s USING (id_servico);
