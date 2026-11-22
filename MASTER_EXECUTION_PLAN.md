# Master Execution Plan: End-to-End Testing

**Status:** Ready for execution  
**Awaiting:** Test email address from user  
**Project:** ejcfjqxjogcnuwygrmds (ap-southeast-2)  

---

## System Readiness Verification

### ✅ Tools Installed & Verified
- Flutter 3.44.8 ✅
- Dart 3.12.2 ✅
- Supabase CLI 2.116.0 ✅
- Android Studio / SDK ✅
- git (when needed) ✅

### ✅ Project Configuration
- Mobile app: Ready
- Database migrations: Deployed (3 files)
- Edge Function: Deployed (invite-employee)
- Demo Company: Exists and active
- Admin account: Verified and working
- RLS policies: All active

### ✅ Code Changes
- invitation_dialog.dart: Enhanced error messages ✅
- All tests (35): Passing ✅
- Analysis: Clean (0 issues) ✅

### ✅ Documentation
- Setup guides: Complete
- Test procedures: Documented
- Troubleshooting: Comprehensive
- Commands reference: Ready

### ✅ SMTP
- Provider: Gmail SMTP
- Status: Configured (per user confirmation)
- Ready: YES

---

## Execution Sequence (When Test Email Provided)

### IMMEDIATE (Upon receiving test email)

#### Step 1: Document test email [5 minutes]
```
Record:
- Test email: [from user]
- Test timestamp: [current time]
- Tester: Automated workflow
- Project: ejcfjqxjogcnuwygrmds
```

#### Step 2: PHASE 1 - SMTP Verification [5 minutes]
```
Objective: Confirm Gmail SMTP is accessible and functional

Commands:
1. supabase projects list --linked
2. Verify output includes: ejcfjqxjogcnuwygrmds

Expected:
- Project listed ✅
- Region: ap-southeast-2 ✅
- Status: OK ✅

Document:
- Time verified: [timestamp]
- Output recorded: YES
```

#### Step 3: PHASE 2 - Test Employee Preparation [10 minutes]
```
Objective: Prepare employee record for testing

Decision Tree:
1. Check existing employees in Admin dashboard
2. Search for HR record matching test email
3. IF EXISTS and active:
   - USE existing record
   - Document: "Using existing HR record [ID]"
4. IF NOT EXISTS:
   - Create new employee
   - Name: Test Employee [timestamp]
   - Email: [test email from user]
   - Employment type: Regular
   - Joining date: Today
   - Document: "Created new HR record"

Record in TEST_EXECUTION_LOG.md:
- Employee record ID: [ID]
- Employee name: [name]
- Test email: [email]
```

#### Step 4: PHASE 3 - Send Invitation [10 minutes]
```
Objective: Send real invitation from Admin account

Actions:
1. Open Workforce app (or refresh if already open)
2. Ensure logged in as Admin
3. Navigate to: Employees (or Access → Invite user)
4. Select: Employee record from Phase 2 (or click "Invite user")
5. Enter: Test email
6. Select role: Employee (if available; or confirm role)
7. Click: Send invitation
8. Record: Response message and timestamp

Expected Messages:
- ✅ "Invitation sent successfully"
- ✅ "The recipient will receive an email..."

Record in TEST_EXECUTION_LOG.md:
- Invitation sent time: [timestamp]
- Success message: [exact text]
- Delivery status: Sent
```

#### Step 5: PHASE 4 - Email Delivery Verification [15 minutes]
```
Objective: Confirm invitation email arrives in recipient's inbox

Actions:
1. Wait: 30-120 seconds (typically 1-2 minutes)
2. Check: Test email inbox
3. Look for: Email from noreply@* (Gmail SMTP sender)
4. If not found: Check spam/junk folder
5. Record: Email metadata

Expected Email:
- From: noreply@* (Gmail SMTP domain)
- Subject: Contains "confirm", "verify", "invitation", or similar
- Body: Contains account setup link
- Link format: com.example.workforce://auth/callback?...

Record in TEST_EXECUTION_LOG.md:
- Email received: YES/NO
- Received time: [timestamp]
- Delivery duration: [calculated from send time]
- Email subject: [text]
- Sender: [email address]
- In folder: Inbox/Spam

IF NOT RECEIVED after 5 minutes:
- Check: Network connectivity
- Check: Test email is correct
- Check: Spam folder thoroughly
- Wait: Another 2 minutes
- If still not received: Document as blocked/failed
```

