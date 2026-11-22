# Phase 5: Salary Advances & Employee Loans — Design (REVISED)

**Document Status:** Ready for Implementation  
**Date:** November 21, 2026 (Revised with Scope Decisions Locked)  
**Scope:** Salary advance requests, employee loan applications, optional manager approval, repayment integration with payroll, and Flutter UI

---

## 1. Design Overview

Phase 5 extends the existing Workforce application with two distinct but related financial products:

- **Salary Advances:** Short-term cash advances against future salary, typically repaid over 1–3 months via payroll deduction.
- **Employee Loans:** Structured loans with principal, configurable interest, and fixed installment schedules, typically repaid over 12–60 months.

Both features integrate with the payroll engine (Phase 4) to automatically deduct approved and due repayments. The design reuses existing approval workflow patterns from leave management (Phase 3), leverages payroll immutability safeguards, and enforces company-scoped Row-Level Security (RLS).

### Key Architectural Decisions

1. **Ledger-Based Repayment Tracking:** Both advances and loans use immutable ledger tables (similar to `leave_ledger` from Phase 3). This enables reversal, audit trails, and flexible partial-payment scenarios without storing redundant balances.

2. **Read-Time Outstanding Balance Calculation:** Outstanding balances are calculated on read (approved amount – sum of repayments) rather than stored, preventing mismatch between calculated totals and recorded payments. This pattern mirrors payroll's existing outstanding-payment calculation.

3. **Payroll Deduction via `payroll_adjustments`:** Repayments are recorded as deduction-type `payroll_adjustments` with category `'advance_recovery'` (already reserved in Phase 4) or a new category `'loan_repayment'`. A new table `repayment_allocations` links each deduction to the source advance or loan for audit.

4. **Idempotent Commands:** All RPC operations use `p_key` idempotent retry keys (consistent with leave, attendance, payroll patterns). Repeated submissions with the same key return the same result without duplicate state changes.

5. **Immutability & Finalization:** Once an advance is disbursed or a loan is active, only reversals (for admin) are permitted. Finalized payroll cannot be re-opened to modify deductions; corrections are recorded as separate reversals with audit.

6. **Company Scope & RLS:** All tables use composite foreign keys `(company_id, id)` and `(company_id, employee_id)`. RLS policies extend `salary_reader()` and add `is_manager()` checks for optional manager review.

7. **No Interest Calculation in DB:** Interest is zero by default. If configured, the loan application captures a requested rate; approval can override it. Interest is applied once (at disbursal or on first repayment calculation) and included in the principal for installment scheduling. No ongoing interest accrual.

---

## 2. Database Schema (Migrations)

### 2.1 New Tables for Salary Advances

**Table: `advance_policies`** (company configuration)
```sql
create table public.advance_policies (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id),
  version integer not null,
  effective_from date not null,
  effective_to date not null check(effective_to >= effective_from),
  
  -- Eligibility and limits
  min_service_days integer not null check(min_service_days >= 0),  -- min days employed
  max_outstanding_balance numeric(20,4) not null check(max_outstanding_balance > 0),  -- max total advances at once
  max_single_advance numeric(20,4) not null check(max_single_advance > 0),
  max_monthly_salary_fraction numeric(5,2) not null check(max_monthly_salary_fraction > 0 and max_monthly_salary_fraction <= 1),  -- 0.5 = 50% of monthly
  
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

-- RLS: Admin only read
```

**Table: `advance_requests`** (employee requests)
```sql
create table public.advance_requests (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null,
  employee_id uuid not null,
  
  -- Request details
  requested_amount numeric(20,4) not null check(requested_amount > 0 and requested_amount < 1000000000),
  reason text not null check(length(btrim(reason)) between 10 and 1000),
  attachment_id uuid,  -- optional supporting document
  
  -- Status lifecycle
  status text not null default 'pending' check(status in ('pending','approved','rejected','disbursed','cancelled')),
  current_step integer not null default 1 check(current_step in (1, 2, 3)),  -- 1: employee, 2: manager review, 3: admin approval
  
  -- Approval trail
  approved_amount numeric(20,4),
  manager_reviewed_at timestamptz,
  manager_reviewed_by uuid,
  manager_recommendation text check(manager_recommendation is null or length(btrim(manager_recommendation)) between 5 and 500),
  admin_approved_at timestamptz,
  admin_approved_by uuid,
  admin_approval_reason text check(admin_approval_reason is null or length(btrim(admin_approval_reason)) between 5 and 500),
  
  -- Disbursement
  disbursed_at timestamptz,
  disbursed_by uuid,
  disbursement_amount numeric(20,4),  -- approved_amount at time of disbursement
  repayment_months integer,
  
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
  foreign key(company_id, attachment_id) references public.leave_attachments(company_id, id),  -- reuse leave attachments bucket
  foreign key(company_id, manager_reviewed_by) references public.company_memberships(company_id, id),
  foreign key(company_id, admin_approved_by) references public.company_memberships(company_id, id),
  foreign key(company_id, disbursed_by) references public.company_memberships(company_id, id),
  foreign key(company_id, rejected_by) references public.company_memberships(company_id, id),
  foreign key(company_id, cancelled_by) references public.company_memberships(company_id, id),
  foreign key(company_id, submitted_by) references public.company_memberships(company_id, id)
);

create index advance_request_scope on public.advance_requests(company_id, employee_id, status, submitted_at);
create index advance_request_admin_scope on public.advance_requests(company_id, status, submitted_at);

-- RLS: employees see own; managers see assigned scope (if configured); admin sees all
```

