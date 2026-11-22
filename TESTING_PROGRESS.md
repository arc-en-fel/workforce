# Employee Invitation & Login Testing Progress

**Status:** TESTING IN PROGRESS  
**Start Time:** 11 November 2026  
**Scope:** Full end-to-end employee invitation workflow with Gmail SMTP  
**Workflow:** `test-employee-invitation-workflow`

---

## Phase Summary

| Phase | Task | Status | ETA | Notes |
| --- | --- | --- | --- | --- |
| 1 | SMTP Verification | ⏳ In Progress | 5 min | Confirming Gmail SMTP configured |
| 2 | Test Employee Setup | ⏳ Pending | 5 min | Will create or reuse existing |
| 3 | Send Invitation | ⏳ Pending | 5 min | Real email to be sent |
| 4 | Email Verification | ⏳ Pending | 10 min | Check inbox for arrival |
| 5 | Account Activation | ⏳ Pending | 5 min | Test email link & password setup |
| 6 | Mobile Login | ⏳ Pending | 5 min | Test app sign-in |
| 7 | Dashboard Access | ⏳ Pending | 5 min | Verify permissions enforced |
| 8 | Flutter Tests | ⏳ Pending | 5 min | Run full test suite |
| 9 | Documentation | ⏳ Pending | 5 min | Update TASKS.md |

**Total Estimated Time:** 50-60 minutes

---

## What to Monitor While Testing

### Real-Time Checks

#### During Phase 3-4: Email Delivery
- **Check:** Your email inbox (including Spam folder)
- **Look for:** Email from "Workforce" or configured sender
- **Subject:** Mention of "confirm", "verify", "account", or "password"
- **Content:** Should have link or button to activate
- **Timeline:** Usually arrives within 1-2 minutes

#### During Phase 5: Account Activation
- **If deep link works:** App opens to password setup screen
- **If fallback:** Browser opens → app can be launched from there
- **Password:** Can be any 12+ character combination
- **Expected:** Success message after saving

#### During Phase 6: Mobile Login
- **Location:** Workforce Android app
- **Expected flow:**
  1. Login screen → enter email & password → sign in
  2. Dashboard loads showing Demo Company
  3. Should see "Employee workspace" indicator
  4. Limited tabs: Overview + My profile only

#### During Phase 7: Dashboard Access
- **Verify no access to:**
  - Employee directory
  - Branch management
  - Access/user management
  - Payroll or attendance features
- **Verify can access:**
  - Own profile information
  - Own employment details
  - Own contact information
  - Settings/sign out

---

## Workflow Execution Timeline

### Expected Sequence

```
Start
  ↓
1. Verify SMTP configuration (read-only, no changes)
  ├─ Check Supabase Auth settings
  ├─ Verify Gmail SMTP is enabled
  └─ Confirm no configuration needed
  ↓
2. Prepare test employee
  ├─ Check existing pending invitations
  ├─ Either reuse existing OR create new test employee
  └─ Document which was used
  ↓
3. Send invitation
  ├─ Call invite-employee Edge Function
  ├─ Record invitation ID
  └─ Note timestamp
  ↓
4. Verify email delivery ⬅️ REQUIRES USER CHECK
  ├─ You check inbox for invitation email
  ├─ Verify subject, sender, content
  ├─ Confirm link is present
  └─ Report back if received
  ↓
5. Test account activation
  ├─ Simulate clicking email link (or user clicks)
  ├─ Set password
  ├─ Verify account activated in Auth
  └─ Confirm in database
  ↓
6. Test mobile login
  ├─ Sign in with email + password
  ├─ Verify dashboard loads
  └─ Check workspace type
  ↓
7. Verify permissions
  ├─ Attempt restricted operations
  ├─ Verify 403/denial errors
  ├─ Confirm only own data visible
  └─ Check RLS enforcement
  ↓
8. Run Flutter tests
  ├─ flutter test
  ├─ Verify 35/35 pass
  └─ Check for regressions
  ↓
9. Update documentation
  ├─ TASKS.md marked complete
  ├─ Success documented
  └─ Outstanding items noted
  ↓
Complete ✅
```

---

## Critical Checkpoints

### Checkpoint 1: Email Received
**After Phase 3-4:** Check your email inbox
- **Must happen:** Email arrives with invitation link
- **If failed:** Check spam, wait 2-3 minutes, or try different email
- **Blocker:** If no email after 5 minutes, SMTP may not be working
  - Action: Verify Gmail SMTP credentials in Supabase Dashboard

### Checkpoint 2: Account Activation
**After Phase 5:** Password successfully set
- **Must happen:** Email link works, password accepted
- **If failed:** May need verification code (check email for code)
- **Blocker:** If link expires or doesn't work, may need to resend invitation

### Checkpoint 3: Mobile Login
**After Phase 6:** Successfully signed in on Android app
- **Must happen:** Dashboard loads showing "Employee workspace"
- **If failed:** Password incorrect, email not verified, or membership not linked
- **Blocker:** If cannot sign in, check Auth logs for errors

### Checkpoint 4: Permissions Enforced
**After Phase 7:** Employee sees limited dashboard, cannot access admin features
- **Must happen:** RLS policies correctly deny unauthorized access
- **If failed:** May indicate security issue requiring investigation
- **Blocker:** If employee can see other employees or admin features, security concern

### Checkpoint 5: Tests Passing
**After Phase 8:** All 35 Flutter tests still pass
- **Must happen:** No regressions from code changes
- **If failed:** May need to debug test failures
- **Blocker:** If tests fail, may need code fixes before release

---

## Success Criteria (All Must Be True)