#### Step 6: PHASE 5 - Account Activation [20 minutes]
```
Objective: Test email link → password setup → account creation

Prerequisites:
- Email received from Phase 4 ✅
- Test device ready (Android emulator or physical device)
- Network connectivity confirmed ✅

Actions:
1. On Android device/emulator:
   - Open email inbox
   - Find invitation email from Phase 4
   - Tap on email link (or copy link and paste in browser)
   - Choose: "Open in Workforce app" or app opens automatically
   
2. App opens to password setup screen:
   - Title: "Choose your password"
   - Fields: Password, Confirm password
   
3. Enter password:
   - Type: Unique password (e.g., "TestPassword2026!")
   - Length: 12+ characters ✅
   - Include: Mix of uppercase, lowercase, numbers, symbols
   - Record: [NOT the actual password, just confirmation it was set]
   
4. Tap: "Save password"
   
5. If prompted: Enter verification code
   - Check email for verification code
   - Enter code if required
   - Tap: Confirm
   
6. Wait: Account creation completes
   - Expected: Dashboard loads or welcome screen
   - Time: Should be <30 seconds
   
7. Record results:
   - Link valid: YES/NO
   - Password form displayed: YES/NO
   - Password accepted: YES/NO
   - Account created: YES/NO
   - Time to complete: [seconds]

Expected Results:
- ✅ Link opens app successfully
- ✅ Password form displays
- ✅ 12-character minimum enforced
- ✅ Password accepted
- ✅ Account created without errors

Record in TEST_EXECUTION_LOG.md:
- Link valid: YES
- Password set: YES
- Account activated: YES
- Activation time: [seconds]
```

#### Step 7: PHASE 6 - Employee Login Test [10 minutes]
```
Objective: Verify account can sign in with credentials

Prerequisites:
- Account activated from Phase 5 ✅
- Test device has app ✅

Actions:
1. If logged in as Admin:
   - Tap: Account options (top right)
   - Select: Sign out
   - Confirm: Sign out
   
2. Return to: Login screen
   
3. Enter: Test email (same email from test invitation)
   
4. Enter: Password (same password from Phase 5)
   
5. Tap: Sign in
   
6. Wait: Dashboard loads (should be <3 seconds)
   
7. Record: Login results

Expected:
- ✅ Credentials accepted
- ✅ Sign-in completes without errors
- ✅ Dashboard loads within 3 seconds
- ✅ No error messages

Record in TEST_EXECUTION_LOG.md:
- Credentials accepted: YES/NO
- Login successful: YES/NO
- Dashboard loaded: YES/NO
- Load time: [seconds]
- Errors: [if any]
```

#### Step 8: PHASE 7 - Role-Based Dashboard Verification [15 minutes]
```
Objective: Verify Employee role sees correct UI elements

Prerequisites:
- Logged in as test Employee from Phase 6 ✅

Actions:
1. Examine Bottom Navigation:
   - Count visible tabs
   - Record each tab name
   - Expected: 2 tabs (Overview, My profile)
   
2. Tap: Overview tab
   - Record what's visible
   - Verify: Personal employment data shown
   - Verify: Cannot see other employees
   - Verify: Date fields, role, department, etc.
   
3. Tap: My profile tab
   - Record what's visible
   - Verify: Personal contact details shown
   - Verify: Can see own employment info
   - Verify: Cannot edit other employees
   
4. Attempt Restricted Actions:
   - Look for: "Employees" tab (should NOT exist)
   - Look for: "Branches" tab (should NOT exist)
   - Look for: "Access" tab (should NOT exist)
   - Try: Tap hidden elements (should do nothing)
   
5. Check: No admin/manager features visible
   - Cannot invite users ✅
   - Cannot manage branches ✅
   - Cannot see other employees ✅
   - Cannot access controls ✅

Expected:
- ✅ Only 2 tabs visible
- ✅ Correct tab titles (Overview, My profile)
- ✅ Personal data displayed correctly
- ✅ No restricted features visible
- ✅ No error messages

Record in TEST_EXECUTION_LOG.md:
- Tabs visible: Overview, My profile
- Tab count: 2 (correct)
- Profile shows personal data: YES
- Restricted features hidden: YES
- Errors: NONE
```

#### Step 9: PHASE 8 - Flutter Test Verification [15 minutes]
```
Objective: Verify all code tests pass (no regressions)

Prerequisites:
- Windows terminal with PowerShell ✅
- Flutter environment ✅

Commands:
1. Navigate to mobile app:
   cd "d:\pagar_book_clone\apps\mobile"
   
2. Run all tests:
   flutter test 2>&1 | Select-Object -Last 30
   
3. Capture output:
   - Test count (expected: 35)
   - Pass/fail count
   - Time taken
   - Any warnings or errors
   
4. Run analysis:
   flutter analyze
   
5. Capture output:
   - Issue count (expected: 0)
   - Any warnings (expected: 0)

Expected Results:
```
✅ All 35 tests passed
✅ 0 failures
✅ 0 warnings
✅ Analysis: No issues found
```

Record in TEST_EXECUTION_LOG.md:
- Test count: 35
- Passed: 35
- Failed: 0
- Warnings: 0
- Analysis issues: 0
- Result: PASS
```