**Table: `advance_repayments`** (immutable ledger)
```sql
create table public.advance_repayments (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null,
  employee_id uuid not null,
  advance_id uuid not null,
  
  -- Repayment info
  kind text not null check(kind in ('installment','partial','full','reversal')),  -- installment: scheduled; partial: early/extra; full: lump; reversal: admin undo
  amount numeric(20,4) not null check(amount <> 0),  -- negative for reversals
  repayment_date date not null,
  
  -- Payroll integration
  payroll_adjustment_id uuid,  -- links to payroll_adjustments(company_id, id) after deduction
  payroll_period_id uuid,  -- references payroll_periods(company_id, id)
  
  -- Audit
  source_key text not null check(length(source_key) between 1 and 160),  -- idempotent retry key
  reason text not null check(length(btrim(reason)) between 5 and 500),
  actor_id uuid not null,
  created_at timestamptz not null default now(),
  
  unique(advance_id, source_key),
  unique(company_id, id),
  foreign key(company_id, employee_id) references public.employees(company_id, id),
  foreign key(company_id, advance_id) references public.advance_requests(company_id, id),
  foreign key(company_id, actor_id) references public.company_memberships(company_id, id),
  foreign key(company_id, payroll_adjustment_id) references public.payroll_adjustments(company_id, id),
  foreign key(company_id, payroll_period_id) references public.payroll_periods(company_id, id)
);

create index advance_repayment_scope on public.advance_repayments(company_id, employee_id, advance_id, repayment_date);

-- RLS: similar to salary_reader; employee sees own; admin sees all
```

---

### 2.2 New Tables for Employee Loans

**Table: `loan_policies`** (company configuration)
```sql
create table public.loan_policies (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id),
  version integer not null,
  effective_from date not null,
  effective_to date not null check(effective_to >= effective_from),
  
  -- Eligibility
  min_service_days integer not null check(min_service_days >= 0),
  max_outstanding_balance numeric(20,4) not null check(max_outstanding_balance > 0),  -- total loans at once
  max_single_loan_amount numeric(20,4) not null check(max_single_loan_amount > 0),
  max_single_loan_months integer not null check(max_single_loan_months between 12 and 60),
  
  -- Interest (default zero)
  default_interest_rate numeric(6,4) not null check(default_interest_rate >= 0 and default_interest_rate <= 100),
  allow_employee_interest_rate_request boolean not null default false,
  
  -- Approval
  require_manager_approval boolean not null default false,
  require_supporting_document boolean not null default false,
  admin_approval_threshold_months integer not null check(admin_approval_threshold_months between 12 and 60),  -- loans above this need manager approval
  
  created_by uuid not null,
  created_at timestamptz not null default now(),
  
  unique(company_id, id),
  unique(company_id, version),
  foreign key(company_id, created_by) references public.company_memberships(company_id, id)
);

-- RLS: Admin only read
```

**Table: `loan_applications`** (employee applications)
```sql
create table public.loan_applications (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null,
  employee_id uuid not null,
  
  -- Application details
  principal_amount numeric(20,4) not null check(principal_amount > 0 and principal_amount < 1000000000),
  requested_months integer not null check(requested_months between 12 and 60),
  requested_interest_rate numeric(6,4) check(requested_interest_rate is null or (requested_interest_rate >= 0 and requested_interest_rate <= 100)),
  reason text not null check(length(btrim(reason)) between 10 and 1000),
  attachment_id uuid,
  
  -- Status lifecycle
  status text not null default 'pending' check(status in ('pending','approved','rejected','disbursed','active','closed','cancelled')),
  current_step integer not null default 1 check(current_step in (1, 2, 3, 4)),  -- 1: employee, 2: manager review (if configured), 3: admin approval, 4: disbursement
  
  -- Approval trail
  manager_reviewed_at timestamptz,
  manager_reviewed_by uuid,
  manager_recommendation text check(manager_recommendation is null or length(btrim(manager_recommendation)) between 5 and 500),
  
  admin_approved_at timestamptz,
  admin_approved_by uuid,
  approved_principal_amount numeric(20,4),
  approved_months integer,
  approved_interest_rate numeric(6,4),  -- admin-set rate, may differ from requested
  approval_reason text check(approval_reason is null or length(btrim(approval_reason)) between 5 and 500),
  
  -- Disbursement
  disbursed_at timestamptz,
  disbursed_by uuid,
  disbursement_amount numeric(20,4),  -- approved_principal_amount
  
  -- Repayment schedule (calculated at disbursal)
  first_installment_due_date date,
  monthly_installment_amount numeric(20,4),
  total_interest_amount numeric(20,4),  -- calculated; principal + interest total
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

-- RLS: employees see own; managers see assigned scope (if configured); admin sees all
```

