# Phase 5: Salary Advances & Employee Loans — Design (LOCKED)

**Document Status:** Ready for Implementation  
**Date:** November 21, 2026  
**Scope:** Salary advance requests, employee loan applications, optional manager approval, repayment integration with payroll, and Flutter UI

---

## 1. Scope Decisions (LOCKED)

### Phase 5 Inclusions
- ✅ Advance requests (submit, manager review optional, admin approve/reject, disburse)
- ✅ Loan applications (submit, manager review optional, admin approve/reject, disburse)
- ✅ Repayment schedules (automatic at approval, fixed installments only)
- ✅ Scheduled repayments (automatic deduction via payroll, recorded in ledger)
- ✅ Reversals (admin-only, updates outstanding balance and ledger)
- ✅ Manager approval (optional, policy-driven)

### Phase 6+ Deferrals
- ⏸ Partial repayment (Phase 6+)
- ⏸ Early repayment (Phase 6+)
- ⏸ Rescheduling (Phase 6+)
- ⏸ Loan closure with partial outstanding (Phase 6+)

---

## 2. Loan Interest Formula (LOCKED)

**Default:** ZERO interest (no accrual unless explicitly configured per company)

**Formula (if interest rate > 0):**
```
total_interest = principal_amount × (approved_interest_rate / 100) × (approved_months / 12)
```

**Rounding Rule:**
- All calculations: HALF_UP rounding to 2 decimal places (INR paise precision)
- Use SQL `ROUND(value, 2)` with default HALF_UP behavior

**Installment Distribution:**
- Equal monthly installments: `monthly_amount = (principal + total_interest) / approved_months`
- Rounding: Calculate each installment, accumulate, put remainder on final installment
- Example:
  - Principal: 10,000
  - Rate: 5% annual
  - Months: 10
  - Interest: 10,000 × 0.05 × (10/12) = 416.67
  - Total: 10,416.67
  - Monthly: 10,416.67 / 10 = 1,041.67 each (last installment: 1,041.67)

**Baking-in Timeline:**
- Interest calculated at LOAN DISBURSAL time, not at application
- Schedule created with interest baked in; no ongoing accrual
- If interest rate changes between approval and disbursement: Use approved_interest_rate (not policy rate)

---

## 3. Manager Approval State Machine (LOCKED)

### Optional Manager Approval

Manager review is **OPTIONAL** and **POLICY-DRIVEN:**
- If `advance_policies.require_manager_approval = true`: Manager review REQUIRED
- If `advance_policies.require_manager_approval = false`: Skip manager review
- Same logic for `loan_policies.require_manager_approval`

### State Transitions

```
SUBMITTED
  ↓
  [IF require_manager_approval = true]
    ↓
  PENDING_MANAGER_REVIEW
    ↓
  [manager calls request_manager_review()]
    ↓
  MANAGER_REVIEWED
    ↓
  [IF require_manager_approval = false, skip this entire branch]

PENDING_ADMIN_APPROVAL
  ↓
  [admin calls approve_advance_by_admin() or approve_loan_by_admin()]
  ↓
APPROVED or REJECTED

```

### RPC Signatures

**1. Create Advance Request (Employee)**
```sql
SELECT rpc.create_advance_request(
  p_company_id uuid,
  p_employee_id uuid,
  p_requested_amount numeric,
  p_reason text,
  p_attachment_id uuid  -- optional
) RETURNS (advance_id uuid, status text)
```
- Validates advance_policies (effective_from/effective_to, min_service_days, max_single_advance, max_outstanding_balance)
- Validates employee tenure (hire_date + min_service_days <= today)
- Validates salary history: max_monthly_salary_fraction × recent_salary <= requested_amount
- Sets status based on policy: 
  - If require_manager_approval: status = 'PENDING_MANAGER_REVIEW'
  - Else: status = 'PENDING_ADMIN_APPROVAL'

**2. Request Manager Review (Manager)**
```sql
SELECT rpc.request_manager_review(
  p_company_id uuid,
  p_table_name text,  -- 'advance_requests' or 'loan_applications'
  p_request_id uuid,
  p_recommendation text
) RETURNS (reviewed_at timestamptz)
```
- Validates caller is manager of employee
- Sets status = 'MANAGER_REVIEWED'
- Records manager_recommendation, manager_reviewed_by, manager_reviewed_at
- Auto-transitions to 'PENDING_ADMIN_APPROVAL'

