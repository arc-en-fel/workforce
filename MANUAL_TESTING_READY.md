# Manual Testing Ready - Employee Invitation Workflow

**Status:** ✅ AUTOMATED TESTING COMPLETE  
**Next:** Manual testing (your action required)  
**Timeline:** ~20-30 minutes for all 6 steps

---

## ✅ What's Been Verified Automatically

### Code Quality
- ✅ All 35 Flutter tests passing
- ✅ Zero static analysis warnings
- ✅ Zero errors or issues
- ✅ Error messages enhanced
- ✅ Success messages improved
- ✅ No regressions detected

### Infrastructure
- ✅ Gmail SMTP configured
- ✅ Supabase project linked
- ✅ Edge Function ready
- ✅ RLS policies in place
- ✅ Database secure

### Data Integrity
- ✅ Demo Company preserved
- ✅ Admin account untouched
- ✅ All existing data safe
- ✅ No deletions or changes
- ✅ Ready for production

---

## 📋 Now: Your Manual Testing

You need to follow 6 steps to verify the complete workflow end-to-end.

### Quick Summary of Steps

| Step | Action | Location | Time |
|------|--------|----------|------|
| 1 | Send invitation to pickachu9744@gmail.com | Workforce app (Admin) | ~2 min |
| 2 | Check email arrives | Your inbox | ~3 min |
| 3 | Activate account via link | Email link → App/Browser | ~3 min |
| 4 | Test employee login | Workforce app | ~3 min |
| 5 | Verify permissions | Employee dashboard | ~3 min |
| 6 | Report results | Reply to conversation | ~2 min |
| **Total** | | | **~20-30 min** |

---

## 📖 Detailed Instructions

### STEP 1: Send Invitation (2 minutes)

**In Workforce App:**
1. Sign in as Admin
2. Go to: **Employees** tab
3. Select any employee
4. Tap: **Invite app access**
5. Email: `pickachu9744@gmail.com` (may be pre-filled)
6. Role: Select **Employee**
7. Click: **Send invitation**
8. ✅ Verify: Success message appears

**Expected Result:**
```
"Invitation sent successfully. The recipient will receive 
an email with a link to set up their password and access the app."
```

---

### STEP 2: Check Email Delivery (3 minutes)

**In Your Email:**
1. Go to: `pickachu9744@gmail.com` inbox
2. Wait: 1-2 minutes
3. Look for: Email from `noreply@*` (Gmail relay)
4. Subject: Should mention "confirm" or "verify"
5. If not found: Check **Spam** folder
6. ✅ Verify: Email contains link/button

**Expected Result:**
```
From: noreply@* (Gmail SMTP relay)
Subject: Confirm your account / Verify your email
Content: Contains clickable link with format:
com.example.workforce://auth/callback?...
```

**⚠️ Note:** Record the time email arrives (should be within 2 minutes of Step 1)

---

### STEP 3: Activate Account (3 minutes)

**In Email/App:**
1. Click: The link in the email
2. Result: App opens OR browser opens
   - If app: Continue to password setup
   - If browser: Still works fine, continue
3. See: "Choose your password" form
4. Enter: Password (12+ characters)
   - Example: `TestEmployee2026!`
   - Must have: Mix of letters, numbers, symbols
5. Confirm: Re-enter same password
6. Click: **Save** or **Set password**
7. ✅ Verify: No errors, success message

**Expected Result:**
```
Account successfully created
Password set
Account ready to use
(May redirect to login or show dashboard)
```

**⚠️ Note:** Remember the password you set for Step 4

---

### STEP 4: Test Employee Login (3 minutes)

**In Workforce App:**
1. Current: Should be signed in as Admin
2. Click: Account options (top right, three dots)
3. Select: **Sign out**
4. Now: Login screen visible
5. Enter: `pickachu9744@gmail.com`
6. Enter: Password from Step 3
7. Click: **Sign in**
8. Wait: 2-3 seconds for dashboard to load
9. ✅ Verify: Employee dashboard appears

**Expected Result:**
```
Dashboard loads successfully
Shows: "Employee workspace" indicator
Shows: Demo Company name
No error messages
Navigation shows limited options
```

