import assert from 'node:assert/strict';
import { execFile } from 'node:child_process';
import { createHash } from 'node:crypto';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';
import pg from 'pg';

const execute = promisify(execFile);
const root = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
const out = process.env.PHASE5_BACKUP_DIRECTORY;
assert.ok(out, 'PHASE5_BACKUP_DIRECTORY is required; backups must be outside Git');
assert.ok(!resolve(out).toLowerCase().startsWith(root.toLowerCase() + '/'));
const secretFile = process.env.PHASE5_BACKUP_CONNECTION;
assert.ok(secretFile, 'Supply an ignored connection file populated by secure CLI authentication');
const settings = JSON.parse(await readFile(secretFile, 'utf8'));
assert.ok(/\.supabase\.(co|com)$/.test(settings.PGHOST));
assert.equal(settings.PGDATABASE, 'postgres');
const binary = (name) => join(root, '.tools/postgres17/pgsql/bin', `${name}.exe`);
const env = { ...process.env, ...settings, PGSSLMODE: 'require', PGCONNECT_TIMEOUT: '20', PGAPPNAME: 'workforce-read-only-backup' };
const options = { env, windowsHide: true, timeout: 300000, maxBuffer: 8 * 1024 * 1024 };
const quote = (s) => '"' + s.replaceAll('"', '""') + '"';
const client = new pg.Client({ host: settings.PGHOST, port: Number(settings.PGPORT), user: settings.PGUSER,
  password: settings.PGPASSWORD, database: settings.PGDATABASE, ssl: { rejectUnauthorized: false },
  application_name: 'workforce-backup-snapshot', connectionTimeoutMillis: 20000 });
const summary = { project: 'ejcfjqxjogcnuwygrmds', method: 'pg_dump custom archive; pg_dumpall roles without passwords',
  transport: 'TLS required; Supabase CLI endpoint and short-lived credentials', started: new Date().toISOString(), steps: [] };
await mkdir(out, { recursive: true });
try {
  await client.connect();
  // The CLI's temporary login is a member of postgres, not its permissions by default.
  await client.query('set role postgres');
  await client.query('begin isolation level repeatable read read only');
  const snapshot = (await client.query('select pg_export_snapshot() as snapshot')).rows[0].snapshot;
  summary.server = (await client.query('select version()')).rows[0].version;
  summary.extensions = (await client.query('select extname,extversion from pg_extension order by extname')).rows;
  const tables = (await client.query(`select n.nspname as schema,c.relname as name from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where c.relkind in ('r','p') and n.nspname not in ('pg_catalog','information_schema') and n.nspname not like 'pg_toast%' order by 1,2`)).rows;
  const inventory = [];
  for (const table of tables) {
    // Hash the complete row set inside the database; no employee values in logs.
    const value = (await client.query(`select count(*)::text as count,md5(coalesce(string_agg(h,'' order by h),'')) as row_hash
      from (select md5(row_to_json(t)::text) h from ${quote(table.schema)}.${quote(table.name)} t) s`)).rows[0];
    inventory.push({ ...table, ...value });
  }
  await writeFile(join(out, 'hosted-inventory.json'), JSON.stringify(inventory, null, 2));
  await writeFile(join(out, 'hosted-columns.json'), JSON.stringify((await client.query(`select table_schema,table_name,column_name,ordinal_position,data_type,udt_name,is_nullable,column_default from information_schema.columns where table_schema in ('public','app_private','auth','storage','supabase_migrations') order by 1,2,4`)).rows, null, 2));
  await writeFile(join(out, 'hosted-constraints.json'), JSON.stringify((await client.query(`select n.nspname,c.relname,k.conname,k.contype,k.convalidated,pg_get_constraintdef(k.oid) as definition from pg_constraint k join pg_class c on c.oid=k.conrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname in ('public','auth','storage','supabase_migrations') order by 1,2,3`)).rows, null, 2));
  for (const [name, args] of [
    ['pg_dump', ['--role=postgres', '--format=custom', '--no-password', `--snapshot=${snapshot}`, `--file=${join(out, 'hosted-full.dump')}`]],
    ['pg_dumpall', ['--role=postgres', '--roles-only', '--no-role-passwords', '--no-password', `--file=${join(out, 'roles.sql')}`]],
  ]) {
    try {
      const result = await execute(binary(name), args, options);
      await writeFile(join(out, `${name}.log`), result.stdout + result.stderr);
      summary.steps.push({ name, exit: 0 }); console.log(`PASS ${name}: exit 0`);
    } catch (error) {
      // pg_dump stderr describes database objects; never include connection env.
      await writeFile(join(out, `${name}.log`), error.stderr ?? error.message);
      summary.steps.push({ name, exit: error.code, error: (error.stderr ?? 'backup failed').slice(0,1500) });
      throw new Error(`${name} failed; inspect protected backup log`);
    }
  }
  await client.query('commit');
  const list = await execute(binary('pg_restore'), ['--list', join(out, 'hosted-full.dump')], options);
  await writeFile(join(out, 'archive-toc.txt'), list.stdout);
  summary.tables = inventory.length;
  summary.finished = new Date().toISOString();
  console.log(`Captured ${inventory.length} table counts and row hashes under one exported snapshot.`);
} catch (error) {
  summary.error = error.message; process.exitCode = 1; console.error(error.message);
} finally {
  await client.query('rollback').catch(() => {}); await client.end().catch(() => {});
  await writeFile(join(out, 'backup-result.json'), JSON.stringify(summary, null, 2));
  const checksums = [];
  for (const name of ['hosted-full.dump','roles.sql','hosted-inventory.json','hosted-columns.json','hosted-constraints.json','archive-toc.txt','backup-result.json']) {
    try { checksums.push(`${createHash('sha256').update(await readFile(join(out,name))).digest('hex')}  ${name}`); } catch {}
  }
  await writeFile(join(out, 'SHA256SUMS.txt'), checksums.join('\n')+'\n');
}