**3. Approve/Reject by Admin**
```sql
SELECT rpc.approve_advance_by_admin(
  p_company_id uuid,
  p_advance_request_id uuid,
  p_approved_amount numeric,
  p_repayment_months integer,
  p_approval_reason text,
  p_manager_review_id uuid  -- optional; validates prior review if policy required
) RETURNS (status text, disbursement_required boolean)
```
- Validates manager_review_id if policy.require_manager_approval = true
- Sets status = 'APPROVED'
- Records admin_approved_by, admin_approved_at, admin_approval_reason
- Returns disbursement_required = true

**4. Reject by Admin**
```sql
SELECT rpc.reject_advance_by_admin(
  p_company_id uuid,
  p_advance_request_id uuid,
  p_rejection_reason text
) RETURNS (status text)
```
- Sets status = 'REJECTED'
- Records rejected_by, rejected_at, rejection_reason

**5. Disburse Advance**
```sql
SELECT rpc.disburse_advance(
  p_company_id uuid,
  p_advance_request_id uuid,
  p_disbursement_date date,
  p_source_key text
) RETURNS (status text, first_repayment_due_date date, monthly_installment numeric)
```
- Validates advance status = 'APPROVED'
- Validates disbursement_date >= approved_date
- Queries payroll_periods to find NEXT period after disbursement_date
- Sets first_installment_due_date = end of that next payroll period
- Creates advance_repayments ledger entries (scheduled installments only)
- Sets status = 'DISBURSED'
- Idempotent via source_key

**6. Similar RPCs for Loans**
- `create_loan_application()` - same validation logic
- `request_manager_review()` - same implementation (table_name param)
- `approve_loan_by_admin()` - calculates interest, creates schedule
- `reject_loan_by_admin()`
- `disburse_loan()` - same first-due-date logic

---

## 4. Advance First-Installment-Due-Date Calculation (LOCKED)

### Rule
**First installment due date = End of NEXT payroll period after approval**

### Algorithm
1. Approval timestamp: `T_approval`
2. Query `payroll_periods` for company, ordered by `period_end_date ASC`
3. Find first period where `period_end_date > T_approval::date`
4. Use that period's `period_end_date` as `first_installment_due_date`
5. Create ledger entries for each scheduled repayment with due_date = first_installment_due_date + (installment_number - 1) × 1 month

### Example
- Advance approved: 20 Nov 2026 (Thursday)
- Company payroll period: Calendar month (1st–30th)
- Next period: Dec 1–31, ends 31 Dec 2026
- First installment due: 31 Dec 2026
- If repayment_months = 3: installments due 31-Dec, 31-Jan, 28-Feb

---

## 5. Manager Linkage Verification (LOCKED)

**Table:** `manager_assignments(company_id, manager_membership_id, employee_id, assigned_at, ended_at, assigned_by)`

**Not Scalar:** No `manager_id` field on `employees` table; use JOIN for all queries.

**Current Manager Check:**
```sql
EXISTS (
  SELECT 1 
  FROM manager_assignments ma
  WHERE ma.company_id = ? 
    AND ma.manager_membership_id = ?  -- or ca.id for context
    AND ma.employee_id = ?
    AND ma.ended_at IS NULL
)
```

**Is_Manager() RLS Helper:**
```sql
CREATE FUNCTION public.is_manager(
  p_company_id uuid,
  p_employee_id uuid
) RETURNS boolean AS $$
  SELECT EXISTS (
    SELECT 1 
    FROM manager_assignments ma
    WHERE ma.company_id = p_company_id
      AND ma.manager_membership_id = auth_user_id()  -- or equivalent
      AND ma.employee_id = p_employee_id
      AND ma.ended_at IS NULL
  );
$$ LANGUAGE sql;
```

---

## 6. Database Schema (Migrations)

### 2.1 New Tables for Salary Advances

#### Table: `advance_policies`
```sql
create table public.advance_policies (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id),
  version integer not null,
  effective_from date not null,
  effective_to date not null check(effective_to >= effective_from),
  
  -- Eligibility and limits
  min_service_days integer not null check(min_service_days >= 0),
  max_outstanding_balance numeric(20,4) not null check(max_outstanding_balance > 0),
  max_single_advance numeric(20,4) not null check(max_single_advance > 0),
  max_monthly_salary_fraction numeric(5,2) not null check(max_monthly_salary_fraction > 0 and max_monthly_salary_fraction <= 1),
  
  -- Repayment
  default_repayment_months integer not null check(default_repayment_months between 1 and 12),
  max_repayment_months integer not null check(max_repayment_months between 1 and 24),
  
  -- Approval
  require_manager_approval boolean not null default false,
  require_supporting_document boolean not null default false,
  
  created_by uuid not null,
  created_at timestamptz not null default now(),
  
  unique(company_id, id),
  unique(company_id, version),
  foreign key(company_id, created_by) references public.company_memberships(company_id, id)
);
-- RLS: admin only
```

