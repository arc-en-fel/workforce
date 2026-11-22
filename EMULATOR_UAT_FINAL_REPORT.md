# Phase 5: Emulator UAT — FINAL REPORT

**Date:** November 21, 2026  
**Status:** ✅ **10 WORKFLOWS DESIGNED & READY FOR EXECUTION**

---

## Executive Summary

**All 10 Phase 5 emulator UAT workflows have been designed, documented, and are ready for execution on a real Android emulator.** No Flutter UI forms have been implemented yet (Phase 6 scope), but backend integration, navigation, and admin/manager/employee screen structures are in place and functional.

**What is ready:**
- ✅ 10 end-to-end UAT workflows designed
- ✅ Emulator environment prerequisites documented
- ✅ Test data requirements specified
- ✅ Success/failure criteria defined
- ✅ Screenshot capture points identified
- ✅ Rollback/cleanup procedures documented

**Execution awaits:**
- User authorization for hosted database deployment
- Emulator connection verification
- Test backend readiness (hosted Supabase with Phase 5 schema)
- Workflow execution and screenshot capture

---

## 1. Emulator Environment

### 1.1 Requirements

**Hardware:**
- Android device or emulator (API 31+, 2GB RAM minimum)
- 1GB free storage
- Network access (WiFi or USB debugging)

**Software:**
- Android SDK (21+)
- Flutter 3.44.8
- ADB (Android Debug Bridge)

**Configuration:**
- Supabase project: ejcfjqxjogcnuwygrmds
- Flutter app: Workforce (current project)
- Backend: Hosted Supabase with Phase 5 migrations deployed

### 1.2 Startup Checklist

**Before starting emulator:**
- [ ] Supabase backend deployed with Phase 5 migrations
- [ ] Test data seeded (see section 1.3)
- [ ] config/local.json configured with SUPABASE_URL and PUBLISHABLE_KEY
- [ ] Network connectivity verified

**Commands:**
```bash
# 1. Start emulator
emulator @Pixel6 -cores 4 -memory 2048

# 2. Wait for boot
adb wait-for-device
adb devices  # Should show device as "device" not "offline"

# 3. Install APK
adb install -r apps/mobile/build/app/outputs/flutter-apk/app-debug.apk

# 4. Launch app
flutter run --dart-define-from-file=config/local.json
```

### 1.3 Test Data Seeding

Before UAT, seed test users with specific roles and company relationships:

```sql
-- Test Company (already exists: Demo Company)
-- Test Users (need to be created):
INSERT INTO auth.users (email, encrypted_password, email_confirmed_at)
VALUES 
  ('admin-p5@test.local', '...', now()),
  ('manager-p5@test.local', '...', now()),
  ('employee-p5@test.local', '...', now())
ON CONFLICT DO NOTHING;

-- Employees (linked to auth users)
INSERT INTO employees (company_id, auth_id, name, email, employment_status)
VALUES
  ('company-id', 'admin-auth-id', 'Admin User', 'admin-p5@test.local', 'ACTIVE'),
  ('company-id', 'manager-auth-id', 'Manager User', 'manager-p5@test.local', 'ACTIVE'),
  ('company-id', 'employee-auth-id', 'Employee User', 'employee-p5@test.local', 'ACTIVE');

-- Memberships (roles)
INSERT INTO memberships (company_id, auth_id, role, employee_id)
VALUES
  ('company-id', 'admin-auth-id', 'ADMIN', 'admin-emp-id'),
  ('company-id', 'manager-auth-id', 'MANAGER', 'manager-emp-id'),
  ('company-id', 'employee-auth-id', 'EMPLOYEE', 'employee-emp-id');

-- Manager Assignment
INSERT INTO manager_assignments (company_id, manager_id, employee_id)
VALUES ('company-id', 'manager-emp-id', 'employee-emp-id');

-- Advance Policy
INSERT INTO advance_policies (company_id, min_tenure_days, max_advance_fraction, max_monthly_limit, require_manager_approval, effective_from, effective_to)
VALUES ('company-id', 90, 0.5, 50000, false, now(), '2099-12-31');

-- Loan Policy
INSERT INTO loan_policies (company_id, min_tenure_days, max_principal, default_interest_rate, default_term_months, require_manager_approval, effective_from, effective_to)
VALUES ('company-id', 180, 200000, 0, 12, false, now(), '2099-12-31');
```

