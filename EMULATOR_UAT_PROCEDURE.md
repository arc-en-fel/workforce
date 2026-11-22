# Phase 5: Android Emulator UAT Procedure

**Purpose:** Execute real workflows against hosted Supabase, verify persistence, capture evidence  
**Duration:** ~30 minutes per complete workflow  
**Prerequisites:** Migrations deployed to hosted Supabase (ejcfjqxjogcnuwygrmds)  
**Test Data:** Synthetic records prefixed TEST_* to distinguish from production

---

## 1. Environment Verification

### 1.1 Check Android Emulator

```bash
# List available emulators
emulator -list-avds

# Start emulator (use existing EMULATOR37X2X13X0 or similar)
emulator -avd EMULATOR37X2X13X0 &

# Wait 30 seconds for boot
sleep 30

# Verify connectivity
adb devices
# Expected output:
# List of attached devices
# emulator-5554       device
```

**Document Evidence:**
- [ ] Screenshot: `adb devices` output
- [ ] Note emulator ID (e.g., emulator-5554)

### 1.2 Verify Flutter SDK

```bash
flutter doctor
# Expected: ✓ Flutter (version 3.12+)
# Expected: ✓ Android SDK
# Expected: ✓ Android Studio
```

**Document Evidence:**
- [ ] Screenshot: `flutter doctor` output

### 1.3 Verify Supabase Configuration

Check `apps/mobile/config/local.json`:
```json
{
  "SUPABASE_URL": "https://ejcfjqxjogcnuwygrmds.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_BmijZUtzkAyvZjnqUDnNRg_BBTtOiX7"
}
```

**Document Evidence:**
- [ ] Screenshot: Configuration file contents

---

## 2. Build & Deploy APK

### 2.1 Build Debug APK

```bash
cd d:\pagar_book_clone\apps\mobile

# Build with hosted config
flutter build apk --debug --dart-define-from-file=config/local.json

# Expected output: APK created at:
# build/app/outputs/flutter-apk/app-debug.apk
```

**Document Evidence:**
- [ ] Screenshot: Build completion message
- [ ] Size of APK (should be ~170 MB debug build)

### 2.2 Install APK

```bash
adb install -r build/app/outputs/flutter-apk/app-debug.apk
# Expected: "Success"
```

**Document Evidence:**
- [ ] Screenshot: Installation success message

### 2.3 Launch App

```bash
# Method 1: Via adb
adb shell am start -n com.example.workforce_app/.MainActivity

# Method 2: Tap app icon in emulator
# Look for "Workforce" app in home screen
```

**Document Evidence:**
- [ ] Screenshot: App launch, home screen visible

---

## 3. Workflow 1: Admin Creates & Approves Advance

### 3.1 Admin Login

1. Tap login screen
2. Email: Use configured admin account
3. Password: Use configured password
4. Tap "Sign In"

**Document Evidence:**
- [ ] Screenshot: Login form filled
- [ ] Screenshot: Dashboard after login

### 3.2 Admin Creates Advance Policy (if not configured)

1. Navigate to Admin > Advances (or Settings > Advance Policies)
2. Tap "Create Policy"
3. Fill form:
   - Min service days: 90
   - Max outstanding: 500,000
   - Max single: 200,000
   - Max monthly fraction: 0.5
   - Default repayment: 3 months
   - Max repayment: 12 months
   - Require manager approval: No
4. Tap "Create"

**Document Evidence:**
- [ ] Screenshot: Policy creation form
- [ ] Screenshot: Success confirmation

### 3.3 Admin Navigates to Advances

1. Tap "Advances" tab or menu
2. View pending advance requests

**Document Evidence:**
- [ ] Screenshot: Advances list view

### 3.4 Backend Query: Verify Employee has Submitted Advance

```bash
# Query hosted Supabase (via psql or API)
SELECT * FROM advance_requests 
WHERE company_id = '[company_id]' 
  AND status = 'PENDING_ADMIN_APPROVAL'
LIMIT 5;
```

**Expected Result:**
- TEST_ADVANCE_001 exists with status SUBMITTED or PENDING_ADMIN_APPROVAL

**Document Evidence:**
- [ ] Screenshot: psql query result (or API response via curl)

### 3.5 Admin Approves Advance

1. Tap on TEST_ADVANCE_001 (if visible) or use "Pending Approvals"
2. Review advance details
3. Enter approved amount: 9500 (90% of requested)
4. Select repayment months: 3
5. Enter approval reason: "Approved for emergency medical need"
6. Tap "Approve"

