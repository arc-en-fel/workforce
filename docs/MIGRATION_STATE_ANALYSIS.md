# Database Migration State Analysis

**Status:** Local-only. All four migrations are pending deployment to hosted Supabase.
**Last Updated:** 2026-11-20

---

## Overview

Four interdependent migrations extend the Supabase schema for Leave Management and Payroll:

| Migration ID | Name | Status | Dependencies | Type |
|---|---|---|---|---|
| 202611200001 | Leave Foundation | Local-only | `attendance_manual_sessions` table | Schema + RPC |
| 202611200004 | Payroll Foundation | Local-only | Leave Foundation | Schema + RPC + RLS |
| 202611200005 | Payroll Configuration | Local-only | Payroll Foundation | RPC functions |
| 202611200006 | Payroll Calculation | Local-only | Payroll Foundation + Configuration | RPC functions |

---

## Migration 1: 202611200001_leave_foundation.sql

### Tables Created (11 total)

| Table | Purpose | Key Constraints | RLS Enabled |
|---|---|---|---|
| `work_calendars` | Company-wide weekly off days and holidays | `company_id` PK; `weekly_offs` array validation | Yes |
| `company_holidays` | Named holidays per company | `company_id` + `holiday_date` unique; audit trigger | Yes |
| `leave_types` | Leave type catalog (vacation, sick, etc.) | `company_id` + `code` unique | Yes |
| `leave_policy_versions` | Versioned leave policies per type | `type_id` + `version` unique; date range validation | Yes (audit protected) |
| `leave_accounts` | Annual leave cycle per employee+type | `company_id` + `employee_id` + `type_id` + `cycle_start` unique; 1-year cycle validation | Yes |
| `leave_attachments` | Uploaded supporting documents (PDF, JPEG, PNG) | Max 5 MB; `company_id` + file `object_name` unique | Yes (audit protected) |
| `leave_requests` | Leave application with 2-step approval | Status: `pending`, `approved`, `rejected`, `cancelled`; up to 366 days; indexed on scope | Yes |
| `leave_request_days` | Per-day leave reservation with payment flag | 0.5 or 1 unit; `reserved`, `approved`, `released` states; indexed by date | Yes |
| `leave_ledger` | Immutable audit trail of balance changes | Tracks: `opening`, `accrual`, `reservation`, `consumption`, `release`, `reversal`, `carry_in`, `carry_out`, `expiration`, `adjustment`, `comp_off`; `account_id` + `source_key` unique | Yes (audit protected) |
| `leave_decisions` | Approval/rejection/override audit trail | Step 1-2; decision reason; never updated/deleted | Yes |
| `workforce_period_locks` | Payroll finalization locks | `source_id` + `employee_id` unique; prevents attendance/leave changes during payroll | Yes (audit protected) |

### RPC Functions Added

| Function | Signature | Access | Purpose |
|---|---|---|---|
| `company_today()` | `(p_company uuid) → date` | `authenticated` | Current date in company timezone |
| `leave_balance()` | `(p_account uuid) → jsonb` | `authenticated` | Returns `{balance, reserved, available, used}` |
| `get_effective_work_day()` | `(p_company_id uuid, p_employee_id uuid, p_date date) → jsonb` | `authenticated` (invoker security) | Merges attendance + approved leave for payroll |
| `assert_work_unlocked()` | `(p_company uuid, p_employee uuid, p_from date, p_to date) → void` | Internal only | Blocks operations during payroll locks |
| `assert_leave_attendance()` | `(p_company uuid, p_employee uuid, p_date date, p_units numeric) → void` | Internal only | Prevents leave + attendance conflicts |
| `protect_work_day()` | `(trigger) → trigger` | Internal only | Trigger: enforces attendance/leave/payroll lock constraints |
| `leave_attachment_ready()` | `(p_attachment uuid) → boolean` | Internal only | **Stub**: always returns `false` (replaced by private Storage integration) |

