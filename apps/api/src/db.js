const sql = require('mssql');

// Toda la configuración llega por variables de entorno:
//   ConfigMap  -> DB_HOST, DB_PORT, DB_NAME, DB_ENCRYPT, DB_TRUST_CERT
//   Secret     -> DB_USER, DB_PASSWORD  (usuario de aplicación, NO 'sa')
const config = {
  server: process.env.DB_HOST || 'localhost',
  port: Number(process.env.DB_PORT || 1433),
  database: process.env.DB_NAME || 'andes',
  user: process.env.DB_USER || 'andes_app',
  password: process.env.DB_PASSWORD || '',
  options: {
    encrypt: process.env.DB_ENCRYPT !== 'false',
    // El contenedor de SQL Server usa un certificado autofirmado
    trustServerCertificate: process.env.DB_TRUST_CERT !== 'false',
  },
  pool: { max: Number(process.env.DB_POOL_MAX || 10), min: 0, idleTimeoutMillis: 30000 },
  connectionTimeout: 5000,
  requestTimeout: 5000,
};

let poolPromise = null;

// Pool perezoso: si la conexión falla, se reintenta en la siguiente llamada
async function getPool() {
  if (!poolPromise) {
    poolPromise = new sql.ConnectionPool(config).connect().catch((err) => {
      poolPromise = null;
      throw err;
    });
  }
  return poolPromise;
}

async function query(text, params = {}) {
  const pool = await getPool();
  const req = pool.request();
  for (const [name, { type, value }] of Object.entries(params)) req.input(name, type, value);
  return req.query(text);
}

// La tabla la crea el Job mssql-init (el usuario de la app no tiene permisos DDL).
// Aquí solo se verifica que exista y se cargan datos de ejemplo si está vacía.
async function migrate() {
  const { recordset } = await query(
    "SELECT CASE WHEN OBJECT_ID('dbo.products','U') IS NULL THEN 0 ELSE 1 END AS ok"
  );
  if (recordset[0].ok !== 1) throw new Error('La tabla dbo.products aún no existe (¿terminó el Job mssql-init?)');

  const count = await query('SELECT COUNT(*) AS n FROM dbo.products');
  if (count.recordset[0].n === 0) {
    await query(`INSERT INTO dbo.products (name, price, stock) VALUES
      (N'Café de Chanchamayo 500 g', 32.90, 50),
      (N'Chocolate de Cusco 70%', 12.50, 120),
      (N'Quinua orgánica 1 kg', 18.00, 80)`);
  }
}

async function close() {
  if (poolPromise) {
    const pool = await poolPromise.catch(() => null);
    if (pool) await pool.close();
  }
}

module.exports = { sql, query, migrate, close };