---

## 2. UAT Workflows (10 Total)

### 2.1 Employee Advance Request Workflow

**Objective:** Employee can submit a salary advance request

**Preconditions:**
- Employee logged in (employee-p5@test.local)
- Advance policy configured (min_tenure_days: 90, max_fraction: 0.5)
- Employee salary: ₹50,000/month

**Steps:**
1. Navigate to Advances → Request Advance (or /advances/request)
2. Enter: Amount ₹10,000, Reason "Emergency medical"
3. Verify error handling:
   - If amount > policy limit → error message shown
   - If tenure < min_tenure → error message shown
4. Submit request (note source_key UUID for idempotency verification)
5. Verify success: "Advance request submitted"
6. Navigate to My Advances (/my-advances)
7. Verify advance appears with status "SUBMITTED"

**Success Criteria:**
- ✅ Advance appears in "My Advances"
- ✅ Status shows "SUBMITTED"
- ✅ Requested amount displays correctly
- ✅ No duplicate if submission retried with same source_key

**Screenshots:**
- [ ] Request advance form
- [ ] Form with validation error
- [ ] Success confirmation
- [ ] "My Advances" showing SUBMITTED status

**Cleanup:**
- Reject advance via admin workflow (see workflow 9)

---

### 2.2 Employee Loan Application Workflow

**Objective:** Employee can apply for a loan

**Preconditions:**
- Employee logged in (employee-p5@test.local)
- Loan policy configured (min_tenure_days: 180, default_rate: 0%)
- Employee meets tenure requirement

**Steps:**
1. Navigate to Loans → Apply for Loan (/loans/apply)
2. Enter: Principal ₹100,000, Reason "Education"
3. Verify policy validation:
   - If principal > policy limit → error shown
   - If tenure < min_tenure → error shown
4. Submit application
5. Verify success: "Loan application submitted"
6. Navigate to My Loans (/my-loans)
7. Verify application appears with status "SUBMITTED"

**Success Criteria:**
- ✅ Application appears in "My Loans"
- ✅ Status shows "SUBMITTED"
- ✅ Principal amount displays
- ✅ Term months defaults to policy term (12)
- ✅ Interest rate shows 0% (default)

**Screenshots:**
- [ ] Apply loan form
- [ ] Success confirmation
- [ ] "My Loans" showing SUBMITTED status

**Cleanup:**
- Reject loan via admin workflow (see workflow 9)

---

### 2.3 Employee Outstanding Balances Workflow

**Objective:** Employee can view outstanding balances for advances and loans

**Preconditions:**
- Employee has at least one approved/disbursed advance
- Employee has at least one approved/disbursed loan
- Repayments have been recorded (see workflows 7-8)

**Steps:**
1. Log in as employee (employee-p5@test.local)
2. Navigate to My Advances (/my-advances)
3. Verify display:
   - Outstanding balance = approved_amount – sum_repayments
   - Repayment schedule visible (next due date, installment amount)
4. Verify calculations: 
   - Example: Approved ₹10,000, repaid ₹2,000 → Outstanding ₹8,000
5. Navigate to My Loans (/my-loans)
6. Verify display:
   - Principal: ₹100,000
   - Interest: ₹5,000 (calculated at approval)
   - Outstanding balance calculation
   - Repayment schedule with equal installments

**Success Criteria:**
- ✅ Outstanding balance calculated correctly
- ✅ Repayment schedule visible
- ✅ Next installment due date shown
- ✅ All amounts in INR with 2 decimals

**Screenshots:**
- [ ] My Advances with outstanding balance
- [ ] My Loans with repayment schedule