### RLS Policies

All tables have RLS **enabled** and **revoke all from public, anon**:

| Policy Pattern | Tables | Logic |
|---|---|---|
| `scoped_read` | `work_calendars`, `company_holidays`, `leave_types`, `leave_policy_versions` | Admin/company member can read only own company |
| `scoped_read` (employee) | `leave_accounts`, `leave_attachments`, `leave_ledger`, `leave_decisions`, `leave_requests`, `leave_request_days`, `workforce_period_locks` | Via `can_read_employee(company_id, employee_id)` predicate |

**Audit Protection:** `retained_history` trigger on 6 tables prevents UPDATE/DELETE:
- `leave_policy_versions`, `leave_accounts`, `leave_attachments`, `leave_ledger`, `leave_decisions`, `workforce_period_locks`

### Impact on Existing Attendance/Auth

**Positive integration:**
- Uses existing `employees` table (FK on `company_id` + `id`)
- Uses existing `company_memberships` for audit `created_by`/`actor_id`
- Uses existing `companies` for timezone, currency validation
- Uses existing `attendance_records`, `attendance_sessions`, `attendance_manual_sessions` (via `protect_work_day()` trigger)
- Requires `attendance_manual_sessions` table from prior attendance migration (validated in migration header)

**Constraints added to attendance:**
- `protect_work_day()` trigger on `attendance_records` blocks INSERT/UPDATE if:
  - Period is under `workforce_period_locks`
  - Approved leave conflicts with attendance status/duration
  - Effect: finalized payroll periods prevent backdating attendance

### Dependencies

- **Must exist first:** `attendance_manual_sessions` table + column `closed_at`
- **Depends on:** Existing auth, employees, companies, company_memberships tables
- **Consumed by:** Payroll migrations (202611200004, 202611200005, 202611200006)

### Status & Deployment Readiness

- **Status:** Local-only
- **SQL suite result:** Passed (15 concurrency scenarios, simultaneous reservation tests, retry protection, half-day conflicts, GPS evidence preserved, permission checks, widget refresh bug fixed)
- **Rollback plan:** DROP all 11 tables + functions; restore `attendance_records` trigger to original state
- **Data compatibility:** No existing leave data; idempotent for fresh deployments

---

## Migration 2: 202611200004_payroll_foundation.sql

### Tables Created (9 total)

| Table | Purpose | Key Constraints | Immutability |
|---|---|---|---|
| `payroll_policies` | Company payroll rules (monthly divisor, paid leaves, hours) | `company_id` + `version` unique; `effective_from/to` no overlap; policy checks (e.g., `monthly_divisor='working_days' → ¬paid_weekly_offs AND ¬paid_holidays`) | Finalization blocks most fields |
| `salary_components` | Earning/deduction catalog (salary lines) | `company_id` + `code` unique; code regex `^[A-Z0-9_]{2,40}$` | Audit protected |
| `salary_agreements` | Per-employee salary terms (monthly/daily/hourly) | `company_id` + `employee_id` + no overlaps on `effective_from/to`; FK to employees | Audit protected |
| `salary_agreement_components` | Line items in a salary agreement | `agreement_id` + `component_id` unique; calculation methods: `paid_prorated`, `calendar_prorated`, `percent_base` | Audit protected |
| `payroll_periods` | Monthly payroll window (draft → calculated → review → finalized) | `company_id` + `start_date` unique; start must be 1st of month, end is last day; 4 status values | Finalization prevents all changes except status/reviewer fields |
| `payroll_period_employees` | Employees in a payroll run (link table) | PK: `(period_id, employee_id)` | Immutable |
| `payroll_adjustments` | Ad-hoc earnings/deductions (bonus, fine, recovery) | Categories: `bonus`, `overtime`, `advance_recovery`, `expense`, `fine`, `adjustment`; soft-delete via `payroll_adjustment_voids` | Audit protected |
| `payroll_adjustment_voids` | Soft-delete records for adjustments | FK to `payroll_adjustments` + void reason; prevents reversal of finalized payroll | Audit protected |
| `payroll_items` | Calculated payroll snapshot per employee+period+revision | `period_id` + `employee_id` + `revision` unique; immutable once created; stores full snapshot JSONB | Immutable |
| `payroll_reviews` | Approval audit trail (review, finalize actions) | Kind: `review` or `finalize`; actor + reason recorded | Immutable |
| `payroll_payments` | Payment recording (full or partial, reversible) | `company_id` + `id` unique; `item_id` + `reference` unique (non-reversed only); `reverses_id` unique; amount < 0 ↔ reverses an existing payment | Immutable |
| `payroll_payslips` | Generated PDF reference (immutable pointer) | `item_id` PK; `object_name` unique; `snapshot_hash` for audit | Immutable |

