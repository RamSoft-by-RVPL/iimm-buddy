// Crony on our own server (rvpl-srv): serves public/ and runs the same
// api/<name>.js handlers that Cloudflare Pages ran, against our Postgres.
//   node host/main.js        (settings come from the environment, see compose.yaml)
// Listens on 127.0.0.1 only; Cloudflare Tunnel brings the traffic in.
const fs = require('fs');
const http = require('http');
const path = require('path');
const { makeSql } = require('./pg-sql');

const root = path.join(__dirname, '..');
const pub = path.join(root, 'public');
const port = Number(process.env.PORT || 8790);
const host = process.env.HOST || '127.0.0.1';
const MAX_BODY = 30 * 1024 * 1024;

if (!process.env.DATABASE_URL) throw new Error('DATABASE_URL is not set');
// lib/db.js takes this instead of the Neon driver.
globalThis.CRONY_SQL = makeSql(process.env.DATABASE_URL);

// ---- API handlers: api/<name>.js, loaded once.
const handlers = new Map();
for (const f of fs.readdirSync(path.join(root, 'api'))) {
  if (/^[a-z-]+\.js$/.test(f)) handlers.set(f.slice(0, -3), path.join(root, 'api', f));
}

function parseBody(raw, type, method) {
  if (method === 'GET' || method === 'HEAD') return undefined;
  if (type.includes('application/json')) return raw.length ? JSON.parse(raw.toString('utf8')) : {};
  if (type.includes('application/x-www-form-urlencoded')) {
    return Object.fromEntries(new URLSearchParams(raw.toString('utf8')));
  }
  if (type.startsWith('text/')) return raw.toString('utf8');
  return raw;
}

async function runApi(name, url, nreq, nres, raw) {
  const file = handlers.get(name);
  const send = (status, o) => {
    nres.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8' });
    nres.end(JSON.stringify(o));
  };
  if (!file) return send(404, { error: 'no such endpoint' });
  let body;
  try {
    body = parseBody(raw, nreq.headers['content-type'] || '', nreq.method);
  } catch (e) {
    return send(400, { error: 'invalid JSON' });
  }
  const query = {};
  for (const [k, v] of url.searchParams) query[k] = k in query ? [].concat(query[k], v) : v;
  const req = {
    method: nreq.method,
    url: url.pathname + url.search,
    headers: { ...nreq.headers },
    query,
    body,
  };

  let status = 200;
  let sent = null;
  const headers = {};
  const res = {
    get statusCode() { return status; },
    set statusCode(c) { status = c; },
    status(c) { status = c; return res; },
    setHeader(k, v) { headers[k.toLowerCase()] = Array.isArray(v) ? v.map(String) : String(v); return res; },
    getHeader: (k) => headers[k.toLowerCase()],
    json(o) {
      if (!headers['content-type']) headers['content-type'] = 'application/json; charset=utf-8';
      sent = JSON.stringify(o);
      return res;
    },
    send(x) {
      if (x !== null && typeof x === 'object' && !Buffer.isBuffer(x) && !(x instanceof Uint8Array)) return res.json(x);
      sent = x ?? '';
      return res;
    },
    end(x) { sent = x ?? ''; return res; },
  };

  try {
    await require(file)(req, res);
  } catch (e) {
    console.error(`/api/${name}: ${e.stack || e.message}`);
    return send(500, { error: 'server error' });
  }
  const noBody = status === 204 || status === 304 || nreq.method === 'HEAD';
  nres.writeHead(status, headers);
  nres.end(noBody ? undefined : sent ?? '');
}

// ---- static files, with the rules from public/_headers (exact paths).
const TYPES = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8', '.css': 'text/css; charset=utf-8',
  '.png': 'image/png', '.jpg': 'image/jpeg', '.webp': 'image/webp', '.svg': 'image/svg+xml', '.ico': 'image/x-icon',
  '.woff2': 'font/woff2', '.txt': 'text/plain; charset=utf-8',
  '.apk': 'application/vnd.android.package-archive', '.pdf': 'application/pdf',
};

