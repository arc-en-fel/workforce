// Integration tests for this repository's disposable LOCAL Supabase stack only.
// Real Auth accounts, emails and application records are created. Finally retires
// only this run's fixtures; retained history is intentionally not deleted.
import { readFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createHash, randomBytes, randomUUID } from 'node:crypto';
import pg from 'pg';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
const callback = 'com.example.workforce://auth/callback';
const prefix = `phase1-${randomBytes(6).toString('hex')}`;
const companies = [randomUUID(), randomUUID()];
const fixtureEmails = new Set();
const fixtureUsers = new Set();
let database;
let connected = false;
let fixturesStarted = false;
let api;
let mail;
let publicKey;
let serviceKey;
let checks = 0;

class CheckFailure extends Error {}
function check(condition, message) {
  if (!condition) throw new CheckFailure(message);
}
function pass(message) {
  checks++;
  console.log(`PASS ${message}`);
}
function loopback(value, label, protocols = ['http:', 'https:']) {
  let url;
  try { url = new URL(value); } catch { throw new CheckFailure(`${label} must be a URL`); }
  check(['127.0.0.1', 'localhost', '[::1]'].includes(url.hostname), `${label} must use a literal loopback host`);
  check(protocols.includes(url.protocol), `${label} has an unsupported protocol`);
  check(!url.search && !url.hash, `${label} cannot contain query parameters or fragments`);
  return url;
}
function sameJson(actual, expected, message) {
  check(JSON.stringify(actual) === JSON.stringify(expected), message);
}
function password() { return `Aa1!${randomBytes(24).toString('base64url')}`; }
function email(label) {
  const value = `${prefix}-${label}@example.test`;
  fixtureEmails.add(value);
  return value;
}
function safeCode(body) {
  const candidate = body?.error_code ?? body?.code;
  return typeof candidate === 'string' && /^[A-Za-z0-9_]{1,60}$/.test(candidate) ? ` (${candidate})` : '';
}
async function request(path, { method = 'GET', body, token, privileged = false, expected = [200], label = path.split('?')[0] } = {}) {
  const headers = { apikey: privileged ? serviceKey : publicKey, 'Content-Type': 'application/json' };
  if (privileged || token) headers.Authorization = `Bearer ${privileged ? serviceKey : token}`;
  const response = await fetch(new URL(path, api), {
    method, headers, body: body === undefined ? undefined : JSON.stringify(body),
    redirect: 'error', signal: AbortSignal.timeout(30000),
  });
  const text = await response.text();
  let data;
  try { data = text ? JSON.parse(text) : null; } catch { data = null; }
  check(expected.includes(response.status), `${label}: expected HTTP ${expected.join('/')}, received ${response.status}${safeCode(data)}`);
  return data;
}
const rpc = (name, body, token, expected = [200]) => request(`/rest/v1/rpc/${name}`, {
  method: 'POST', body, token, expected, label: `RPC ${name}`,
});
async function deniedRpc(name, body, token, message) {
  const result = await rpc(name, body, token, [403]);
  check(result?.code === '42501' && (!message || result.message === message), `${name} must fail with its expected authorization error`);
}
async function login(identity) {
  const session = await request('/auth/v1/token?grant_type=password', {
    method: 'POST', body: { email: identity.email, password: identity.password }, label: 'Password sign-in',
  });
  check(session?.access_token && session?.refresh_token && session?.user?.id === identity.id, 'Auth must issue a session for the requested user');
  return session;
}
async function createIdentity(label) {
  const identity = { email: email(label), password: password() };
  const user = await request('/auth/v1/admin/users', {
    method: 'POST', privileged: true, body: { ...identity, email_confirm: true }, label: 'Create isolated Auth fixture',
  });
  check(typeof user?.id === 'string', 'Auth admin API must return an identity');
  identity.id = user.id;
  fixtureUsers.add(user.id);
  identity.session = await login(identity);
  return identity;
}
async function addMembership(company, identity, role) {
  const id = randomUUID();
  await database.query(`insert into public.company_memberships(id,company_id,user_id,display_name,role)
    values($1,$2,$3,$4,$5)`, [id, company, identity.id, `${prefix} ${role}`, role]);
  return id;
}
async function saveEmployee(token, code, options = {}) {
  const p_employee = {
    employee_code: code, full_name: `${prefix} ${code}`, employment_type: 'regular',
    hire_date: '2026-01-01', job_title: 'Integration fixture', ...options,
  };
  return rpc('save_employee', { p_company_id: companies[0], p_employee, p_idempotency_key: randomUUID() }, token);
}
async function findMail(recipient, type) {
  const deadline = Date.now() + 30000;
  while (Date.now() < deadline) {
    const search = new URL('/api/v1/search', mail);
    search.searchParams.set('query', `to:${recipient}`);
    const response = await fetch(search, { redirect: 'error', signal: AbortSignal.timeout(5000) });
    check(response.ok, `Mailpit search failed with HTTP ${response.status}`);
    const result = await response.json();
    for (const summary of result.messages ?? []) {
      check(typeof summary.ID === 'string' && /^[A-Za-z0-9-]+$/.test(summary.ID), 'Mailpit returned an invalid message ID');
      const detail = await fetch(new URL(`/api/v1/message/${summary.ID}`, mail), { redirect: 'error', signal: AbortSignal.timeout(5000) });
      check(detail.ok, `Mailpit message fetch failed with HTTP ${detail.status}`);
      const message = await detail.json();
      const contents = `${message.HTML ?? ''}\n${message.Text ?? ''}`.replaceAll('&amp;', '&');
      for (const match of contents.matchAll(/https?:\/\/[^\s"'<>]+/g)) {
        let link;
        try { link = new URL(match[0]); } catch { continue; }
        if (link.pathname !== '/auth/v1/verify' || link.searchParams.get('type') !== type) continue;
        check(['127.0.0.1', 'localhost', '[::1]'].includes(link.hostname), 'Refusing a nonlocal email verification URL');
        check(link.port === api.port && link.protocol === api.protocol, 'Email verification URL must target the tested local API');
        return link;
      }
    }
    await new Promise((done) => setTimeout(done, 500));
  }
  throw new CheckFailure(`No ${type} email arrived for this run within 30 seconds`);
}
async function followVerification(link, expectError = false) {
  // Never follow the custom app scheme or expose its credentials in errors/logs.
  const response = await fetch(link, { redirect: 'manual', signal: AbortSignal.timeout(15000) });
  check([302, 303].includes(response.status), `Auth verification must redirect; received HTTP ${response.status}`);
  const location = response.headers.get('location');
  check(location, 'Auth verification redirect is missing');
  let redirect;
  try { redirect = new URL(location); } catch { throw new CheckFailure('Auth verification redirect is malformed'); }
  check(`${redirect.protocol}//${redirect.host}${redirect.pathname}` === callback, 'Auth verification must use the configured native callback');
  const fragment = new URLSearchParams(redirect.hash.slice(1));
  const hasError = fragment.has('error') || redirect.searchParams.has('error');
  check(hasError === expectError, expectError ? 'Reused verification link must be rejected' : 'Verification link was rejected');
  return { redirect, fragment };
}

export function validateLocalStatus(status, config) {
  const apiUrl = loopback(status.API_URL, 'API_URL');
  const mailUrl = loopback(status.INBUCKET_URL ?? status.MAILPIT_URL, 'Mailpit URL');
  const dbUrl = loopback(status.DB_URL, 'DB_URL', ['postgres:', 'postgresql:']);
  check(apiUrl.pathname === '/' && mailUrl.pathname === '/', 'HTTP origins cannot include a base path');
  check(!apiUrl.username && !apiUrl.password && !mailUrl.username && !mailUrl.password, 'HTTP origins must not contain credentials');
  check(dbUrl.pathname === '/postgres', 'Only the local Supabase postgres database is supported');
  const clientKey = status.PUBLISHABLE_KEY ?? status.ANON_KEY;
  const privilegedKey = status.SERVICE_ROLE_KEY ?? status.SECRET_KEY;
  check(typeof clientKey === 'string' && clientKey.length > 0 && typeof privilegedKey === 'string' && privilegedKey.length > 0, 'Local Supabase public and service API keys are required');
  check(/project_id\s*=\s*"pagar-book-phase1"/.test(config), 'Unexpected local project ID');
  check(apiUrl.port === /\[api\][\s\S]*?\bport\s*=\s*(\d+)/.exec(config)?.[1], 'API port must match this repository config');
  check(dbUrl.port === /\[db\][\s\S]*?\bport\s*=\s*(\d+)/.exec(config)?.[1], 'Database port must match this repository config');
  check(mailUrl.port === /\[inbucket\][\s\S]*?\bport\s*=\s*(\d+)/.exec(config)?.[1], 'Mailpit port must match this repository config');
  return { api: apiUrl, mail: mailUrl, dbUrl, publicKey: clientKey, serviceKey: privilegedKey };
}

async function run() {
  let status;
  try {
    status = JSON.parse((await readFile(resolve(root, '.tools/supabase-status.json'), 'utf8')).replace(/^\uFEFF/, ''));
  } catch { throw new CheckFailure('Capture local `supabase status -o json` into .tools/supabase-status.json first'); }
  const config = validateLocalStatus(status, await readFile(resolve(root, 'supabase/config.toml'), 'utf8'));
  ({ api, mail, publicKey, serviceKey } = config);
  await request('/auth/v1/health', { label: 'Local Auth health' });
  await request('/functions/v1/invite-employee', { method: 'POST', body: {}, expected: [401], label: 'Unauthenticated Edge access' });
  database = new pg.Client({ connectionString: config.dbUrl.href, connectionTimeoutMillis: 5000, statement_timeout: 10000, application_name: 'phase1-http-validation' });
  await database.connect();
  connected = true;
  const schema = await database.query(`select to_regclass('auth.identities') is not null
    and to_regprocedure('public.accept_my_invitations()') is not null as ready`);
  check(schema.rows[0].ready, 'Real Supabase Auth and all Phase 1 migrations must already be installed');
  console.log(`Running isolated local fixtures: ${prefix}; no credentials will be printed.`);

  fixturesStarted = true;
  const admin = await createIdentity('admin');
  const manager = await createIdentity('manager');
  const employee = await createIdentity('employee');
  const otherAdmin = await createIdentity('other-admin');
  const existing = await createIdentity('existing');
  await database.query(`insert into public.companies(id,name,timezone,currency_code,country_code)
    values($1,$3,'UTC','USD','US'),($2,$4,'UTC','USD','US')`, [companies[0], companies[1], `${prefix} test A`, `${prefix} test B`]);
  await addMembership(companies[0], admin, 'admin');
  const managerId = await addMembership(companies[0], manager, 'manager');
  const employeeId = await addMembership(companies[0], employee, 'employee');
  await addMembership(companies[1], otherAdmin, 'admin');
  const a = admin.session.access_token;
  const m = manager.session.access_token;
  const e = employee.session.access_token;
  const branch = await rpc('save_branch', { p_company_id: companies[0], p_branch: { code: 'TEST', name: 'Integration branch', timezone: 'UTC' }, p_idempotency_key: randomUUID() }, a);
  const own = await saveEmployee(a, 'ASSIGNED', { branch_id: branch.id, manager_membership_id: managerId, email: employee.email, phone: '+15550101001' });
  await database.query('update public.employees set membership_id=$1 where id=$2 and company_id=$3', [employeeId, own.id, companies[0]]);
  const unassigned = await saveEmployee(a, 'UNASSIGNED');
  const unrelated = (await database.query(`insert into public.employees(company_id,employee_code,full_name,hire_date)
    values($1,'OTHER','Other company fixture','2026-01-01') returning id`, [companies[1]])).rows[0];
  pass('Real Auth users, company fixtures and Admin branch/employee RPC persistence');

  const refresh = await request('/auth/v1/token?grant_type=refresh_token', { method: 'POST', body: { refresh_token: admin.session.refresh_token }, label: 'Refresh session' });
  check(refresh.user.id === admin.id && Boolean(refresh.access_token), 'Refresh must preserve authenticated identity');
  const memberships = await rpc('get_my_memberships', {}, refresh.access_token);
  check(memberships.length === 1 && memberships[0].role === 'admin', 'Refreshed session must resolve actual database membership');
  pass('Auth-issued JWT refresh and membership restoration');

  for (const [token, expectedIds, label] of [[a, [own.id, unassigned.id], 'Admin'], [m, [own.id], 'Manager'], [e, [own.id], 'Employee']]) {
    const rows = await request('/rest/v1/employees?select=id', { token });
    sameJson(rows.map((row) => row.id).sort(), expectedIds.sort(), `${label} REST work scope must match membership`);
    const detail = await rpc('get_employee', { p_employee_id: own.id }, token);
    check(Object.hasOwn(detail, 'email') === (label !== 'Manager'), `${label} contact visibility must be enforced in PostgreSQL`);
    const forbidden = await request(`/rest/v1/employees?select=id&id=eq.${unrelated.id}`, { token });
    check(forbidden.length === 0, `${label} must not see another company`);
  }
  check((await request('/rest/v1/employee_private?select=employee_id', { token: m })).length === 0, 'Manager direct REST must not expose assigned employee contacts');
  for (const table of ['audit_events', 'employee_invitations']) {
    check((await request(`/rest/v1/${table}?select=id`, { token: m })).length === 0, `Manager must not see ${table}`);
  }
  await deniedRpc('get_employee', { p_employee_id: unassigned.id }, m, 'NOT_FOUND_OR_FORBIDDEN');
  await deniedRpc('get_employee', { p_employee_id: unassigned.id }, e, 'NOT_FOUND_OR_FORBIDDEN');
  await deniedRpc('get_dashboard', { p_company_id: companies[1] }, a, 'FORBIDDEN');
  pass('Direct REST and RPC role scopes, company isolation and private contact protection');

  const deniedInsert = await request('/rest/v1/employees', { method: 'POST', token: e, body: { company_id: companies[0], employee_code: 'FORGED', full_name: 'Forbidden', hire_date: '2026-01-01' }, expected: [403] });
  const deniedEscalation = await request(`/rest/v1/company_memberships?id=eq.${employeeId}`, { method: 'PATCH', token: e, body: { role: 'admin' }, expected: [403] });
  check(deniedInsert?.code === '42501' && deniedEscalation?.code === '42501', 'Direct mutations must fail with PostgreSQL permission errors');
  await request('/auth/v1/user', { method: 'PUT', token: e, body: { data: { role: 'admin', company_id: companies[1] } } });
  const forgedSession = await login(employee);
  check((await rpc('get_my_memberships', {}, forgedSession.access_token))[0].role === 'employee', 'User metadata must not determine application role');
  await deniedRpc('save_branch', { p_company_id: companies[0], p_branch: { code: 'FORGED', name: 'Forbidden branch', timezone: 'UTC' }, p_idempotency_key: randomUUID() }, forgedSession.access_token, 'FORBIDDEN');
  await deniedRpc('claim_invitation_delivery', { p_invitation_id: randomUUID() }, a);
  const anonymous = await request('/rest/v1/employees?select=id', { expected: [401] });
  check(anonymous?.code === '42501', 'Anonymous access must fail at database authorization');
  pass('Anonymous/direct-write denial, metadata escalation prevention and service-only RPC denial');

  const editBody = { p_company_id: companies[0], p_idempotency_key: randomUUID(), p_employee: {
    id: unassigned.id, row_version: unassigned.row_version, employee_code: 'UNASSIGNED', full_name: `${prefix} Edited`,
    job_title: 'Edited title', hire_date: '2026-01-01', employment_type: 'regular', branch_id: branch.id,
  } };
  const edited = await rpc('save_employee', editBody, a);
  sameJson(await rpc('save_employee', editBody, a), edited, 'Identical HTTP retries must return the saved result');
  const conflict = await rpc('save_employee', { ...editBody, p_employee: { ...editBody.p_employee, full_name: 'Changed retry' } }, a, [400]);
  check(conflict?.code === '22023' && conflict.message === 'IDEMPOTENCY_CONFLICT', 'Changed retry must fail with the expected idempotency error');
  const stale = await rpc('save_employee', { ...editBody, p_idempotency_key: randomUUID() }, a, [409, 500]);
  check(stale?.code === '40001' && stale.message === 'STALE_VERSION', 'Stale edit must return the expected serialization error');
  const search = await rpc('list_employees', { p_company_id: companies[0], p_search: 'Edited', p_limit: 1, p_offset: 0 }, a);
  check(search.total === 1 && search.items[0].id === edited.id, 'Search and paging must read persisted edits');
  const stored = await database.query('select full_name,row_version from public.employees where id=$1', [edited.id]);
  check(stored.rows[0].full_name === edited.full_name && Number(stored.rows[0].row_version) === edited.row_version, 'Separate database connection must observe the RPC commit');
  pass('Employee edit persistence, retry deduplication, conflicting retry and stale version rejection');

  const invitedEmail = email('invited');
  const target = await saveEmployee(a, 'INVITED', { email: invitedEmail });
  const invitationBody = { company_id: companies[0], employee_id: target.id, email: invitedEmail, role: 'employee', idempotency_key: randomUUID() };
  const deniedInvite = await request('/functions/v1/invite-employee', { method: 'POST', token: m, body: invitationBody, expected: [403] });
  check(deniedInvite?.error === 'FORBIDDEN', 'Manager invitation must fail with an authorization error');
  const invitation = await request('/functions/v1/invite-employee', { method: 'POST', token: a, body: invitationBody });
  check(invitation.status === 'sent' && invitation.existing_account === false, 'New invitation must report successful delivery');
  const reopened = await request('/functions/v1/invite-employee', { method: 'POST', token: a, body: { ...invitationBody, idempotency_key: randomUUID() } });
  check(reopened.invitation_id === invitation.invitation_id, 'Reopened dialog must reuse the pending invitation');
  const inviteLink = await findMail(invitedEmail, 'invite');
  const verified = await followVerification(inviteLink);
  const invitedToken = verified.fragment.get('access_token');
  check(invitedToken, 'Invitation link must issue an authenticated session');
  const invitedUser = await request('/auth/v1/user', { token: invitedToken });
  fixtureUsers.add(invitedUser.id);
  check(invitedUser.email === invitedEmail && Boolean(invitedUser.email_confirmed_at), 'Invitation must verify the intended Auth email');
  check((await rpc('accept_my_invitations', {}, invitedToken)).accepted === 1, 'Verified recipient must activate one membership');
  check((await rpc('accept_my_invitations', {}, invitedToken)).accepted === 0, 'Acceptance replay must not create another membership');
  const invitedMemberships = await rpc('get_my_memberships', {}, invitedToken);
  check(invitedMemberships.length === 1 && invitedMemberships[0].employee_id === target.id && invitedMemberships[0].role === 'employee' && invitedMemberships[0].must_set_password === true, 'Accepted invite must link HR profile and require password setup');
  await deniedRpc('complete_invited_password_setup', {}, invitedToken, 'PASSWORD_SETUP_REQUIRED');
  const invitedPassword = password();
  await request('/auth/v1/user', { method: 'PUT', token: invitedToken, body: { password: invitedPassword } });
  await rpc('complete_invited_password_setup', {}, invitedToken, [200, 204]);
  check((await rpc('get_my_memberships', {}, invitedToken))[0].must_set_password === false, 'Verified password setup must clear onboarding');
  await login({ id: invitedUser.id, email: invitedEmail, password: invitedPassword });
  await followVerification(inviteLink, true);
  pass('Edge authorization, real invitation email, verified onboarding, password setup and replay rejection');

  const existingTarget = await saveEmployee(a, 'EXISTING');
  const existingInvite = await request('/functions/v1/invite-employee', { method: 'POST', token: a, body: {
    company_id: companies[0], employee_id: existingTarget.id, email: existing.email, role: 'employee', idempotency_key: randomUUID(),
  } });
  check(existingInvite.existing_account === true, 'Existing Auth account must not be reported as newly emailed');
  const existingSession = await login(existing);
  check((await rpc('accept_my_invitations', {}, existingSession.access_token)).accepted === 1, 'Existing verified account must accept without a password reset');
  check((await rpc('get_my_memberships', {}, existingSession.access_token))[0].must_set_password === false, 'Existing account must retain password state');
  pass('Existing-account invitation preserves password and accurately reports delivery');

  // Use a separate existing identity for recovery to avoid per-recipient mail cooldown.
  const verifier = randomBytes(32).toString('base64url');
  const challenge = createHash('sha256').update(verifier).digest('base64url');
  await request(`/auth/v1/recover?redirect_to=${encodeURIComponent(callback)}`, { method: 'POST', body: {
    email: employee.email, code_challenge: challenge, code_challenge_method: 's256',
  }, label: 'Request PKCE password recovery' });
  const recovery = await followVerification(await findMail(employee.email, 'recovery'));
  const code = recovery.redirect.searchParams.get('code');
  check(code && !recovery.fragment.has('access_token'), 'PKCE callback must carry an exchange code');
  const recovered = await request('/auth/v1/token?grant_type=pkce', { method: 'POST', body: { auth_code: code, code_verifier: verifier }, label: 'Exchange recovery PKCE code' });
  check(recovered.user.id === employee.id && Boolean(recovered.access_token), 'PKCE exchange must authenticate the recovery recipient');
  employee.password = password();
  await request('/auth/v1/user', { method: 'PUT', token: recovered.access_token, body: { password: employee.password } });
  await login(employee);
  await request('/auth/v1/token?grant_type=pkce', { method: 'POST', body: { auth_code: code, code_verifier: verifier }, expected: [400, 403], label: 'Reject reused PKCE code' });
  pass('Real recovery email, PKCE exchange, password change and one-time code enforcement');

  const beforeOffboard = await rpc('get_employee', { p_employee_id: own.id }, a);
  await rpc('deactivate_employee', { p_employee_id: own.id, p_expected_version: beforeOffboard.row_version, p_idempotency_key: randomUUID() }, a);
  check((await request('/rest/v1/employees?select=id', { token: e })).length === 0, 'Still-valid old JWT must lose employee reads immediately');
  check((await rpc('get_my_memberships', {}, e)).length === 0, 'Offboarded membership must immediately disappear');
  await deniedRpc('get_employee', { p_employee_id: own.id }, e, 'NOT_FOUND_OR_FORBIDDEN');
  const offboarded = await rpc('get_employee', { p_employee_id: own.id }, a);
  check(offboarded.status === 'inactive', 'Offboarding must retain inactive HR history');
  pass('Transactional offboarding revokes old JWT database scope and retains history');
  console.log(`PASS: ${checks} real local Supabase integration groups. Native device callbacks and hosted SMTP remain separate acceptance checks.`);
}

async function retireFixtures() {
  if (!connected || !fixturesStarted) return;
  // Exact random IDs/emails generated by THIS process; no prefix-wide updates.
  await database.query('begin');
  try {
    await database.query('update public.companies set is_active=false,updated_at=now() where id=any($1::uuid[])', [companies]);
    await database.query("update public.company_memberships set status='disabled',row_version=row_version+1,updated_at=now() where company_id=any($1::uuid[])", [companies]);
    await database.query("update public.employee_invitations set status='revoked' where company_id=any($1::uuid[]) and status in ('pending','sent')", [companies]);
    await database.query('update public.manager_assignments set ended_at=now() where company_id=any($1::uuid[]) and ended_at is null', [companies]);
    await database.query('commit');
  } catch (error) { await database.query('rollback'); throw error; }
  // Also find an Auth account created by an invite whose HTTP response was lost.
  const users = await database.query('select id from auth.users where email=any($1::text[])', [[...fixtureEmails]]);
  for (const user of users.rows) fixtureUsers.add(user.id);
  for (const id of fixtureUsers) {
    await request(`/auth/v1/admin/users/${id}`, { method: 'PUT', privileged: true, body: { ban_duration: '876000h' }, label: 'Retire isolated Auth fixture' });
  }
  console.log('Retired this run\'s companies, memberships, pending invitations and Auth identities; audit/history retained.');
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  try {
    await run();
  } catch (error) {
    // Do not print arbitrary errors/stacks: HTTP URLs or PostgreSQL details could
    // include credentials or identity values. All CheckFailure messages are ours.
    console.error(error instanceof CheckFailure ? `FAIL: ${error.message}` : 'FAIL: local integration infrastructure error (details withheld to protect credentials).');
    process.exitCode = 1;
  } finally {
    try { await retireFixtures(); } catch {
      console.error(`FAIL: cleanup incomplete for fixture run ${prefix}. Retire only this run's test identities and companies before using the stack.`);
      process.exitCode = 1;
    }
    if (connected) await database.end();
  }
}