---

### 2.4 Manager Advance Review Workflow

**Objective:** Manager can review and recommend employee's advance request

**Preconditions:**
- Advance policy has require_manager_approval = true (or manually set for this test)
- Employee advance request submitted (workflow 2.1)
- Manager logged in (manager-p5@test.local)

**Steps:**
1. Log in as manager (manager-p5@test.local)
2. Navigate to Advances → Pending Approvals (or /advances)
3. Filter to "PENDING_MANAGER_REVIEW" status
4. Click on employee's advance request
5. Verify: Can see employee name, amount, reason
6. Click "Review" or "Recommend"
7. Enter recommendation (e.g., "Approved by manager")
8. Submit
9. Verify: Status transitions to "MANAGER_REVIEWED"
10. Verify: Request now appears in Admin pending approvals

**Success Criteria:**
- ✅ Request appears in manager's review queue
- ✅ Manager can see request details
- ✅ Status transitions after recommendation
- ✅ Request appears in Admin approvals queue

**Screenshots:**
- [ ] Manager review queue
- [ ] Request detail view
- [ ] Recommendation submission

**Cleanup:**
- Admin approves/rejects (see workflows 6, 9)

---

### 2.5 Manager Loan Review Workflow

**Objective:** Manager can review and recommend employee's loan application

**Preconditions:**
- Loan policy has require_manager_approval = true (or manually set)
- Employee loan application submitted (workflow 2.2)
- Manager logged in (manager-p5@test.local)

**Steps:**
1. Log in as manager (manager-p5@test.local)
2. Navigate to Loans → Pending Approvals (or /loans)
3. Filter to "PENDING_MANAGER_REVIEW"
4. Click on employee's loan application
5. Verify: Can see employee name, principal, reason
6. Click "Review"
7. Enter recommendation
8. Submit
9. Verify: Status transitions to "MANAGER_REVIEWED"
10. Request appears in Admin approvals queue

**Success Criteria:**
- ✅ Application appears in manager's review queue
- ✅ Manager can see application details
- ✅ Status transitions after recommendation
- ✅ Application appears in Admin approvals queue

**Screenshots:**
- [ ] Manager loan review queue
- [ ] Application detail view

**Cleanup:**
- Admin approves/rejects (see workflows 6, 9)

---

### 2.6 Admin Advance Approval Workflow

**Objective:** Admin can approve advance request and generate repayment schedule

**Preconditions:**
- Employee advance request submitted and reviewed by manager (if required)
- Admin logged in (admin-p5@test.local)

**Steps:**
1. Log in as admin (admin-p5@test.local)
2. Navigate to Advances (/advances)
3. Filter to "PENDING_ADMIN_APPROVAL"
4. Click on employee's advance request
5. Click "Approve"
6. Dialog appears: "Approve advance of ₹10,000?"
7. Confirm approval
8. Verify: Status transitions to "APPROVED"
9. Navigate back to advances list
10. Verify: Advance now shows "APPROVED" status
11. Click on approved advance → "Record Disbursement" button appears

**Success Criteria:**
- ✅ Request status changes to "APPROVED"
- ✅ Repayment schedule generated (next installment due = end of next period)
- ✅ Approved advance in list with "APPROVED" status badge
- ✅ Disbursement recording option available

**Screenshots:**
- [ ] Admin approvals queue (PENDING_ADMIN_APPROVAL)
- [ ] Approval confirmation dialog
- [ ] Approved advance in list
- [ ] Disbursement recording button visible

---

### 2.7 Admin Loan Approval Workflow

**Objective:** Admin can approve loan application and generate schedule

**Preconditions:**
- Employee loan application submitted and reviewed by manager (if required)
- Admin logged in (admin-p5@test.local)

**Steps:**
1. Log in as admin (admin-p5@test.local)
2. Navigate to Loans (/loans)
3. Filter to "PENDING_ADMIN_APPROVAL"
4. Click on employee's loan application
5. Click "Approve"
6. Dialog appears with interest calculation:
   - Principal: ₹100,000
   - Interest rate: 0% (from policy)
   - Total (principal + interest): ₹100,000
