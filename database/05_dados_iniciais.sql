-- TROQUE os dados de exemplo pelos dados reais.

-- Administrador inativo até você gravar um hash de senha verdadeiro
INSERT INTO administrador (nome, email, senha_hash, ativo)
VALUES ('Administrador', 'admin@exemplo.com', 'TROCAR_PELO_HASH', FALSE);

INSERT INTO papelaria (nome_fantasia, razao_social, cnpj, telefone, email,
                       endereco, cidade, estado, id_administrador)
VALUES ('Minha Papelaria', 'Minha Papelaria LTDA', '00.000.000/0000-00',
        '(00) 00000-0000', 'contato@exemplo.com', 'Rua Exemplo, 100',
        'Sua Cidade', 'SP', 1);

-- Imagens do carrossel: coloque seus arquivos na pasta do site
-- (ex.: img/carrossel/) e ajuste os caminhos abaixo.
INSERT INTO carrossel_imagens (titulo, imagem_url, texto_alternativo, ordem) VALUES
    ('Banner 1', '/img/carrossel/banner1.jpg', 'Descrição da imagem 1', 1),
    ('Banner 2', '/img/carrossel/banner2.jpg', 'Descrição da imagem 2', 2),
    ('Banner 3', '/img/carrossel/banner3.jpg', 'Descrição da imagem 3', 3);

INSERT INTO produtos (nome, descricao, preco, quantidade_estoque, estoque_minimo, imagem_url) VALUES
    ('Caderno universitário', '10 matérias, capa dura', 24.90, 50, 10, '/img/produtos/caderno.jpg'),
    ('Caneta azul',           'Esferográfica 1.0 mm',    2.50, 200, 30, '/img/produtos/caneta.jpg'),
    ('Lápis preto',           'Grafite HB',              1.50, 150, 30, '/img/produtos/lapis.jpg');

INSERT INTO servicos (nome, descricao, preco) VALUES
    ('Impressão P&B', 'Por página A4', 0.50),
    ('Encadernação',  'Espiral, até 100 folhas', 8.00);
