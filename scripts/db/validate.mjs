import { PGlite } from '@electric-sql/pglite';
import { readdir, readFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { checkBootstrap } from './bootstrap-check.mjs';
import { checkManualUpgrade } from './manual-upgrade-check.mjs';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
const database = new PGlite();

async function sqlFiles(directory) {
  return (await readdir(directory))
    .filter((name) => name.endsWith('.sql'))
    .sort()
    .map((name) => resolve(directory, name));
}

try {
  // The actual application schema, RPCs and RLS execute in real PostgreSQL.
  // Only Supabase-managed identity helpers are reproduced for this isolated
  // database test. This does not emulate Auth HTTP, PostgREST or Edge Functions.
  await database.exec(await readFile(resolve(root, 'scripts/db/auth-shim.sql'), 'utf8'));

  const migrations = await sqlFiles(resolve(root, 'supabase/migrations'));
  if (migrations.length === 0) throw new Error('No SQL migrations found.');
  for (const migration of migrations) {
    const sql = await readFile(migration, 'utf8');
    if (migration.endsWith('202611180001_attendance_manual_sessions.sql')) {
      await checkManualUpgrade((text) => database.exec(text), (text) => database.query(text), root, sql);
    }
    await database.exec(sql);
    console.log(`PASS migration: ${migration.slice(root.length + 1)}`);
  }

  const tests = await sqlFiles(resolve(root, 'supabase/tests'));
  if (tests.length === 0) throw new Error('No SQL test files found.');
  for (const test of tests) {
    await database.exec(await readFile(test, 'utf8'));
    console.log(`PASS assertions: ${test.slice(root.length + 1)}`);
  }

  await checkBootstrap((sql) => database.exec(sql), (sql) => database.query(sql), resolve(root, 'supabase/bootstrap.example.sql'));
  const version = await database.query('select version() as version');
  console.log(version.rows[0].version);
  console.log('All migration and SQL assertion files passed.');
  console.log('Not covered: concurrent sessions, Supabase Auth HTTP, PostgREST, email, Edge deployment.');
} catch (error) {
  console.error('Database validation failed:', error.message);
  if (error.detail) console.error('Detail:', error.detail);
  if (error.hint) console.error('Hint:', error.hint);
  if (error.where) console.error('Where:', error.where);
  process.exitCode = 1;
} finally {
  await database.close();
}