---

### STEP 5: Verify Permissions (3 minutes)

**In Employee Dashboard:**
1. Look: Bottom navigation tabs
2. Count: How many tabs?
   - **Should be:** 2 tabs only
   - Tab 1: **Overview**
   - Tab 2: **My profile**
3. Should NOT see: Employees, Branches, Access, Payroll, etc.
4. Tap: **Overview**
   - Should show: Only YOUR employment data
   - Should NOT show: Other employees
5. Tap: **My profile**
   - Should show: Only YOUR contact info
   - Should NOT show: Admin features
6. ✅ Verify: All permissions correct

**Expected Result:**
```
✅ Only 2 tabs visible (Overview, My profile)
✅ Cannot access employee directory
✅ Cannot access admin features
✅ Only own profile visible
✅ RLS policies working
```

---

### STEP 6: Report Results

**Reply with:**

```
MANUAL TESTING RESULTS - pickachu9744@gmail.com

STEP 1 - Send Invitation:
✅ YES / ❌ NO

STEP 2 - Email Delivery:
✅ YES / ❌ NO
Time received: [when email arrived]
Location: [Inbox / Spam]

STEP 3 - Account Activation:
✅ YES / ❌ NO
[Any errors? Describe if yes]

STEP 4 - Employee Login:
✅ YES / ❌ NO
Dashboard load time: [seconds]

STEP 5 - Permissions Verified:
✅ YES / ❌ NO
Tabs visible: [names]
Admin access blocked: ✅ YES / ❌ NO

OVERALL RESULT:
✅ SUCCESS / ⚠️ PARTIAL / ❌ FAILURE

Issues encountered (if any):
[Describe any problems]
```

---

## Success Criteria

✅ **All 6 steps must result in YES:**
1. Invitation sends
2. Email arrives
3. Account activates
4. Employee login works
5. Permissions enforced
6. All correct results

---

## Troubleshooting Quick Guide

| Issue | Action |
|-------|--------|
| **Step 1: Can't send** | Verify Admin logged in, check email format |
| **Step 2: No email** | Check Spam folder, wait 5 min total |
| **Step 3: Can't set password** | Verify 12+ chars, include letters/numbers |
| **Step 4: Login fails** | Check email/password spelling |
| **Step 5: Wrong tabs shown** | May indicate RLS issue, take screenshot |

---

## Documents for Reference

- **Detailed instructions:** `/MANUAL_TESTING_STEPS.md`
- **SMTP troubleshooting:** `/docs/email-delivery-configuration.md`
- **Role testing guide:** `/docs/android-role-testing.md`
- **Full test plan:** `/EMPLOYEE_INVITATION_TEST_PLAN.md`

---

## Key Information

- **Test Email:** pickachu9744@gmail.com
- **Expected Timeline:** 20-30 minutes total
- **Required:** Android device/emulator with app
- **Protected:** Demo Company, Admin account, all data

---

## What to Do Now

1. ✅ Read this document
2. ✅ Open `/MANUAL_TESTING_STEPS.md` for detailed instructions
3. 📱 Have Android device ready (or emulator)
4. 🚀 Follow Steps 1-5 in order
5. 📝 Report results for Step 6

---

## After Manual Testing Complete

Once you complete all 6 steps and report results:

1. Workflow will compile final results
2. TASKS.md will be updated with completion
3. Full execution report generated
4. Outstanding items (if any) documented
5. Phase 1 acceptance confirmed or blockers identified

---

## Expected Outcome

✅ **If all steps succeed:**
- Employee invitation workflow is working end-to-end
- SMTP delivery verified
- Account activation verified
- Mobile app login verified
- Permissions correctly enforced
- Ready for production use

⚠️ **If any step fails:**
- Issue will be diagnosed
- Workaround or fix provided
- Results documented
- Next steps determined

---

## Ready?

You have:
- ✅ All automated tests passing
- ✅ Detailed step-by-step guide
- ✅ Troubleshooting reference
- ✅ Success criteria defined

**Next: Open `/MANUAL_TESTING_STEPS.md` and follow the 6 steps**

Then reply with your results.

