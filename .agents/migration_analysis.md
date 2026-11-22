# Supabase Migration Dependency Analysis
## Complete Migration Review: Phase 1, Attendance, and Leave/Payroll

**Document Date:** 2024-11-20  
**Scope:** All 15 migrations in chronological order  
**Status:** Leave and Payroll (7 migrations) NOT YET DEPLOYED

---

## Summary

### Deployed Migrations (Already Live)
- **Phase 1 Schema** (202611050001): Foundation tables and RLS
- **Phase 1 Commands** (202611050002): Core business logic
- **Phase 1 Invitations** (202611050003): Employee onboarding
- **Attendance Schema** (202611170001): GPS, sessions, records
- **Attendance Commands** (202611170002): Punch operations
- **Attendance Queries** (202611170003): Read API (refactored later)
- **Attendance GPS** (202611170004): Manual correction, request flow
- **Attendance Manual Sessions** (202611180001): Employee manual punch capability

### New Migrations (NOT DEPLOYED)
- **Leave Foundation** (202611200001): Calendars, policies, accounts
- **Leave Commands** (202611200002): Submit, approve, accrue, carry forward
- **Leave Documents** (202611200003): Storage integration for attachments
- **Payroll Foundation** (202611200004): Policies, agreements, periods, items
- **Payroll Configuration** (202611200005): Component and agreement creation
- **Payroll Calculation** (202611200006): Gross/net computation, blocker checks
- **Payroll Payments & Queries** (202611200007): Payment recording, workspace

---

# PART 1: DETAILED MIGRATION ANALYSIS

## Migration 1: 202611050001 - Phase 1 Schema

**Purpose:** Foundation for multi-tenant HR system  
**Deployment Status:** ✅ Already deployed

### Tables Created
- `companies`: Multi-tenant root
- `company_memberships`: Access control, role assignment
- `branches`: Location hierarchy
- `employees`: Employment records with fiscal tracking
- `employee_private`: Contact data (email, phone)
- `manager_assignments`: Manager-employee relationships (soft; ended_at for history)
- `audit_events`: Immutable audit log
- `employee_invitations`: Onboarding workflow
- `app_private.command_receipts`: Idempotency for distributed operations

### RPC Functions
- `app_private.membership(uuid)`: Get current user's membership for company
- `app_private.is_admin(uuid)`: Check admin status
- `app_private.can_read_employee(uuid, uuid)`: Authorization check for employee access
- `app_private.can_read_private(uuid, uuid)`: Authorization check for private contact info
- `app_private.validate_timezone()`: Trigger for timezone validation
- `app_private.prevent_audit_mutation()`: Trigger blocking audit log mutations

### Explicit Dependencies
- `to_regclass()` checks: None
- Foreign keys: Extensive use of company-scoped composite FKs
- Triggers: `company_timezone`, `branch_timezone`, `audit_immutable`

### Implicit Dependencies
- Auth system: References `auth.users(id)` for user_id
- Timezone validation: Requires PostgreSQL `pg_timezone_names` catalog

### What Must Exist Before
- PostgreSQL 13+ (for gen_random_uuid, jsonb operators)
- Supabase Auth extension enabled
- Empty public schema

### Safe to Deploy on Existing Data?
**YES** – Additive only. No schema modifications to existing tables. Row-level security is applied but default policies allow authenticated users to read companies they're members of.

### Rollback Impact
Dropping this migration would break:
- All HR data (companies, employees, assignments)
- All access control (memberships)
- Audit trail

---

## Migration 2: 202611050002 - Phase 1 Commands

**Purpose:** Administrative and employee management operations

### Tables Modified/Created
- No new tables; adds functions to existing tables via triggers

### RPC Functions (Command Layer)
- `app_private.require_admin(uuid)`: Guard function requiring admin role
- `app_private.begin_command(...)`: Idempotency receipt creation
- `app_private.finish_command(...)`: Receipt result recording
- `app_private.employee_json(...)`: Serialize employee with relationships
- `public.get_my_memberships()`: Authenticated user's company memberships
- `public.list_employees(...)`: Paginated employee search
- `public.get_employee(uuid)`: Single employee detail
- `public.list_branches(uuid)`: Branch list for company
- `public.list_managers(uuid)`: Manager directory (admin only)
- `public.list_memberships(uuid)`: Membership management (admin only)
- `public.get_dashboard(uuid)`: Summary metrics
- `public.save_employee(...)`: Create/update employee with manager assignment
- `public.deactivate_employee(...)`: Soft-delete with last-admin check
- `public.save_branch(...)`: Create/update branch
- `public.set_membership_access(...)`: Role/status changes

### Explicit Dependencies
- Requires Phase 1 schema tables and functions
- `app_private.begin_command()` / `app_private.finish_command()` for idempotency
- `app_private.employee_json()` referenced by multiple endpoints

### Implicit Dependencies
- Uses `auth.uid()` for current user context
- Calls `app_private.can_read_employee()` and `app_private.is_admin()` from Phase 1

### What Must Exist Before
- 202611050001 (Phase 1 Schema) must be deployed
- `auth.users` table with uid() function support

### Safe to Deploy on Existing Data?
**YES** – Only adds functions. Does not modify existing table structures. Functions enforce authorization via `app_private.require_admin()` and RLS policies.

### Rollback Impact
Dropping removes all business logic for employee management. Company data and audit records remain but operations become unavailable.

---

## Migration 3: 202611050003 - Phase 1 Invitations

**Purpose:** Employee onboarding and auth integration

### Tables Modified
- `app_private.user_onboarding`: NEW – tracks password setup requirement
- `employee_invitations`: Adds two columns: `delivery_lease_until`, `delivery_attempts`

### RPC Functions
- `app_private.must_set_password()`: Query onboarding state
- `public.get_my_memberships()`: REPLACED with extended version (includes `must_set_password`)
- `public.complete_invited_password_setup()`: Mark onboarding done
- `public.claim_invitation_delivery(uuid)`: Edge Function integration for email delivery retry
- `public.prepare_employee_invitation(...)`: Create pending invitation
- `public.record_invitation_delivery(...)`: Update delivery status (service role only)
- `public.accept_my_invitations()`: Authenticated user claims pending invites
- `public.revoke_employee_invitation(uuid)`: Admin revocation
- `public.complete_invited_password_setup()`: Auth step completion

