// Serve o site (pasta public) e faz a ponte com o PostgreSQL.
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const { Pool } = require('pg');

const PORTA = process.env.PORT || 3000;
const PUBLICO = path.join(__dirname, 'public');
const pool = new Pool({ connectionString: process.env.DATABASE_URL });
pool.on('error', (e) => console.error('Erro no banco:', e.message));

const TIPOS = {
  '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg',
  '.png': 'image/png', '.webp': 'image/webp', '.svg': 'image/svg+xml', '.ico': 'image/x-icon',
};

// Limite simples contra cliques repetidos: 10 pedidos por minuto por IP
const acessos = new Map();
setInterval(() => acessos.clear(), 60000).unref();
const excedeu = (ip) => {
  const n = (acessos.get(ip) || 0) + 1;
  acessos.set(ip, n);
  return n > 10;
};

const json = (res, status, corpo) => {
  res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
  res.end(JSON.stringify(corpo));
};

async function listarItens() {
  const [produtos, servicos] = await Promise.all([
    pool.query('SELECT * FROM vw_produtos_site'),
    pool.query('SELECT * FROM vw_servicos_site'),
  ]);
  const item = (r, tipo) => ({
    id: tipo === 'produto' ? r.id_produto : r.id_servico,
    tipo,
    nome: r.nome,
    descricao: r.descricao || '',
    categoria: r.categoria,
    preco: r.preco == null ? null : Number(r.preco),
    estoque: tipo === 'produto' ? r.quantidade_estoque : null,
    imagem: r.imagem_url || '',
  });
  return [
    ...produtos.rows.map((r) => item(r, 'produto')),
    ...servicos.rows.map((r) => item(r, 'servico')),
  ];
}

function lerCorpo(req) {
  return new Promise((ok, falha) => {
    let texto = '';
    req.on('data', (parte) => {
      texto += parte;
      if (texto.length > 5000) { req.destroy(); falha(new Error('Corpo grande demais')); }
    });
    req.on('end', () => ok(texto));
    req.on('error', falha);
  });
}

async function criarPedido(req, res) {
  // O cabeçalho próprio impede que outros sites enviem pedidos
  if (req.headers['x-requested-with'] !== 'site') return json(res, 403, { erro: 'Acesso negado' });
  if (excedeu(req.socket.remoteAddress)) return json(res, 429, { erro: 'Muitas tentativas. Aguarde um minuto.' });

  let d;
  try { d = JSON.parse(await lerCorpo(req)); } catch { d = null; }
  const inteiro = (n) => Number.isInteger(n) && n > 0 && n < 1e9;
  const texto = (t) => typeof t === 'string' && t.trim() !== '';
  if (!d || !inteiro(d.id) || !inteiro(d.quantidade) || !texto(d.nome) || !texto(d.telefone)) {
    return json(res, 400, { erro: 'Preencha todos os campos corretamente.' });
  }

  try {
    const { rows } = await pool.query(
      'SELECT fazer_pedido_site($1, $2, $3, $4, $5, $6) AS pedido',
      [d.tipo, d.id, d.quantidade, d.nome.trim(), d.telefone.trim(), d.pagamento]
    );
    return json(res, 201, { pedido: rows[0].pedido });
  } catch (e) {
    // P0001: regras do banco (ex.: estoque insuficiente)
    if (e.code === 'P0001') {
      const erro = e.message.startsWith('Estoque insuficiente') ? 'Estoque insuficiente para essa quantidade.' : e.message;
      return json(res, 409, { erro });
    }
    if (e.code === '23514' || e.code === '22001') return json(res, 400, { erro: 'Dados inválidos.' });
    throw e;
  }
}

function servirArquivo(res, caminho) {
  const arquivo = path.join(PUBLICO, caminho === '/' ? 'index.html' : caminho);
  if (!arquivo.startsWith(PUBLICO + path.sep)) return json(res, 403, { erro: 'Acesso negado' });
  fs.readFile(arquivo, (erro, dados) => {
    if (erro) return json(res, 404, { erro: 'Não encontrado' });
    res.writeHead(200, { 'Content-Type': TIPOS[path.extname(arquivo).toLowerCase()] || 'application/octet-stream' });
    res.end(dados);
  });
}

http.createServer(async (req, res) => {
  try {
    const caminho = decodeURIComponent(req.url.split('?')[0]);

    if (req.method === 'GET' && caminho === '/api/produtos') {
      return json(res, 200, await listarItens());
    }

    if (req.method === 'POST' && caminho === '/api/pedidos') {
      return await criarPedido(req, res);
    }

    if (req.method !== 'GET') return json(res, 405, { erro: 'Método não permitido' });
    servirArquivo(res, caminho);
  } catch (e) {
    console.error(e.message);
    json(res, 500, { erro: 'Erro no servidor' });
  }
}).listen(PORTA, () => console.log(`Site em http://localhost:${PORTA}`));
