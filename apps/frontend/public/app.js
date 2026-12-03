// Rutas relativas: el Ingress (ALB) envía /api a la API y / al frontend
const API = '/api/products';
const $ = (id) => document.getElementById(id);

function esc(s) {
  return String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

async function load() {
  try {
    const r = await fetch(API);
    const body = await r.json();
    $('meta').textContent = `API v${body.version} · pod ${body.pod}`;
    $('rows').innerHTML = body.data.map((p) =>
      `<tr><td>${p.id}</td><td>${esc(p.name)}</td><td>S/ ${p.price.toFixed(2)}</td><td>${p.stock}</td></tr>`
    ).join('');
  } catch (e) {
    $('msg').textContent = 'No se pudo cargar el catálogo: ' + e.message;
  }
}

$('f').addEventListener('submit', async (ev) => {
  ev.preventDefault();
  const payload = { name: $('name').value, price: Number($('price').value), stock: Number($('stock').value || 0) };
  const r = await fetch(API, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(payload) });
  const body = await r.json();
  $('msg').textContent = r.ok ? `Producto #${body.data.id} guardado en SQL Server` : `Error: ${body.error}`;
  if (r.ok) { ev.target.reset(); load(); }
});

load();