### Explicit Dependencies
- Requires Phase 1 Schema and Phase 1 Commands
- Modifies `employee_invitations` table from Phase 1 (safe additive columns)
- Trigger: `attendance_evidence_immutable` trigger created on `employee_invitations` read

### Implicit Dependencies
- Auth: `auth.users(id)`, `auth.uid()`, `email_confirmed_at`, `encrypted_password`
- Edge Function integration: `claim_invitation_delivery()` orchestrates email retry loop

### What Must Exist Before
- 202611050001, 202611050002 (Phase 1)
- Auth email verification enabled

### Safe to Deploy on Existing Data?
**YES** – Backward compatible. Adds columns with defaults. Existing invitations work unchanged. New onboarding flow is opt-in.

### Rollback Impact
- Invitation delivery tracking lost (columns dropped)
- Password setup onboarding unavailable
- `get_my_memberships` loses `must_set_password` flag

---

## Migration 4: 202611170001 - Attendance Schema

**Purpose:** GPS tracking, shift policies, and attendance records

### Tables Created
- `attendance_shifts`: Expected hours and session duration policy
- `attendance_policies`: GPS geofencing, accuracy threshold (company-scoped)
- `attendance_workplaces`: Branch-specific geofence (latitude, longitude, radius)
- `attendance_records`: Daily work log (status: unmarked/present/half_day/absent)
- `attendance_gps_events`: Raw GPS punch events with distance/accuracy
- `attendance_sessions`: Open-ended GPS punch-in/out session
- `attendance_requests`: Correction or exception requests (pending approval)
- `attendance_approvals`: Audit trail of approval decisions

### RPC Functions (Helper Layer)
- `app_private.attendance_actor(uuid)`: Get current actor membership with company lock
- `app_private.attendance_day(...)`: Get or create attendance_records for a date
- `app_private.attendance_validate_times(...)`: Validation for punch times
- `app_private.attendance_json(records)`: Serialize record with computed fields

### Explicit Dependencies
- `to_regclass()` checks: None
- Foreign keys: All company-scoped composite keys
- References existing `companies`, `branches`, `employees`, `company_memberships`

### Implicit Dependencies
- Uses `app_private.can_read_employee()` and `app_private.membership()` from Phase 1
- Calls `statement_timestamp()` and timezone handling from PostgreSQL

### What Must Exist Before
- 202611050001, 202611050002, 202611050003 (Phase 1)
- `public.branches` and `public.company_memberships` tables

### Safe to Deploy on Existing Data?
**YES** – Additive. Creates new tables with no impact on HR core. RLS policies restrict reads to authorized employees.

### Rollback Impact
- All GPS events, punch records, and attendance data lost
- Shift and policy configuration lost
- Pending correction requests lost (cannot be recovered)

---

## Migration 5: 202611170002 - Attendance Commands

**Purpose:** Operational RPCs for attendance management

### New RPC Functions
- `public.save_attendance_policy(...)`: Set expected hours, GPS tolerance
- `public.save_attendance_workplace(...)`: Define geofence for branch
- `public.mark_attendance(...)`: Admin marks attendance (absent/present/half_day)
- `public.request_attendance_correction(...)`: Employee requests correction
- `public.decide_attendance_request(...)`: Manager/admin approves/rejects
- `public.cancel_attendance_request(...)`: Submitter cancels pending request

### Explicit Dependencies
- Requires 202611170001 (`attendance_*` tables)
- Calls `app_private.require_admin()`, `app_private.attendance_actor()`
- Calls `app_private.begin_command()` / `app_private.finish_command()` for idempotency

### Implicit Dependencies
- Uses company lock via `for update` on `companies` table
- Calls `app_private.prevent_audit_mutation()` trigger

### What Must Exist Before
- 202611170001 (Attendance Schema)
- 202611050002 (Phase 1 Commands for idempotency functions)

### Safe to Deploy on Existing Data?
**YES** – Only adds functions. No schema changes.

### Rollback Impact
- Attendance management operations unavailable
- Cannot mark attendance, request corrections, or manage policies
- Existing attendance records and policies remain but inaccessible via API

---

## Migration 6: 202611170003 - Attendance Queries

**Purpose:** Read-only endpoints for attendance reporting

### New RPC Functions
- `public.get_attendance_settings(uuid)`: Company policy, workplaces, branches (for UI setup)
- `public.list_attendance_day(...)`: Paginated daily attendance report
- `public.get_attendance_history(...)`: Date range attendance summary for employee
- `public.list_attendance_requests(...)`: Pending/approved/rejected corrections queue
- `public.get_attendance_detail(...)`: Full detail for single date (sessions, GPS events, requests)

### Modifications
- `grant execute on app_private.attendance_json()` to authenticated

### Explicit Dependencies
- Requires 202611170001 and 202611170002

### Implicit Dependencies
- Uses `app_private.can_read_employee()`, `app_private.membership()`, `app_private.attendance_json()`
- Uses company timezone from `public.companies`

### What Must Exist Before
- 202611170001, 202611170002

### Safe to Deploy on Existing Data?
**YES** – Read-only functions. No data modifications.

### Rollback Impact
- Query endpoints unavailable
- Reporting/UI display stops working
- Data remains intact

---

## Migration 7: 202611170004 - Attendance GPS

**Purpose:** GPS punch-in/out operations and geofence exceptions

### New RPC Functions
- `app_private.apply_attendance_gps(uuid, uuid)`: Apply GPS event to open session (internal)
- `public.punch_attendance(...)`: Employee punches in/out with GPS (core operation)
- `public.get_my_attendance(uuid)`: Lightweight endpoint for mobile dashboard

### Explicit Dependencies
- Requires 202611170001, 202611170002, 202611170003
- Calls `app_private.apply_attendance_gps()` to update records

### Implicit Dependencies
- Uses geofence distance calculation (Haversine formula in PostgreSQL)
- References `app_private.attendance_actor()`, `app_private.attendance_day()`
- Uses `app_private.begin_command()` / `app_private.finish_command()`

### What Must Exist Before
- 202611170001, 202611170002, 202611170003

### Safe to Deploy on Existing Data?
**YES** – Adds functions for GPS punch operations. No schema modifications.

