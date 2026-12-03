const express = require('express');
const { sql, query, migrate, close } = require('./db');

const APP_VERSION = process.env.APP_VERSION || 'dev';
const PORT = Number(process.env.PORT || 3000);
const HOSTNAME = process.env.HOSTNAME || 'local';

const app = express();
app.use(express.json({ limit: '10kb' }));

// Log estructurado (JSON) de cada petición -> CloudWatch Logs vía Container Insights
app.use((req, res, next) => {
  const start = Date.now();
  res.on('finish', () => {
    if (req.path === '/api/healthz' || req.path === '/api/ready') return; // no ensuciar logs con probes
    console.log(JSON.stringify({
      level: 'info', method: req.method, path: req.path, status: res.statusCode,
      ms: Date.now() - start, pod: HOSTNAME, version: APP_VERSION,
    }));
  });
  next();
});

// livenessProbe: ¿el proceso está vivo? (no depende de la BD)
app.get('/api/healthz', (_req, res) => res.json({ status: 'ok' }));

// readinessProbe: ¿puedo recibir tráfico? (sí depende de la BD)
let shuttingDown = false;
let migrated = false;
app.get('/api/ready', async (_req, res) => {
  if (shuttingDown) return res.status(503).json({ status: 'shutting-down' });
  if (!migrated) return res.status(503).json({ status: 'migrating' });
  try {
    await query('SELECT 1 AS ok');
    res.json({ status: 'ready' });
  } catch (err) {
    res.status(503).json({ status: 'db-unavailable', error: err.message });
  }
});

// GET /api/products -> lista productos (máx. 100)
app.get('/api/products', async (_req, res) => {
  try {
    const { recordset } = await query(
      'SELECT TOP 100 id, name, CAST(price AS FLOAT) AS price, stock, created_at FROM dbo.products ORDER BY id DESC'
    );
    res.json({ version: APP_VERSION, pod: HOSTNAME, count: recordset.length, data: recordset });
  } catch (err) {
    console.error(JSON.stringify({ level: 'error', msg: 'list products', error: err.message }));
    res.status(500).json({ error: 'Error al leer productos' });
  }
});

// POST /api/products -> crea un producto
app.post('/api/products', async (req, res) => {
  const { name, price, stock = 0 } = req.body || {};
  if (typeof name !== 'string' || name.trim() === '' || name.length > 120) {
    return res.status(400).json({ error: 'name es obligatorio (máx. 120 caracteres)' });
  }
  const p = Number(price);
  const s = Number(stock);
  if (!Number.isFinite(p) || p < 0) return res.status(400).json({ error: 'price debe ser un número >= 0' });
  if (!Number.isInteger(s) || s < 0) return res.status(400).json({ error: 'stock debe ser un entero >= 0' });

  try {
    // Consulta parametrizada (evita inyección SQL)
    const { recordset } = await query(
      `INSERT INTO dbo.products (name, price, stock)
       OUTPUT INSERTED.id, INSERTED.name, CAST(INSERTED.price AS FLOAT) AS price, INSERTED.stock, INSERTED.created_at
       VALUES (@name, @price, @stock)`,
      {
        name: { type: sql.NVarChar(120), value: name.trim() },
        price: { type: sql.Decimal(10, 2), value: p },
        stock: { type: sql.Int, value: s },
      }
    );
    res.status(201).json({ version: APP_VERSION, data: recordset[0] });
  } catch (err) {
    console.error(JSON.stringify({ level: 'error', msg: 'create product', error: err.message }));
    res.status(500).json({ error: 'Error al guardar el producto' });
  }
});

app.get('/api', (_req, res) => res.json({ service: 'andes-api', version: APP_VERSION, pod: HOSTNAME }));

// Migración en segundo plano: reintenta hasta que la BD esté lista.
// Mientras tanto el proceso escucha (liveness OK) pero /api/ready responde 503.
async function migrateWithRetry() {
  for (let i = 1; ; i++) {
    try {
      await migrate();
      migrated = true;
      console.log(JSON.stringify({ level: 'info', msg: 'esquema listo' }));
      return;
    } catch (err) {
      console.error(JSON.stringify({ level: 'warn', msg: `BD no disponible (intento ${i})`, error: err.message }));
      await new Promise((r) => setTimeout(r, 2000));
    }
  }
}

function start() {
  migrateWithRetry();
  const server = app.listen(PORT, () => {
    console.log(JSON.stringify({ level: 'info', msg: `andes-api ${APP_VERSION} escuchando en :${PORT}` }));
  });

  // Apagado ordenado: deja de estar "ready", termina las peticiones en curso y cierra el pool
  const shutdown = (signal) => {
    console.log(JSON.stringify({ level: 'info', msg: `${signal} recibido, cerrando` }));
    shuttingDown = true;
    server.close(async () => {
      await close().catch(() => {});
      process.exit(0);
    });
    setTimeout(() => process.exit(0), 25000).unref();
  };
  process.on('SIGTERM', shutdown);
  process.on('SIGINT', shutdown);
}

start();