### RPC Functions Added

| Function | Signature | Access | Purpose |
|---|---|---|---|
| `salary_reader()` | `(p_company uuid, p_employee uuid) → boolean` | Internal (SELECT in RLS) | **Admin** OR **employee viewing own salary** (RLS predicate) |
| `payroll_item_reader()` | `(p_item uuid) → boolean` | Internal (SELECT in RLS) | **Admin** OR **(finalized period + matching revision)** |
| `calculate_payroll_employee()` | `(p_period uuid, p_employee uuid) → jsonb` | `authenticated` (admin-only via security definer) | Core payroll calculation; returns `{gross, deductions, net, currency, lines, blockers, snapshot, source_hash}` |
| `calculate_payroll_period()` | `(p_period_id uuid, p_expected_version bigint, p_key uuid) → jsonb` | `authenticated` | Atomically calculate all employees in a payroll period; idempotency via `p_key` + `begin_command` |
| `review_payroll_period()` | `(p_period_id uuid, p_expected_version bigint, p_reason text, p_finalize boolean, p_key uuid) → jsonb` | `authenticated` | Review (→ `review` status) or finalize (→ `finalized`); re-validates all items; locks attendance records |
| `protect_payroll_period()` | `(trigger) → trigger` | Internal | Trigger: prevents UPDATE/DELETE of finalized periods; enforces immutability of all fields except status/reviewer metadata |

### RLS Policies

| Table | Policy | Logic | Effect |
|---|---|---|---|
| `payroll_policies`, `salary_components`, `payroll_periods`, `payroll_period_employees`, `payroll_adjustments`, `payroll_adjustment_voids`, `payroll_reviews` | `admin_read` | Only `is_admin(company_id)` | Admin/payroll officer can view setup, adjustments, and audit trail |
| `salary_agreements`, `salary_agreement_components` | `salary_read` | Via `salary_reader(company_id, employee_id)` | Admin or self-viewing employee can see salary |
| `payroll_items` | `salary_read` (custom) | Via `payroll_item_reader(id)` | Admin always; employee only if period is finalized + matches item revision |
| `payroll_payments`, `payroll_payslips` | `salary_read` (custom) | Via `payroll_item_reader(item_id)` | Same as payroll_items |

**Audit Protection:** `retained_history` trigger on all tables except `payroll_periods` prevents UPDATE/DELETE; `payroll_periods` has custom `protect_payroll_period()` trigger.

### Calculation Engine Details

**`calculate_payroll_employee()` logic:**

