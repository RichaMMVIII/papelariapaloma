-- ============ ADMINISTRAÇÃO ============
CREATE TABLE administrador (
    id_administrador INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nome             VARCHAR(100) NOT NULL,
    email            VARCHAR(100) NOT NULL UNIQUE,
    senha_hash       VARCHAR(255) NOT NULL,  -- gerado pelo back-end (bcrypt/argon2)
    ativo            BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE papelaria (
    id_papelaria     INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nome_fantasia    VARCHAR(100) NOT NULL,
    razao_social     VARCHAR(150) NOT NULL,
    cnpj             VARCHAR(18)  NOT NULL UNIQUE,
    telefone         VARCHAR(20),
    email            VARCHAR(100),
    endereco         TEXT,
    cidade           VARCHAR(100),
    estado           CHAR(2),
    ativo            BOOLEAN NOT NULL DEFAULT TRUE,
    id_administrador INT NOT NULL REFERENCES administrador (id_administrador)
);

-- ============ CATÁLOGO E ESTOQUE ============
CREATE TABLE produtos (
    id_produto         INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nome               VARCHAR(100)  NOT NULL,
    descricao          TEXT,
    preco              DECIMAL(10,2) NOT NULL CHECK (preco >= 0),
    quantidade_estoque INT NOT NULL DEFAULT 0 CHECK (quantidade_estoque >= 0),
    estoque_minimo     INT NOT NULL DEFAULT 5 CHECK (estoque_minimo >= 0),
    imagem_url         VARCHAR(500),
    ativo              BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE servicos (
    id_servico INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nome       VARCHAR(100)  NOT NULL,
    descricao  TEXT,
    preco      DECIMAL(10,2) NOT NULL CHECK (preco >= 0),
    ativo      BOOLEAN NOT NULL DEFAULT TRUE
);

-- ============ VENDAS / PEDIDOS ============
CREATE TABLE vendas (
    id_venda        INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    data_venda      TIMESTAMPTZ   NOT NULL DEFAULT now(),
    valor_total     DECIMAL(10,2) NOT NULL DEFAULT 0 CHECK (valor_total >= 0),
    status          VARCHAR(20)   NOT NULL DEFAULT 'pendente'
                    CHECK (status IN ('pendente','confirmado','concluido','cancelado')),
    forma_pagamento VARCHAR(30)   NOT NULL
                    CHECK (forma_pagamento IN ('pix','dinheiro','cartao_credito','cartao_debito')),
    id_papelaria    INT NOT NULL REFERENCES papelaria (id_papelaria),
    -- Dados preenchidos no formulário do site
    nome_cliente     VARCHAR(100) NOT NULL CHECK (btrim(nome_cliente) <> ''),
    telefone_cliente VARCHAR(20)  NOT NULL CHECK (btrim(telefone_cliente) <> ''),
    email_cliente    VARCHAR(100),
    observacoes      TEXT
);

-- Relação N:N "contém" (venda x produto)
CREATE TABLE venda_produtos (
    id_venda       INT NOT NULL REFERENCES vendas (id_venda) ON DELETE CASCADE,
    id_produto     INT NOT NULL REFERENCES produtos (id_produto),
    quantidade     INT NOT NULL CHECK (quantidade > 0),
    preco_unitario DECIMAL(10,2) NOT NULL CHECK (preco_unitario >= 0),
    PRIMARY KEY (id_venda, id_produto)
);

-- Relação N:N "contém" (venda x serviço)
CREATE TABLE venda_servicos (
    id_venda       INT NOT NULL REFERENCES vendas (id_venda) ON DELETE CASCADE,
    id_servico     INT NOT NULL REFERENCES servicos (id_servico),
    quantidade     INT NOT NULL CHECK (quantidade > 0),
    preco_unitario DECIMAL(10,2) NOT NULL CHECK (preco_unitario >= 0),
    PRIMARY KEY (id_venda, id_servico)
);

CREATE TABLE movimentacoes_estoque (
    id_movimentacao INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_produto      INT NOT NULL REFERENCES produtos (id_produto),
    tipo            VARCHAR(10) NOT NULL CHECK (tipo IN ('entrada','saida')),
    quantidade      INT NOT NULL CHECK (quantidade > 0),
    estoque_final   INT NOT NULL,
    id_venda        INT REFERENCES vendas (id_venda) ON DELETE SET NULL,
    data_movimento  TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============ FRONT-END ============
-- Guarda apenas o caminho da imagem; o arquivo fica na pasta do site.
CREATE TABLE carrossel_imagens (
    id_imagem         INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    titulo            VARCHAR(100),
    imagem_url        VARCHAR(500) NOT NULL,
    texto_alternativo VARCHAR(200) NOT NULL,
    link_destino      VARCHAR(500),
    ordem             INT NOT NULL DEFAULT 0,
    ativo             BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE INDEX idx_vendas_status         ON vendas (status, data_venda);
CREATE INDEX idx_vendas_papelaria      ON vendas (id_papelaria);
CREATE INDEX idx_movimentacoes_produto ON movimentacoes_estoque (id_produto, data_movimento);