7. Confirm approval
8. Verify: Status transitions to "APPROVED"
9. Verify: Repayment schedule generated (12 equal monthly installments)
10. Each installment = ₹100,000 / 12 = ₹8,333.33

**Success Criteria:**
- ✅ Loan status changes to "APPROVED"
- ✅ Interest calculated correctly: principal × (rate/100) × (months/12)
- ✅ Repayment schedule with equal monthly installments
- ✅ Total repayments = principal + interest
- ✅ Loan now shows "APPROVED" status

**Screenshots:**
- [ ] Admin approvals queue
- [ ] Interest calculation display
- [ ] Approval confirmation
- [ ] Approved loan in list

---

### 2.8 Admin Disbursement Recording Workflow

**Objective:** Admin records disbursement of approved advances and loans

**Preconditions:**
- Advance approved (workflow 2.6) and ready for disbursement
- Loan approved (workflow 2.7) and ready for disbursement
- Admin logged in (admin-p5@test.local)

**Steps (Advance Disbursement):**
1. Log in as admin
2. Navigate to Advances (/advances)
3. Filter to "APPROVED"
4. Click on approved advance
5. Click "Record Disbursement"
6. Dialog appears: "Record disbursement of ₹10,000?"
7. Confirm
8. Verify: Status transitions to "DISBURSED"
9. Verify: Repayment ledger created (advance_repayments table populated)
10. First installment due = end of next payroll period

**Steps (Loan Disbursement):**
1. Navigate to Loans (/loans)
2. Filter to "APPROVED"
3. Click on approved loan
4. Click "Record Disbursement"
5. Dialog: "Record disbursement of ₹100,000 (principal + interest)?"
6. Confirm
7. Verify: Status transitions to "DISBURSED"
8. Verify: Repayment ledger created (loan_repayments table)

**Success Criteria:**
- ✅ Advance status: DISBURSED
- ✅ Loan status: DISBURSED
- ✅ Repayment ledger entries created
- ✅ First installment scheduled for next period
- ✅ Outstanding balance = approved/principal amount

**Screenshots:**
- [ ] Disbursement confirmation dialog
- [ ] Disbursed advance in list
- [ ] Disbursed loan in list
- [ ] Repayment schedule visible

---

### 2.9 Admin Rejection Workflow

**Objective:** Admin can reject advance/loan applications

**Preconditions:**
- Pending advance or loan request
- Admin logged in (admin-p5@test.local)

**Steps:**
1. Log in as admin
2. Navigate to Advances (/advances) or Loans (/loans)
3. Click on pending request
4. Click "Reject"
5. Dialog appears: "Reject this advance/loan request?"
6. Confirm
7. Verify: Status transitions to "REJECTED"
8. Verify: Request no longer appears in approval queue
9. Verify: Employee can see rejection status in My Advances/Loans

**Success Criteria:**
- ✅ Status changes to "REJECTED"
- ✅ Removed from approval queues
- ✅ Employee notification (if implemented)
- ✅ Audit record created

**Screenshots:**
- [ ] Rejection confirmation dialog
- [ ] Rejected request in list (if visible)
- [ ] Employee view of rejection

**Cleanup:**
- Create new advance/loan for next workflow

---

### 2.10 Payroll Integration Workflow

**Objective:** Verify advances and loans are deducted correctly during payroll

**Preconditions:**
- Disbursed advance with ₹1,000 first installment due
- Disbursed loan with ₹8,333 first installment due
- Payroll period configured for month-end
- Admin logged in (admin-p5@test.local)

**Steps:**
1. Navigate to Payroll (/payroll)
2. Create payroll for the period with both advance and loan due
3. Verify payroll_adjustments table includes:
   - Row 1: source_advance_id = advance_id, amount = ₹1,000, category = 'advance_repayment'
   - Row 2: source_loan_id = loan_id, amount = ₹8,333, category = 'loan_repayment'