**Table: `loan_repayment_schedules`** (immutable schedule)
```sql
create table public.loan_repayment_schedules (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null,
  loan_id uuid not null,
  
  -- Schedule entry
  installment_number integer not null check(installment_number >= 1),
  due_date date not null,
  principal_amount numeric(20,4) not null check(principal_amount >= 0),
  interest_amount numeric(20,4) not null check(interest_amount >= 0),
  total_due numeric(20,4) not null check(total_due > 0),
  
  -- Payment status
  paid_amount numeric(20,4) not null default 0 check(paid_amount >= 0),
  status text not null default 'pending' check(status in ('pending','partial','paid','overdue','waived')),
  paid_on date,
  
  unique(loan_id, installment_number),
  unique(company_id, id),
  foreign key(company_id, loan_id) references public.loan_applications(company_id, id)
);

create index loan_schedule_scope on public.loan_repayment_schedules(company_id, loan_id, due_date, status);

-- RLS: similar to salary_reader
```

**Table: `loan_repayments`** (immutable ledger)
```sql
create table public.loan_repayments (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null,
  employee_id uuid not null,
  loan_id uuid not null,
  
  -- Repayment info
  kind text not null check(kind in ('scheduled','early','partial','full','reversal')),  -- scheduled: installment; early: ahead of schedule; partial: partial inst.; full: close loan early; reversal: admin undo
  amount numeric(20,4) not null check(amount <> 0),  -- negative for reversals
  repayment_date date not null,
  
  -- Allocation (which schedules does this repay?)
  against_schedule_ids uuid[] not null,  -- array of schedule IDs this repayment covers
  
  -- Payroll integration
  payroll_adjustment_id uuid,
  payroll_period_id uuid,
  
  -- Audit
  source_key text not null check(length(source_key) between 1 and 160),  -- idempotent retry key
  reason text not null check(length(btrim(reason)) between 5 and 500),
  actor_id uuid not null,
  created_at timestamptz not null default now(),
  
  unique(loan_id, source_key),
  unique(company_id, id),
  foreign key(company_id, employee_id) references public.employees(company_id, id),
  foreign key(company_id, loan_id) references public.loan_applications(company_id, id),
  foreign key(company_id, actor_id) references public.company_memberships(company_id, id),
  foreign key(company_id, payroll_adjustment_id) references public.payroll_adjustments(company_id, id),
  foreign key(company_id, payroll_period_id) references public.payroll_periods(company_id, id)
);

create index loan_repayment_scope on public.loan_repayments(company_id, employee_id, loan_id, repayment_date);

-- RLS: similar to salary_reader
```

**Table: `loan_repayment_allocations`** (tracks schedule-to-repayment mapping)
```sql
create table public.loan_repayment_allocations (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null,
  schedule_id uuid not null,
  repayment_id uuid not null,
  
  allocated_amount numeric(20,4) not null check(allocated_amount > 0),
  
  unique(company_id, id),
  unique(schedule_id, repayment_id),  -- each schedule-repayment pair only once
  foreign key(company_id, schedule_id) references public.loan_repayment_schedules(company_id, id),
  foreign key(company_id, repayment_id) references public.loan_repayments(company_id, id)
);

-- RLS: similar to salary_reader
```

**Table: `advance_attachments` / Reuse** `leave_attachments`
- Reuse the existing `leave_attachments` table and `workforce-leave-documents` storage bucket.
- Namespace by `company_id` and `employee_id`.

---

### 2.3 Updates to Existing Tables

**`payroll_adjustments` category expansion:**
- Existing categories: `'bonus', 'overtime', 'advance_recovery', 'expense', 'fine', 'adjustment'`
- Add new category: `'loan_repayment'` (for clarity, though `advance_recovery` covers advances)
- Add optional column `source_advance_id` and `source_loan_id` for linking:
  ```sql
  alter table public.payroll_adjustments 
    add column source_advance_id uuid references public.advance_requests(company_id, id),
    add column source_loan_id uuid references public.loan_applications(company_id, id);
  ```

---

### 2.4 RLS Policies

#### For Advance Tables

```sql
-- advance_policies: Admin only
create policy admin_read_advance_policies 
  on public.advance_policies for select to authenticated 
  using (app_private.is_admin(company_id));

-- advance_requests: employee sees own; manager sees assigned scope (if configured); admin sees all
create policy employee_read_advance_requests 
  on public.advance_requests for select to authenticated 
  using (
    app_private.salary_reader(company_id, employee_id)  -- employee sees own; admin sees all
    or app_private.is_manager(company_id, employee_id)  -- manager sees assigned employees
  );

-- advance_repayments: similar
create policy employee_read_advance_repayments 
  on public.advance_repayments for select to authenticated 
  using (
    app_private.salary_reader(company_id, employee_id)
    or app_private.is_manager(company_id, employee_id)
  );
```

#### For Loan Tables