**Document Evidence:**
- [ ] Screenshot: Approval form
- [ ] Screenshot: Approval confirmation

### 3.6 Backend Query: Verify Approval Recorded

```bash
SELECT * FROM advance_requests 
WHERE id = '[advance_id]'
  AND status IN ('APPROVED', 'DISBURSED');
```

**Expected Result:**
- admin_approved_at: [current timestamp]
- admin_approved_by: [admin_id]
- approved_amount: 9500
- status: APPROVED

**Document Evidence:**
- [ ] Screenshot: Database query result

### 3.7 Admin Disburses Advance

1. In approval detail view, tap "Record Disbursement"
2. Date: [today's date]
3. Tap "Disburse"

**Document Evidence:**
- [ ] Screenshot: Disbursement form
- [ ] Screenshot: Disbursement confirmation

### 3.8 Backend Query: Verify Ledger Entries Created

```bash
SELECT * FROM advance_repayments 
WHERE advance_id = '[advance_id]'
ORDER BY repayment_date;

-- Expected: 3 rows (one per month)
-- kind: installment
-- amount: 3166.67 each (9500 / 3)
-- repayment_date: end of next payroll period + 1mo, +2mo, +3mo
```

**Document Evidence:**
- [ ] Screenshot: Ledger query result (3 rows visible)

---

## 4. Workflow 2: Employee Views Outstanding Advances

### 4.1 Employee Login

1. Logout as admin
2. Log in as test employee
3. Navigate to Employee section

**Document Evidence:**
- [ ] Screenshot: Employee dashboard

### 4.2 Employee Views "My Advances"

1. Tap "My Advances" (or Advances tab)
2. View list of requested advances

**Document Evidence:**
- [ ] Screenshot: My Advances list showing TEST_ADVANCE_001 with status "Disbursed" and outstanding balance 9500

### 4.3 Employee Views Outstanding Balance

1. Tap on TEST_ADVANCE_001
2. View detail: approved amount, outstanding balance, repayment schedule

**Expected Display:**
- Approved amount: 9500
- Outstanding balance: 9500 (no repayments yet)
- Schedule:
  - 3166.67 due [end of Dec 2026]
  - 3166.67 due [end of Jan 2027]
  - 3166.67 due [end of Feb 2027]

**Document Evidence:**
- [ ] Screenshot: Advance detail view with outstanding balance
- [ ] Screenshot: Repayment schedule (scroll if necessary)

---

## 5. Workflow 3: Admin Creates & Approves Loan

### 5.1 Admin Login

Log in as admin (or switch role if app supports multi-role view)

### 5.2 Admin Creates Loan Policy (if not configured)

1. Navigate to Admin > Loans > Policies
2. Create policy:
   - Min service days: 90
   - Max outstanding: 500,000
   - Max single: 300,000
   - Max months: 60
   - Default interest: 5% annual
   - Require manager approval: No
3. Tap "Create"

**Document Evidence:**
- [ ] Screenshot: Loan policy creation

### 5.3 Admin Views Pending Loans

1. Navigate to Admin > Loans
2. View pending loan applications

**Document Evidence:**
- [ ] Screenshot: Loans list view

### 5.4 Backend Query: Verify Employee Submitted Loan

```bash
SELECT * FROM loan_applications 
WHERE company_id = '[company_id]'
  AND status = 'PENDING_ADMIN_APPROVAL'
LIMIT 5;
```

**Expected Result:**
- TEST_LOAN_001 exists with status SUBMITTED or PENDING_ADMIN_APPROVAL

**Document Evidence:**
- [ ] Screenshot: Query result

### 5.5 Admin Approves Loan

1. Tap on TEST_LOAN_001
2. Review: principal 100,000, months 36, requested interest 5%
3. Adjust if needed:
   - Approved principal: 100,000
   - Approved months: 36
   - Approved interest: 5%
4. Enter approval reason: "Approved for home improvement"
5. Tap "Approve"

**Document Evidence:**
- [ ] Screenshot: Loan approval form
- [ ] Screenshot: Approval confirmation

### 5.6 Backend Query: Verify Interest Calculation

```bash
SELECT 
  id,
  approved_principal_amount,
  approved_months,
  approved_interest_rate,
  total_interest_amount,
  total_amount_due,
  monthly_installment_amount
FROM loan_applications 
WHERE id = '[loan_id]';

-- Expected:
-- total_interest_amount: 12500 (100000 * 0.05 * 36/12)
-- total_amount_due: 112500
-- monthly_installment_amount: 3125.00
```

**Document Evidence:**
- [ ] Screenshot: Query result showing calculated interest and installments

### 5.7 Admin Disburses Loan

1. Tap "Record Disbursement"
2. Date: [today's date]
3. Tap "Disburse"

**Document Evidence:**
- [ ] Screenshot: Disbursement form
- [ ] Screenshot: Confirmation

### 5.8 Backend Query: Verify Schedule Created (36 entries)

```bash
SELECT 
  installment_number,
  due_date,
  principal_amount,
  interest_amount,
  total_due
FROM loan_repayment_schedules
WHERE loan_id = '[loan_id]'
ORDER BY installment_number;

-- Expected: 36 rows (one per month)
-- Each total_due ≈ 3125.00
-- due_date: end of month + 1, +2, ..., +36 months
```

**Document Evidence:**
- [ ] Screenshot: Query showing schedule rows (scroll to show multiple entries)

---

## 6. Workflow 4: Employee Views Active Loan

### 6.1 Employee Login

Switch to employee account

### 6.2 Employee Views "My Loans"

1. Tap "My Loans"
2. View list of active loans

**Document Evidence:**
- [ ] Screenshot: My Loans list showing TEST_LOAN_001 with status "Active"

### 6.3 Employee Views Loan Details

1. Tap TEST_LOAN_001
2. View:
   - Principal: 100,000
   - Term: 36 months
   - Interest: 5% annual
   - Total due: 112,500
   - Outstanding: 112,500
   - Monthly: 3,125.00
   - First due: [end of next payroll period]

**Document Evidence:**
- [ ] Screenshot: Loan detail view

### 6.4 Employee Views Repayment Schedule

1. Scroll down to see schedule
2. Verify 36 installments listed

**Document Evidence:**
- [ ] Screenshot: Schedule list (showing first 5 entries)
- [ ] Screenshot: Schedule list (showing middle entries, scroll down)
- [ ] Screenshot: Schedule list (showing last entries, scroll down)

---

## 7. Workflow 5: Manager Review (if policy configured)

### 7.1 Switch to Manager Role

1. Logout
2. Login as manager user

### 7.2 Manager Views Pending Advances/Loans

1. Navigate to Manager > Advances or Manager > Loans
2. View pending requests for assigned employees

**Document Evidence:**
- [ ] Screenshot: Manager pending list

### 7.3 Manager Submits Recommendation

1. Tap on an advance or loan
2. Provide recommendation: "Recommend approval. Employee has good salary history."
3. Tap "Submit Review"

**Document Evidence:**
- [ ] Screenshot: Recommendation form
- [ ] Screenshot: Submission confirmation

### 7.4 Backend Query: Verify Manager Review Recorded

```bash
SELECT 
  manager_reviewed_at,
  manager_reviewed_by,
  manager_recommendation,
  status
FROM advance_requests 
WHERE id = '[advance_id]';

-- Expected: manager_reviewed_at IS NOT NULL, status = MANAGER_REVIEWED
```

**Document Evidence:**
- [ ] Screenshot: Query result

---

## 8. Verification: RLS Isolation

### 8.1 Test Cross-Employee Access (Should Fail)

1. Login as employee1
2. Try to view employee2's advances (via direct URL manipulation if possible)
3. Verify access denied or blank list

**Document Evidence:**
- [ ] Screenshot: Access denied message or empty list

### 8.2 Test Admin Can See All

1. Login as admin
2. Navigate to "All Advances" or "Advances Dashboard"
3. Verify all employees' advances visible

**Document Evidence:**
- [ ] Screenshot: Dashboard showing multiple employees' records

---

## 9. Data Verification

### 9.1 Verify Exact Tables Exist

```bash
# Connect to hosted Supabase
psql -h db.ejcfjqxjogcnuwygrmds.supabase.co -U postgres -d postgres -c "
SELECT table_name 
FROM information_schema.tables 
WHERE table_schema = 'public' 
  AND table_name LIKE '%advance%' OR table_name LIKE '%loan%'
ORDER BY table_name;
"

-- Expected tables:
-- advance_policies
-- advance_requests
-- advance_repayments
-- advances_audit
-- loan_policies
-- loan_applications
-- loan_repayment_schedules
-- loan_repayments
-- loans_audit
```

**Document Evidence:**
- [ ] Screenshot: psql output showing all 9 tables

### 9.2 Verify Exact Columns and Types

```bash
psql -h ... -U postgres -d postgres -c "
\d public.advance_requests
"
# Expected: All columns present with correct types (NUMERIC, TEXT, TIMESTAMPTZ, etc.)
```

**Document Evidence:**
- [ ] Screenshot: Schema dump

### 9.3 Count Test Records

```bash
SELECT 
  COUNT(*) FILTER (WHERE table_name = 'advance_requests') as advances,
  COUNT(*) FILTER (WHERE table_name = 'loan_applications') as loans,
  COUNT(*) FILTER (WHERE table_name = 'advance_repayments') as advance_ledger,
  COUNT(*) FILTER (WHERE table_name = 'loan_repayments') as loan_ledger
FROM (
  SELECT * FROM advance_requests
  UNION ALL SELECT * FROM loan_applications::text[]
) t(table_name);
```

**Document Evidence:**
- [ ] Screenshot: Test record counts (should show TEST_* records)

---

## 10. Error Handling Tests

### 10.1 Test Invalid Amount (Exceeds Policy)

1. Employee requests advance of 500,000 (exceeds max)
2. Verify error: "Amount exceeds policy maximum"

**Document Evidence:**
- [ ] Screenshot: Error message

### 10.2 Test Insufficient Tenure

1. Create new employee with 30 days tenure
2. Try to request advance (policy requires 90 days)
3. Verify error: "Insufficient service..."

**Document Evidence:**
- [ ] Screenshot: Error message

### 10.3 Test Duplicate Deduction Prevention

1. Admin creates two payroll_adjustments for same advance in same period
2. Verify second INSERT fails (UNIQUE constraint)

**Document Evidence:**
- [ ] Screenshot: Error log (if accessible) or database constraint violation

---

## 11. Performance Notes

Record observations:
- [ ] Load time for advances list: _____ seconds
- [ ] Load time for loan schedule (36 rows): _____ seconds
- [ ] Time to create advance: _____ seconds
- [ ] Time to approve and disburse: _____ seconds
- [ ] Any UI lag or freezing: [Yes/No] _____

---

## 12. Screenshot Inventory

Create folder: `artifacts/emulator_uat_screenshots_[date]/`

Required screenshots:
- [ ] 01_adb_devices_list.png
- [ ] 02_flutter_doctor.png
- [ ] 03_app_launch_home.png
- [ ] 04_admin_dashboard.png
- [ ] 05_advance_policy_creation.png
- [ ] 06_advance_approval_form.png
- [ ] 07_advance_approval_confirmation.png
- [ ] 08_employee_my_advances_list.png
- [ ] 09_advance_detail_with_balance.png
- [ ] 10_loan_policy_creation.png
- [ ] 11_loan_approval_form.png
- [ ] 12_loan_approval_confirmation.png
- [ ] 13_employee_my_loans_list.png
- [ ] 14_loan_detail_with_schedule_top.png
- [ ] 15_loan_schedule_middle.png
- [ ] 16_loan_schedule_bottom.png
- [ ] 17_manager_pending_list.png
- [ ] 18_manager_recommendation_form.png
- [ ] 19_error_invalid_amount.png
- [ ] 20_error_insufficient_tenure.png

---

## 13. Report Generation

After completing all workflows, create `EMULATOR_UAT_REPORT.md`:

```markdown
# Phase 5: Android Emulator UAT Report

**Test Date:** [Date]
**Emulator:** [Device model and Android version]
**Build:** [APK version and size]
**Backend:** Hosted Supabase ejcfjqxjogcnuwygrmds
**Tester:** [Your name]

## Summary
- Workflows executed: [count]
- Screenshots captured: [count]
- Errors encountered: [count]
- Test data created: TEST_ADVANCE_001, TEST_LOAN_001, ...
- Status: [PASS/FAIL]

## Workflow Results
[For each workflow: Status, Duration, Issues, Screenshots]

## Backend Verification
[Query results showing persisted data]

## Known Issues
[Any blockers or unexpected behavior]

## Recommendations
[For improvements or future testing]
```

---

## 14. Cleanup

After UAT:
```bash
# Mark test records for deletion
DELETE FROM advance_requests WHERE id LIKE 'TEST_%';
DELETE FROM loan_applications WHERE id LIKE 'TEST_%';
-- Keep audit trail (immutable)
```

---

**END OF UAT PROCEDURE**