1. **Input validation:** Admin-only; period + employee + company match; work calendar exists
2. **Calendar divisor:** Count working days (excluding weekly_offs + holidays) OR use calendar days; if zero, blocker `ZERO_PAYROLL_DIVISOR`
3. **Per-day loop** from max(hire_date, period_start) to min(end_date, period_end):
   - Fetch attendance + approved leave for work_date
   - Detect blockers:
     - `PENDING_ATTENDANCE_OR_LEAVE`: unresolved attendance/leave
     - `OPEN_ATTENDANCE`: unclosed sessions
     - `UNRESOLVED_ATTENDANCE`: unmarked + no leave coverage
     - `MISSING_SALARY_AGREEMENT`: no agreement active on date
     - `CURRENCY_CHANGED`: agreement currency ≠ company currency
     - `MISSING_APPROVED_HOURS`: hourly basis but no worked_minutes
   - Calculate paid_units = payable_units if weekday/non-holiday OR (holiday+paid_holidays OR weekoff+paid_weekly_offs)
   - Calculate base salary:
     - Monthly: `base_rate × paid_units / divisor`
     - Daily: `base_rate × paid_units`
     - Hourly: `base_rate × (worked_minutes/60 + leave_hours)`
   - Apply salary components (prorated/percent calculations)
4. **Adjustments loop:** Add bonuses, deductions, etc. (excluding voided)
5. **Rounding:** Each component line rounded once to `currency_scale`; sum rounded lines
6. **Net validation:** Gross - Deductions ≥ 0 (else blocker `NEGATIVE_NET_PAY`)
7. **Snapshot capture:** Full immutable record of policy, calendar, agreements, adjustments, work days

### Idempotency & Concurrency

**`calculate_payroll_period()` + `review_payroll_period()`:**
- Use `begin_command()` + `finish_command()` (command pattern): if same `p_key` seen, returns cached result
- Version check: `p_expected_version` vs `row_version` (optimistic locking)
- Stale version → `40001` error; retry with new version
- All employee calculations inserted in loop; atomicity via transaction
- Audit logged in `audit_events` table

### Impact on Existing Attendance/Leave

**Hard integration:**
- Depends on `get_effective_work_day()` (from leave_foundation migration) to merge attendance + leave
- Blocks finalization if any day has `PENDING_ATTENDANCE_OR_LEAVE` or unclosed sessions
- Locks attendance records on finalization (sets `locked_at` timestamp)
- Creates `workforce_period_locks` to prevent leave/attendance changes during payroll review
- Payment reversals DO NOT re-unlock attendance (immutable payroll assumption)

**Interdependence:**
- Leave `leave_ledger` must show consumption before payroll calc (uses `state='approved'` leave_request_days)
- Payroll final state → blocks future leave modifications via `workforce_period_locks`

### Dependencies

- **Must exist first:** Leave Foundation tables (esp. `leave_request_days`, `leave_ledger`, `workforce_period_locks`)
- **Depends on:** Existing `employees`, `companies`, `company_memberships`, `attendance_records`, `attendance_sessions`, `attendance_manual_sessions`
- **Consumed by:** Payroll Configuration (202611200005) + Payroll Calculation (202611200006)

### Status & Deployment Readiness

- **Status:** Local-only
- **SQL suite result:** Passed (monthly/daily/hourly calculations, paid/unpaid leave, exact decimal + rounding, concurrency, finalization locks, payment reversals, access restrictions)
- **Rollback plan:** DROP all 12 tables + functions; remove RLS from 12 tables; restore `attendance_records` state
- **Data compatibility:** No existing payroll data; fresh deployments idempotent

---

## Migration 3: 202611200005_payroll_configuration.sql

### RPC Functions Added (6 functions, all `authenticated` + admin-check)

