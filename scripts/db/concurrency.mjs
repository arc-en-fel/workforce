import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';
import pg from 'pg';

// Separate real TCP sessions; no sleeps are used as proof of concurrency.
// Each race waits for PostgreSQL to report the expected blocking backend PID.
export async function runConcurrencyChecks(configuration, observer) {
  const connect = async () => {
    const client = new pg.Client(configuration);
    await client.connect();
    return client;
  };
  async function begin(client, userId) {
    await client.query('begin');
    await client.query("select set_config('request.jwt.claim.sub', $1, true)", [userId]);
    await client.query('set local role authenticated');
  }
  async function asUser(userId, operation) {
    const client = await connect();
    try {
      await begin(client, userId);
      const value = await operation(client);
      await client.query('commit');
      return value;
    } finally {
      await client.query('rollback').catch(() => {});
      await client.end();
    }
  }
  async function race(firstUser, secondUser, firstOperation, secondOperation) {
    const first = await connect();
    const second = await connect();
    let pending;
    try {
      await begin(first, firstUser);
      await begin(second, secondUser);
      const firstResult = await firstOperation(first);
      pending = secondOperation(second).then(
        (result) => ({ result }), (error) => ({ error }),
      );
      const deadline = Date.now() + 5000;
      let blocked = false;
      while (Date.now() < deadline) {
        const state = await observer.query(
          'select $1::int = any(pg_blocking_pids($2::int)) as blocked',
          [first.processID, second.processID],
        );
        if (state.rows[0].blocked) { blocked = true; break; }
        await delay(20);
      }
      assert.ok(blocked, 'second transaction must actually block on the first');
      await first.query('commit');
      const secondResult = await pending;
      await second.query(secondResult.error ? 'rollback' : 'commit');
      return { first: firstResult, second: secondResult };
    } finally {
      // Release the blocker even on assertion failure, then drain the waiter.
      await first.query('rollback').catch(() => {});
      if (pending) await pending;
      await second.query('rollback').catch(() => {});
      await Promise.all([first.end(), second.end()]);
    }
  }
  const save = async (client, fixture, payload, key = randomUUID()) =>
    (await client.query('select public.save_employee($1,$2::jsonb,$3) as result',
      [fixture.company, JSON.stringify(payload), key])).rows[0].result;
  const payload = (code, fullName = 'Concurrent Test Employee') => ({
    employee_code: code, full_name: fullName, employment_type: 'regular', hire_date: '2026-01-01',
  });
  async function fixture(label) {
    const value = {
      company: randomUUID(), a: randomUUID(), b: randomUUID(), recipient: randomUUID(),
      memberA: randomUUID(), memberB: randomUUID(),
    };
    await observer.query('begin');
    try {
      for (const id of [value.a, value.b, value.recipient]) {
        await observer.query(
          "insert into auth.users(id,email,email_confirmed_at,encrypted_password) values($1,$2,now(),'test-only-hash')",
          [id, `${id}@example.test`],
        );
      }
      await observer.query(
        "insert into public.companies(id,name,timezone,currency_code,country_code) values($1,$2,'UTC','USD','US')",
        [value.company, `Concurrency test: ${label}`],
      );
      await observer.query(
        `insert into public.company_memberships(id,company_id,user_id,display_name,role) values
         ($1,$2,$3,'Test Admin A','admin'),($4,$2,$5,'Test Admin B','admin')`,
        [value.memberA, value.company, value.a, value.memberB, value.b],
      );
      await observer.query('commit');
    } catch (error) {
      await observer.query('rollback');
      throw error;
    }
    return value;
  }
  async function inviteFixture(label) {
    const f = await fixture(label);
    f.employee = await asUser(f.a, (client) => save(client, f, payload('INVITEE')));
    f.invitation = await asUser(f.a, async (client) => (
      await client.query('select public.prepare_employee_invitation($1,$2,$3,$4,$5) as result',
        [f.company, f.employee.id, `${f.recipient}@example.test`, 'employee', randomUUID()])
    ).rows[0].result);
    return f;
  }
  const accept = async (client) =>
    (await client.query('select public.accept_my_invitations() as result')).rows[0].result;

  {
    const f = await fixture('duplicate create');
    const key = randomUUID();
    const values = payload('ONCE');
    const result = await race(f.a, f.a,
      (c) => save(c, f, values, key), (c) => save(c, f, values, key));
    assert.ifError(result.second.error);
    assert.equal(result.first.id, result.second.result.id);
    const counts = await observer.query(`select
      (select count(*)::int from public.employees where company_id=$1) as employees,
      (select count(*)::int from public.audit_events where company_id=$1 and action='employee.created') as audits`, [f.company]);
    assert.deepEqual(counts.rows[0], { employees: 1, audits: 1 });
    console.log('PASS concurrency: duplicate create persists one employee and one audit event');
  }
  {
    const f = await fixture('conflicting retry');
    const key = randomUUID();
    const result = await race(f.a, f.a,
      (c) => save(c, f, payload('CONFLICT', 'Original request'), key),
      (c) => save(c, f, payload('CONFLICT', 'Changed retry'), key));
    assert.equal(result.second.error?.code, '22023');
    assert.equal(result.second.error?.message, 'IDEMPOTENCY_CONFLICT');
    const stored = await observer.query('select full_name from public.employees where company_id=$1', [f.company]);
    assert.deepEqual(stored.rows, [{ full_name: 'Original request' }]);
    console.log('PASS concurrency: changed input under a shared retry key is rejected');
  }
  {
    const f = await fixture('stale employee edit');
    const employee = await asUser(f.a, (c) => save(c, f, payload('EDIT')));
    const edit = (name) => ({ ...payload('EDIT', name), id: employee.id, row_version: employee.row_version });
    const result = await race(f.a, f.b,
      (c) => save(c, f, edit('First committed edit')),
      (c) => save(c, f, edit('Stale second edit')));
    assert.equal(result.second.error?.code, '40001');
    assert.equal(result.second.error?.message, 'STALE_VERSION');
    const stored = await observer.query('select full_name,row_version::int from public.employees where id=$1', [employee.id]);
    assert.deepEqual(stored.rows, [{ full_name: 'First committed edit', row_version: 2 }]);
    console.log('PASS concurrency: stale employee edit cannot overwrite the winning version');
  }
  {
    const f = await fixture('mutual Admin revocation');
    const disable = (c, target) => c.query('select public.set_membership_access($1,$2,$3,$4,$5)',
      [target, 'admin', 'disabled', 1, randomUUID()]);
    const result = await race(f.a, f.b,
      (c) => disable(c, f.memberB), (c) => disable(c, f.memberA));
    assert.equal(result.second.error?.code, '42501');
    assert.equal(result.second.error?.message, 'FORBIDDEN');
    const active = await observer.query("select user_id from public.company_memberships where company_id=$1 and role='admin' and status='active'", [f.company]);
    assert.deepEqual(active.rows, [{ user_id: f.a }]);
    console.log('PASS concurrency: revoked Admin loses authority after waiting; one Admin remains');
  }
  {
    const f = await inviteFixture('duplicate acceptance');
    const result = await race(f.recipient, f.recipient, accept, accept);
    assert.ifError(result.second.error);
    assert.equal(result.first.accepted, 1);
    assert.equal(result.second.result.accepted, 0);
    const links = await observer.query(`select m.id=e.membership_id as linked from public.company_memberships m
      join public.employees e on e.company_id=m.company_id where m.company_id=$1 and m.user_id=$2`, [f.company, f.recipient]);
    assert.deepEqual(links.rows, [{ linked: true }]);
    console.log('PASS concurrency: simultaneous invitation acceptance links exactly one membership');
  }
  {
    const f = await inviteFixture('revocation before acceptance');
    const result = await race(f.a, f.recipient,
      (c) => c.query('select public.revoke_employee_invitation($1)', [f.invitation.invitation_id]), accept);
    assert.ifError(result.second.error);
    assert.equal(result.second.result.accepted, 0);
    const members = await observer.query('select id from public.company_memberships where company_id=$1 and user_id=$2', [f.company, f.recipient]);
    assert.equal(members.rowCount, 0);
    console.log('PASS concurrency: invitation revocation prevents waiting activation');
  }
  {
    const f = await inviteFixture('deactivation before acceptance');
    const result = await race(f.a, f.recipient,
      (c) => c.query('select public.deactivate_employee($1,$2,$3)', [f.employee.id, f.employee.row_version, randomUUID()]), accept);
    assert.ifError(result.second.error);
    assert.equal(result.second.result.accepted, 0);
    const stored = await observer.query('select status,membership_id from public.employees where id=$1', [f.employee.id]);
    assert.deepEqual(stored.rows, [{ status: 'inactive', membership_id: null }]);
    console.log('PASS concurrency: HR deactivation prevents waiting invitation activation');
  }

  // Attendance scenarios reuse the same deterministic lock-wait harness.
  {
    const f = await fixture('attendance optimistic conflict');
    const employee = await asUser(f.a, (c) => save(c, f, payload('ATTENDANCE')));
    const mark = (c, status) => c.query('select public.mark_attendance($1,$2,$3,$4,$5,$6,$7)',
      [f.company, employee.id, '2026-10-01', status, 'Verified register', 0, randomUUID()]);
    const result = await race(f.a, f.b, (c) => mark(c,'present'), (c) => mark(c,'absent'));
    assert.equal(result.second.error?.code,'40001');
    const stored = await observer.query('select status from public.attendance_records where company_id=$1',[f.company]);
    assert.deepEqual(stored.rows,[{status:'present'}]);
    console.log('PASS concurrency: manual attendance versions prevent competing overwrite');
  }
  async function gpsFixture(label) {
    const f = await fixture(label);
    const branch = randomUUID(), employee = randomUUID();
    await observer.query("insert into public.branches(id,company_id,code,name,timezone) values($1,$2,'GPS','Test workplace','UTC')",[branch,f.company]);
    await observer.query("insert into public.employees(id,company_id,membership_id,branch_id,employee_code,full_name,hire_date) values($1,$2,$3,$4,'SELF','Test employee','2026-01-01')",
      [employee,f.company,f.memberA,branch]);
    await asUser(f.b, (c) => c.query('select public.save_attendance_policy($1,480,1440,true,100,0,$2)',[f.company,randomUUID()]));
    await asUser(f.b, (c) => c.query('select public.save_attendance_workplace($1,$2,19,72,150,true,0,$3)',[f.company,branch,randomUUID()]));
    return {...f,employee};
  }
  const punch = (c,f,key) => c.query("select public.punch_attendance($1,'in',19,72,10,$2) as result",[f.company,key]);
  {
    const f = await gpsFixture('GPS duplicate request');
    const key = randomUUID();
    const result = await race(f.a,f.a,(c)=>punch(c,f,key),(c)=>punch(c,f,key));
    assert.ifError(result.second.error);
    assert.deepEqual(result.first.rows[0], result.second.result.rows[0]);
    const counts = await observer.query('select (select count(*)::int from public.attendance_gps_events where company_id=$1) as events, (select count(*)::int from public.attendance_sessions where company_id=$1) as sessions',[f.company]);
    assert.deepEqual(counts.rows,[{events:1,sessions:1}]);
    console.log('PASS concurrency: simultaneous GPS retry creates one event and session');
  }
  {
    const f = await gpsFixture('GPS different duplicate keys');
    const result = await race(f.a,f.a,(c)=>punch(c,f,randomUUID()),(c)=>punch(c,f,randomUUID()));
    assert.equal(result.second.error?.message,'ALREADY_CHECKED_IN');
    console.log('PASS concurrency: new retry keys cannot create duplicate check-ins');
  }
  {
    const f = await fixture('attendance competing decisions');
    const employee = await asUser(f.a,(c)=>save(c,f,payload('REQUEST')));
    // A third synthetic requester avoids self-approval for both reviewers.
    const member = randomUUID();
    await observer.query("insert into public.company_memberships(id,company_id,user_id,display_name,role) values($1,$2,$3,'Test requester','employee')",[member,f.company,f.recipient]);
    await observer.query('update public.employees set membership_id=$1 where id=$2',[member,employee.id]);
    const request = await asUser(f.recipient, async(c)=>(await c.query("select public.request_attendance_correction($1,$2,'2026-10-01','present',null,null,'Forgot to mark attendance',0,$3) as result",[f.company,employee.id,randomUUID()])).rows[0].result);
    const decide=(c,approve)=>c.query('select public.decide_attendance_request($1,$2,$3,$4)',[request.id,approve,'Reviewed evidence',randomUUID()]);
    const result=await race(f.a,f.b,(c)=>decide(c,true),(c)=>decide(c,false));
    assert.equal(result.second.error?.message,'ATTENDANCE_ALREADY_DECIDED');
    const decisions=await observer.query('select decision from public.attendance_approvals where request_id=$1',[request.id]);
    assert.deepEqual(decisions.rows,[{decision:'approved'}]);
    console.log('PASS concurrency: competing reviewers persist one immutable decision');
  }

  const manualPunch = (c,f,kind,key) => c.query('select public.manual_punch_attendance($1,$2,$3,$4) as result',[f.company,kind,'Concurrency fixture',key]);
  async function manualFixture(label) {
    const f = await gpsFixture(label);
    await asUser(f.b,(c)=>c.query('select public.save_manual_attendance_policy($1,true,1,$2)',[f.company,randomUUID()]));
    await observer.query("update public.company_memberships set role='employee' where id=$1",[f.memberA]);
    return f;
  }
  {
    const f = await manualFixture('manual duplicate in');
    const key = randomUUID();
    const result = await race(f.a,f.a,(c)=>manualPunch(c,f,'in',key),(c)=>manualPunch(c,f,'in',key));
    assert.ifError(result.second.error);
    assert.deepEqual(result.first.rows[0],result.second.result.rows[0]);
    const count = await observer.query('select count(*)::int as n from public.attendance_manual_sessions where company_id=$1',[f.company]);
    assert.equal(count.rows[0].n,1);
    console.log('PASS concurrency: manual check-in retry creates one session');
    const outKey = randomUUID();
    const out = await race(f.a,f.a,(c)=>manualPunch(c,f,'out',outKey),(c)=>manualPunch(c,f,'out',outKey));
    assert.ifError(out.second.error);
    assert.deepEqual(out.first.rows[0],out.second.result.rows[0]);
    const request = await observer.query("select count(*)::int as n from public.attendance_requests where company_id=$1 and kind='manual_session'",[f.company]);
    assert.equal(request.rows[0].n,1);
    console.log('PASS concurrency: manual check-out retry creates one approval request');
  }
  for (const manualFirst of [true,false]) {
    const f = await manualFixture('manual versus GPS');
    const manual = (c)=>manualPunch(c,f,'in',randomUUID());
    const gps = (c)=>punch(c,f,randomUUID());
    const result = await race(f.a,f.a,manualFirst ? manual : gps,manualFirst ? gps : manual);
    assert.equal(result.second.error?.message,manualFirst ? 'MANUAL_SESSION_OPEN' : 'GPS_SESSION_OPEN');
    console.log('PASS concurrency: '+(manualFirst ? 'manual' : 'GPS')+' check-in blocks competing attendance mode');
  }

  async function leaveFixture(label) {
    const f=await fixture(label);
    const e=await asUser(f.a,c=>save(c,f,payload('LEAVE')));
    f.employee=e.id;
    const member=randomUUID();
    await observer.query("insert into public.company_memberships(id,company_id,user_id,display_name,role) values($1,$2,$3,'Leave employee','employee')",[member,f.company,f.recipient]);
    await observer.query('update public.employees set membership_id=$1 where id=$2',[member,e.id]);
    const year=new Date().getUTCFullYear()+1; f.day=`${year}-02-10`; f.next=`${year}-02-11`;
    await asUser(f.a,async c=>{
      await c.query('select public.save_work_calendar($1,$2,0,$3)',[f.company,[],randomUUID()]);
      const values={code:'TEST',name:'Test leave',effective_from:'2020-01-01',effective_to:'2099-12-31',paid:true,balance_required:true,allow_negative:false,annual_entitlement:20,accrual_frequency:'none',carry_forward_limit:0,maximum_balance:20,expiry_days:null,minimum_service_days:0,minimum_notice_days:0,document_required:false,half_day_allowed:true,approval_route:'admin',admin_override_allowed:false,count_weekly_offs:false,count_holidays:false};
      const policy=(await c.query('select public.create_leave_policy($1,$2,$3) as p',[f.company,values,randomUUID()])).rows[0].p;
      f.account=(await c.query('select public.create_leave_account($1,$2,$3,$4,$5) as a',[f.company,e.id,policy.id,`${year}-01-01`,randomUUID()])).rows[0].a.id;
      await c.query("select public.adjust_leave_balance($1,1,'opening','Synthetic opening', $2)",[f.account,randomUUID()]);
    });return f;
  }
  const applyLeave=(c,f,date,key)=>c.query("select public.submit_leave_request($1,$2,$3,$3,'full','Concurrent test request',null,$4) as r",[f.company,f.account,date,key]);
  {
    const f=await leaveFixture('leave reservation');
    const result=await race(f.recipient,f.recipient,c=>applyLeave(c,f,f.day,randomUUID()),c=>applyLeave(c,f,f.next,randomUUID()));
    assert.equal(result.second.error?.message,'INSUFFICIENT_LEAVE_BALANCE');
    const balance=await asUser(f.recipient,c=>c.query('select app_private.leave_balance($1) as b',[f.account]));
    assert.equal(Number(balance.rows[0].b.reserved),1);
    console.log('PASS concurrency: reservations cannot overspend one remaining day');
  }
  {
    const f=await leaveFixture('leave duplicate'); const key=randomUUID();
    const result=await race(f.recipient,f.recipient,c=>applyLeave(c,f,f.day,key),c=>applyLeave(c,f,f.day,key));
    assert.ifError(result.second.error);assert.deepEqual(result.first.rows[0],result.second.result.rows[0]);
    console.log('PASS concurrency: simultaneous leave retries reserve exactly once');
    const request=result.first.rows[0].r;
    const decide=(c,approved)=>c.query('select public.decide_leave_request($1,$2,$3,1,false,$4)',[request.id,approved,'Concurrent reviewed evidence',randomUUID()]);
    const review=await race(f.a,f.b,c=>decide(c,true),c=>decide(c,false));
    assert.ok(review.second.error,'second reviewer must fail');
    assert.ok(['40001','22023'].includes(review.second.error.code));
    const count=await observer.query('select count(*)::int as n from public.leave_decisions where request_id=$1',[request.id]);
    assert.equal(count.rows[0].n,1);
    console.log('PASS concurrency: competing leave decisions consume once');
  }

  async function payrollFixture(label) {
    const f=await fixture(label);
    const e=await asUser(f.a,c=>save(c,f,{...payload('PAY'),hire_date:'2020-01-01'}));f.employee=e.id;
    await observer.query("insert into public.attendance_records(company_id,employee_id,work_date,timezone,status,expected_minutes,max_session_minutes,updated_by) select $1,$2,d::date,'UTC','present',480,1440,$3 from generate_series('2020-10-01'::date,'2020-10-31'::date,interval '1 day') d",[f.company,e.id,f.memberA]);
    await asUser(f.a,async c=>{
      await c.query('select public.save_work_calendar($1,$2,0,$3)',[f.company,[],randomUUID()]);
      const policy={effective_from:'2020-01-01',effective_to:'2099-12-31',monthly_divisor:'calendar_days',paid_weekly_offs:false,paid_holidays:false,daily_hours:8,currency_scale:2,rounding:'half_up',finalization_enabled:true,statutory_reviewed:true,separate_reviewer:false,rules_note:'Synthetic isolated payroll policy; no statutory deductions.'};
      f.policy=(await c.query('select public.create_payroll_policy($1,$2,$3) as p',[f.company,policy,randomUUID()])).rows[0].p.id;
      await c.query('select public.create_salary_agreement($1,$2,$3,$4,$5)',[f.company,e.id,{effective_from:'2020-01-01',effective_to:'2020-12-31',pay_basis:'monthly',base_rate:'100.00',reason:'Synthetic concurrency agreement'},JSON.stringify([]),randomUUID()]);
      f.period=(await c.query("select public.create_payroll_period($1,'2020-10-01',$2,$3,$4) as p",[f.company,f.policy,[e.id],randomUUID()])).rows[0].p.id;
    });return f;
  }
  {
    const f=await payrollFixture('simultaneous payroll calculations');
    const calc=c=>c.query('select public.calculate_payroll_period($1,1,$2)',[f.period,randomUUID()]);
    const result=await race(f.a,f.b,calc,calc);assert.equal(result.second.error?.message,'STALE_VERSION');
    const count=await observer.query('select count(*)::int as n from public.payroll_items where period_id=$1',[f.period]);assert.equal(count.rows[0].n,1);
    console.log('PASS concurrency: competing payroll calculations retain one current revision');
    await asUser(f.a,c=>c.query("select public.review_payroll_period($1,2,'Reviewed concurrency fixture',false,$2)",[f.period,randomUUID()]));
    const finalize=c=>c.query("select public.review_payroll_period($1,3,'Finalize synthetic payroll',true,$2)",[f.period,randomUUID()]);
    const final=await race(f.a,f.b,finalize,finalize);assert.equal(final.second.error?.message,'IMMUTABLE_PAYROLL');
    const locks=await observer.query('select count(*)::int as n from public.workforce_period_locks where source_id=$1',[f.period]);assert.equal(locks.rows[0].n,1);
    console.log('PASS concurrency: competing finalizations create one immutable payroll and lock');
    const item=(await observer.query('select id from public.payroll_items where period_id=$1',[f.period])).rows[0].id;
    const pay=c=>c.query("select public.record_payroll_payment($1,60,'cash',$2,'2020-10-31','Synthetic record, no transfer',null,$3)",[item,randomUUID(),randomUUID()]);
    const payments=await race(f.a,f.b,pay,pay);assert.equal(payments.second.error?.message,'INVALID_PAYMENT_AMOUNT');
    const total=await observer.query('select sum(amount)::text as paid from public.payroll_payments where item_id=$1',[item]);assert.equal(Number(total.rows[0].paid),60);
    console.log('PASS concurrency: simultaneous payments cannot exceed outstanding net salary');
    const agreement=c=>c.query('select public.create_salary_agreement($1,$2,$3,$4,$5)',[f.company,f.employee,{effective_from:'2021-01-01',effective_to:'2021-12-31',pay_basis:'monthly',base_rate:'200.00',reason:'Concurrent next salary version'},JSON.stringify([]),randomUUID()]);
    const contracts=await race(f.a,f.b,agreement,agreement);assert.equal(contracts.second.error?.message,'SALARY_AGREEMENT_OVERLAP');
    console.log('PASS concurrency: overlapping salary agreements cannot be inserted concurrently');
  }
  return 22;
}