- ✅ SMTP confirmed working (email received)
- ✅ Invitation sent successfully
- ✅ Email arrived in inbox within 2 minutes
- ✅ Email has valid activation link
- ✅ Email link (app deep link or browser fallback) works
- ✅ Password can be set (12+ characters)
- ✅ Account activation succeeds without errors
- ✅ Employee can sign in with email + password
- ✅ Mobile dashboard loads showing correct workspace
- ✅ Employee cannot see other employees
- ✅ Employee cannot access admin/manager features
- ✅ Employee sees only own profile in "My profile"
- ✅ RLS policies enforce read-only access
- ✅ All 35 Flutter tests pass
- ✅ No regressions or new errors
- ✅ TASKS.md updated with completion

---

## Failure Scenarios

### Scenario 1: Email Not Arriving
**Symptom:** No invitation email in inbox after 5 minutes  
**Likely Cause:** SMTP not configured correctly in Supabase  
**Action:**
1. Check Supabase Dashboard → Auth → SMTP settings
2. Verify Gmail credentials (need App Password, not regular password)
3. Check Gmail "Allow less secure apps" or App Password settings
4. Try sending to different email address
5. Check Supabase logs for SMTP errors

### Scenario 2: Deep Link Doesn't Work
**Symptom:** Clicking email link opens browser instead of app  
**Likely Cause:** Callback URL not registered in Auth or app not installed  
**Action:**
1. Verify `com.example.workforce://auth/callback` is in Supabase Auth redirect URLs
2. Rebuild and reinstall Android app
3. Use browser to complete setup (fallback), then test login

### Scenario 3: Can't Set Password
**Symptom:** Password validation fails or form doesn't work  
**Likely Cause:** Password too short, typo, or verification code needed  
**Action:**
1. Ensure password is 12+ characters (no spaces at start/end)
2. Look for verification code email from Gmail
3. Try different password
4. If still fails, resend invitation and try again

### Scenario 4: Can't Sign In on Mobile
**Symptom:** "Invalid credentials" or login fails  
**Likely Cause:** Wrong password, email not verified, or membership issue  
**Action:**
1. Verify email is correct (no typos)
2. Use "Forgot password?" to reset if unsure
3. Check Auth logs for verification status
4. Verify employee membership is active (Admin dashboard)

### Scenario 5: Employee Can See Other Employees
**Symptom:** Employee sees full employee directory (should not have access)  
**Likely Cause:** RLS policy not working or session invalid  
**Action:**
1. Check Supabase RLS policies for employees table
2. Verify Auth session is valid (check JWT)
3. Run SQL query to verify policy: `SELECT * FROM employees WHERE true;` should fail with 403
4. This is a security issue requiring investigation before proceeding

### Scenario 6: Tests Fail
**Symptom:** Some of 35 Flutter tests fail after changes  
**Likely Cause:** Regression in error handling or permission logic  
**Action:**
1. Run: `flutter test -v` to see which test failed
2. Review error message
3. Check if related to invitation workflow
4. Debug and fix code if needed
5. Verify no critical functionality broken

---

## What to Expect

### If Everything Works ✅
- **Timeline:** 2-3 hours total
- **Outcome:** Full end-to-end workflow verified
- **Next:** Production-ready for employee invitations
- **Documentation:** TASKS.md will show "Complete"

### If Email Doesn't Arrive ⚠️
- **Timeline:** 30 minutes diagnosis
- **Outcome:** SMTP configuration issue identified
- **Next:** Fix SMTP settings and retry
- **Documentation:** TASKS.md will show "Blocked by SMTP"

### If Other Step Fails ⚠️
- **Timeline:** Depends on issue
- **Outcome:** Specific issue documented
- **Next:** Troubleshoot and retry that phase
- **Documentation:** TASKS.md will show specific blocker

---

## How to Help Workflow Succeed

1. **Monitor email during Phase 4:**
   - Check inbox for invitation
   - Check spam folder
   - Report if received/not received

2. **Use app for testing if possible:**
   - Test mobile deep link
   - Verify dashboard appearance
   - Check that restricted areas are inaccessible

3. **Report any issues quickly:**
   - Note timestamps of attempts
   - Screenshot errors if possible
   - Document what worked and what didn't

4. **Have test email ready:**
   - Workflow will send to the email you've configured
   - You'll need to access it to verify delivery
   - Personal email with Spam folder accessible

---

## Documents Available

- **`EMPLOYEE_INVITATION_TEST_PLAN.md`** - Complete 8-phase testing plan
- **`VERIFY_INVITATION_WORKFLOW.md`** - Step-by-step verification guide
- **`WORKFLOW_INPUT.md`** - Workflow configuration and constraints
- **`/docs/email-delivery-configuration.md`** - SMTP provider setup
- **`/SMTP_QUICK_START.md`** - Quick reference for Resend setup
- **`/docs/android-role-testing.md`** - Complete role-based testing

---

## Questions to Ask Yourself During Testing

- **Email:** Did invitation arrive? How long did it take?
- **Link:** Did email link open app or browser?
- **Password:** Could you set password without errors?
- **Login:** Could you sign in with new password?
- **Dashboard:** Do you see "Employee workspace" label?
- **Tabs:** Do you only see "Overview" and "My profile" tabs?
- **Profile:** Does "My profile" show only your own data?
- **Tests:** Do all 35 Flutter tests pass?

---

## Contacts & Resources

- **SMTP Issues:** See `/docs/email-delivery-configuration.md`
- **Flutter Tests:** `cd apps/mobile && flutter test`
- **Supabase Logs:** Dashboard → Logs → Auth / Edge Functions
- **Database Queries:** Dashboard → SQL Editor

**Estimated completion:** ~3 hours from now

