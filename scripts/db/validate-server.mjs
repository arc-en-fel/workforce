import assert from 'node:assert/strict';
import { readdir, readFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import pg from 'pg';
import { runConcurrencyChecks } from './concurrency.mjs';
import { checkBootstrap } from './bootstrap-check.mjs';
import { checkManualUpgrade } from './manual-upgrade-check.mjs';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../..');

export async function validateServer(configuration) {
  // Never load the Auth shim into a real Supabase project or an existing app DB.
  assert.ok(['127.0.0.1', 'localhost', '::1'].includes(configuration.host), 'Only a loopback test server is allowed');
  assert.equal(configuration.database, 'workforce_phase1_test', 'Dedicated test database name is required');
  const clientOptions = {
    ...configuration, connectionTimeoutMillis: 5000, statement_timeout: 10000,
    idle_in_transaction_session_timeout: 15000, application_name: 'workforce-phase1-validation',
  };
  const database = new pg.Client(clientOptions);
  await database.connect();
  try {
    const version = await database.query('show server_version_num');
    assert.equal(Math.floor(Number(version.rows[0].server_version_num) / 10000), 17,
      'This check requires native PostgreSQL 17');
    const occupied = await database.query(`select
      exists(select 1 from pg_namespace where nspname in ('auth','app_private')) or
      exists(select 1 from pg_class where relnamespace='public'::regnamespace and relkind in ('r','v','m','p','f'))
      as occupied`);
    assert.equal(occupied.rows[0].occupied, false, 'Refusing to modify a nonempty application database');
    await database.query(await readFile(resolve(root, 'scripts/db/auth-shim.sql'), 'utf8'));
    for (const folder of ['supabase/migrations', 'supabase/tests']) {
      const files = (await readdir(resolve(root, folder))).filter((name) => name.endsWith('.sql')).sort();
      assert.ok(files.length > 0, `No SQL files found in ${folder}`);
      for (const file of files) {
        const sql = await readFile(resolve(root, folder, file), 'utf8');
        if (folder === 'supabase/migrations' && file === '202611180001_attendance_manual_sessions.sql') {
          await checkManualUpgrade((text) => database.query(text), (text) => database.query(text), root, sql);
        }
        await database.query(sql);
        console.log(`PASS PostgreSQL 17: ${folder}/${file}`);
      }
    }
    await checkBootstrap((sql) => database.query(sql), (sql) => database.query(sql), resolve(root, 'supabase/bootstrap.example.sql'));
    const count = await runConcurrencyChecks(clientOptions, database);
    const nativeVersion = (await database.query('select version()')).rows[0].version;
    console.log(nativeVersion);
    console.log(`PASS: migrations, SQL security assertions and ${count} deterministic concurrent-session scenarios.`);
    console.log('Not covered: Supabase Auth HTTP/JWT issuance, PostgREST, Edge deployment, email or devices.');
  } finally {
    await database.end();
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  try {
    // CI supplies only this dedicated local container, never a hosted URL.
    await validateServer({
      host: process.env.TEST_PG_HOST ?? '127.0.0.1',
      port: Number(process.env.TEST_PG_PORT ?? 55432),
      database: 'workforce_phase1_test', user: process.env.TEST_PG_USER ?? 'postgres',
      password: process.env.TEST_PG_PASSWORD,
    });
  } catch (error) {
    console.error('PostgreSQL 17 validation failed:', error.message);
    process.exitCode = 1;
  }
}