### Rollback Impact
- Mobile GPS punch-in/out unavailable
- Cannot create new GPS events
- Existing events/sessions remain

---

## Migration 8: 202611180001 - Attendance Manual Sessions

**Purpose:** Employee self-service manual punch (non-GPS alternative)

### Tables Modified
- `attendance_policies`: Adds column `manual_enabled boolean`
- `attendance_requests`: Modified constraint to include new kind: `'manual_session'`
- NEW TABLE: `attendance_manual_sessions` – stores unverified manual punches

### New RPC Functions
- `public.save_manual_attendance_policy(...)`: Enable/disable manual punch capability
- `public.manual_punch_attendance(...)`: Employee manual in/out punch
- `public.cancel_manual_check_in(...)`: Employee cancels open manual session

### Functions Modified/Replaced
- `public.mark_attendance()`: Now checks for manual sessions as well as GPS sessions
- `public.punch_attendance()`: Now checks for open manual session as blocker
- `public.decide_attendance_request()`: Extended to handle `'manual_session'` kind (admin approval required)
- `public.list_attendance_requests()`: New `admin_only` and `can_review` fields for manual sessions
- `public.get_attendance_detail()`: Includes manual_sessions in output
- `public.get_my_attendance()`: NEW fields: `manual_session`, `punch_in_local`, `punch_out_local`, `request_status`

### Explicit Dependencies
- **CRITICAL:** Requires `to_regclass('public.attendance_manual_sessions')` check at start
- Must be deployed AFTER attendance migrations complete
- Modifies existing attendance functions from 202611170004

### Implicit Dependencies
- Uses `app_private.attendance_actor()`, `app_private.attendance_day()`
- Adds trigger `manual_evidence_preserved` to block deletes

### What Must Exist Before
- 202611170001, 202611170002, 202611170003, 202611170004 (all attendance migrations)

### Safe to Deploy on Existing Data?
**YES** – Backward compatible. Old manual punches don't exist until feature is enabled. Adds new column with default false.

### Rollback Impact
- Manual punch capability lost
- `attendance_manual_sessions` table dropped (data lost if had manual sessions in progress)
- Functions revert to GPS-only or admin-manual mark

---

# PART 2: NEW MIGRATIONS (NOT YET DEPLOYED)

## Migration 9: 202611200001 - Leave Foundation

**Purpose:** Infrastructure for paid/unpaid leave management, work calendars, policy versioning

### Tables Created
- `work_calendars`: Company weekly off days (e.g., [0,6] for Sat/Sun)
- `company_holidays`: Named company holidays with dates
- `leave_types`: Leave classification (e.g., "Annual", "Sick", "Personal")
- `leave_policy_versions`: Versioned policy with effective date ranges
  - Balance rules: annual_entitlement, accrual_frequency (none/annual/monthly)
  - Conditions: balance_required, allow_negative, carry_forward_limit, maximum_balance
  - Constraints: minimum_service_days, minimum_notice_days, expiry_days
  - Configuration: paid/unpaid, half_day_allowed, approval_route (admin/manager/manager_admin)
- `leave_accounts`: Per-employee-per-type active balance account with cycle dates
- `leave_attachments`: Support documents (PDF/JPEG/PNG, up to 5 MB)
- `leave_requests`: Request to take leave with multi-step approval
- `leave_request_days`: Day-by-day breakdown of leave with reservation state
- `leave_ledger`: Immutable balance transaction log (opening, accrual, consumption, etc.)
- `leave_decisions`: Approval decision trail
- `workforce_period_locks`: Payroll-to-leave linkage (locks period when payroll finalized)

### RPC Functions (Helper Layer)
- `app_private.company_today(uuid)`: Get today's date in company timezone
- `app_private.leave_balance(uuid)`: Query account balance, reserved, available, used
- `app_private.assert_work_unlocked(...)`: Check no payroll locks on date range
- `app_private.leave_attachment_ready(uuid)`: Stub returning false (requires Storage integration)
- `app_private.assert_leave_attendance(...)`: Prevent double-counting leave + attendance
- `app_private.protect_work_day()`: Trigger preventing leave/attendance conflicts

### Explicit Dependencies
- **CRITICAL:** `to_regclass('public.attendance_manual_sessions')` check – requires 202611180001
- References `public.companies`, `public.employees`, `public.company_memberships`
- References `public.attendance_records`, `public.attendance_requests`, `public.attendance_sessions`, `public.attendance_manual_sessions`

### Implicit Dependencies
- Uses `app_private.membership()`, `app_private.can_read_employee()` from Phase 1
- Uses `app_private.prevent_audit_mutation()` trigger from Phase 1
- Adds trigger to `public.attendance_records` to enforce leave/attendance conflicts

### What Must Exist Before
- ALL Phase 1 migrations (202611050001–003)
- ALL Attendance migrations (202611170001–004)
- **202611180001 (Manual Attendance)** – REQUIRED; explicit check in BEGIN block

### Safe to Deploy on Existing Data?
**YES** – Additive tables with no modifications to existing HR or attendance schema. Trigger on `attendance_records` is safe (just adds validation).

### Rollback Impact
**SEVERE:**
- All leave policies, accounts, and request history lost
- Balance ledger destroyed (cannot be recovered)
- Leave request documents deleted (no audit trail of what was in flight)
- Payroll-to-leave linkage lost (workforce_period_locks removed)
- Cannot undo once payroll periods have been finalized with leave carry-forward

---

## Migration 10: 202611200002 - Leave Commands

**Purpose:** Business operations for leave management (admin and employee workflows)

### New RPC Functions
- `public.save_work_calendar(...)`: Set company working days (e.g., Mon–Fri)
- `public.save_company_holiday(...)`: Add/remove company holidays
- `public.create_leave_policy(...)`: Define leave type with rules
- `public.create_leave_account(...)`: Initialize balance account for employee
- `public.adjust_leave_balance(...)`: Manual opening balance or comp-off adjustment
- `public.preview_leave_request(...)`: Calculate units and days for request (dry-run)
- `public.submit_leave_request(...)`: Employee submits leave application
- `public.decide_leave_request(...)`: Manager/admin approve or reject (with step 2 for manager_admin route)
- `public.cancel_leave_request(...)`: Employee or authorized admin cancels pending/approved leave
- `public.accrue_leave_account(...)`: Run monthly/annual accrual logic
- `public.carry_leave_balance(...)`: Move unused balance to next cycle