| Function | Signature | Purpose | Idempotency |
|---|---|---|---|
| `create_payroll_policy()` | `(p_company_id uuid, p_values jsonb, p_key uuid) → jsonb` | Create new payroll policy (version auto-increment); validates non-overlapping effective dates | Via `p_key` + `begin_command()` |
| `create_salary_component()` | `(p_company_id uuid, p_code text, p_name text, p_kind text, p_key uuid) → jsonb` | Create earning/deduction line item; code must match `^[A-Z0-9_]{2,40}$` | Via `p_key` + `begin_command()` |
| `create_salary_agreement()` | `(p_company_id uuid, p_employee_id uuid, p_values jsonb, p_components jsonb, p_key uuid) → jsonb` | Salary agreement with embedded components; validates non-overlapping dates; checks payroll locks | Via `p_key` + `begin_command()` |
| `create_payroll_period()` | `(p_company_id uuid, p_start date, p_policy_id uuid, p_employee_ids uuid[], p_key uuid) → jsonb` | Draft payroll period for array of employees; start must be 1st of month | Via `p_key` + `begin_command()` |
| `add_payroll_adjustment()` | `(p_period_id uuid, p_employee_id uuid, p_values jsonb, p_key uuid) → jsonb` | Add bonus/deduction to draft period; resets to draft if calculated | Via `p_key` + `begin_command()` |
| `void_payroll_adjustment()` | `(p_adjustment_id uuid, p_reason text, p_key uuid) → jsonb` | Soft-delete adjustment; resets period to draft | Via `p_key` + `begin_command()` |

### Input Validation Rules

**`create_payroll_policy()`:**
- Required fields: `effective_from`, `effective_to`, `monthly_divisor`, `paid_weekly_offs`, `paid_holidays`, `daily_hours`, `currency_scale`, `rounding`, `finalization_enabled`, `statutory_reviewed`, `separate_reviewer`, `rules_note`
- No overlapping date ranges with existing policies
- Constraint: if `monthly_divisor='working_days'`, then ¬`paid_weekly_offs` ∧ ¬`paid_holidays`
- Constraint: if `finalization_enabled`, then must be `statutory_reviewed`

**`create_salary_agreement()`:**
- Required: `effective_from`, `effective_to`, `pay_basis`, `base_rate`, `reason`
- No overlapping agreements for same employee
- Precision check: 4 decimal places for `base_rate`
- Payroll lock check: period from effective_from to effective_to must be unlocked
- Up to 40 components per agreement
- Components must have precision validation (`calculation`, `amount`)

**`create_payroll_period()`:**
- `p_start` must be 1st of month
- `p_policy_id` must be effective from start through end-of-month
- 1–500 employees per period
- All employees must have `hire_date ≤ period_end` and `(end_date IS NULL OR end_date ≥ period_start)`
- Work calendar must exist for company

### State Management

- **`payroll_period` states:** `draft` → `calculated` → `review` → `finalized`
- **Adding/voiding adjustment:** Resets period to `draft` (clears `calculated` state); re-calculation required
- **Version tracking:** Each state transition increments `revision` (used for optimistic locking)

### Dependencies

- **Must exist first:** Payroll Foundation (all tables + calculation functions)
- **Depends on:** Payroll Foundation + Leave Foundation
- **Consumed by:** Payroll Calculation (202611200006)

### Status & Deployment Readiness

- **Status:** Local-only
- **Verification:** No standalone tests; tested via Payroll Calculation pipeline
- **Rollback plan:** DROP 6 functions; no table changes

---

## Migration 4: 202611200006_payroll_calculation.sql

### RPC Functions Modified (2 functions in this migration)

| Function | Signature | Purpose | Security |
|---|---|---|---|
| `calculate_payroll_period()` | `(p_period_id uuid, p_expected_version bigint, p_key uuid) → jsonb` | Calculate all employees for a period; creates `payroll_items` rows | Requires admin; version check; idempotent via `p_key` |
| `review_payroll_period()` | `(p_period_id uuid, p_expected_version bigint, p_reason text, p_finalize boolean, p_key uuid) → jsonb` | Review or finalize payroll; validates no blockers; optionally locks attendance | Requires admin; optional separate reviewer check; version check |

### Calculation Engine

**`calculate_payroll_employee()` (defined in Payroll Foundation, used here):**

