# Manual Testing Steps - Employee Invitation Workflow

**Test Email:** pickachu9744@gmail.com  
**Status:** Ready for manual execution  
**Automated Tests:** ✅ 35/35 passing

---

## Overview

Now that automated tests pass, we need to verify the real workflow manually:
1. Send invitation from Admin app
2. Check email arrives
3. Activate account via email link
4. Test login on mobile
5. Verify permissions

**Total time:** ~20-30 minutes

---

## STEP 1: Send Invitation from Admin App

### What You'll Do
Open the Workforce app and send an invitation to pickachu9744@gmail.com

### Instructions

**1.1 Open Workforce App**
- [ ] Open Workforce on your Android device
- [ ] You should already be signed in as Admin

**1.2 Navigate to Invite Option**

Choose ONE of these paths:

**Path A: Through Employee (Recommended)**
- [ ] Go to: **Employees** tab (bottom)
- [ ] Search or scroll to: Any employee
- [ ] Tap: The employee
- [ ] Tap: **Invite app access** button
- [ ] Email should be pre-filled with employee email
- [ ] Skip to 1.4

**Path B: Through Access**
- [ ] Go to: **Access** tab (bottom)
- [ ] Tap: **Invite user** or **+** button
- [ ] Tap: **Invite user** button
- [ ] Continue to 1.3

**1.3 Fill in Invitation Form**
- [ ] Email field: Enter `pickachu9744@gmail.com`
- [ ] Role dropdown: Select **Employee**
- [ ] Other fields: Leave as default

**1.4 Send Invitation**
- [ ] Verify email shows: `pickachu9744@gmail.com`
- [ ] Verify role shows: **Employee**
- [ ] Tap: **Send invitation** button
- [ ] Look for success message

**1.5 Verify Success**
- [ ] Expected message: "Invitation sent successfully..."
- [ ] Or: "The recipient will receive an email..."
- [ ] Should see: Green checkmark or success indication

**Screenshot tip:** If possible, take a screenshot showing the success message

### Troubleshooting Step 1
| Issue | Action |
|-------|--------|
| Can't find Employees tab | Scroll bottom navigation left/right |
| Can't find employee | Check if you have Demo Company selected |
| Send button disabled | Verify email is valid format |
| Error message | Screenshot and note the error |

**✅ Step 1 Complete When:**
- Success message appears
- You see "Invitation sent" or similar
- App shows employee invited

---

## STEP 2: Check Email Delivery

### What You'll Do
Check that the invitation email arrives at pickachu9744@gmail.com

### Instructions

**2.1 Wait for Email**
- [ ] Wait: 1-2 minutes for Gmail to deliver
- [ ] (Gmail SMTP usually delivers within 2 minutes)

**2.2 Open Email Inbox**
- [ ] Open Gmail app or go to gmail.com
- [ ] Navigate to: pickachu9744@gmail.com inbox
- [ ] Look at: Recently arrived emails

**2.3 Find Invitation Email**
- [ ] Look for: Email from "noreply@" or "Workforce"
- [ ] Subject should mention: "confirm", "verify", or "account"
- [ ] If not in Inbox: Check **Spam** or **Promotions** tabs

**2.4 Verify Email Contents**
- [ ] From: `noreply@...` (Gmail relay sender)
- [ ] To: `pickachu9744@gmail.com`
- [ ] Subject: Contains account confirmation language
- [ ] Body: Contains link or button to activate account
- [ ] Link format: Should look like `com.example.workforce://...`

**2.5 Record Timing**
- [ ] Note the time you received the email
- [ ] Calculate: How long after sending?
- [ ] Expected: 1-2 minutes

**Screenshot tip:** Take screenshot of email subject line and sender