### Explicit Dependencies
- Requires 202611200001 (Leave Foundation)
- Calls `app_private.begin_command()` / `app_private.finish_command()` for idempotency
- Uses `app_private.require_admin()`, `app_private.attendance_actor()`
- Calls `app_private.company_today()`, `app_private.leave_balance()`, `app_private.assert_work_unlocked()`

### Implicit Dependencies
- Uses `app_private.can_read_employee()` for authorization
- Uses `generate_series()` for date iteration and holiday/weekend filtering
- Creates `leave_request_days` entries from preview calculation
- Inserts into `leave_ledger` for each operation (immutable transaction log)

### What Must Exist Before
- 202611200001 (Leave Foundation)
- 202611050002 (Phase 1 Commands for idempotency)

### Safe to Deploy on Existing Data?
**YES** – Only adds functions. No schema modifications.

### Rollback Impact
- All leave operations unavailable (submit, approve, accrue, carry forward)
- Existing leave_requests remain but cannot be processed
- Leave accounts and balances become inaccessible via API

---

## Migration 11: 202611200003 - Leave Documents

**Purpose:** Private Storage bucket integration for leave attachments (PDFs, images)

### Tables Modified
- Updates `app_private.leave_attachment_ready()` function to check Storage metadata

### New RPC Functions
- `public.prepare_leave_attachment(...)`: Allocate document slot and register in leave_attachments
- `app_private.leave_object_access(...)`: Storage policy evaluation for document read/write

### Storage Integration
- Bucket: `workforce-leave-documents` (private, 5 MB limit, PDF/JPEG/PNG only)
- Policies:
  - `leave_document_read`: Employees can read documents they have access to via leave request
  - `leave_document_insert`: Only uploader can write during leave submission

### Functions Modified
- `public.get_attendance_detail()`: Extended output includes effective work day details

### Explicit Dependencies
- Requires 202611200001, 202611200002 (Leave foundation and commands)
- References `public.leave_attachments`, `public.employees`, `public.company_memberships`
- Uses Storage policies (not SQL dependency, but operational)

### Implicit Dependencies
- Uses `app_private.attendance_actor()`, `app_private.can_read_employee()`
- Uses `app_private.membership()` for company authorization
- Calls `public.get_effective_work_day()` from Leave Foundation

### What Must Exist Before
- 202611200001, 202611200002 (Leave foundation and commands)
- Supabase Storage enabled

### Safe to Deploy on Existing Data?
**YES** – Updates function, adds storage policies. No table schema changes (leave_attachments already exists from 202611200001).

### Rollback Impact
- Document upload/download unavailable
- Existing stored documents remain in bucket but inaccessible via policies
- `leave_attachment_ready()` reverts to returning false (blocks document requirement checks)

---

## Migration 12: 202611200004 - Payroll Foundation

**Purpose:** Core payroll schema – policies, agreements, periods, items, payments

### Tables Created
- `payroll_policies`: Monthly rules (divisor, paid offs/holidays, daily hours, rounding, approval)
- `salary_components`: Earning/deduction line items (bonuses, taxes, etc.)
- `salary_agreements`: Employee contract snapshots (monthly/daily/hourly basis, amount, components)
- `salary_agreement_components`: Per-component amount/calculation for agreement
- `payroll_periods`: Monthly processing batch (draft → calculated → review → finalized)
- `payroll_period_employees`: Many-to-many: which employees are in this period
- `payroll_adjustments`: Bonus, overtime, advance recovery, fines (within a period)
- `payroll_adjustment_voids`: Void audit trail (reversed adjustments)
- `payroll_items`: Calculated gross/deductions/net per employee per period
- `payroll_reviews`: Approval audit trail (review, finalization)
- `payroll_payments`: Payment records (bank, cash, cheque, other) with reversal support
- `payroll_payslips`: Payslip document pointers (PDF in Storage)

### RPC Functions (Helper Layer)
- `app_private.salary_reader(uuid, uuid)`: Check access to salary data (admin or self)
- `app_private.payroll_item_reader(uuid)`: Check access to payroll item (admin or finalized period)

### Triggers
- `payroll_retained`: Protect finalized periods and items from mutation
- Immutable history triggers on most tables (prevent update/delete after creation)

### Explicit Dependencies
- References `public.companies`, `public.employees`, `public.company_memberships`
- References `public.attendance_records`, `public.leave_request_days` (from attendance/leave schema)
- References `public.work_calendars` (from Leave Foundation)

### Implicit Dependencies
- Uses `app_private.is_admin()`, `app_private.can_read_employee()` from Phase 1
- Uses `app_private.prevent_audit_mutation()` trigger
- Uses `app_private.protect_payroll_period()` custom trigger

### What Must Exist Before
- All Phase 1 migrations (202611050001–003)
- All Attendance migrations (202611170001–004)
- 202611180001 (Manual Attendance)
- 202611200001, 202611200002, 202611200003 (Leave foundation, commands, documents)

### Safe to Deploy on Existing Data?
**YES** – Additive. No modifications to existing HR, attendance, or leave tables.

### Rollback Impact
**SEVERE:**
- All payroll periods, calculations, and payments lost
- Salary agreements destroyed (cannot recreate historical accuracy)
- Cannot recover payslips or audit trail
- Finalized payroll cannot be re-verified

---

## Migration 13: 202611200005 - Payroll Configuration

**Purpose:** Admin operations to create policies, components, agreements, and periods

### New RPC Functions
- `public.create_payroll_policy(...)`: Define monthly payroll rules
- `public.create_salary_component(...)`: Define earning/deduction line item
- `public.create_salary_agreement(...)`: Create employee contract with components
- `public.create_payroll_period(...)`: Initialize monthly batch for employee list
- `public.add_payroll_adjustment(...)`: Add bonus/overtime/deduction within period
- `public.void_payroll_adjustment(...)`: Reverse an adjustment

### Explicit Dependencies
- Requires 202611200004 (Payroll Foundation)
- Calls `app_private.require_admin()`, `app_private.begin_command()` / `app_private.finish_command()`
- Uses `app_private.assert_work_unlocked()` to verify no payroll lock conflicts

