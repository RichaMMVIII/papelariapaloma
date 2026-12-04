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

// Limite simples contra cliques repetidos: 10 baixas por minuto por IP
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

    const baixa = caminho.match(/^\/api\/produtos\/(\d{1,9})\/baixa$/);
    if (req.method === 'POST' && baixa) {
      // O cabeçalho próprio impede que outros sites disparem a baixa
      if (req.headers['x-requested-with'] !== 'site') return json(res, 403, { erro: 'Acesso negado' });
      if (excedeu(req.socket.remoteAddress)) return json(res, 429, { erro: 'Muitas tentativas' });
      const { rows } = await pool.query('SELECT baixar_estoque_whatsapp($1) AS estoque', [Number(baixa[1])]);
      if (rows[0].estoque === null) return json(res, 409, { erro: 'Sem estoque' });
      return json(res, 200, { estoque: rows[0].estoque });
    }

    if (req.method !== 'GET') return json(res, 405, { erro: 'Método não permitido' });
    servirArquivo(res, caminho);
  } catch (e) {
    console.error(e.message);
    json(res, 500, { erro: 'Erro no servidor' });
  }
}).listen(PORTA, () => console.log(`Site em http://localhost:${PORTA}`));
