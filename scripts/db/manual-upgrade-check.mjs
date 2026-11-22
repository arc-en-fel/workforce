import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { resolve } from 'node:path';

// Invoked only by the isolated PGlite / empty-loopback PostgreSQL runners.
// Roll back both synthetic legacy rows and the trial migration, then let the
// normal runner apply the exact unmodified migration for the remaining suites.
export async function checkManualUpgrade(execute, query, root, migration) {
  assert.equal((migration.match(/^begin;$/gm) ?? []).length, 1);
  assert.equal((migration.match(/^commit;$/gm) ?? []).length, 1);
  const body = migration.replace(/^begin;$/m, '').replace(/^commit;$/m, '');
  const relationNames = (await query(`select schemaname, tablename from pg_tables
    where schemaname in ('public','auth','app_private') order by schemaname,tablename`)).rows;
  const functions = async () => (await query(`select n.nspname, p.proname,
    pg_get_function_identity_arguments(p.oid) as arguments, p.prosecdef, p.proconfig, p.proacl
    from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname in ('public','app_private') order by n.nspname,p.proname,arguments`)).rows;
  const originalFunctions = await functions();
  await execute('begin');
  try {
    await execute(await readFile(resolve(root, 'scripts/db/fixtures/manual-upgrade.sql'), 'utf8'));
    const snapshots = [];
    for (const { schemaname, tablename } of relationNames) {
      assert.match(schemaname + '.' + tablename, /^[a-z_]+\.[a-z_]+$/);
      const name = `${schemaname}.${tablename}`;
      const snapshot = async (upgraded = false) => (await query(`select coalesce(jsonb_agg(
        ${upgraded && tablename === 'attendance_policies' ? "to_jsonb(t)-'manual_enabled'" : 'to_jsonb(t)'}
        order by to_jsonb(t)::text),'[]'::jsonb) as rows from ${name} t`)).rows[0].rows;
      snapshots.push({ name, before: await snapshot(), snapshot });
    }
    await execute(body);
    for (const { name, before, snapshot } of snapshots) {
      assert.deepEqual(await snapshot(true), before, `Upgrade changed existing data in ${name}`);
    }
    const upgradedFunctions = await functions();
    for (const before of originalFunctions) {
      assert.deepEqual(upgradedFunctions.find(after => after.nspname === before.nspname &&
        after.proname === before.proname && after.arguments === before.arguments), before,
        `Upgrade changed existing function grants/security: ${before.proname}`);
    }
    await execute(`
      select test_support.assert_true((select bool_and(not manual_enabled) from public.attendance_policies),'existing policies default off');
      select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
      set local role authenticated;
      select test_support.assert_true(public.get_my_attendance('20000000-0000-4000-8000-000000000001')->>'open_session'='true','existing GPS session readable');
      select test_support.assert_true(public.punch_attendance('20000000-0000-4000-8000-000000000001','in',19,72,5,'60000000-0000-4000-8000-000000000091')=current_setting('test.legacy_punch')::jsonb,'old retry receipt remains valid');
      select public.punch_attendance('20000000-0000-4000-8000-000000000001','out',19,72,5,gen_random_uuid());
      select test_support.assert_true((select count(*)=2 from public.attendance_gps_events),'legacy GPS session completes once');
      reset role;
      select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
      set local role authenticated;
      select public.decide_attendance_request(current_setting('test.legacy_correction')::uuid,true,'Manager reviewed legacy request',gen_random_uuid());
      select test_support.assert_true((select status='approved' from public.attendance_requests where id=current_setting('test.legacy_correction')::uuid),'legacy correction keeps assigned Manager review');
      reset role;
    `);
    console.log(`PASS manual migration upgrade: ${snapshots.length} existing tables preserved, function grants/security unchanged, policy default-off, legacy GPS/retry/correction flows work`);
  } finally {
    await execute('rollback');
  }
  assert.equal((await query("select to_regclass('public.attendance_manual_sessions')::text as table_name")).rows[0].table_name, null,
    'Trial migration must roll back before normal validation');
}
