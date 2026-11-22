// Development-only activation UI. Auth requests go directly from the browser
// to Supabase over HTTPS; this server never receives passwords or Auth tokens.
import http from 'node:http';
import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { resolve, dirname } from 'node:path';

const directory = dirname(fileURLToPath(import.meta.url));
const root = resolve(directory, '../..');
const port = 47821;
const origin = `http://127.0.0.1:${port}`;
const local = JSON.parse(await readFile(resolve(root, '.tools/activation-config.json'), 'utf8'));
const mobile = JSON.parse(await readFile(resolve(root, 'apps/mobile/config/local.json'), 'utf8'));
const backend = new URL(mobile.SUPABASE_URL);
if (backend.protocol !== 'https:' || backend.pathname !== '/' || backend.search || backend.hash || backend.username || backend.password ||
    !mobile.SUPABASE_PUBLISHABLE_KEY.startsWith('sb_publishable_') || typeof local.email !== 'string' || !local.email.includes('@')) {
  throw new Error('Invalid public activation configuration');
}
const configuration = JSON.stringify({ url: backend.origin, key: mobile.SUPABASE_PUBLISHABLE_KEY, email: local.email, company: local.company });
const assets = new Map([
  ['/activation', { type: 'text/html; charset=utf-8', data: await readFile(resolve(directory, 'index.html')) }],
  ['/activation.js', { type: 'text/javascript; charset=utf-8', data: await readFile(resolve(directory, 'activation.js')) }],
  ['/config.json', { type: 'application/json', data: configuration }],
]);
const events = [];
const allowedEvents = new Set(['email_verified', 'password_saved', 'signed_in', 'admin_dashboard_loaded']);
const server = http.createServer(async (request, response) => {
  response.setHeader('Cache-Control', 'no-store');
  response.setHeader('Referrer-Policy', 'no-referrer');
  response.setHeader('X-Content-Type-Options', 'nosniff');
  response.setHeader('Content-Security-Policy', `default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; connect-src 'self' ${backend.origin}; form-action 'none'; frame-ancestors 'none'; base-uri 'none'`);
  if (request.headers.host !== `127.0.0.1:${port}` || (request.headers.origin && request.headers.origin !== origin)) {
    response.writeHead(403); response.end(); return;
  }
  let path;
  try { path = new URL(request.url, origin).pathname; } catch { response.writeHead(400); response.end(); return; }
  if (request.method === 'POST' && path === '/event') {
    // UI progress only, never an authorization source. Bootstrap independently
    // checks Auth's verified email/password in PostgreSQL.
    let body = '';
    try {
      for await (const chunk of request) {
        body += chunk.toString();
        if (body.length > 160) { response.writeHead(413); response.end(); return; }
      }
      const event = JSON.parse(body);
      if (Object.keys(event).length !== 1 || !allowedEvents.has(event.event)) throw new Error();
      events.push({ event: event.event, at: new Date().toISOString() });
      if (events.length > 20) events.shift();
      response.writeHead(204); response.end();
    } catch { response.writeHead(400); response.end(); }
    return;
  }
  if (request.method !== 'GET') { response.writeHead(405); response.end(); return; }
  if (path === '/status.json') {
    response.writeHead(200, { 'Content-Type': 'application/json' });
    response.end(JSON.stringify({ events })); return;
  }
  const asset = assets.get(path);
  if (!asset) { response.writeHead(404); response.end(); return; }
  response.writeHead(200, { 'Content-Type': asset.type }); response.end(asset.data);
});
server.requestTimeout = 10000;
server.headersTimeout = 10000;
server.on('error', (error) => { console.error(`Activation server unavailable: ${error.code ?? 'startup error'}`); process.exitCode = 1; });
server.listen(port, '127.0.0.1', () => console.log(`Local activation page: ${origin}/activation (no passwords/tokens are logged)`));
process.on('SIGINT', () => server.close());
process.on('SIGTERM', () => server.close());
