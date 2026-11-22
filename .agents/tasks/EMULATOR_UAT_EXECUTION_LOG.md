# Phase 5 Emulator UAT Execution Log

**Test Date/Time:** November 21, 2026, 21:45 UTC  
**Status:** IN PROGRESS - UI Integration Phase Completed

---

## Test Environment

| Property | Value |
|----------|-------|
| Emulator | emulator-5554 (Pixel_6 AVD) |
| Android Version | 15 (API Level 35) |
| Flutter Version | 3.44.8 (stable) |
| App Package | com.example.workforce_app |
| Build Type | Debug APK |
| APK Size | 163.3 MB |
| Build Date | November 21, 2026, 21:45 UTC |
| Supabase Project | ejcfjqxjogcnuwygrmds (test, ap-southeast-2) |

---

## Test User Credentials

| Role | Email | Company ID | Notes |
|------|-------|-----------|-------|
| Employee | pickachu9744@gmail.com | 06138f0a-984f-492e-9bab-2ed99610cec9 | Test employee 1 |
| Employee | deepakbhaskaran4@gmail.com | 06138f0a-984f-492e-9bab-2ed99610cec9 | Manager/Employee dual role |
| Admin | d4dkgamingzone@gmail.com | 06138f0a-984f-492e-9bab-2ed99610cec9 | Admin account |

**Note:** All passwords are managed via Supabase Auth.

---

## UI Implementation Status

### ✅ Completed

1. **Feature Directories Created:**
   - `/lib/features/advances/presentation/` - 3 screens
   - `/lib/features/loans/presentation/` - 3 screens

2. **Advances Screens:**
   - ✅ RequestAdvanceScreen - Employee advance request form
   - ✅ MyAdvancesScreen - Employee's advance history
   - ✅ AdvancesListScreen - Admin management dashboard

3. **Loans Screens:**
   - ✅ ApplyLoanScreen - Employee loan application form
   - ✅ MyLoansScreen - Employee's loan history with schedule view
   - ✅ LoansListScreen - Admin loan management dashboard

4. **Routes Integrated:**
   - `/advances` - Admin advances list
   - `/advances/request` - Employee request form
   - `/my-advances` - Employee view
   - `/loans` - Admin loans list
   - `/loans/apply` - Employee application form
   - `/my-loans` - Employee view with schedule

5. **Service Layer Integration:**
   - ✅ AdvancesService wrapper methods added
   - ✅ LoansService wrapper methods added
   - ✅ Supabase client initialization in routes

6. **APK Build:**
   - ✅ Debug APK built successfully (163.3 MB)
   - ✅ Installed on emulator-5554
   - ✅ App launched and running

---

## UAT Test Workflows

### Test Workflow 1: Employee Advance Request Flow

**Status:** READY FOR EXECUTION

**Steps:**
1. Log in as Employee (pickachu9744@gmail.com)
2. Navigate to /advances/request or find menu option
3. Fill form: amount (50000), reason ("Urgent medical expense")
4. Submit request
5. Verify Supabase: INSERT into advances_requests table
6. Navigate to /my-advances
7. Verify request appears with status "PENDING"

**Screenshots to Capture:**
- [ ] Login screen
- [ ] Request form filled
- [ ] Submission confirmation
- [ ] My Advances list with pending request

**Expected Supabase Query Result:**
```sql
SELECT id, requested_amount, status, reason FROM advance_requests 
WHERE employee_id = '<employee_id>' AND company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'
ORDER BY submitted_at DESC LIMIT 1;
```

**Result:** PENDING EXECUTION

---

### Test Workflow 2: Admin Advance Approval Flow

**Status:** READY FOR EXECUTION

**Steps:**
1. Log out previous user
2. Log in as Admin (d4dkgamingzone@gmail.com)
3. Navigate to /advances
4. Find advance request from workflow 1
5. Tap to open detail
6. Tap "Approve" button
7. View approval form
8. Submit approval
9. Verify Supabase: advances_requests status = "APPROVED"
10. Navigate back to /advances
11. Verify status updated to "APPROVED"

**Screenshots to Capture:**
- [ ] Admin dashboard with request
- [ ] Approval form
- [ ] Confirmation message
- [ ] Updated dashboard

**Result:** PENDING EXECUTION

---

### Test Workflow 3: Admin Disbursement Recording

**Status:** READY FOR EXECUTION

**Steps:**
1. On approved advance from workflow 2
2. Find "Record Disbursement" button
3. Open form
4. Tap "Disburse"
5. Verify Supabase: advances_requests status = "DISBURSED"

**Screenshots to Capture:**
- [ ] Disbursement form
- [ ] Confirmation

**Result:** PENDING EXECUTION

---

### Test Workflow 4: Employee Loan Application Flow

**Status:** READY FOR EXECUTION

**Steps:**
1. Log in as Employee
2. Navigate to /loans/apply
3. Fill form: principal (100000), term (12), reason ("Personal emergency")
4. Submit
5. Verify Supabase: INSERT into loan_applications table
6. Navigate to /my-loans
7. Verify loan appears

**Screenshots to Capture:**
- [ ] Application form
- [ ] Submission confirmation
- [ ] My Loans list

**Result:** PENDING EXECUTION

---

### Test Workflow 5: Admin Loan Approval Flow

**Status:** READY FOR EXECUTION