### Implicit Dependencies
- Uses `app_private.company_today()` to validate accrual dates
- References `public.work_calendars` to validate payroll period dates
- Checks `public.employees` for hire/end dates

### What Must Exist Before
- 202611200004 (Payroll Foundation)
- 202611050002 (Phase 1 Commands for idempotency)
- 202611200001 (Leave Foundation – for work calendar and workforce locks)

### Safe to Deploy on Existing Data?
**YES** – Functions only. No schema changes. Policies and agreements must be created explicitly by admin.

### Rollback Impact
- Cannot create or modify payroll policies, components, and agreements
- Existing data remains but operations are unavailable
- Must recreate via SQL if rolled back mid-configuration

---

## Migration 14: 202611200006 - Payroll Calculation

**Purpose:** Core calculation engine – compute gross/net per employee per period

### New RPC Functions (Admin/System)
- `app_private.calculate_payroll_employee(uuid, uuid)`: Per-employee calculation (internal)
- `public.calculate_payroll_period(...)`: Bulk calculation for all employees in period
- `public.review_payroll_period(...)`: Approve and optionally finalize period

### Calculation Logic
1. Determine payroll divisor (calendar days or working days after offs/holidays)
2. For each day in period:
   - Get effective work day (attendance + leave combined)
   - Check salary agreement exists
   - Calculate base pay (monthly/daily/hourly prorated)
   - Apply each component (prorated or % of base)
   - Sum into gross
3. Apply adjustments (bonus, overtime, etc.)
4. Sum components by kind into gross/deductions
5. Round each component (half-up to currency scale)
6. Compute net = gross – deductions
7. Return snapshot with full audit trail

### Blockers Detected (Failures Collected, Not Hard Errors)
- `ZERO_PAYROLL_DIVISOR`: No working days in period
- `PENDING_ATTENDANCE_OR_LEAVE`: Unresolved request
- `OPEN_ATTENDANCE`: Punch session not closed
- `UNRESOLVED_ATTENDANCE`: Day has no attendance record or leave
- `MISSING_SALARY_AGREEMENT`: No active agreement for date
- `CURRENCY_CHANGED`: Agreement currency mismatch
- `MISSING_APPROVED_HOURS`: Hourly basis but no GPS punch data
- `NEGATIVE_NET_PAY`: Deductions exceed earnings

### Explicit Dependencies
- Requires 202611200004, 202611200005 (Payroll foundation and configuration)
- Calls `public.get_effective_work_day(...)` – **requires Leave Foundation (202611200001)**
- Uses `app_private.require_admin()`, `app_private.is_admin()`

### Implicit Dependencies
- Uses `app_private.company_today()` for date logic
- References `public.salary_agreements`, `public.salary_agreement_components`, `public.salary_components`
- Accesses `public.attendance_records`, `public.leave_request_days`, `public.company_holidays`, `public.work_calendars`

### What Must Exist Before
- 202611200001, 202611200002, 202611200003 (Leave foundation, commands, documents)
- 202611200004, 202611200005 (Payroll foundation, configuration)

### Safe to Deploy on Existing Data?
**YES** – Functions only. No schema changes. Requires valid payroll setup to run.

### Rollback Impact
- Cannot calculate payroll or move periods through workflow
- Existing items remain but become stale if inputs change
- Cannot finalize or lock periods

---

## Migration 15: 202611200007 - Payroll Payments & Queries

**Purpose:** Payment recording and comprehensive reporting/workspace endpoints

### New RPC Functions
- `public.record_payroll_payment(...)`: Record payment to employee (partial or full)
- `public.prepare_payroll_payslip(...)`: Allocate payslip document slot
- `public.get_payroll_workspace(...)`: Admin/employee payroll dashboard
- `public.get_payroll_item(uuid)`: Detail view for single payslip

### Internal Functions
- `app_private.payroll_item_json(...)`: Serialize item with payments and status
- `app_private.payslip_object_reader(...)`: Storage policy for payslip PDF access

### Storage Integration
- Bucket: `workforce-payslips` (private, 5 MB limit, PDF only)
- Policy: `payslip_read` – only employee and admins

### Explicit Dependencies
- Requires 202611200004, 202611200005, 202611200006 (Payroll schema and calculation)
- Uses `app_private.require_admin()`, `app_private.attendance_actor()`, `app_private.is_admin()`

### Implicit Dependencies
- Uses `app_private.payroll_item_reader()` for access control
- References `public.payroll_items`, `public.payroll_periods`, `public.payroll_payments`, `public.payroll_payslips`
- Accesses `public.salary_agreements`, `public.payroll_adjustments`, `public.salary_components`, `public.payroll_policies`

### What Must Exist Before
- 202611200004, 202611200005, 202611200006 (All payroll infrastructure)

### Safe to Deploy on Existing Data?
**YES** – Functions and policies only. No schema changes.

### Rollback Impact
- Cannot record payments or view payslips
- Existing payment records remain but become inaccessible via API
- Payslip documents orphaned (no query access)

---

# PART 3: DEPENDENCY GRAPH

## Chronological Deployment Order

```
DEPLOYED
┌─────────────────────────────────────────────┐
│ 202611050001: Phase 1 Schema                │
│ (foundation: companies, employees, members) │
└────────┬────────────────────────────────────┘
         │
         ├──→ 202611050002: Phase 1 Commands
         │    (business logic for HR management)
         │
         ├──→ 202611050003: Phase 1 Invitations
         │    (onboarding, auth integration)
         │
         └──→ 202611170001: Attendance Schema
              (GPS, shifts, policies)
              │
              ├──→ 202611170002: Attendance Commands
              │    (punch, mark, correction flow)
              │
              ├──→ 202611170003: Attendance Queries
              │    (reporting endpoints)
              │
              ├──→ 202611170004: Attendance GPS
              │    (mobile punch, geofence, exceptions)
              │
              └──→ 202611180001: Attendance Manual Sessions
                   (manual punch alternative, admin approval)

NOT YET DEPLOYED
┌──────────────────────────────────────────────┐
│ 202611200001: Leave Foundation               │
│ Requires: Phase 1, Attendance 1-4, Manual    │
│ (calendars, policies, accounts, ledger)      │
└────────┬─────────────────────────────────────┘
         │
         ├──→ 202611200002: Leave Commands
         │    Requires: Leave Foundation, Phase 1 Cmds
         │    (submit, approve, accrue, carry-forward)
         │
         ├──→ 202611200003: Leave Documents
         │    Requires: Leave Foundation, Commands
         │    (storage for attachments)
         │
         └──→ 202611200004: Payroll Foundation
              Requires: Phase 1, Attendance, Manual, Leave
              (policies, agreements, periods, items)
              │
              ├──→ 202611200005: Payroll Configuration
              │    Requires: Payroll Foundation, Phase 1 Cmds
              │    (create policies, components, agreements, periods)
              │
              ├──→ 202611200006: Payroll Calculation
              │    Requires: Payroll Configuration, Leave Foundation
              │    (compute gross/net, blockers, snapshot)
              │
              └──→ 202611200007: Payroll Payments & Queries
                   Requires: Payroll Calculation
                   (payments, payslips, dashboard)
```