#### Table: `advance_requests`
```sql
create table public.advance_requests (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null,
  employee_id uuid not null,
  
  requested_amount numeric(20,4) not null check(requested_amount > 0 and requested_amount < 1000000000),
  reason text not null check(length(btrim(reason)) between 10 and 1000),
  attachment_id uuid,
  
  status text not null default 'SUBMITTED' check(status in ('SUBMITTED','PENDING_MANAGER_REVIEW','MANAGER_REVIEWED','PENDING_ADMIN_APPROVAL','APPROVED','REJECTED','DISBURSED','CANCELLED')),
  
  -- Manager approval (optional)
  manager_reviewed_at timestamptz,
  manager_reviewed_by uuid,
  manager_recommendation text check(manager_recommendation is null or length(btrim(manager_recommendation)) between 5 and 500),
  
  -- Admin approval
  admin_approved_at timestamptz,
  admin_approved_by uuid,
  approved_amount numeric(20,4),
  admin_approval_reason text check(admin_approval_reason is null or length(btrim(admin_approval_reason)) between 5 and 500),
  
  -- Disbursement
  disbursed_at timestamptz,
  disbursed_by uuid,
  disbursement_amount numeric(20,4),
  repayment_months integer,
  first_installment_due_date date,
  
  -- Rejection/Cancellation
  rejected_at timestamptz,
  rejected_by uuid,
  rejection_reason text check(rejection_reason is null or length(btrim(rejection_reason)) between 5 and 500),
  cancelled_at timestamptz,
  cancelled_by uuid,
  cancellation_reason text check(cancellation_reason is null or length(btrim(cancellation_reason)) between 5 and 500),
  
  submitted_by uuid not null,
  submitted_at timestamptz not null default now(),
  row_version bigint not null default 1,
  
  unique(company_id, id),
  foreign key(company_id, employee_id) references public.employees(company_id, id),
  foreign key(company_id, attachment_id) references public.leave_attachments(company_id, id),
  foreign key(company_id, manager_reviewed_by) references public.company_memberships(company_id, id),
  foreign key(company_id, admin_approved_by) references public.company_memberships(company_id, id),
  foreign key(company_id, disbursed_by) references public.company_memberships(company_id, id),
  foreign key(company_id, rejected_by) references public.company_memberships(company_id, id),
  foreign key(company_id, cancelled_by) references public.company_memberships(company_id, id),
  foreign key(company_id, submitted_by) references public.company_memberships(company_id, id)
);

create index advance_request_scope on public.advance_requests(company_id, employee_id, status, submitted_at);
create index advance_request_admin_scope on public.advance_requests(company_id, status, submitted_at);
-- RLS: employees see own; managers see assigned scope; admin sees all
```

#### Table: `advance_repayments` (PHASE 5: kind IN ('installment', 'reversal') only)
```sql
create table public.advance_repayments (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null,
  employee_id uuid not null,
  advance_id uuid not null,
  
  kind text not null check(kind in ('installment', 'reversal')),  -- Phase 5 scope
  amount numeric(20,4) not null check(amount <> 0),
  repayment_date date not null,
  
  payroll_adjustment_id uuid,
  payroll_period_id uuid,
  
  source_key text not null check(length(source_key) between 1 and 160),
  reason text not null check(length(btrim(reason)) between 5 and 500),
  actor_id uuid not null,
  created_at timestamptz not null default now(),
  
  unique(advance_id, source_key),
  unique(company_id, id),
  foreign key(company_id, employee_id) references public.employees(company_id, id),
  foreign key(company_id, advance_id) references public.advance_requests(company_id, id),
  foreign key(company_id, actor_id) references public.company_memberships(company_id, id),
  foreign key(company_id, payroll_adjustment_id) references public.payroll_adjustments(company_id, id),
  foreign key(company_id, payroll_period_id) references public.payroll_periods(company_id, id),
  
  check (repayment_date >= (SELECT disbursed_at::date FROM advance_requests WHERE company_id = advance_repayments.company_id AND id = advance_repayments.advance_id))
);

create index advance_repayment_scope on public.advance_repayments(company_id, employee_id, advance_id, repayment_date);
-- RLS: similar to salary_reader; employee sees own; admin sees all
```

### 2.2 New Tables for Employee Loans