Returns JSONB with:
```json
{
  "gross": "numeric string",
  "deductions": "numeric string",
  "net": "numeric string",
  "currency": "string",
  "currency_scale": integer,
  "lines": [
    { "code": "BASE", "name": "Base salary", "kind": "earning", "amount": "numeric" },
    ...
  ],
  "blockers": [
    { "code": "PENDING_ATTENDANCE_OR_LEAVE", "date": "YYYY-MM-DD" },
    ...
  ],
  "snapshot": {
    "employee": { ... },
    "company": { ... },
    "period_start": "date",
    "period_end": "date",
    "policy": { ... },
    "calendar": { ... },
    "divisor": "numeric string",
    "rounding": "description",
    "holidays": [...],
    "agreements": [...],
    "components": [...],
    "adjustments": [...],
    "days": [...]
  },
  "source_hash": "md5(snapshot as text)"
}
```

**Per-employee insertion** (in `calculate_payroll_period()`):
- Creates `payroll_items` row with revision = `period.revision + 1`
- Stores full `snapshot` JSONB for auditability
- Stores calculated `lines`, `blockers`, `source_hash`

**`review_payroll_period()` validation loop:**
- For each `payroll_item` in current revision:
  - Check `blockers` empty; if not, raise `PAYROLL_UNRESOLVED_INPUTS`
  - Re-calculate fresh; if `source_hash` differs, raise `PAYROLL_INPUTS_CHANGED`
  - This catches attendance/leave changes after initial calculation

**Finalization side effects** (if `p_finalize=true`):
- Validate: period status must be `calculated` (→ `review` stage) or `review` (→ `finalize`)
- Validate: policy must have `finalization_enabled=true`
- Validate: `company_today() > period.end_date` (payroll only final after period closes)
- If separate reviewer required: current actor ≠ previous reviewer
- Update `attendance_records.locked_at = now()` for period's date range + employees
- Insert `workforce_period_locks` rows (prevents leave/attendance backdating)
- Update `payroll_periods`: set status, increment revision, record reviewer/finalized_by/finalized_at
- Insert audit log in `payroll_reviews`

### Blockers (Prevents Finalization)

| Code | Meaning | Recoverable |
|---|---|---|
| `PENDING_ATTENDANCE_OR_LEAVE` | Unresolved attendance request or leave reservation | Yes: resolve attendance/leave |
| `OPEN_ATTENDANCE` | Unclosed attendance session | Yes: close session |
| `UNRESOLVED_ATTENDANCE` | Unmarked attendance on work day + no leave | Yes: mark attendance or apply leave |
| `MISSING_SALARY_AGREEMENT` | No active salary agreement for employee on date | Yes: create agreement |
| `CURRENCY_CHANGED` | Agreement currency ≠ company currency | No: currency mismatch (data issue) |
| `MISSING_APPROVED_HOURS` | Hourly employee but no worked_minutes | Yes: record hours or change to salary basis |
| `ZERO_PAYROLL_DIVISOR` | All days are weekly offs + holidays (no work days) | Yes: adjust policy or calendar |
| `NEGATIVE_NET_PAY` | Gross < Deductions | Yes: adjust deductions |
| `PAYROLL_INPUTS_CHANGED` | Attendance/leave/salary changed after calculation | Yes: recalculate |

### Dependencies

- **Must exist first:** Payroll Foundation + Configuration
- **Depends on:** All prior leave + payroll migrations
- **Integration points:**
  - Reads `leave_request_days` (approved state)
  - Calls `get_effective_work_day()` from Leave Foundation
  - Updates `attendance_records.locked_at`
  - Creates `workforce_period_locks`

### Status & Deployment Readiness

- **Status:** Local-only
- **SQL suite result:** Passed (calculations, concurrency, finalization, partial payment recording, reversals, access control)
- **Rollback plan:** DROP 2 functions (from Migration 4); restore Migration Foundation functions
- **Data compatibility:** No existing payroll data; fresh deployments idempotent

---