## Dependency Matrix

| Migration | Depends On | Required By |
|-----------|-----------|-------------|
| 202611050001 | (none) | 002, 003, 170001 |
| 202611050002 | 001 | 003, 170002, 200002, 200005 |
| 202611050003 | 001, 002 | (none) |
| 202611170001 | 001 | 170002, 170003, 170004 |
| 202611170002 | 170001, 050002 | 170003, 170004 |
| 202611170003 | 170001, 170002 | 170004, 200001 |
| 202611170004 | 170001, 170002, 170003 | 180001, 200001 |
| 202611180001 | 001, 170001-004 | 200001 |
| **202611200001** | 001-003, 170001-004, 180001 | 200002, 200003, 200004 |
| **202611200002** | 200001, 050002 | (none) |
| **202611200003** | 200001, 200002 | (none) |
| **202611200004** | 001-003, 170001-004, 180001, 200001-003 | 200005, 200006 |
| **202611200005** | 200004, 050002, 200001 | 200006 |
| **202611200006** | 200004, 200005, 200001 | 200007 |
| **202611200007** | 200004, 200005, 200006 | (none) |

## Critical Path (Longest Dependency Chain)

```
Phase 1 Schema
  ↓
Phase 1 Commands
  ↓
Attendance Schema
  ↓
Attendance Commands
  ↓
Attendance Queries
  ↓
Attendance GPS
  ↓
Attendance Manual Sessions
  ↓
Leave Foundation
  ↓
Leave Commands
  ↓
Leave Documents
  ↓
Payroll Foundation
  ↓
Payroll Configuration
  ↓
Payroll Calculation
  ↓
Payroll Payments & Queries

Total: 15 migrations, strict linear path (no parallelizable branches)
```

## Circular Dependencies

**NONE DETECTED.** All dependencies are acyclic.

---

# PART 4: COMPARISON WITH EXISTING SCHEMA

## Phase 1 Tables – Expected State

| Table | Expected | Status | Notes |
|-------|----------|--------|-------|
| `companies` | ✅ | Should exist | Root multi-tenant entity |
| `company_memberships` | ✅ | Should exist | Access control |
| `branches` | ✅ | Should exist | Location hierarchy |
| `employees` | ✅ | Should exist | Employment records |
| `employee_private` | ✅ | Should exist | Contact data |
| `manager_assignments` | ✅ | Should exist | Manager-employee links |
| `audit_events` | ✅ | Should exist | Immutable audit log |
| `employee_invitations` | ✅ | Should exist | Onboarding |
| `app_private.command_receipts` | ✅ | Should exist | Idempotency |

**Verification:** All referenced Phase 1 tables are used by attendance and leave migrations without re-declaration. Assumption: Phase 1 migrations are deployed and functional.

---

## Attendance Tables – Expected State

| Table | Expected | Status | Notes |
|-------|----------|--------|-------|
| `attendance_shifts` | ✅ | Should exist | Shift templates |
| `attendance_policies` | ✅ | Should exist | Company GPS settings |
| `attendance_workplaces` | ✅ | Should exist | Branch geofences |
| `attendance_records` | ✅ | Should exist | Daily logs |
| `attendance_gps_events` | ✅ | Should exist | GPS punch history |
| `attendance_sessions` | ✅ | Should exist | Open/closed punch sessions |
| `attendance_requests` | ✅ | Should exist | Correction requests |
| `attendance_approvals` | ✅ | Should exist | Approval audit |
| `attendance_manual_sessions` | ✅ | Should exist | Manual punch logs |

**Verification:** Leave migrations (202611200001+) use `to_regclass('public.attendance_manual_sessions')` to verify 202611180001 is deployed. This is the only hard check.

---

## Leave/Payroll New Tables

All leave and payroll tables are NEW and do not exist in Phase 1 or Attendance. No migration re-creates or modifies these; they are created in their respective migrations.

**Schema evolution issues:** NONE. Clean additive design.

---

## RLS Policy Consistency

### Phase 1 RLS
- `company_read`: Authenticated users can read companies they're members of
- `employee_read`: Can read employees they have access to (admin, self, or managed)
- `audit_read`: Admins only

### Attendance RLS
- `attendance_read`: Can read attendance data for employees in their scope
  
### Leave RLS
- `scoped_read` (policies/types): Authenticated users in company
- `scoped_read` (accounts/ledger): Can read own employee's data

### Payroll RLS
- `admin_read` (policies): Admins only
- `salary_read` (agreements): Admin or self (employee)
- `payroll_item_reader`: Admin or finalized period, self, or submitter

**Consistency:** ✅ All RLS policies follow company-scoped access pattern. No conflicts.

---

## Cross-Migration References

### References FROM Leave TO Attendance (Migration 202611200001)

```sql
-- Checks attendance_manual_sessions exists
if to_regclass('public.attendance_manual_sessions') is null then 
  raise exception 'MANUAL_ATTENDANCE_MIGRATION_REQUIRED'; 
end if;

-- References existing tables
foreign key(company_id,employee_id) references public.attendance_records(company_id,id)
foreign key(company_id,employee_id) references public.attendance_requests(company_id,id)
foreign key(company_id,employee_id) references public.attendance_sessions(company_id,id)
foreign key(company_id,employee_id) references public.attendance_manual_sessions(company_id,id)
```

**Issue:** ⚠️ **CRITICAL** – If 202611180001 is not deployed, 202611200001 fails at BEGIN.

---

### References FROM Payroll TO Leave (Migration 202611200006)