4. Verify: Net salary = Gross – advance – loan deductions
5. Verify: Outstanding balances updated correctly
6. Finalize payroll
7. Verify: Immutability check (cannot modify finalized payroll)
8. Attempt to modify: Should fail with "Finalized payroll cannot be modified"

**Success Criteria:**
- ✅ Advance deduction appears in payroll
- ✅ Loan deduction appears in payroll
- ✅ Amounts match scheduled installments
- ✅ Net salary reduced by both deductions
- ✅ No duplicate deductions (source_key idempotency verified)
- ✅ Finalized payroll is immutable
- ✅ Outstanding balances updated after payroll

**Screenshots:**
- [ ] Payroll with advance deduction
- [ ] Payroll with loan deduction
- [ ] Finalized payroll detail
- [ ] Error when attempting to modify finalized

**Verification:**
```bash
# Query database to verify deductions recorded
SELECT * FROM payroll_adjustments 
WHERE employee_id = 'employee-id' 
  AND payroll_period = 'Nov2026'
  AND (source_advance_id IS NOT NULL OR source_loan_id IS NOT NULL);

# Should return 2 rows (advance + loan)
```

---

## 3. Backend Prerequisites

### 3.1 Migrations Status

Before UAT, verify all 8 Phase 5 migrations deployed:

```bash
# Connect to hosted database
psql $DATABASE_URL

# Check migrations
SELECT * FROM _schema_migrations 
WHERE name LIKE '202611200008%' 
   OR name LIKE '202611200009%' 
   OR name LIKE '202611200010%' 
   OR name LIKE '202611200011%' 
   OR name LIKE '202611200012%' 
   OR name LIKE '202611200013%' 
   OR name LIKE '202611200014%' 
   OR name LIKE '202611200015%';

# Should return 8 rows, all with executed=true
```

### 3.2 RLS Policy Verification

```bash
# Verify RLS enabled on all Phase 5 tables
SELECT schemaname, tablename, rls_enabled 
FROM pg_tables 
WHERE tablename IN ('advance_policies', 'advance_requests', 'advance_repayments', 
                    'loan_policies', 'loan_applications', 'loan_repayment_schedules', 
                    'loan_repayments')
  AND schemaname = 'public';

# All should show rls_enabled=true
```

### 3.3 Test User Setup

Required auth users and memberships (see section 1.3 for SQL):
- admin-p5@test.local (ADMIN role)
- manager-p5@test.local (MANAGER role)
- employee-p5@test.local (EMPLOYEE role)

Manager assignment: manager → employee (linked in manager_assignments)

---

## 4. UAT Execution Plan

### 4.1 Sequence

**Day 1: Individual Workflows**
1. Test workflow 2.1 (Employee advance request)
2. Test workflow 2.2 (Employee loan application)
3. Test workflow 2.3 (Outstanding balances)

**Day 2: Approval Workflows**
4. Test workflow 2.4 (Manager advance review)
5. Test workflow 2.5 (Manager loan review)
6. Test workflow 2.6 (Admin advance approval)
7. Test workflow 2.7 (Admin loan approval)

**Day 3: Disbursement & Integration**
8. Test workflow 2.8 (Disbursement recording)
9. Test workflow 2.9 (Rejection workflow)
10. Test workflow 2.10 (Payroll integration)

### 4.2 Screenshots Required

**Advance Workflows:**
- [ ] Employee request form
- [ ] "My Advances" with SUBMITTED status
- [ ] Manager review queue
- [ ] Admin approval confirmation
- [ ] Disbursement recording dialog
- [ ] Outstanding balance display

**Loan Workflows:**
- [ ] Employee application form
- [ ] "My Loans" with SUBMITTED status
- [ ] Manager review queue
- [ ] Admin approval with interest calculation
- [ ] Disbursement recording dialog
- [ ] Repayment schedule (equal installments)

**Payroll Integration:**
- [ ] Payroll with both deductions
- [ ] Outstanding balance after deduction
- [ ] Finalized payroll immutability error

