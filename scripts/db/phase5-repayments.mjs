import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';
import pg from 'pg';

// Actual RPC calls against native PostgreSQL, with synthetic records only.
export async function checkPhase5Repayments(configuration, observer) {
  assert.ok(['127.0.0.1', 'localhost', '::1'].includes(configuration.host));
  assert.equal(configuration.database, 'workforce_phase1_test');
  const results = [];
  const connect = async () => {
    const client = new pg.Client(configuration);
    await client.connect();
    return client;
  };
  async function begin(client, user) {
    await client.query('begin');
    await client.query("select set_config('request.jwt.claim.sub',$1,true)", [user ?? '']);
    await client.query('set local role authenticated');
  }
  async function asUser(user, operation) {
    const client = await connect();
    try {
      await begin(client, user);
      const value = await operation(client);
      await client.query('commit');
      return value;
    } finally {
      await client.query('rollback').catch(() => {});
      await client.end();
    }
  }
  async function fixture(type, options = {}) {
    const f = { type, company: randomUUID(), foreignCompany: randomUUID(), employee: randomUUID(),
      instrument: randomUUID(), policy: randomUUID(), periods: [randomUUID(), randomUUID(), randomUUID()],
      users: {}, members: {} };
    for (const role of ['admin', 'manager', 'employee', 'foreignAdmin']) {
      f.users[role] = randomUUID(); f.members[role] = randomUUID();
      await observer.query("insert into auth.users(id,email,email_confirmed_at) values($1,$2,now())",
        [f.users[role], `${f.users[role]}@example.test`]);
    }
    for (const company of [f.company, f.foreignCompany]) {
      await observer.query("insert into public.companies(id,name,timezone,currency_code,country_code) values($1,'Synthetic repayment fixture','Asia/Kolkata','INR','IN')", [company]);
    }
    for (const role of Object.keys(f.users)) {
      await observer.query('insert into public.company_memberships(id,company_id,user_id,display_name,role) values($1,$2,$3,$4,$5)',
        [f.members[role], role === 'foreignAdmin' ? f.foreignCompany : f.company, f.users[role], `Synthetic ${role}`, role === 'foreignAdmin' ? 'admin' : role]);
    }
    await observer.query("insert into public.employees(id,company_id,membership_id,employee_code,full_name,hire_date) values($1,$2,$3,'SYNTHETIC','Synthetic repayment employee','2020-01-01')", [f.employee, f.company, f.members.employee]);
    await observer.query(`insert into public.payroll_policies(id,company_id,version,effective_from,effective_to,monthly_divisor,paid_weekly_offs,paid_holidays,daily_hours,currency_scale,rounding,separate_reviewer,rules_note,created_by)
      values($1,$2,1,'2026-01-01','2027-12-31','calendar_days',false,false,8,2,'half_up',false,'Synthetic repayment regression policy only',$3)`, [f.policy, f.company, f.members.admin]);
    for (const [i, period] of f.periods.entries()) {
      await observer.query(`insert into public.payroll_periods(id,company_id,start_date,end_date,policy_id,status,created_by)
        values($1,$2,make_date(2026,$3,1),(make_date(2026,$3,1)+interval '1 month - 1 day')::date,$4,$5,$6)`,
      [period, f.company, i + 9, f.policy, options.periodStatus ?? 'draft', f.members.admin]);
      if (!options.omitEmployee) await observer.query('insert into public.payroll_period_employees(company_id,period_id,employee_id) values($1,$2,$3)', [f.company, period, f.employee]);
    }
    const common = [f.instrument, f.company, f.employee, f.members.employee, f.members.admin,
      options.disbursedAt ?? '2026-08-10T12:00:00Z'];
    if (type === 'advance') {
      await observer.query(`insert into public.advance_requests(id,company_id,employee_id,requested_amount,reason,status,submitted_by,approved_amount,admin_approved_by,disbursement_amount,disbursed_by,disbursed_at)
        values($1,$2,$3,1000,'Synthetic advance repayment test','DISBURSED',$4,1000,$5,1000,$5,$6)`, common);
    } else {
      await observer.query(`insert into public.loan_applications(id,company_id,employee_id,principal_amount,requested_months,reason,status,submitted_by,approved_principal_amount,approved_months,approved_interest_rate,total_amount_due,admin_approved_by,disbursement_amount,disbursed_by,disbursed_at)
        values($1,$2,$3,1000,12,'Synthetic loan repayment test','ACTIVE',$4,1000,12,0,1000,$5,1000,$5,$6)`, common);
    }
    return f;
  }
  const call = async (client, f, amount = 400, period = f.periods[0], key = null, company = f.company) =>
    (await client.query(`select * from public.record_${f.type}_repayment_in_payroll($1,$2,$3,$4,$5)`,
      [company, f.instrument, period, amount, key])).rows[0];
  const repay = (f, amount, period, key, user = f.users.admin, company) =>
    asUser(user, (client) => call(client, f, amount, period, key, company));
  const ledger = async (f) => (await observer.query(`select amount::text,repayment_date::text,payroll_adjustment_id,payroll_period_id,actor_id from public.${f.type}_repayments where ${f.type}_id=$1 order by repayment_date`, [f.instrument])).rows;
  const adjustments = async (f) => (await observer.query(`select * from public.payroll_adjustments where source_${f.type}_id=$1`, [f.instrument])).rows;
  function denied(value, message) {
    assert.equal(value.status, 'ERROR'); assert.equal(value.error_message, message);
    assert.equal(value.repayment_id, null); assert.equal(value.adjustment_id, null);
  }
  async function test(name, operation) {
    try { await operation(); results.push({ name, passed: true }); console.log(`PASS financial RPC: ${name}`); }
    catch (error) { results.push({ name, passed: false, error: error.message }); console.error(`FAIL financial RPC: ${name}: ${error.message}`); }
  }
  // Prove blocking with pg_blocking_pids; elapsed time alone is never evidence.
  async function race(f, firstOperation, secondOperation) {
    const first = await connect(), second = await connect();
    let pending;
    try {
      await begin(first, f.users.admin); await begin(second, f.users.admin);
      const initial = await firstOperation(first);
      let completed = false;
      pending = secondOperation(second).then((value) => { completed = true; return { value }; }, (error) => { completed = true; return { error }; });
      let blocked = false;
      for (let attempts = 0; attempts < 150 && !completed; attempts++) {
        blocked = (await observer.query('select $1::int=any(pg_blocking_pids($2::int)) as blocked', [first.processID, second.processID])).rows[0].blocked;
        if (blocked) break;
        await delay(20);
      }
      await first.query('commit');
      const next = await pending;
      await second.query(next.error ? 'rollback' : 'commit');
      if (next.error) throw next.error;
      return { initial, next: next.value, blocked };
    } finally {
      await first.query('rollback').catch(() => {});
      if (pending) await pending;
      await second.query('rollback').catch(() => {});
      await Promise.all([first.end(), second.end()]);
    }
  }
  for (const type of ['advance', 'loan']) {
    for (const role of ['employee', 'manager', 'foreignAdmin']) await test(`${type}: ${role} denied`, async () => {
      const f = await fixture(type);
      denied(await repay(f, 400, undefined, null, f.users[role]), 'ACTOR_NOT_AUTHORIZED_ADMIN');
      assert.equal((await ledger(f)).length, 0);
    });
    await test(`${type}: unauthenticated denied`, async () => {
      const f = await fixture(type);
      denied(await repay(f, 400, undefined, null, ''), 'ACTOR_NOT_AUTHORIZED_ADMIN');
    });
    await test(`${type}: cross-company instrument denied`, async () => {
      const f = await fixture(type);
      denied(await repay(f, 400, undefined, null, f.users.foreignAdmin, f.foreignCompany), `${type.toUpperCase()}_NOT_FOUND`);
    });
    await test(`${type}: admin inserts linked ledger with repayment date`, async () => {
      const f = await fixture(type), result = await repay(f, 400);
      assert.equal(result.status, 'CREATED'); assert.equal(result.error_message, null);
      const rows = await ledger(f), adj = await adjustments(f);
      assert.equal(rows.length, 1); assert.equal(adj.length, 1);
      assert.equal(rows[0].amount, '400.0000'); assert.equal(rows[0].repayment_date, '2026-09-30');
      assert.equal(rows[0].payroll_adjustment_id, result.adjustment_id);
      assert.equal(rows[0].actor_id, f.members.admin); assert.equal(adj[0].kind, 'deduction');
    });
    await test(`${type}: duplicate retry after full repayment`, async () => {
      const f = await fixture(type), first = await repay(f, 1000), retry = await repay(f, 1000);
      assert.equal(first.status, 'CREATED'); assert.equal(retry.status, 'IDEMPOTENT');
      assert.equal(retry.repayment_id, first.repayment_id); assert.equal(retry.adjustment_id, first.adjustment_id);
      assert.equal((await ledger(f)).length, 1);
    });
    await test(`${type}: changed amount conflicts with prior request`, async () => {
      const f = await fixture(type); await repay(f, 100);
      denied(await repay(f, 200), 'IDEMPOTENCY_CONFLICT'); assert.equal((await ledger(f)).length, 1);
    });
    await test(`${type}: reused source key across periods denied`, async () => {
      const f = await fixture(type); await repay(f, 100, f.periods[0], 'synthetic-retry');
      denied(await repay(f, 100, f.periods[1], 'synthetic-retry'), 'IDEMPOTENCY_CONFLICT');
      assert.equal((await ledger(f)).length, 1); assert.equal((await adjustments(f)).length, 1);
    });
    await test(`${type}: outstanding balance limit`, async () => {
      const f = await fixture(type); await repay(f, 700);
      const result = await repay(f, 301, f.periods[1]);
      assert.equal(result.status, 'ERROR'); assert.match(result.error_message, /^INSUFFICIENT_OUTSTANDING_BALANCE:/);
      assert.equal((await ledger(f)).length, 1);
    });
    for (const amount of [null, 0, -1, 'NaN', 'Infinity', '0.00001']) await test(`${type}: invalid amount ${amount} denied`, async () => {
      const f = await fixture(type); denied(await repay(f, amount), 'INVALID_REPAYMENT_AMOUNT');
      assert.equal((await ledger(f)).length, 0); assert.equal((await adjustments(f)).length, 0);
    });
    await test(`${type}: date before disbursement denied`, async () => {
      const f = await fixture(type, { disbursedAt: '2026-10-01T00:00:00Z' });
      denied(await repay(f, 100), 'REPAYMENT_DATE_BEFORE_DISBURSEMENT');
    });
    await test(`${type}: repayment date uses company timezone`, async () => {
      const f = await fixture(type, { disbursedAt: '2026-09-30T23:30:00Z' });
      denied(await repay(f, 100), 'REPAYMENT_DATE_BEFORE_DISBURSEMENT');
    });
    await test(`${type}: employee outside payroll denied`, async () => {
      const f = await fixture(type, { omitEmployee: true });
      denied(await repay(f, 100), 'EMPLOYEE_NOT_IN_PAYROLL_PERIOD');
      assert.equal((await ledger(f)).length, 0);
    });
    await test(`${type}: blank source key denied`, async () => {
      const f = await fixture(type);
      denied(await repay(f, 100, undefined, '   '), 'INVALID_SOURCE_KEY');
    });
    await test(`${type}: finalized payroll denied`, async () => {
      const f = await fixture(type, { periodStatus: 'finalized' });
      denied(await repay(f, 100), 'PAYROLL_PERIOD_FINALIZED'); assert.equal((await ledger(f)).length, 0);
    });
    await test(`${type}: calculated payroll becomes draft`, async () => {
      const f = await fixture(type, { periodStatus: 'calculated' }); await repay(f, 100);
      const row = (await observer.query('select status,row_version from public.payroll_periods where id=$1', [f.periods[0]])).rows[0];
      assert.equal(row.status, 'draft'); assert.equal(row.row_version, '2');
    });
    await test(`${type}: ledger failure rolls back adjustment`, async () => {
      const f = await fixture(type);
      // An injected, narrowly scoped ledger failure must roll back the earlier insert.
      await observer.query(`create function public.phase5_test_reject() returns trigger language plpgsql as $$ begin if new.${type}_id='${f.instrument}'::uuid then raise exception using errcode='23514',message='synthetic ledger failure';end if;return new;end $$`);
      await observer.query(`create trigger phase5_test_reject before insert on public.${type}_repayments for each row execute function public.phase5_test_reject()`);
      try {
        await assert.rejects(repay(f, 100), (error) => error.code === '23514');
        assert.equal((await adjustments(f)).length, 0); assert.equal((await ledger(f)).length, 0);
      } finally {
        await observer.query(`drop trigger phase5_test_reject on public.${type}_repayments`);
        await observer.query('drop function public.phase5_test_reject()');
      }
    });
    await test(`${type}: concurrent identical requests insert once`, async () => {
      const f = await fixture(type);
      const r = await race(f, (c) => call(c, f, 1000), (c) => call(c, f, 1000));
      assert.equal(r.blocked, true); assert.equal(r.initial.status, 'CREATED'); assert.equal(r.next.status, 'IDEMPOTENT');
      assert.equal((await ledger(f)).length, 1);
    });
    await test(`${type}: concurrent periods cannot over-repay`, async () => {
      const f = await fixture(type);
      const r = await race(f, (c) => call(c, f, 700), (c) => call(c, f, 700, f.periods[1]));
      assert.equal(r.blocked, true); assert.equal(r.initial.status, 'CREATED'); assert.equal(r.next.status, 'ERROR');
      assert.match(r.next.error_message, /^INSUFFICIENT_OUTSTANDING_BALANCE:/);
      assert.equal((await ledger(f)).length, 1);
    });
    await test(`${type}: concurrent finalization protects payroll`, async () => {
      const f = await fixture(type);
      const r = await race(f, async (c) => {
        await c.query('reset role');
        return c.query("update public.payroll_periods set status='finalized' where id=$1", [f.periods[0]]);
      }, (c) => call(c, f, 100));
      assert.equal(r.blocked, true); denied(r.next, 'PAYROLL_PERIOD_FINALIZED');
      assert.equal((await ledger(f)).length, 0); assert.equal((await adjustments(f)).length, 0);
    });
  }
  const failed = results.filter((r) => !r.passed);
  console.log(`FINANCIAL_RPC_RESULTS ${JSON.stringify({ passed: results.length - failed.length, failed: failed.length, total: results.length, results })}`);
  assert.equal(failed.length, 0, `${failed.length} financial RPC scenarios failed`);
  return results.length;
}