```sql
-- Similar to advances; loan_policies: Admin only
-- loan_applications, loan_repayments: employee/manager/admin scope
-- loan_repayment_schedules: visible to employee and admin
```

#### New RLS Helper Functions

```sql
-- Check if authenticated user is a manager for the given employee
create function app_private.is_manager(p_company uuid, p_employee uuid) returns boolean 
  language sql stable security definer set search_path='' as $$
  select exists(
    select 1 from public.employees e
    where e.company_id = p_company and e.id = p_employee
    and e.manager_id = (app_private.membership(p_company)).id
  );
$$;
```

---

## 3. Flutter Screens & Navigation

### 3.1 Feature Structure

Following the existing pattern:

```
features/
  ├── advances/
  │   ├── domain/
  │   │   ├── advance_repository.dart
  │   │   ├── models.dart
  │   │   └── advance_use_case.dart
  │   ├── data/
  │   │   └── supabase_advance_repository.dart
  │   └── presentation/
  │       ├── advance_screen.dart           # Dashboard (Admin/Manager/Employee)
  │       ├── request_advance_dialog.dart   # Request form
  │       ├── approve_advance_dialog.dart   # Admin/Manager approval
  │       └── advance_detail_screen.dart    # View request, repayment history
  │
  ├── loans/
  │   ├── domain/
  │   │   ├── loan_repository.dart
  │   │   ├── models.dart
  │   │   └── loan_use_case.dart
  │   ├── data/
  │   │   └── supabase_loan_repository.dart
  │   └── presentation/
  │       ├── loan_screen.dart              # Dashboard (Admin/Manager/Employee)
  │       ├── apply_loan_dialog.dart        # Loan application form
  │       ├── approve_loan_dialog.dart      # Admin/Manager approval
  │       ├── loan_detail_screen.dart       # Loan details, schedule, repayment history
  │       └── loan_schedule_view.dart       # Installment schedule
```

### 3.2 Admin Screens

#### **Advances Dashboard**
- **Pending Requests:** List of pending advance requests (current_step = 1 or 2)
  - Show: Employee name, requested amount, reason, status, submitted date
  - Actions: Tap to approve/reject/disburse
- **My Advances (if admin is also employee):** Personal advances
- **Disbursements:** List of approved advances awaiting disbursement
- **Outstanding Balances:** Per-employee total outstanding advances
- **Summary:** Total pending, approved, disbursed

#### **Loan Management**
- **Active Loans:** Current loans with next installment due
- **Applications:** Pending loan applications
- **Closed Loans:** Past loans (archive)
- **Repayment Schedule:** View all loans' schedules; filter by due date
- **Outstanding Balances:** Per-employee total outstanding loans

#### **Approve/Reject Advance**
- Dialog showing:
  - Employee, requested amount, reason
  - Attachment (if provided, with download link)
  - Manager recommendation (if manager approval is enabled)
  - Approve/Reject buttons with optional reason field
  - Checkbox: "Disburse immediately after approval"

#### **Approve/Reject Loan**
- Similar dialog with additional fields:
  - Approve with custom interest rate (if different from requested)
  - Months to repay (can adjust from requested)
  - Option to disburse immediately or later

