// buddy.iimmumbai.in and iimm-buddy.pages.dev now only pass every request on
// to Crony's own server (rvpl-srv, through Cloudflare Tunnel), so phones that
// know only these names keep working. The site and the API live there.
const UPSTREAM = 'https://crony.ramyaventures.in';

export async function onRequest({ request }) {
  const url = new URL(request.url);
  const headers = new Headers();
  for (const [k, v] of request.headers) {
    if (!k.startsWith('cf-') && k !== 'host' && k !== 'x-forwarded-for' && k !== 'x-real-ip') headers.set(k, v);
  }
  headers.set('X-Forwarded-Host', url.host);
  const init = { method: request.method, headers, redirect: 'manual' };
  if (request.method !== 'GET' && request.method !== 'HEAD') init.body = request.body;
  try {
    return await fetch(UPSTREAM + url.pathname + url.search, init);
  } catch (e) {
    return new Response(JSON.stringify({ error: 'server unreachable' }), {
      status: 502,
      headers: { 'Content-Type': 'application/json' },
    });
  }
}