function readHeaderRules() {
  const rules = new Map();
  let cur = null;
  try {
    for (const line of fs.readFileSync(path.join(pub, '_headers'), 'utf8').split('\n')) {
      if (!line.trim() || line.trim().startsWith('#')) continue;
      if (!/^\s/.test(line)) { cur = {}; rules.set(line.trim(), cur); continue; }
      const i = line.indexOf(':');
      if (cur && i > 0) cur[line.slice(0, i).trim().toLowerCase()] = line.slice(i + 1).trim();
    }
  } catch (e) { /* no _headers file */ }
  return rules;
}

function serveStatic(url, nreq, nres) {
  let p;
  try { p = decodeURIComponent(url.pathname); } catch (e) { p = '/'; }
  if (p.includes('\0') || p.split('/').includes('..') || p.split('/').some((s) => s.startsWith('.'))) {
    nres.writeHead(404, { 'Content-Type': 'text/plain' });
    return nres.end('not found');
  }
  // Like Pages: "/" -> index.html, "/admin" -> admin.html.
  const candidates = p.endsWith('/') ? [p + 'index.html'] : [p, p + '.html'];
  for (const c of candidates) {
    const f = path.join(pub, c);
    if (!f.startsWith(pub + path.sep) || path.basename(f) === '_headers') continue;
    let st;
    try { st = fs.statSync(f); } catch (e) { continue; }
    if (!st.isFile()) continue;
    const head = {
      'content-type': TYPES[path.extname(f).toLowerCase()] || 'application/octet-stream',
      'content-length': st.size,
      'last-modified': st.mtime.toUTCString(),
      'x-content-type-options': 'nosniff',
    };
    const rules = readHeaderRules();
    Object.assign(head, rules.get(p) || {}, rules.get(c) || {});
    if (!head['cache-control']) head['cache-control'] = 'public, max-age=300';
    nres.writeHead(200, head);
    if (nreq.method === 'HEAD') return nres.end();
    return fs.createReadStream(f).pipe(nres);
  }
  nres.writeHead(404, { 'Content-Type': 'text/plain' });
  nres.end('not found');
}

// ---- the server
http.createServer(async (nreq, nres) => {
  const started = Date.now();
  const url = new URL(nreq.url, 'http://localhost');
  nres.on('finish', () => {
    if (url.pathname.startsWith('/api/') && nres.statusCode >= 500) {
      console.log(`${nreq.method} ${url.pathname} ${nres.statusCode} ${Date.now() - started}ms`);
    }
  });
  try {
    if (url.pathname === '/healthz') {
      await globalThis.CRONY_SQL`SELECT 1`;
      nres.writeHead(200, { 'Content-Type': 'text/plain', 'Cache-Control': 'no-store' });
      return nres.end('ok');
    }
    if (url.pathname.startsWith('/api/')) {
      const chunks = [];
      let size = 0;
      for await (const c of nreq) {
        size += c.length;
        if (size > MAX_BODY) {
          nres.writeHead(413, { 'Content-Type': 'application/json' });
          return nres.end('{"error":"too big"}');
        }
        chunks.push(c);
      }
      return await runApi(url.pathname.slice(5), url, nreq, nres, Buffer.concat(chunks));
    }
    if (nreq.method !== 'GET' && nreq.method !== 'HEAD') {
      nres.writeHead(405, { 'Content-Type': 'text/plain' });
      return nres.end('method not allowed');
    }
    return serveStatic(url, nreq, nres);
  } catch (e) {
    console.error(`${nreq.method} ${url.pathname}: ${e.stack || e.message}`);
    if (!nres.headersSent) nres.writeHead(500, { 'Content-Type': 'application/json' });
    nres.end('{"error":"server error"}');
  }
}).listen(port, host, () => console.log(`Crony on http://${host}:${port}`));

process.on('SIGTERM', () => process.exit(0));