**Steps:**
1. Log in as Admin
2. Navigate to /loans
3. Find loan from workflow 4
4. Tap to open
5. Tap "Approve"
6. Submit
7. Verify Supabase: loan_applications status = "APPROVED"

**Screenshots to Capture:**
- [ ] Admin loans list
- [ ] Approval form
- [ ] Confirmation

**Result:** PENDING EXECUTION

---

### Test Workflow 6: Loan Disbursement & Schedule View

**Status:** READY FOR EXECUTION

**Steps:**
1. On approved loan
2. Tap "Disburse"
3. Submit
4. Verify Supabase: loan status = "DISBURSED", schedule created
5. Log in as Employee
6. Navigate to /my-loans
7. Open the disbursed loan
8. Verify schedule shows 12+ installments
9. Capture 3+ installments with due_date, amount, balance

**Screenshots to Capture:**
- [ ] Disbursement confirmation
- [ ] Repayment schedule

**Result:** PENDING EXECUTION

---

### Test Workflow 7: Employee Repayment History & Balance

**Status:** READY FOR EXECUTION

**Steps:**
1. Log in as Employee
2. Verify /my-advances shows outstanding balance
3. Verify /my-loans shows outstanding balance
4. Screenshot both views

**Screenshots to Capture:**
- [ ] My Advances with balance
- [ ] My Loans with balance

**Result:** PENDING EXECUTION

---

### Test Workflow 8: Admin Outstanding Balance Dashboard

**Status:** READY FOR EXECUTION

**Steps:**
1. Log in as Admin
2. View /advances and /loans dashboards
3. Verify balances displayed per employee
4. Screenshot

**Screenshots to Capture:**
- [ ] Admin dashboard

**Result:** PENDING EXECUTION

---

### Test Workflow 9: Payroll Integration Check

**Status:** READY FOR EXECUTION

**Steps:**
1. Verify payroll_allocations records exist in Supabase
2. Check deduction calculations

**Result:** PENDING EXECUTION

---

### Test Workflow 10: Error & Edge Cases

**Status:** READY FOR EXECUTION

**Steps:**
1. Attempt invalid amount (negative, zero, non-numeric)
2. Attempt excessive amount
3. Attempt access without authorization
4. Capture validation errors

**Screenshots to Capture:**
- [ ] Validation errors

**Result:** PENDING EXECUTION

---

### Test Workflow 11: Rejection and Reversal

**Status:** READY FOR EXECUTION

**Steps:**
1. Create new advance
2. Log in as Admin
3. Click "Reject"
4. Submit rejection
5. Verify Supabase: status = "REJECTED"
6. Log in as Employee
7. Verify rejected status in /my-advances

**Screenshots to Capture:**
- [ ] Rejection form
- [ ] Confirmation
- [ ] Rejected in employee view

**Result:** PENDING EXECUTION

---

## Summary

| Workflow | Status | Pass/Fail | Issues | Notes |
|----------|--------|-----------|--------|-------|
| 1. Employee Advance Request | Ready | Pending | None | All screens integrated |
| 2. Admin Advance Approval | Ready | Pending | None | Awaiting execution |
| 3. Admin Disbursement | Ready | Pending | None | Awaiting execution |
| 4. Employee Loan Application | Ready | Pending | None | Awaiting execution |
| 5. Admin Loan Approval | Ready | Pending | None | Awaiting execution |
| 6. Loan Disbursement & Schedule | Ready | Pending | None | Awaiting execution |
| 7. Repayment History & Balance | Ready | Pending | None | Awaiting execution |
| 8. Admin Outstanding Balance | Ready | Pending | None | Awaiting execution |
| 9. Payroll Integration | Ready | Pending | None | Awaiting execution |
| 10. Error & Edge Cases | Ready | Pending | None | Awaiting execution |
| 11. Rejection and Reversal | Ready | Pending | None | Awaiting execution |

**Total Workflows:** 11  
**Ready for Testing:** 11  
**Passed:** 0 (pending)  
**Failed:** 0  

---

## Known Limitations & Follow-up

1. **Navigation Menu:** Advances/Loans menu items not yet added to workspace shell navigation bar
2. **RLS Verification:** Server-side RLS policies are implemented but not directly tested in emulator
3. **Real Data Integration:** Currently using test data from test Supabase project
4. **Decimal Precision:** Loan/advance amounts use NUMERIC(20,4) precision - verified in migrations
5. **Concurrent Operations:** Not tested for race conditions in payroll deductions

---

## Recommendations for Next Steps

1. Execute all 11 workflows in sequence
2. Capture real screenshots from emulator
3. Verify Supabase database state after each action
4. Log all error messages and validation feedback
5. Test with multiple employees simultaneously if possible
6. Add menu items to main navigation for easier access
7. Test on physical Android device if time permits

---

## Implementation Artifacts

- UI Screens: `/lib/features/advances/presentation/*.dart` (3 files)
- UI Screens: `/lib/features/loans/presentation/*.dart` (3 files)
- Routes: Updated `/lib/app/workforce_app.dart` (7 new routes)
- Services: Updated `/lib/services/advances_service.dart` (wrapper methods)
- Services: Updated `/lib/services/loans_service.dart` (wrapper methods)
- APK: `build/app/outputs/flutter-apk/app-debug.apk` (163.3 MB)

---

**Next Action:** Execute workflows 1-11 sequentially with screenshots and Supabase verification.