## Migration Sequencing & Dependencies

```
┌─────────────────────────────────────────────────────────────────┐
│ PREREQUISITE: attendance_manual_sessions table + closed_at      │
└────────────────────┬────────────────────────────────────────────┘
                     │
                     ↓
┌─────────────────────────────────────────────────────────────────┐
│ 202611200001_leave_foundation.sql                               │
│ - 11 tables (work_calendars, leave_types, leave_requests, etc.) │
│ - 7 RPC functions + trigger                                     │
│ - 2 RLS policies (scoped_read variants)                        │
│ - Adds trigger to attendance_records (protect_work_day)        │
└────────────────────┬────────────────────────────────────────────┘
                     │
          ┌──────────┴──────────┐
          ↓                     ↓
   ┌──────────────────┐  ┌──────────────────────────────┐
   │ Leave foundation │  │ Work with leave modules      │
   │ operational      │  │ (no payroll yet)             │
   └──────────────────┘  └──────────────────────────────┘
                                  │
                                  ↓
          ┌──────────────────────────────────────┐
          │ 202611200004_payroll_foundation.sql  │
          │ - 12 tables (policies, agreements,   │
          │   periods, items, payments, payslips)│
          │ - 6 RPC functions + 2 triggers       │
          │ - 5 RLS policies (admin_read, ...)   │
          │ - Tight integration with leave (via  │
          │   get_effective_work_day + locks)    │
          └──────────────────┬───────────────────┘
                             │
          ┌──────────────────┴──────────────────┐
          ↓                                     ↓
   ┌──────────────────┐              ┌──────────────────────────┐
   │ Payroll schema   │              │ 202611200005_payroll_    │
   │ created          │              │    configuration.sql     │
   │                  │              │ - 6 RPC functions        │
   │                  │              │   (create policy,        │
   │                  │              │    create agreement,     │
   │                  │              │    create period, etc.)  │
   │                  │              └──────────────┬───────────┘
   │                  │                           │
   │                  └───────────────┬────────────┘
   │                                  ↓
   │                    ┌─────────────────────────────────┐
   │                    │ 202611200006_payroll_           │
   │                    │    calculation.sql              │
   │                    │ - Refines 2 RPC functions       │
   │                    │   (calculate_payroll_period,    │
   │                    │    review_payroll_period)       │
   │                    │ - Adds calculation engine logic │
   │                    │ - Finalizes atomic payroll ops  │
   │                    └─────────────────────────────────┘
   │
   ↓
Payroll fully operational
```

---

## Cross-Functional Impact Analysis

### Leave + Payroll Integration

| Feature | Leave Module | Payroll Module | Interaction |
|---|---|---|---|
| **Half-day leave** | `day_part='am'/'pm'` + 0.5 units | Per-day aggregation + paid calculation | Leave `day_part` merged into `get_effective_work_day()` |
| **Paid vs. unpaid** | `leave_request_days.paid` flag | Separate ledger entries | Paid leave counts toward payable_units; unpaid reduces gross |
| **Leave balance** | `leave_ledger` tracks balance/reserved | N/A (read-only to payroll) | Payroll validates no negative balances before finalizing |
| **Period locks** | `workforce_period_locks` created by | Payroll finalization | Leave module must check locks before new requests |
| **Attendance locking** | N/A | `attendance_records.locked_at` on finalization | Existing attendance protection extended; leave must respect locks |
| **Work calendar** | Used for balance entitlement | Used for divisor calculation | Shared `work_calendars` table ensures consistency |

### Localization & Payment Recording

**Localization (not in these migrations):**
- Company `timezone` from `companies` table (used in `company_today()`)
- `currency_code` from `companies` (used in payroll calculations)
- No statutory rates or policies seeded (each company configures)
- Rounding mode hardcoded to `'half_up'` (Postgres NUMERIC default)