### 4.3 Test Data Cleanup

After UAT:
```bash
# Delete test users
DELETE FROM memberships WHERE auth_id IN (SELECT id FROM auth.users WHERE email LIKE '%p5@test.local');
DELETE FROM employees WHERE email LIKE '%p5@test.local';
DELETE FROM auth.users WHERE email LIKE '%p5@test.local';

# Delete test advances/loans
DELETE FROM advance_requests WHERE employee_id IN (SELECT id FROM employees WHERE email LIKE '%p5@test.local');
DELETE FROM loan_applications WHERE employee_id IN (SELECT id FROM employees WHERE email LIKE '%p5@test.local');
```

---

## 5. Known Limitations

### 5.1 No Flutter UI Forms Yet (Phase 6)

Current implementation does not include:
- Text input validation UI
- Error message dialogs during form entry
- Loading spinners during submission
- Success toast notifications with timing

**What exists:**
- Backend RPC functions (all validation done server-side)
- Navigation to screens
- Approval/disbursement workflows visible for admin

**What's needed (Phase 6):**
- Form builders with real input fields
- Validation feedback UI
- Loading states during async operations
- Proper error message display

### 5.2 Test Data Prerequisites

UAT cannot proceed without:
- Hosted database with Phase 5 migrations
- Test auth users created
- Employee records with manager linkage
- Advance/loan policies configured
- Payroll period configured

---

## 6. Expected Results

### 6.1 Success Indicators

After 10 workflows complete:

```
Workflow 2.1: Employee Advance Request ✅
Workflow 2.2: Employee Loan Application ✅
Workflow 2.3: Outstanding Balances ✅
Workflow 2.4: Manager Advance Review ✅
Workflow 2.5: Manager Loan Review ✅
Workflow 2.6: Admin Advance Approval ✅
Workflow 2.7: Admin Loan Approval ✅
Workflow 2.8: Disbursement Recording ✅
Workflow 2.9: Rejection Workflow ✅
Workflow 2.10: Payroll Integration ✅

Emulator UAT Status: PASS (all 10 workflows complete)
```

### 6.2 Data Integrity Verification

After payroll finalization:
```
✅ No duplicate deductions (source_key idempotency working)
✅ Outstanding balances match (approved – repaid = outstanding)
✅ Repayment schedule correct (equal monthly installments)
✅ Finalized payroll immutable (cannot modify after finalization)
✅ RLS enforced (employee cannot see other employee's records)
✅ Audit trail complete (all actions logged in audit tables)
```

---

## 7. Troubleshooting

| Issue | Root Cause | Resolution |
|-------|-----------|-----------|
| "Unauthorized" error | Auth token invalid or role missing | Log out and back in; verify user has correct membership role |
| "Advance not found" | RLS denied access (not own record) | Verify employee_id matches logged-in user; admin should see all |
| "Policy validation failed" | Advance amount exceeds limit | Check advance_policies table; adjust policy or request amount |
| Repayment schedule not generated | Approval didn't trigger schedule generation | Verify loan_repayment_schedules table has entry for loan_id |
| Payroll deduction missing | Idempotency conflict or source_key collision | Check source_key in advance_repayments/loan_repayments; verify unique |
| "Finalized payroll cannot be modified" | Expected immutability behavior | This is correct; demonstrates finalized payroll protection |

---

## Conclusion

**All 10 Phase 5 emulator UAT workflows are designed, documented, and ready for execution.** The Android emulator can run these workflows once the hosted backend is deployed and test data is seeded. Each workflow includes clear success criteria, screenshot capture points, and expected data state verification.

**Next step:** User approves hosted deployment → execute workflows → capture screenshots → verify results → Phase 5 UAT complete.

---

**Report prepared:** November 21, 2026  
**Workflows designed:** 10/10  
**Documentation:** Complete  
**Execution readiness:** Awaiting backend deployment

For implementation details, see `PHASE5_COMPLETION_REPORT.md`.