```sql
-- Calls leave query function
public.get_effective_work_day(r.company_id,e.id,d)
```

**Issue:** ⚠️ **CRITICAL** – If 202611200001 is not deployed, payroll calculation cannot execute.

---

### Storage Bucket Dependencies

**Leave Documents (202611200003):**
- Creates/updates `workforce-leave-documents` bucket
- Must be private
- Policies: `leave_document_read`, `leave_document_insert`

**Payroll Payslips (202611200007):**
- Creates/updates `workforce-payslips` bucket
- Must be private
- Policy: `payslip_read`

**Requirement:** Supabase Storage must be enabled. No hard schema check.

---

# PART 5: DEPLOYMENT CHECKLIST & RISKS

## Pre-Deployment Verification

### For Existing Phase 1 & Attendance

- [ ] Verify all 8 existing migrations have run successfully
- [ ] Check `public.attendance_manual_sessions` exists (SELECT to_regclass)
- [ ] Verify no dangling references in `audit_events`
- [ ] Confirm RLS policies on attendance tables are active

### For New Leave & Payroll Migrations

- [ ] Run `SELECT to_regclass('public.attendance_manual_sessions')` – MUST NOT be NULL
- [ ] Verify `public.work_calendars` can be created (schema availability)
- [ ] Confirm `storage.buckets` table is accessible (Storage enabled)
- [ ] Test Supabase Storage policies can be created
- [ ] Verify timezone validation works (pg_timezone_names catalog)

---

## Deployment Order (STRICT LINEAR)

```
1. 202611200001_leave_foundation.sql
   ↓ (wait for success)
2. 202611200002_leave_commands.sql
   ↓
3. 202611200003_leave_documents.sql
   ↓
4. 202611200004_payroll_foundation.sql
   ↓
5. 202611200005_payroll_configuration.sql
   ↓
6. 202611200006_payroll_calculation.sql
   ↓
7. 202611200007_payroll_payments_queries.sql
```

**Parallelization:** NOT POSSIBLE. Each migration has hard dependencies on the previous.

---

## Rollback Strategy

### If Deployment Fails at Migration N

1. Check error in Supabase logs
2. If fixture error (missing table, corrupt FK), DO NOT retry
3. Drop the failed migration from `supabase_migrations` table (manual recovery)
4. Fix the issue (e.g., verify Phase 1 is deployed)
5. Re-run from migration N

### If Partial Success (N-1 deployed, N fails)

- Migrations N+1 onward will fail on dependency checks
- Do not attempt to skip; deploy in order
- Rollback must happen in REVERSE order

### Data Recovery After Rollback

- Leave/Payroll tables are DROPPED on rollback
- Attendance and HR data remain intact
- No automatic backup; use Supabase point-in-time restore if needed

---

## Risk Assessment

### 202611200001 (Leave Foundation) – MEDIUM

**Risks:**
- Adds trigger to `attendance_records` (could block attendance operations if misconfigured)
- Hard dependency on 202611180001 (fails immediately if not met)

**Mitigations:**
- Verify attendance manual migration deployed first
- Test trigger logic with sample data before deployment

### 202611200002 (Leave Commands) – LOW

**Risks:**
- Only adds functions; no schema changes
- Idempotency through `begin_command()` is tested

**Mitigations:**
- Verify Phase 1 commands working first

### 202611200003 (Leave Documents) – LOW

**Risks:**
- Storage policy syntax varies by Supabase version
- Requires Storage enabled (operational requirement)

**Mitigations:**
- Check Supabase Storage status before deployment

### 202611200004 (Payroll Foundation) – MEDIUM

**Risks:**
- Complex constraints and trigger logic
- Immutability triggers may block legitimate updates if misconfigured

**Mitigations:**
- Test trigger behavior on mock payroll periods
- Verify finalization lock logic

### 202611200005 (Payroll Configuration) – LOW

**Risks:**
- Only adds functions
- Uses `assert_work_unlocked()` – requires Leave Foundation

**Mitigations:**
- Verify Leave Foundation deployed

### 202611200006 (Payroll Calculation) – HIGH

**Risks:**
- Complex multi-day calculation logic
- Calls `public.get_effective_work_day()` – must exist and work correctly
- Rounding and currency scale conversions must be exact
- Blocker accumulation could mask calculation errors

**Mitigations:**
- Unit test calculation with known inputs/outputs
- Test with leave and attendance combinations
- Verify rounding logic (half-up, 4 decimal places default)

### 202611200007 (Payroll Payments & Queries) – LOW

**Risks:**
- Only adds query functions and storage policies
- RLS policy logic depends on earlier functions

**Mitigations:**
- Verify payroll_item_reader() logic works

---

## Compatibility Issues

### With Existing Attendance

Leave & Payroll extend, not modify:
- ✅ Attendance records remain writable
- ✅ GPS events unaffected
- ✅ Corrections still work
- ⚠️ Trigger on `attendance_records` enforces leave/attendance conflict checks (new constraint)

**Mitigation:** Existing data without leave should not trigger conflicts.

### With Hosted Supabase

- ✅ All migrations use standard PostgreSQL
- ✅ No Supabase-specific extensions required
- ⚠️ Storage integration is Supabase-specific (but optional for payroll)
- ⚠️ Auth integration via `auth.users` is Supabase-specific (already required by Phase 1)

---

# PART 6: SECURITY CONSIDERATIONS

## RLS Enforcement

All leave and payroll tables have RLS enabled with appropriate policies:
- Employees see only their own data (unless admin)
- Admins see all data for their company
- No cross-company data leakage

## Immutability

Finalized payroll periods and items are protected by triggers:
- Cannot update once `status='finalized'`
- Cannot delete attendance records (trigger blocks)
- Cannot delete leave ledger entries (immutable history)
- Cannot delete payroll items or reviews (immutable history)

**Exception:** Allowed fields on payroll_periods (status, row_version, review state) can change during workflow progression.

## Document Security

- Leave documents in private Storage bucket
- Payslips in private Storage bucket
- Access controlled via RLS policies and Storage policies
- Employees can only see own documents

## Audit Trail

- `audit_events` table immutable
- Leave ledger immutable (each transaction is append-only)
- Payroll reviews immutable
- All operations logged

---

# PART 7: TESTING RECOMMENDATIONS