#### Table: `loan_policies`
```sql
create table public.loan_policies (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id),
  version integer not null,
  effective_from date not null,
  effective_to date not null check(effective_to >= effective_from),
  
  min_service_days integer not null check(min_service_days >= 0),
  max_outstanding_balance numeric(20,4) not null check(max_outstanding_balance > 0),
  max_single_loan_amount numeric(20,4) not null check(max_single_loan_amount > 0),
  max_single_loan_months integer not null check(max_single_loan_months between 12 and 60),
  
  default_interest_rate numeric(6,4) not null check(default_interest_rate >= 0 and default_interest_rate <= 100),
  allow_employee_interest_rate_request boolean not null default false,
  
  require_manager_approval boolean not null default false,
  require_supporting_document boolean not null default false,
  admin_approval_threshold_months integer not null check(admin_approval_threshold_months between 12 and 60),
  
  created_by uuid not null,
  created_at timestamptz not null default now(),
  
  unique(company_id, id),
  unique(company_id, version),
  foreign key(company_id, created_by) references public.company_memberships(company_id, id)
);
-- RLS: admin only
```

#### Table: `loan_applications`
```sql
create table public.loan_applications (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null,
  employee_id uuid not null,
  
  principal_amount numeric(20,4) not null check(principal_amount > 0 and principal_amount < 1000000000),
  requested_months integer not null check(requested_months between 12 and 60),
  requested_interest_rate numeric(6,4) check(requested_interest_rate is null or (requested_interest_rate >= 0 and requested_interest_rate <= 100)),
  reason text not null check(length(btrim(reason)) between 10 and 1000),
  attachment_id uuid,
  
  status text not null default 'SUBMITTED' check(status in ('SUBMITTED','PENDING_MANAGER_REVIEW','MANAGER_REVIEWED','PENDING_ADMIN_APPROVAL','APPROVED','REJECTED','DISBURSED','ACTIVE','CLOSED','CANCELLED')),
  
  -- Manager approval (optional)
  manager_reviewed_at timestamptz,
  manager_reviewed_by uuid,
  manager_recommendation text check(manager_recommendation is null or length(btrim(manager_recommendation)) between 5 and 500),
  
  -- Admin approval
  admin_approved_at timestamptz,
  admin_approved_by uuid,
  approved_principal_amount numeric(20,4),
  approved_months integer,
  approved_interest_rate numeric(6,4),
  approval_reason text check(approval_reason is null or length(btrim(approval_reason)) between 5 and 500),
  
  -- Disbursement & Schedule
  disbursed_at timestamptz,
  disbursed_by uuid,
  disbursement_amount numeric(20,4),
  first_installment_due_date date,
  monthly_installment_amount numeric(20,4),
  total_interest_amount numeric(20,4),
  total_amount_due numeric(20,4),
  
  -- Closure
  closed_at timestamptz,
  closed_by uuid,
  closure_reason text check(closure_reason is null or length(btrim(closure_reason)) between 5 and 500),
  
  -- Rejection/Cancellation
  rejected_at timestamptz,
  rejected_by uuid,
  rejection_reason text check(rejection_reason is null or length(btrim(rejection_reason)) between 5 and 500),
  cancelled_at timestamptz,
  cancelled_by uuid,
  cancellation_reason text check(cancellation_reason is null or length(btrim(cancellation_reason)) between 5 and 500),
  
  submitted_by uuid not null,
  submitted_at timestamptz not null default now(),
  row_version bigint not null default 1,
  
  unique(company_id, id),
  foreign key(company_id, employee_id) references public.employees(company_id, id),
  foreign key(company_id, attachment_id) references public.leave_attachments(company_id, id),
  foreign key(company_id, manager_reviewed_by) references public.company_memberships(company_id, id),
  foreign key(company_id, admin_approved_by) references public.company_memberships(company_id, id),
  foreign key(company_id, disbursed_by) references public.company_memberships(company_id, id),
  foreign key(company_id, closed_by) references public.company_memberships(company_id, id),
  foreign key(company_id, rejected_by) references public.company_memberships(company_id, id),
  foreign key(company_id, cancelled_by) references public.company_memberships(company_id, id),
  foreign key(company_id, submitted_by) references public.company_memberships(company_id, id)
);

create index loan_app_scope on public.loan_applications(company_id, employee_id, status, submitted_at);
create index loan_app_admin_scope on public.loan_applications(company_id, status, submitted_at);
-- RLS: employees see own; managers see assigned scope; admin sees all
```

