-- ============ VALOR TOTAL DA VENDA ============
CREATE FUNCTION fn_atualizar_total() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    v_id INT;
BEGIN
    IF TG_OP = 'DELETE' THEN v_id := OLD.id_venda; ELSE v_id := NEW.id_venda; END IF;

    UPDATE vendas SET valor_total =
          COALESCE((SELECT SUM(quantidade * preco_unitario) FROM venda_produtos WHERE id_venda = v_id), 0)
        + COALESCE((SELECT SUM(quantidade * preco_unitario) FROM venda_servicos WHERE id_venda = v_id), 0)
    WHERE id_venda = v_id;
    RETURN NULL;
END $$;

CREATE TRIGGER trg_total_produtos AFTER INSERT OR UPDATE OR DELETE ON venda_produtos
    FOR EACH ROW EXECUTE FUNCTION fn_atualizar_total();
CREATE TRIGGER trg_total_servicos AFTER INSERT OR UPDATE OR DELETE ON venda_servicos
    FOR EACH ROW EXECUTE FUNCTION fn_atualizar_total();

-- ============ ITENS SÓ MUDAM EM PEDIDO PENDENTE ============
CREATE FUNCTION fn_proteger_itens() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    v_id     INT;
    v_status VARCHAR(20);
BEGIN
    IF TG_OP = 'UPDATE' AND NEW.id_venda <> OLD.id_venda THEN
        RAISE EXCEPTION 'Não é permitido mover um item para outro pedido';
    END IF;
    IF TG_OP = 'DELETE' THEN v_id := OLD.id_venda; ELSE v_id := NEW.id_venda; END IF;

    SELECT status INTO v_status FROM vendas WHERE id_venda = v_id FOR UPDATE;
    IF v_status <> 'pendente' THEN
        RAISE EXCEPTION 'Os itens do pedido % não podem ser alterados (status: %)', v_id, v_status;
    END IF;

    IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_proteger_produtos BEFORE INSERT OR UPDATE OR DELETE ON venda_produtos
    FOR EACH ROW EXECUTE FUNCTION fn_proteger_itens();
CREATE TRIGGER trg_proteger_servicos BEFORE INSERT OR UPDATE OR DELETE ON venda_servicos
    FOR EACH ROW EXECUTE FUNCTION fn_proteger_itens();

-- ============ STATUS DO PEDIDO x ESTOQUE ============
-- pendente -> confirmado : baixa o estoque
-- confirmado -> cancelado: devolve o estoque
CREATE FUNCTION fn_mudar_status() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    item RECORD;
BEGIN
    IF NOT ((OLD.status = 'pendente'   AND NEW.status IN ('confirmado','cancelado'))
         OR (OLD.status = 'confirmado' AND NEW.status IN ('concluido','cancelado'))) THEN
        RAISE EXCEPTION 'Mudança de status inválida: % -> %', OLD.status, NEW.status;
    END IF;

    PERFORM set_config('app.id_venda', NEW.id_venda::text, true);

    IF NEW.status = 'confirmado' THEN
        FOR item IN SELECT id_produto, quantidade FROM venda_produtos
                    WHERE id_venda = NEW.id_venda ORDER BY id_produto LOOP
            UPDATE produtos SET quantidade_estoque = quantidade_estoque - item.quantidade
            WHERE id_produto = item.id_produto AND quantidade_estoque >= item.quantidade;
            IF NOT FOUND THEN
                RAISE EXCEPTION 'Estoque insuficiente para o produto %', item.id_produto;
            END IF;
        END LOOP;
    ELSIF OLD.status = 'confirmado' AND NEW.status = 'cancelado' THEN
        FOR item IN SELECT id_produto, quantidade FROM venda_produtos
                    WHERE id_venda = NEW.id_venda ORDER BY id_produto LOOP
            UPDATE produtos SET quantidade_estoque = quantidade_estoque + item.quantidade
            WHERE id_produto = item.id_produto;
        END LOOP;
    END IF;

    PERFORM set_config('app.id_venda', '', true);
    RETURN NEW;
END $$;

CREATE TRIGGER trg_mudar_status BEFORE UPDATE OF status ON vendas
    FOR EACH ROW WHEN (OLD.status IS DISTINCT FROM NEW.status)
    EXECUTE FUNCTION fn_mudar_status();

-- Pedidos confirmados/concluídos não podem ser apagados (histórico e estoque)
CREATE FUNCTION fn_proteger_venda() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF OLD.status IN ('confirmado','concluido') THEN
        RAISE EXCEPTION 'Pedido % não pode ser apagado (status: %)', OLD.id_venda, OLD.status;
    END IF;
    RETURN OLD;