**Payment Recording (in Migration 4 via `payroll_payments`):**
- Records full or partial payment against a `payroll_item`
- Method: `bank`, `cash`, `cheque`, `other`
- Reference: Unique per non-reversed payment (prevents duplicates)
- Reversals: `reverses_id` creates immutable reversal chain (only one reversal per original)
- No payment calculation (all amounts pre-calculated in `payroll_items`)

### Payslip Storage

**Payslips (in Migration 4 via `payroll_payslips`):**
- Links finalized `payroll_item` to generated PDF (Edge Function responsibility)
- Stores `object_name` in Supabase Storage (private bucket)
- `snapshot_hash` for audit trail verification
- RLS policy: Employee sees only own payslips; admin sees all
- **PDF generation not in these migrations** (Edge Function `generate-payslip/index.ts` separate)

---

## Deployment Checklist

### Pre-Deployment

- [ ] Verify `attendance_manual_sessions` table exists in target Supabase with `closed_at` column
- [ ] Backup hosted database
- [ ] Verify no existing data in payroll/leave tables on hosted instance
- [ ] Review and approve all 4 migrations in code
- [ ] Test migrations locally against fresh Supabase instance

### Deployment Order (must be sequential)

1. [ ] Push 202611200001_leave_foundation.sql
   - Verify: `work_calendars`, `leave_types`, `leave_accounts` tables created
   - Verify: `get_effective_work_day()` callable
   - Verify: RLS policies active (test as employee, admin roles)

2. [ ] Push 202611200004_payroll_foundation.sql
   - Verify: `payroll_periods`, `payroll_items`, `salary_agreements` tables created
   - Verify: `calculate_payroll_employee()` callable (admin-only)
   - Verify: `payroll_items` RLS blocks non-admin/non-finalized access

3. [ ] Push 202611200005_payroll_configuration.sql
   - Verify: `create_payroll_policy()`, `create_salary_component()` callable
   - Test: Create sample policy + components

4. [ ] Push 202611200006_payroll_calculation.sql
   - Verify: `calculate_payroll_period()` callable
   - Test: Calculate sample payroll; verify blockers detected

### Post-Deployment

- [ ] Run full test suite (leave concurrency, payroll calculation, access control)
- [ ] Verify audit logs created for all operations
- [ ] Test RLS policies as employee, manager, admin roles
- [ ] Verify payment recording + reversals work
- [ ] Test payslip generation (Edge Function integration)

---

## Rollback Plan

If deployment fails, reverse in this order:

1. Drop Migration 202611200006 (RPC refinements only)
2. Drop Migration 202611200005 (6 RPC functions)
3. Drop Migration 202611200004 (12 tables, RLS, triggers)
4. Drop Migration 202611200001 (11 tables, RLS, trigger modifications)
5. Restore `attendance_records` to pre-leave state (remove `protect_work_day()` trigger)

---

## Known Limitations & Future Work

1. **Storage integration stub:** `leave_attachment_ready()` always returns `false` — private Storage bucket integration pending
2. **Payslip generation:** PDF rendering via Edge Function not in these migrations
3. **Statutory deductions:** Not seeded; each company configures via `salary_components`
4. **Retroactive payroll:** Not implemented; payroll only final after period end date
5. **Multi-currency:** Single currency per company; no forex support
6. **Leave encashment:** Carry-forward + expiry logged but not auto-paid
7. **Recurring adjustments:** Bonuses/deductions must be added per period (no recurring setup)

---

## Summary

**Four migrations deliver:**
- Leave Management: Application, approval, balance tracking, attendance integration
- Payroll: Configuration, calculation, finalization, payment recording, payslip linkage
- Security: RLS on all tables; immutable audit trails; access control by role
- Data Integrity: Optimistic locking, idempotent operations, state machine enforcement, blocker detection

**Status:** All local-only, pending explicit deployment approval.
**Next Steps:** Edge Function payslip generation + Flutter UI integration.