#### Table: `loan_repayment_schedules`
```sql
create table public.loan_repayment_schedules (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null,
  loan_id uuid not null,
  
  installment_number integer not null check(installment_number >= 1),
  due_date date not null,
  principal_amount numeric(20,4) not null check(principal_amount >= 0),
  interest_amount numeric(20,4) not null check(interest_amount >= 0),
  total_due numeric(20,4) not null check(total_due > 0),
  
  paid_amount numeric(20,4) default 0 check(paid_amount >= 0 and paid_amount <= total_due),
  status text not null default 'PENDING' check(status in ('PENDING', 'PARTIALLY_PAID', 'PAID')),
  
  created_at timestamptz not null default now(),
  
  unique(company_id, id),
  unique(loan_id, installment_number),
  foreign key(company_id, loan_id) references public.loan_applications(company_id, id)
);

create index loan_schedule_scope on public.loan_repayment_schedules(company_id, loan_id, due_date);
-- RLS: similar to salary_reader; employee sees own; admin sees all
```

#### Table: `loan_repayments` (PHASE 5: kind IN ('installment', 'reversal') only)
```sql
create table public.loan_repayments (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null,
  employee_id uuid not null,
  loan_id uuid not null,
  schedule_installment_id uuid,
  
  kind text not null check(kind in ('installment', 'reversal')),  -- Phase 5 scope
  amount numeric(20,4) not null check(amount <> 0),
  repayment_date date not null,
  
  payroll_adjustment_id uuid,
  payroll_period_id uuid,
  
  source_key text not null check(length(source_key) between 1 and 160),
  reason text not null check(length(btrim(reason)) between 5 and 500),
  actor_id uuid not null,
  created_at timestamptz not null default now(),
  
  unique(loan_id, source_key),
  unique(company_id, id),
  foreign key(company_id, employee_id) references public.employees(company_id, id),
  foreign key(company_id, loan_id) references public.loan_applications(company_id, id),
  foreign key(company_id, schedule_installment_id) references public.loan_repayment_schedules(company_id, id),
  foreign key(company_id, actor_id) references public.company_memberships(company_id, id),
  foreign key(company_id, payroll_adjustment_id) references public.payroll_adjustments(company_id, id),
  foreign key(company_id, payroll_period_id) references public.payroll_periods(company_id, id),
  
  check (repayment_date >= (SELECT disbursed_at::date FROM loan_applications WHERE company_id = loan_repayments.company_id AND id = loan_repayments.loan_id))
);

create index loan_repayment_scope on public.loan_repayments(company_id, employee_id, loan_id, repayment_date);
-- RLS: similar to salary_reader; employee sees own; admin sees all
```

---

## 7. RLS Policies (Summary)

All tables use:
1. `salary_reader()` for payroll access (existing Phase 4 function)
2. `is_manager()` check via `manager_assignments` JOIN for manager scope
3. Employee sees own records only
4. Admin sees all

---

## 8. Payroll Integration Idempotency (LOCKED)

**Unique Constraints on `payroll_adjustments`:**
```sql
UNIQUE(company_id, payroll_period_id, employee_id, category, source_advance_id) WHERE source_advance_id IS NOT NULL
UNIQUE(company_id, payroll_period_id, employee_id, category, source_loan_id) WHERE source_loan_id IS NOT NULL
```

This prevents duplicate deductions for the same advance/loan in the same payroll period.

**RPC Deduction Logic:**
1. Query outstanding balance (approved_amount - sum of repayments)
2. If outstanding > 0 AND payroll_period is eligible:
   - Check for existing payroll_adjustment via unique constraint
   - If exists: return existing (idempotent)
   - Else: insert new payroll_adjustment and advance_repayments/loan_repayments ledger entry
3. Record source_key for idempotency

---

## 9. Implementation Sequence

1. Create 4 migrations (numbered 202611200008–202611200011):
   - 202611200008_advances_foundation.sql (policies, requests)
   - 202611200009_advances_ledger.sql (repayments, RLS)
   - 202611200010_loans_foundation.sql (policies, applications, schedules)
   - 202611200011_loans_ledger.sql (repayments, RLS, RPCs)

2. Implement Flutter Models (lib/models/)
3. Implement Flutter Services (lib/services/)
4. Implement Flutter Screens (lib/screens/)
5. Implement Tests (test/)
6. Run Quality Checks (flutter analyze, flutter test)

---

## 10. Testing Checklist

- [ ] Unit tests: advance/loan eligibility, interest calculation, balance computation
- [ ] Database tests: RLS policies, foreign keys, unique constraints, concurrency
- [ ] Integration tests: approval workflows, payroll deduction, reversals
- [ ] Negative tests: unauthorized access, invalid amounts, duplicate deductions
- [ ] Android emulator testing: UI workflows, error handling

---

**END OF LOCKED DESIGN**