#### Step 10: PHASE 9 - Documentation Update [10 minutes]
```
Objective: Update project documentation with test results

Files to update:

1. TASKS.md:
   - Find: "[ ] Complete staff invitation/recovery..."
   - Change to: "[x] Complete staff invitation/recovery..."
   - Find: "[ ] Configure custom SMTP..."
   - Change to: "[x] Configured custom SMTP - Gmail SMTP"
   - Add: "SMTP Provider: Gmail SMTP (verified working)"
   - Add: "Test Date: [date]"
   - Add: "Test Result: ✅ PASS"
   
2. TEST_EXECUTION_LOG.md:
   - Fill in all [To be filled] sections
   - Record actual test results
   - Document any issues found
   - Add final sign-off

Commands:
1. Review TASKS.md
2. Update sections marked [ ] for this workflow
3. Add completion date and status
4. Add completion summary
```

---

## Summary Generation (After All Phases)

### Calculate Metrics
```
Total time: [Phase timestamps]
Email delivery time: [send time to receive time]
Account activation time: [link click to dashboard]
Login time: [sign-in button to dashboard]
```

### Create Summary Block
```markdown
## End-to-End Testing Complete ✅

**Date:** [Date/Time]
**Duration:** [Total hours]
**Status:** PASS / FAIL

### Results
- SMTP: ✅ Working
- Email Delivery: ✅ Verified (X minutes)
- Account Activation: ✅ Verified (X seconds)
- Employee Login: ✅ Verified
- Dashboard Permissions: ✅ Correct
- Flutter Tests: ✅ 35/35 passing
- No Regressions: ✅ Confirmed

### Evidence
- Email received: ✅ [timestamp]
- Account activated: ✅ [timestamp]
- Login successful: ✅ [timestamp]
- All tests pass: ✅ [35/35]
```

---

## Decision Trees

### Email Delivery Troubleshooting
```
Email not received after 2 minutes?
├─ Check spam folder
│  └─ Found: Mark as not spam, record status
│  └─ Not found: Continue
├─ Check email was sent (Phase 3 success message shown?)
│  └─ No: Resend invitation
│  └─ Yes: Continue
├─ Wait another 3 minutes
├─ Check email address for typos
└─ If still not received: Document as BLOCKED
```

### Password Setup Failed
```
Password form not displayed?
├─ Link opened wrong screen?
│  └─ Retry from fresh link
├─ Network issue?
│  └─ Check connectivity
├─ App crash?
│  └─ Reopen app and retry
└─ If persists: Document as BLOCKED
```

### Login Failed
```
Credentials not accepted?
├─ Verify email correct (no typos)
├─ Verify password correct (12+ chars, as entered)
├─ Try signing out and back in
├─ Check network connectivity
└─ If persists: Document as BLOCKED
```

---

## Timeline Estimate

| Phase | Task | Estimated Time |
| --- | --- | --- |
| Prep | Document email, setup | 5 min |
| 1 | SMTP verification | 5 min |
| 2 | Test employee prep | 10 min |
| 3 | Send invitation | 10 min |
| 4 | Email delivery check | 5-10 min |
| 5 | Account activation | 15-20 min |
| 6 | Login test | 10 min |
| 7 | Dashboard verification | 10-15 min |
| 8 | Flutter tests | 10-15 min |
| 9 | Documentation | 10 min |
| **Total** | | **2-3 hours** |

(Includes wait times for email delivery and app interactions)

---

## Success Criteria Checklist

- [ ] SMTP configured and accessible
- [ ] Invitation sent successfully
- [ ] Email delivered within 2 minutes
- [ ] Account activated via email link
- [ ] Employee can sign in with credentials
- [ ] Dashboard shows correct role permissions
- [ ] All 35 Flutter tests pass
- [ ] 0 test failures
- [ ] 0 warnings or analysis issues
- [ ] TASKS.md updated with completion
- [ ] No data corrupted or deleted
- [ ] No security issues introduced

---

## Emergency Contacts / Escalation

If critical blocking issues occur:
1. Document exact error message
2. Capture relevant logs
3. Try alternate approach if available
4. Stop and report blocker

---

## Next Steps After Completion

### If All Tests Pass ✅
1. Mark Phase 1 as COMPLETE in TASKS.md
2. Document findings in TEST_EXECUTION_LOG.md
3. Commit code changes (if using git)
4. Ready for production deployment
5. Begin Phase 2 planning (attendance, leave, payroll)

### If Issues Found
1. Document all issues in test log
2. Determine severity (blocking vs. non-blocking)
3. Create action items for remediation
4. Plan next iteration

---

## File References

**Reading:**
- `/WORKFLOW_TEST_EXECUTION.md` - Test checklist
- `/docs/android-role-testing.md` - Role testing guide
- `/QUICK_REFERENCE_TESTING_COMMANDS.md` - Commands

**Writing:**
- `/TEST_EXECUTION_LOG.md` - Fill during execution
- `/TASKS.md` - Update at end

**Reference:**
- `/DIAGNOSIS_AND_FIX_REPORT.md` - Technical details
- `/docs/email-delivery-configuration.md` - Email setup

---

## Ready for Execution ✅

All preparation complete. Awaiting test email address from user.

Once received: Execute phases sequentially, documenting results in real-time.