END $$;

CREATE TRIGGER trg_proteger_venda BEFORE DELETE ON vendas
    FOR EACH ROW EXECUTE FUNCTION fn_proteger_venda();

-- ============ HISTÓRICO DE ESTOQUE ============
CREATE FUNCTION fn_registrar_movimentacao() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    v_diferenca INT;
BEGIN
    IF TG_OP = 'INSERT' THEN
        v_diferenca := NEW.quantidade_estoque;
    ELSE
        v_diferenca := NEW.quantidade_estoque - OLD.quantidade_estoque;
    END IF;

    IF v_diferenca <> 0 THEN
        INSERT INTO movimentacoes_estoque (id_produto, tipo, quantidade, estoque_final, id_venda)
        VALUES (NEW.id_produto,
                CASE WHEN v_diferenca > 0 THEN 'entrada' ELSE 'saida' END,
                abs(v_diferenca),
                NEW.quantidade_estoque,
                NULLIF(current_setting('app.id_venda', true), '')::INT);
    END IF;
    RETURN NULL;
END $$;

CREATE TRIGGER trg_movimentacao AFTER INSERT OR UPDATE OF quantidade_estoque ON produtos
    FOR EACH ROW EXECUTE FUNCTION fn_registrar_movimentacao();

-- ============ FUNÇÃO CHAMADA PELO FORMULÁRIO DO SITE ============
-- Recebe o pedido em JSON e devolve o número do pedido.
-- Os preços vêm sempre do banco, nunca do navegador.
CREATE FUNCTION criar_pedido(p_pedido JSONB) RETURNS INT
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
    v_id_venda  INT;
    v_papelaria INT := (p_pedido->>'id_papelaria')::INT;
    v_produtos  JSONB := COALESCE(p_pedido->'produtos', '[]'::jsonb);
    v_servicos  JSONB := COALESCE(p_pedido->'servicos', '[]'::jsonb);
    item        RECORD;
    v_preco     DECIMAL(10,2);
    v_estoque   INT;
BEGIN
    IF jsonb_array_length(v_produtos) + jsonb_array_length(v_servicos) = 0 THEN
        RAISE EXCEPTION 'O pedido precisa ter ao menos um item';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM papelaria WHERE id_papelaria = v_papelaria AND ativo) THEN
        RAISE EXCEPTION 'Papelaria inválida';
    END IF;

    INSERT INTO vendas (id_papelaria, forma_pagamento, nome_cliente,
                        telefone_cliente, email_cliente, observacoes)
    VALUES (v_papelaria,
            p_pedido->>'forma_pagamento',
            p_pedido->>'nome_cliente',
            p_pedido->>'telefone_cliente',
            NULLIF(p_pedido->>'email_cliente', ''),
            NULLIF(p_pedido->>'observacoes', ''))
    RETURNING id_venda INTO v_id_venda;

    -- Produtos (itens repetidos são somados)
    FOR item IN
        SELECT x.id_produto AS id, SUM(x.quantidade)::INT AS qtd, MIN(x.quantidade) AS menor
        FROM jsonb_to_recordset(v_produtos) AS x(id_produto INT, quantidade INT)
        GROUP BY x.id_produto
    LOOP
        IF item.menor IS NULL OR item.menor <= 0 THEN
            RAISE EXCEPTION 'Quantidade inválida';
        END IF;

        SELECT preco, quantidade_estoque INTO v_preco, v_estoque
        FROM produtos WHERE id_produto = item.id AND ativo;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Produto % indisponível', item.id;
        END IF;
        IF v_estoque < item.qtd THEN
            RAISE EXCEPTION 'Estoque insuficiente para o produto %', item.id;
        END IF;

        INSERT INTO venda_produtos VALUES (v_id_venda, item.id, item.qtd, v_preco);
    END LOOP;

    -- Serviços
    FOR item IN
        SELECT x.id_servico AS id, SUM(x.quantidade)::INT AS qtd, MIN(x.quantidade) AS menor
        FROM jsonb_to_recordset(v_servicos) AS x(id_servico INT, quantidade INT)
        GROUP BY x.id_servico
    LOOP
        IF item.menor IS NULL OR item.menor <= 0 THEN
            RAISE EXCEPTION 'Quantidade inválida';
        END IF;

        SELECT preco INTO v_preco FROM servicos WHERE id_servico = item.id AND ativo;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Serviço % indisponível', item.id;
        END IF;

        INSERT INTO venda_servicos VALUES (v_id_venda, item.id, item.qtd, v_preco);
    END LOOP;

    RETURN v_id_venda;
END $$;
