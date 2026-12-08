// The same `sql` the handlers get from @neondatabase/serverless, backed by a
// plain Postgres connection pool: used when Crony runs on our own server.
//   sql`SELECT ... WHERE id = ${id}`  -> rows
//   sql.query('SELECT ...', [params]) -> rows
const { Pool } = require('pg');

function makeSql(url) {
  const pool = new Pool({ connectionString: url, max: 10, idleTimeoutMillis: 30000 });
  pool.on('error', (e) => console.error('db pool:', e.message));
  const sql = (strings, ...values) => {
    let text = strings[0];
    for (let i = 0; i < values.length; i++) text += `$${i + 1}` + strings[i + 1];
    return pool.query(text, values).then((r) => r.rows);
  };
  sql.query = (text, params) => pool.query(text, params).then((r) => r.rows);
  sql.pool = pool;
  return sql;
}

module.exports = { makeSql };
