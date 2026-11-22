import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { randomUUID } from 'node:crypto';

// The caller has already established an isolated test database with the Auth
// shim. Execute the actual bootstrap template, never a copy of its conditions.
export async function checkBootstrap(execute, query, templatePath) {
  const fixtureId = '70000000-0000-4000-8000-000000000001';
  const values = {
    REPLACE_WITH_VERIFIED_ADMIN_EMAIL: 'bootstrap-check@example.test',
    REPLACE_WITH_COMPANY_NAME: 'Bootstrap validation fixture',
    REPLACE_WITH_IANA_TIMEZONE: 'UTC',
    REPLACE_WITH_ISO_CURRENCY: 'USD',
    REPLACE_WITH_ISO_COUNTRY: 'US',
    REPLACE_WITH_ADMIN_NAME: 'Bootstrap test Admin',
  };
  const template = await readFile(templatePath, 'utf8');
  const attempt = async (errorPattern, overrides = {}) => {
    let script = template;
    for (const [placeholder, value] of Object.entries({ ...values, ...overrides })) {
      script = script.replaceAll(placeholder, value.replaceAll("'", "''"));
    }
    try {
      if (errorPattern) await assert.rejects(() => execute(script), errorPattern);
      else await execute(script);
    } finally {
      // Failed template transactions must be rolled back before the next case.
      if (errorPattern) await execute('rollback');
    }
  };
  await execute(`insert into auth.users(id,email) values('${fixtureId}','bootstrap-check@example.test')`);
  const required = /Initial Admin must have a verified email and a password/;
  await attempt(required);
  await execute(`update auth.users set email_confirmed_at=now() where id='${fixtureId}'`);
  await attempt(required);
  // Opaque presence marker in the isolated Auth shim, not a usable password or
  // password hash. No real Auth account/password is created by these tests.
  const passwordPresenceMarker = `test-shim-noncredential-${randomUUID()}`;
  await execute(`update auth.users set email_confirmed_at=null,encrypted_password='${passwordPresenceMarker}' where id='${fixtureId}'`);
  await attempt(required);
  assert.equal(Number((await query("select count(*) as total from public.companies where name='Bootstrap validation fixture'")).rows[0].total), 0);
  await execute(`update auth.users set email_confirmed_at=now() where id='${fixtureId}'`);
  await attempt();
  await attempt();
  const company = (await query("select id from public.companies where name='Bootstrap validation fixture'")).rows[0];
  await attempt(/Existing company does not match/, { REPLACE_WITH_ISO_CURRENCY: 'INR' });
  await attempt(/Existing company Admin does not match/, { REPLACE_WITH_ADMIN_NAME: 'Different Admin' });
  await attempt(/Admin already belongs to another workspace/, { REPLACE_WITH_COMPANY_NAME: 'Different workspace' });
  const otherId = '70000000-0000-4000-8000-000000000002';
  await execute(`insert into auth.users(id,email,email_confirmed_at,encrypted_password)
    values('${otherId}','bootstrap-other@example.test',now(),'${passwordPresenceMarker}')`);
  await attempt(/Existing company Admin does not match/, { REPLACE_WITH_VERIFIED_ADMIN_EMAIL: 'bootstrap-other@example.test' });
  await execute(`update public.company_memberships set status='disabled' where user_id='${fixtureId}'`);
  await attempt(/Existing company Admin does not match/);
  await execute(`update public.company_memberships set status='active' where user_id='${fixtureId}'`);
  const duplicateCompanyId = '70000000-0000-4000-8000-000000000003';
  await execute(`insert into public.companies(id,name,timezone,currency_code,country_code)
    values('${duplicateCompanyId}','Bootstrap validation fixture','UTC','USD','US')`);
  await attempt(/Ambiguous company name/);
  // Only the exact temporary fixture created above, in this isolated database.
  await execute(`delete from public.companies where id='${duplicateCompanyId}'`);
  await attempt();
  const result = await query(`select count(*) as total from public.company_memberships where user_id='${fixtureId}' and role='admin' and status='active'`);
  assert.equal(Number(result.rows[0].total), 1);
  assert.equal(Number((await query("select count(*) as total from public.companies where name='Bootstrap validation fixture'")).rows[0].total), 1);
  assert.equal(Number((await query("select count(*) as total from public.companies where name='Different workspace'")).rows[0].total), 0);
  assert.equal(Number((await query(`select count(*) as total from public.company_memberships where user_id='${otherId}'`)).rows[0].total), 0);
  assert.equal(Number((await query(`select count(*) as total from public.audit_events where company_id='${company.id}' and action='company.bootstrapped'`)).rows[0].total), 1);
  console.log('PASS bootstrap: verified password prerequisite, exact retry without duplicates, conflicting/ambiguous workspace and Admin rejection');
}