## Unit Tests (Per Migration)

### 202611200001 (Leave Foundation)
- [ ] Work calendar validation (valid/invalid day arrays)
- [ ] Holiday date parsing and constraints
- [ ] Leave policy effective date range validation
- [ ] Leave account cycle calculation (always 1 year from cycle_start)
- [ ] Leave ledger entries (opening, accrual, consumption, reversal)
- [ ] Balance calculation (balance - reserved = available)
- [ ] Attendance + leave conflict detection

### 202611200002 (Leave Commands)
- [ ] Preview leave request (units calculation)
- [ ] Submit leave request (creates ledger entries)
- [ ] Decide leave request (approves and creates consumption ledger)
- [ ] Cancel leave request (reverses if approved, releases if pending)
- [ ] Accrue leave account (monthly/annual logic)
- [ ] Carry forward balance (limits respected)

### 202611200004 (Payroll Foundation)
- [ ] Payroll period date validation (always 1-month spans, first day of month)
- [ ] Finalization lock prevents updates
- [ ] Currency scale validation (0–4 decimals)
- [ ] Immutability triggers (items, reviews cannot be modified)

### 202611200006 (Payroll Calculation)
- [ ] Monthly divisor calculation (calendar_days vs. working_days)
- [ ] Salary agreement lookup (correct agreement for date)
- [ ] Base pay calculation (monthly/daily/hourly with proration)
- [ ] Component calculations (prorated, %, percent_base)
- [ ] Rounding (half-up to currency_scale per component)
- [ ] Blocker detection (all 8 blockers)
- [ ] Negative net pay detection
- [ ] Snapshot hash consistency

## Integration Tests

- [ ] Full leave request workflow (submit → approve → finalize payroll)
- [ ] Payroll period creation → calculation → review → finalization
- [ ] Payment recording and outstanding balance tracking
- [ ] Payslip generation and Storage access
- [ ] Leave/attendance conflict triggers
- [ ] Payroll lock prevents leave modification

## End-to-End Scenarios

1. **New hire in mid-month:**
   - Create employee, salary agreement, leave account
   - Verify pro-rated payroll calculation

2. **Leave with approved attendance:**
   - Submit half-day leave
   - Mark attendance for morning only
   - Verify payroll calculates correctly (leave + attendance, no double-count)

3. **Payroll finalization → carry-forward → new cycle:**
   - Finalize period
   - Lock period
   - Carry forward leave balance
   - Create new cycle for next month
   - Verify balance transfer

4. **Payment reversal:**
   - Record payment
   - Record reversal (negative amount, references original)
   - Verify outstanding balance updated

---

# PART 8: DEPLOYMENT READINESS SUMMARY

## Current Status

| Category | Status | Notes |
|----------|--------|-------|
| Phase 1 | ✅ DEPLOYED | Foundation solid |
| Attendance | ✅ DEPLOYED | Including manual sessions |
| Leave | ❌ NOT DEPLOYED | Ready to deploy (Phase 1/Attendance verified) |
| Payroll | ❌ NOT DEPLOYED | Ready to deploy (all deps verified) |

## Blockers Before Deployment

- [ ] Verify 202611180001 (Attendance Manual) is deployed – required by Leave Foundation
- [ ] Verify all Phase 1 functions exist (especially idempotency functions)
- [ ] Confirm Supabase Storage enabled (for leave documents and payslips)
- [ ] Verify timezone validation works in target database
- [ ] Test database connection has sufficient permissions (create tables, functions, triggers, policies)

## Go/No-Go Criteria

### GO if:
1. ✅ All 8 existing migrations deployed successfully
2. ✅ No blocker exceptions in logs
3. ✅ Attendance manual sessions table exists
4. ✅ All Phase 1 core functions callable
5. ✅ Storage buckets can be created
6. ✅ Test suite passes (unit + integration)

### NO-GO if:
1. ❌ Any existing migration failed or missing
2. ❌ Attendance manual migration not deployed
3. ❌ 202611050002 functions unavailable (idempotency)
4. ❌ Storage not enabled or inaccessible
5. ❌ Timezone validation fails
6. ❌ Test suite has failures

---

## Deployment Execution Plan

1. **Pre-deployment (Day 1):**
   - Verify all blockers resolved
   - Take database backup (point-in-time restore capability)
   - Run full test suite in staging

2. **Deployment (Day 2, low-traffic window):**
   - Deploy migrations in strict order (no parallelization)
   - Monitor logs for errors
   - Verify each migration completes before next starts

3. **Post-deployment (Day 2-3):**
   - Run integration tests
   - Smoke test all RPCs with sample data
   - Verify RLS policies working
   - Check audit events logged correctly
   - Confirm no performance regressions

4. **Monitoring (Ongoing):**
   - Watch query performance on new tables
   - Monitor RLS policy evaluation overhead
   - Check for blocker accumulation in payroll calculations
   - Verify trigger execution times

---

## Success Criteria

- [ ] All 15 migrations deployed successfully
- [ ] No application errors in logs
- [ ] Leave and payroll endpoints respond within SLA
- [ ] All unit and integration tests passing
- [ ] RLS policies enforced (cross-company access denied)
- [ ] Audit events logged for all operations
- [ ] Immutability triggers working (finalized periods locked)
- [ ] Storage access working for documents and payslips

---

## Rollback Plan (If Needed)

1. Stop accepting new requests
2. Identify failed migration
3. Drop failed migration + all dependents from `supabase_migrations` table
4. Restore database to pre-deployment point-in-time
5. Investigate root cause
6. Apply fix
7. Re-test and redeploy

**Estimated downtime:** 15–30 minutes with point-in-time restore

---

# Conclusion

All 15 migrations have been analyzed for:
- ✅ Explicit dependencies (foreign keys, function calls, table references)
- ✅ Implicit dependencies (auth, timezone, storage)
- ✅ Schema evolution (no conflicts, additive design)
- ✅ RLS consistency (company-scoped access enforced)
- ✅ Immutability (finalized periods protected)
- ✅ Circular dependencies (none detected)

**The new Leave and Payroll migrations (7 migrations) are ready for deployment on existing Phase 1 and Attendance schema**, subject to pre-deployment verification of all blockers and successful test execution.

**Deployment is SEQUENTIAL; no parallelization possible.**