### Troubleshooting Step 2
| Issue | Action |
|-------|--------|
| Email not in inbox | Check Spam folder |
| Still no email after 5 min | May indicate SMTP issue, screenshot error if any |
| Email looks suspicious | Click link anyway (it's legitimate) |
| No link in email | Look for button or copy link from email |

**✅ Step 2 Complete When:**
- Email arrives at pickachu9744@gmail.com
- Email contains activation link
- You've noted the arrival time

---

## STEP 3: Test Account Activation

### What You'll Do
Click the email link and set up the employee password

### Instructions

**3.1 Click Email Link**
- [ ] Open the invitation email
- [ ] Tap/Click: The link in the email
- [ ] Expected: App opens OR browser opens

**3.2 If App Opens (Best Case)**
- [ ] App should launch
- [ ] You should see: "Choose your password" screen
- [ ] Skip to 3.4

**3.3 If Browser Opens (Fallback)**
- [ ] Browser shows: Supabase password setup form
- [ ] That's fine, this still works
- [ ] Continue to 3.4

**3.4 Set Password**
- [ ] Password field: Enter a test password
  - Must be 12+ characters
  - Example: `TestPassword2026!`
  - Can use: Letters, numbers, symbols
- [ ] Confirm field: Re-enter same password exactly
- [ ] Both must match

**3.5 Save Password**
- [ ] Tap/Click: **Save**, **Confirm**, or **Set password** button
- [ ] Look for: Success message or redirect

**3.6 Verify Account Created**
- [ ] You should see: Success message
- [ ] Or: App shows dashboard
- [ ] Or: Redirected to login screen
- [ ] Expected: No errors

**3.7 Note the Password**
- [ ] Write down or remember the password you set
- [ ] You'll need it for Step 4

**Screenshot tip:** Take screenshot of password setup form or success message

### Troubleshooting Step 3
| Issue | Action |
|-------|--------|
| Link doesn't work | Copy link, paste in browser, try manually |
| Password rejected | Verify 12+ chars, try different password |
| Passwords don't match | Re-type confirm password carefully |
| Error message | Screenshot and note the error |
| App crashes | Close app, try again, use browser fallback |

**✅ Step 3 Complete When:**
- Password is set without errors
- You see success message
- You've noted the password you set

---

## STEP 4: Test Employee Login

### What You'll Do
Sign out and sign back in with the new employee account

### Instructions

**4.1 Sign Out from Admin**
- [ ] In Workforce app, find: Account options (top right, usually three dots)
- [ ] Tap: **Account options** or **Settings**
- [ ] Select: **Sign out** or **Logout**
- [ ] Tap: Confirm if asked
- [ ] Expected: Returned to login screen

**4.2 Login Screen Should Appear**
- [ ] See: Email field
- [ ] See: Password field
- [ ] See: "Welcome back" or similar message

**4.3 Enter Employee Credentials**
- [ ] Email field: `pickachu9744@gmail.com`
- [ ] Password field: The password you set in Step 3
- [ ] Double-check both are correct

**4.4 Sign In**
- [ ] Tap: **Sign in** button
- [ ] Wait: 2-3 seconds for dashboard to load

**4.5 Verify Employee Dashboard**
- [ ] Dashboard should load
- [ ] Should show: "Employee workspace" or similar
- [ ] Should see: Company name at top
- [ ] Expected time: Less than 3 seconds to load

**4.6 Note Dashboard State**
- [ ] Check bottom navigation
- [ ] Count tabs visible
- [ ] Note: What options are available

**Screenshot tip:** Take screenshot of employee dashboard

### Troubleshooting Step 4
| Issue | Action |
|-------|--------|
| Invalid credentials error | Check email/password spelling, try again |
| Takes >3 seconds to load | Network issue, try again or wait |
| Goes back to login | Session might have expired, sign in again |
| Shows Admin dashboard | Wrong account, sign out and try again |
| App crashes | Close and reopen app |

**✅ Step 4 Complete When:**
- Successfully signed in
- Employee dashboard loads
- No errors shown

---

## STEP 5: Verify Role Permissions

### What You'll Do
Confirm that Employee can only see their own data and restricted features

### Instructions

**5.1 Check Navigation Tabs**
- [ ] Look at bottom of screen
- [ ] Count visible tabs
- [ ] Should see: **2 tabs only**
  - Tab 1: Overview
  - Tab 2: My profile
- [ ] Should NOT see:
  - Employees tab
  - Branches tab
  - Access tab
  - Payroll tab
  - Attendance tab
- [ ] Record: Which tabs are visible?

**5.2 Check Overview Tab**
- [ ] Tap: **Overview** (if not already selected)
- [ ] Should show: Your employment information
- [ ] Should show: Your name, role, manager
- [ ] Should NOT show: Other employees' information
- [ ] Should NOT show: Payroll or attendance data

**5.3 Check My Profile Tab**
- [ ] Tap: **My profile**
- [ ] Should show: Your personal details
- [ ] Should show: Name, email, phone
- [ ] Should show: Employment details
- [ ] Should NOT show: Other employees' profiles

**5.4 Verify No Admin Access**
- [ ] Try to find: Create employee option (shouldn't exist)
- [ ] Try to find: Manage access option (shouldn't exist)
- [ ] Try to find: Edit settings option (shouldn't exist)
- [ ] Any admin functions should be hidden

**5.5 Check Account Options**
- [ ] Tap: Account options (top right)
- [ ] Should see: Change password, Sign out
- [ ] Should NOT see: Change role, Manage admin, etc.

**Screenshot tip:** Take screenshot of employee dashboard tabs and profile

### Troubleshooting Step 5
| Issue | Action |
|-------|--------|
| See all tabs (including admin) | RLS not working correctly, take screenshot |
| Can access admin features | Permissions not enforced, document issue |
| Can see other employees | Security issue, report immediately |
| Dashboard shows wrong data | Check if logged in as correct employee |

**✅ Step 5 Complete When:**
- Only 2 tabs visible: Overview + My profile
- Cannot access admin features
- Only own data visible

---

## STEP 6: Report Results

### What to Provide

Please reply with your results from all 5 steps:

**Step 1: Send Invitation**
- [ ] Success: YES / NO
- [ ] Message shown: [Note the message]

**Step 2: Email Delivery**
- [ ] Email received: YES / NO
- [ ] Time received: [Note time]
- [ ] Location: Inbox / Spam

**Step 3: Account Activation**
- [ ] Password set: YES / NO
- [ ] Password used: [Just confirm "set", not the actual password]
- [ ] Errors: YES / NO [If yes, describe]

**Step 4: Employee Login**
- [ ] Login successful: YES / NO
- [ ] Dashboard loads: YES / NO
- [ ] Load time: [seconds]
- [ ] Shows "Employee workspace": YES / NO

**Step 5: Permission Verification**
- [ ] Visible tabs: [Count: should be 2]
- [ ] Tab names: [Overview, My profile]
- [ ] Cannot access admin: YES / NO
- [ ] Only own data shown: YES / NO

**Summary**
- [ ] Overall: SUCCESS / FAILURE / PARTIAL
- [ ] Any errors or issues: [Describe]

---

## Success Criteria

✅ **All 6 of these must be YES:**
1. Invitation sends successfully
2. Email arrives at pickachu9744@gmail.com
3. Account activates with password
4. Employee can sign in
5. Dashboard loads correctly
6. Permissions are enforced correctly

---

## If Any Step Fails

| Failure | Next Action |
|---------|------------|
| Step 1: Can't send | Check admin is signed in, try different tab |
| Step 2: No email | Check spam folder, wait 5 min, check SMTP |
| Step 3: Can't set password | Try 12+ chars with variety, check format |
| Step 4: Can't sign in | Verify credentials, check auth logs |
| Step 5: Wrong permissions | May indicate RLS issue, document |

---

## Documents Available

- **SMTP troubleshooting:** `/docs/email-delivery-configuration.md`
- **Role testing guide:** `/docs/android-role-testing.md`
- **Test plan:** `/EMPLOYEE_INVITATION_TEST_PLAN.md`

---

## Ready?

You now have:
- ✅ All 35 automated tests passing
- ✅ SMTP verified working
- ✅ Step-by-step manual testing guide
- ✅ Success criteria defined

**Next: Follow steps 1-6 above, then report results.**