#### **Record Disbursement**
- Dialog for recording disbursement of approved advances/loans
- Fields: Date disbursed, amount, reference (cheque #, bank txn ID, etc.)

#### **Repayment History**
- Combined view of advance and loan repayments
- Filter by type (advance/loan), employee, status (pending, paid, overdue)
- Show: Employee, advance/loan ID, amount, due date, paid date, status
- Bulk action: Mark overdue as collected

---

### 3.3 Manager Screens (if enabled)

#### **Authorized Requests**
- List of pending advances/loans for direct reports (assigned by manager_id in employees table)
- Show: Employee, amount, reason, requested date
- Actions: Review with recommendation (approve/reject/defer to admin)
- Form: "Recommend approval/rejection with reason"

---

### 3.4 Employee Screens

#### **Request Advance**
- Form fields:
  - Amount (with helpful max range based on policy)
  - Repayment months (dropdown, default = policy's default_repayment_months)
  - Reason (text area)
  - Attachment (optional; document upload if policy requires)
  - Submit button
- On submit:
  - Call RPC `create_advance_request()` with idempotent key
  - Show confirmation: "Request submitted; pending approval"
  - Navigate to "My Advances" view

#### **My Advances**
- List of all employee's advance requests with status
  - Show: Amount, reason, status, submitted date, approved date (if applicable), disbursed date (if applicable)
  - Tap to view details
- Summary card: Total outstanding, next repayment due

#### **Advance Details**
- View single advance request:
  - Status timeline (submitted → approved/rejected → disbursed → repayment in progress)
  - Approval history (manager recommendation, admin approval reason)
  - Repayment schedule:
    - List of all repayments (ledger entries)
    - Show: Due date, amount, paid date, status
  - Outstanding balance = disbursed_amount - sum(repayments)
  - Option to request early repayment (not yet implemented in Phase 5)

#### **Apply for Loan**
- Form fields:
  - Principal amount (with helpful max range)
  - Requested months (with min/max slider)
  - Requested interest rate (if policy allows; otherwise read-only default)
  - Reason (text area)
  - Attachment (optional)
  - Submit button
- On submit:
  - Call RPC `create_loan_application()` with idempotent key
  - Show confirmation: "Application submitted; pending approval"

#### **My Loans**
- List of all employee's loan applications with status
  - Show: Principal, months, interest rate, status, submitted date, approved date, disbursed date
  - Tap to view details
- Summary card: Total outstanding, next installment due

#### **Loan Details**
- View single loan:
  - Status timeline
  - Approval history
  - **Repayment Schedule Table:**
    - Columns: Installment #, Due Date, Principal, Interest, Total, Paid Date, Status
    - Show all installments; highlight overdue
  - Outstanding balance = sum(unpaid installments)
  - Early repayment details (if applicable; Phase 5 MVP does not yet support early repayment)

---

### 3.5 Navigation Integration

Update existing navigation shells:

**Admin Shell:**
```dart
bottomNavigationBar: BottomNavigationBar(
  items: const [
    BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
    BottomNavigationBarItem(icon: Icon(Icons.people), label: 'Employees'),
    BottomNavigationBarItem(icon: Icon(Icons.schedule), label: 'Attendance'),
    BottomNavigationBarItem(icon: Icon(Icons.note_alt), label: 'Leave'),
    BottomNavigationBarItem(icon: Icon(Icons.paid), label: 'Payroll'),
    BottomNavigationBarItem(icon: Icon(Icons.attach_money), label: 'Finance'),  // NEW
  ]
)
```

**Finance tab route:** Toggle between Advances, Loans, and other Phase 5+ financial features.

**Employee Shell:**
```dart
bottomNavigationBar: BottomNavigationBar(
  items: const [
    BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
    BottomNavigationBarItem(icon: Icon(Icons.location_on), label: 'Attendance'),
    BottomNavigationBarItem(icon: Icon(Icons.note), label: 'Leave'),
    BottomNavigationBarItem(icon: Icon(Icons.description), label: 'Payslips'),
    BottomNavigationBarItem(icon: Icon(Icons.savings), label: 'Finance'),  // NEW
  ]
)
```

---

## 4. Payroll Integration Logic

### 4.1 Deduction During Payroll Calculation

**Phase:** During `calculate_payroll_period()` RPC (Phase 4)

When processing each employee's salary for a payroll period:

1. **Query due advances:**
   ```sql
   select ar.id, ar.disbursement_amount, ar.repayment_months, ar.disbursed_at
   from public.advance_requests ar
   where ar.company_id = $company_id
   and ar.employee_id = $employee_id
   and ar.status = 'disbursed'
   and ar.id not in (select advance_id from public.advance_repayments 
                     where employee_id = $employee_id and kind != 'reversal')
   order by ar.disbursed_at asc
   ```

2. **Calculate monthly installment:** 
   ```
   installment = disbursement_amount / repayment_months
   ```

3. **Check outstanding balance:**
   ```sql
   select coalesce(ar.disbursement_amount - sum(case when apr.amount > 0 then apr.amount else 0 end), 0)
   from public.advance_requests ar
   left join public.advance_repayments apr on apr.advance_id = ar.id
   where ar.id = $advance_id
   group by ar.id
   ```

4. **If outstanding > 0 and next repayment due in this period:**
   - Create `payroll_adjustment`:
     - `kind = 'deduction'`
     - `category = 'advance_recovery'`
     - `quantity = 1`, `unit_rate = installment_amount` (or min(installment, outstanding))
     - `source_advance_id = advance_id`
     - `reason = 'Advance repayment: ID ...'`
   - Record this as `payroll_adjustment_id` in the repayment ledger (to be inserted during finalization)

5. **Similarly for loans:**
   - Query active loans with schedule due in this period
   - Extract principal + interest = monthly_installment_amount
   - Check outstanding balance
   - Create `payroll_adjustment` with `category = 'loan_repayment'`

### 4.2 Idempotency & Retries

- When `record_payroll_payment()` or `finalize_payroll_period()` is called multiple times with the same idempotent key:
  - Repayment ledger entries are linked via unique constraint on `(advance_id, source_key)` and `(loan_id, source_key)`
  - Repeated calls with the same key return the existing entry without duplicating

### 4.3 Reversals & Corrections

- If a payroll period is reopened (admin action with audit):
  - Admin can edit approved deductions or mark them as void via `payroll_adjustment_voids`
  - Corresponding repayment ledger entries are marked as `kind = 'reversal'` with reason and actor
  - Outstanding balance automatically recalculates from remaining repayments

### 4.4 Constraints & Safeguards

1. **No duplicate deductions in a period:**
   - Unique constraint: `(period_id, employee_id, source_advance_id)` on adjustments
   - Prevents re-processing the same advance in one payroll run

2. **Outstanding never exceeds approved amount:**
   - Validation in RPC: `paid_amount <= approved_amount`

3. **Finalized payroll is immutable:**
   - Trigger `protect_payroll_period()` prevents updates/deletes to finalized periods
   - Corrections must be recorded as negative adjustments in a subsequent period

---

## 5. RPC Commands (Database Functions)

All commands use idempotent `p_key` parameter and validate company scope, employee linkage, and state transitions.

### 5.1 Advance RPCs

#### `create_advance_request(p_company_id, p_employee_id, p_values, p_key)`
- Input: `p_values = { requested_amount, reason, attachment_id?, repayment_months? }`
- Validates:
  - Employee belongs to company
  - Caller is the employee or admin
  - Requested amount <= policy max_single_advance
  - Employee's outstanding advances + requested amount <= policy max_outstanding_balance
  - Employee has min_service_days of employment
- Actions:
  - Insert into `advance_requests` with status='pending'
  - Return full request record
- Returns: `{ id, status, requested_amount, current_step, ... }`

#### `approve_advance_request(p_company_id, p_advance_id, p_approved_amount, p_repayment_months, p_reason, p_key)`
- Caller: Admin only
- Validates: current_step < 3, status = 'pending'
- Actions:
  - Update `advance_requests` set status='approved', approved_amount, admin_approved_by, admin_approved_at, current_step=3, admin_approval_reason=p_reason
  - Return updated record

#### `reject_advance_request(p_company_id, p_advance_id, p_reason, p_key)`
- Caller: Admin only (or Manager if manager approval is enabled and current_step=2)
- Validates: status = 'pending'
- Actions:
  - Update status='rejected', rejected_by, rejected_at, rejection_reason
  - Return updated record

#### `disburse_advance(p_company_id, p_advance_id, p_amount, p_reference, p_disbursement_date, p_key)`
- Caller: Admin only
- Validates: status='approved'
- Actions:
  - Update: status='disbursed', disbursed_amount=p_amount, disbursed_by, disbursed_at
  - Return updated record (note: does NOT create a payment record; this is recordkeeping, not a transfer)

#### `cancel_advance_request(p_company_id, p_advance_id, p_reason, p_key)`
- Caller: Employee (if pending) or Admin
- Validates: status in ('pending', 'approved')
- Actions: Update status='cancelled', cancelled_at, cancelled_by, cancellation_reason

---

### 5.2 Loan RPCs

#### `create_loan_application(p_company_id, p_employee_id, p_values, p_key)`
- Input: `{ principal_amount, requested_months, requested_interest_rate?, reason, attachment_id? }`
- Validates:
  - Employee belongs to company
  - Principal <= policy max_single_loan_amount
  - Months between policy min and max
  - Interest rate (if provided) is allowed by policy
  - Outstanding loans + principal <= policy max_outstanding_balance
  - Min service days met
- Actions:
  - Insert into `loan_applications` with status='pending', current_step=1
  - Return full application record

#### `approve_loan_application(p_company_id, p_loan_id, p_approved_principal, p_approved_months, p_approved_interest_rate, p_reason, p_key)`
- Caller: Admin only
- Validates: status='pending', current_step < 3
- Actions:
  - Calculate: `total_interest = principal * (interest_rate / 100) * (months / 12)` (simplified annual rate)
  - Calculate: `monthly_installment = (principal + total_interest) / months`
  - Insert into `loan_repayment_schedules` (monthly installments with principal/interest split)
  - Update `loan_applications` with approved values, admin_approved_at, current_step=3
  - Return updated record + schedule

#### `reject_loan_application(p_company_id, p_loan_id, p_reason, p_key)`
- Caller: Admin or Manager (if current_step=2)
- Validates: status='pending'
- Actions: Update status='rejected', rejected_by, rejected_at, rejection_reason

#### `disburse_loan(p_company_id, p_loan_id, p_amount, p_reference, p_disbursement_date, p_key)`
- Caller: Admin only
- Validates: status='approved'
- Actions:
  - Update: status='active', disbursed_at, disbursed_by, disbursement_amount
  - Return updated record

#### `record_loan_repayment(p_company_id, p_loan_id, p_amount, p_repayment_date, p_kind, p_reason, p_key)`
- Caller: Admin only (manual recording) or system during payroll
- Validates: status='active', amount <= outstanding_balance
- Actions:
  - Insert into `loan_repayments` with kind, amount, repayment_date, actor_id
  - Auto-allocate to schedules (FIFO: oldest due first) via `loan_repayment_allocations`
  - Update `loan_repayment_schedules` status and paid_amount
  - If all schedules paid, update loan status='closed'
  - Return updated loan record + schedules

#### `cancel_loan_application(p_company_id, p_loan_id, p_reason, p_key)`
- Caller: Employee (if pending) or Admin
- Validates: status in ('pending', 'approved')

---

## 6. Key Implementation Notes

### 6.1 Decimal Arithmetic
- Use `numeric(20,4)` for all amounts (matches payroll)
- RPC calculations: Use PostgreSQL's `numeric` type, never float
- Example: `SELECT (principal::numeric * (interest_rate::numeric / 100) * (months::numeric / 12))::numeric(20,4)`

### 6.2 Outstanding Balance Calculation
- **Advances:** `approved_amount - SUM(repayments WHERE kind != 'reversal')`
- **Loans:** `SUM(unpaid schedule items) = SUM(monthly_installment) - SUM(allocations)`
- Both calculated on read; never stored.

### 6.3 Concurrency Safety
- Payroll finalization and loan repayment recording use database row-level locking
- Idempotent keys prevent duplicate submissions during retries
- Row version increments on approval/disbursement allow optimistic locking if needed

### 6.4 Audit & Immutability
- All ledger tables use `prevent_audit_mutation()` trigger (reuse from payroll)
- Deletions forbidden; reversals only
- Finalized payroll cannot be re-opened; corrections are separate adjustments

### 6.5 Outstanding Balance Tracking at Deduction Time
- When payroll calculates deductions, read the outstanding balance at that moment
- Deduct only the amount due in that period (e.g., monthly installment)
- If a repayment was made after payroll started calculating but before finalization, don't double-deduct
- Idempotent key prevents duplicate adjustment creation

---

## 7. Testing Strategy

### 7.1 Flutter Unit/Widget Tests
- **Advance Request Form:** Validate form fields, submit success/failure
- **Loan Application Form:** Similar
- **RLS Authorization:** Employee sees own records; manager sees team scope; admin sees all
- **Outstanding Balance Calculation:** Math verification with sample data
- **Negative authorization:** Anonymous denied, cross-company denied, cross-employee denied

### 7.2 SQL Tests (`supabase/tests/`)
- **RLS policies:** Test all combinations (admin, manager, employee, anonymous)
- **Idempotency:** Submit same request twice with same key; verify no duplicates
- **Concurrent approvals:** Two admins approve simultaneously; verify only one wins
- **Decimal arithmetic:** Verify no rounding errors in interest/installment calculations
- **Immutability:** Verify finalized payroll cannot be modified; reversals only
- **Constraint violations:** Exceed max_outstanding_balance, max_single_advance, etc.

### 7.3 Integration Tests
- **End-to-end advance workflow:** Employee requests → Manager reviews (if enabled) → Admin approves → Disbursement → Payroll deduction → Repayment ledger
- **End-to-end loan workflow:** Employee applies → Admin approves → Disbursal → Schedule generated → Monthly installments deducted
- **Early repayment:** Partial repayment allocation to schedules
- **Reversals:** Admin reverses a deduction; outstanding balance recalculates
- **Payroll period finalization:** Deductions locked; cannot be modified

---

## 8. Assumptions & Open Decisions

1. **Manager Approval (Optional):** 
   - Phase 5 design includes optional manager review (controlled by policy flags `require_manager_approval`).
   - If disabled, advances/loans skip directly from pending (step 1) to admin approval (step 3).
   - **Assumption:** Manager review is a recommended best practice but not mandatory. Confirmation needed if all companies require it.

2. **Interest Calculation (Zero by Default):**
   - **Assumption:** Loans default to 0% interest unless explicitly configured.
   - If a company requires a different default or fixed rate, the admin sets it in `loan_policies`.
   - Interest is applied once at disbursal and baked into the installment schedule; no ongoing accrual.
   - **Confirmation needed:** Whether this approach is acceptable or if ongoing interest accrual is required.

3. **Partial Repayments & Early Repayment:**
   - Phase 5 design supports recording partial repayments (e.g., employee pays extra early).
   - Full early repayment logic (close loan early, calculate remaining interest, etc.) is **not included in Phase 5 MVP**.
   - **Assumption:** Early repayment is a Phase 6+ feature.
   - **Confirmation needed:** Whether partial early repayment is in-scope for Phase 5.

4. **Attachment Reuse (Leave Bucket):**
   - Advances/loans reuse the existing `leave_attachments` table and `workforce-leave-documents` storage bucket.
   - **Assumption:** File separation is by `company_id` and `employee_id` in metadata, not separate buckets.
   - **Confirmation needed:** Whether advances/loans require a separate bucket or if co-location is acceptable.

5. **Payroll Integration Timing:**
   - Deductions are calculated during `calculate_payroll_period()` (existing RPC).
   - They are inserted into `payroll_adjustments` table as part of payroll finalization.
   - **Assumption:** Deductions are automatic; no manual advance/loan repayment scheduling needed during payroll.
   - **Confirmation needed:** Whether manual override or skipping a month's deduction is allowed.

6. **Notification Infrastructure:**
   - Phase 5 design does **not yet implement** employee notifications for advance approval, disbursement, or loan repayment reminders.
   - **Assumption:** Notifications are a Phase 7+ feature or use existing company email/SMS provider.
   - **Confirmation needed:** Whether approval notifications are in-scope for Phase 5.

---

## 9. Files & Migrations to Create

### 9.1 Database Migrations
```
supabase/migrations/
  202611210001_advance_foundation.sql          -- advance_policies, advance_requests, advance_repayments
  202611210002_advance_commands.sql            -- RPC functions for advance operations
  202611210003_loan_foundation.sql             -- loan_policies, loan_applications, loan_repayment_schedules, loan_repayments
  202611210004_loan_commands.sql               -- RPC functions for loan operations
  202611210005_payroll_advance_loan_integration.sql  -- Update payroll_adjustments with source_advance_id, source_loan_id
```

### 9.2 Flutter Code
```
apps/mobile/lib/features/
  advances/
    domain/advance_repository.dart
    data/supabase_advance_repository.dart
    presentation/advance_screen.dart
    presentation/request_advance_dialog.dart
    presentation/approve_advance_dialog.dart
    presentation/advance_detail_screen.dart
  
  loans/
    domain/loan_repository.dart
    data/supabase_loan_repository.dart
    presentation/loan_screen.dart
    presentation/apply_loan_dialog.dart
    presentation/approve_loan_dialog.dart
    presentation/loan_detail_screen.dart
    presentation/loan_schedule_view.dart
```

### 9.3 Tests
```
supabase/tests/
  advance_management.sql                     -- RLS, idempotency, concurrency tests
  loan_management.sql                        -- RLS, idempotency, concurrency, interest calculations
  payroll_advance_loan_integration.sql       -- Deduction calculation, immutability, reversals

apps/mobile/test/
  features/advances/
    advance_repository_test.dart
    advance_screen_test.dart
  
  features/loans/
    loan_repository_test.dart
    loan_screen_test.dart
    loan_repayment_calculation_test.dart
```

---

## 10. Summary of Architectural Decisions

| Decision | Rationale | Alternative Considered |
|----------|-----------|------------------------|
| **Ledger-Based Repayment Tracking** | Immutable audit trail; supports reversals without losing history; flexible partial repayment scenarios | Store running balance; simpler but loses audit detail |
| **Read-Time Outstanding Balance** | Single source of truth (approved - paid); prevents mismatch between calculated total and sum of payments; matches payroll pattern | Store balance in table; faster reads but requires sync logic |
| **Reuse `leave_attachments` Bucket** | Reduces storage duplication; single RLS policy for attachments; proven pattern | Separate bucket; cleaner separation but more overhead |
| **Optional Manager Approval** | Policy-driven; companies can choose; reduces overhead for smaller companies | Always require; more thorough but more expensive for all |
| **Zero Interest by Default** | Simpler for compliance; configurable per company | Non-zero default; more work to disable |
| **Interest Baked into Schedule** | No ongoing accrual logic; simpler calculation; installments fixed at disbursal | Ongoing accrual; more realistic but more complex to track |
| **Automate Payroll Deduction** | Consistent repayment; no manual processing; matches leave/payroll pattern | Manual recording; more flexibility but error-prone |
| **Idempotent RPC Commands** | Consistent with existing patterns (leave, attendance, payroll); retry-safe | Non-idempotent; simpler but unsafe in unreliable networks |
| **Company-Scoped RLS** | Matches existing model; prevents cross-company data leakage | Per-employee scoping; possible but redundant given company isolation |

---

## 11. Known Limitations & Out of Scope (Phase 5)

1. **Early/Partial Repayment:** Employees cannot request early repayment or make ad-hoc payments; only scheduled repayments via payroll.
2. **Loan Closure Early:** Cannot close a loan early with interest recalculation.
3. **Notifications:** No email/SMS notifications for approvals or repayment reminders.
4. **Batch Disbursement:** Cannot batch disburse multiple approved advances at once; each is recorded individually.
5. **PDF Loan Statements:** No auto-generated loan statement PDFs (similar to payslips).
6. **Multiple Managers for Approval:** Only one manager approval level (not escalation).
7. **Collateral/Guarantor:** No support for co-signers or collateral tracking.
8. **Tax Impact:** No TDS or statutory tax deduction for advance interest (assumes zero interest or non-taxable).
9. **Third-Party Integration:** No bank account verification or credit scoring.

---

## 12. Production Readiness Checklist

- [ ] Database migrations tested on isolated PostgreSQL 17 with realistic concurrency load
- [ ] RLS policies verified with multi-role test suite
- [ ] Flutter screens tested on Android emulator with real Supabase project
- [ ] Payroll integration tested end-to-end (approve advance → disburse → next payroll → deduction applied → repayment ledger recorded)
- [ ] Decimal arithmetic verified (no rounding errors over sample 60-month loan)
- [ ] Idempotent retry keys tested (duplicate submission returns same result)
- [ ] Outstanding balance calculations verified against manual calculations
- [ ] Authorization denied for cross-employee, cross-company, and anonymous access
- [ ] APK built with embedded configuration and tested on Android device
- [ ] Hosted Supabase deployment approved before production use
- [ ] Statutory compliance review completed for advance/loan terms and interest treatment

---

## 13. Design Review Notes

*To be filled in during design review.*

- [ ] Confirmed: Manager approval required or optional?
- [ ] Confirmed: Interest calculation approach acceptable?
- [ ] Confirmed: Partial/early repayment in Phase 5 or Phase 6+?
- [ ] Confirmed: Notification infrastructure required or deferred?
- [ ] Confirmed: Attachment storage (shared bucket vs. separate)?
- [ ] Confirmed: Statutory compliance review timeline?
- [ ] Any additional requirements or scope changes?

---

**End of Design Document**
