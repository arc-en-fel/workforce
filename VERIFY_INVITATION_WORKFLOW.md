# Verification Guide: Employee Invitation Workflow with Gmail SMTP

**Purpose:** Step-by-step verification that employee invitations work end-to-end  
**Scope:** SMTP configuration, email delivery, account activation, login, dashboard access  
**Duration:** 30-45 minutes  
**Requirements:** Access to test email inbox, Android app, Supabase dashboard

---

## Step 0: Pre-Flight Check (5 minutes)

### 0.1 Verify SMTP Is Configured (Without Exposing Credentials)

**In Supabase Dashboard:**

1. Open: https://supabase.com/dashboard/project/ejcfjqxjogcnuwygrmds
2. Navigate: Authentication (left sidebar) → Email Templates
3. Look for: **Email / SMTP** section
4. Verify: The following settings exist (don't screenshot credentials):
   - [ ] SMTP Host: (should be populated, e.g., `smtp.gmail.com`)
   - [ ] SMTP Port: (should be 587 or 465)
   - [ ] SMTP User: (should be populated)
   - [ ] SMTP Password: (should show as hidden dots)
   - [ ] Sender Email: (should be your Gmail or relay address)
   - [ ] From Name: (should be populated)

**What you're checking:**
- SMTP is configured (not empty)
- No credentials are visible to screenshot
- Settings appear valid

**If SMTP is not configured:**
- See: `/docs/email-delivery-configuration.md` for setup instructions
- This must be done before proceeding

### 0.2 Verify Auth Settings

In the same Auth section, verify:
- [ ] Public sign-up: DISABLED
- [ ] Email confirmation required: YES
- [ ] Minimum password length: 12
- [ ] Secure password change: ENABLED

### 0.3 Verify Demo Company and Admin Account

1. Open Workforce app as Admin
2. Verify: Admin can sign in
3. Verify: Dashboard loads and shows "Demo Company"
4. Verify: Employee list is accessible

### 0.4 Prepare Test Email Address

- [ ] Have a real email address ready (one you monitor)
- [ ] This should NOT be your Admin account email
- [ ] Note: If using same Gmail, you can use `+` aliases (e.g., `you+test@gmail.com`)
- [ ] Have the email app open and ready to receive

---

## Step 1: Create and Invite Test Employee (5 minutes)

### 1.1 Admin: Create Test Employee

1. In Workforce app as Admin:
2. Go to: **Employees** tab
3. Click: **Add employee**
4. Fill in:
   - Full name: `Test Employee` (or any name)
   - Employee code: `TEST001` (must be unique)
   - Job title: (optional) `Test`
   - Employment type: `Regular`
   - Joining date: Today's date
   - Email: **Your test email address**
   - Phone: (optional)
   - Manager: (optional, can leave blank)
   - Branch: (optional, can leave blank)
5. Click: **Create employee**
6. Verify: Employee appears in list

### 1.2 Admin: Send Invitation

1. From employee list, click: **Test Employee** (or whoever you created)
2. Click: **Invite app access**
3. Verify: Email is pre-filled with your test email
4. Role: Select **Employee**
5. Click: **Send invitation**
6. Verify: Success message appears (check for green checkmark and text)

**Expected success message:**
```
"Invitation sent successfully. The recipient will receive an email 
with a link to set up their password and access the app."
```

---

## Step 2: Verify Email Delivery (5 minutes)

### 2.1 Check Email Inbox

1. **Wait:** 1-2 minutes for email to arrive
2. **Check:** Your test email inbox
3. **If not in Inbox:**
   - [ ] Check Spam/Junk folder
   - [ ] Check Promotions tab (if Gmail)
4. **Verify email:**
   - [ ] From: Should show "Workforce" or your configured sender name
   - [ ] Subject: Should mention "confirm", "verify", "account", or similar
   - [ ] Content: Should have a link/button to activate account

### 2.2 Extract Verification Link

1. Open the email
2. Look for: Button or link (usually blue, says "Confirm", "Verify", "Set password", etc.)
3. Copy: The link URL (for reference, don't need to copy)
4. Expected format: `com.example.workforce://auth/callback?...`

### 2.3 Document Email Characteristics

- [ ] Email arrived: YES / NO / (Check spam)
- [ ] Arrival time: (How long did it take?)
- [ ] From address: (Screenshot email header without credentials)
- [ ] Subject line: (Full subject)
- [ ] Link format: Looks like `com.example.workforce://...`

**If email didn't arrive:**
- **Troubleshooting:** See "Email Not Arriving" section in `/EMPLOYEE_INVITATION_TEST_PLAN.md`
- Check: Gmail SMTP credentials
- Check: Gmail "Less Secure Apps" or App Password settings
- Retry: Send another invitation with different email address

---

## Step 3: Account Activation via Email Link (10 minutes)

### Option A: Activate on Android Phone (Recommended for Full Test)

#### 3A.1 Open Email on Phone

1. On Android phone with Workforce app installed:
2. Open email client (Gmail app, etc.)
3. Open the invitation email
4. Click: The activation/verification link

#### 3A.2 Expected Flow

**Scenario A: Deep Link Works (Best Case)**
- App opens automatically to password setup screen
- Proceed to step 3A.3

**Scenario B: Deep Link Fails (Fallback)**
- Browser opens instead of app
- Look for: "Open in app" button or link
- Click: To open in Workforce app
- If no button: Continue in browser (still works)

#### 3A.3 Set Password

1. When prompted for password:
2. Enter: A strong password (12+ characters)
   - Example: `TestPass123!@`
   - Must include: Letters, numbers, symbols
   - Should: Be different from any existing password
3. Confirm: Password (re-enter to verify)
4. Click: **Save**, **Set password**, **Confirm**, etc. (button name varies)

#### 3A.4 Handle Verification Code (If Prompted)

- If Gmail sends verification code:
- [ ] Check: Email for verification code
- [ ] Enter: Code when prompted in app
- [ ] Click: **Verify** or **Continue**

#### 3A.5 Verify Success

- Expected: "Password saved" or redirect to login screen
- Look for: Success message or green checkmark
- If error: Take screenshot and note error message

### Option B: Activate in Browser (Easier for Troubleshooting)

If mobile deep link doesn't work:

1. On desktop/laptop browser:
2. Click: Link from email
3. Expected: Supabase password setup form
4. Enter password (12+ chars)
5. Click: Save/Confirm
6. Note: This doesn't require the mobile app yet (we'll test that in Step 4)

---

## Step 4: Mobile Sign In Test (10 minutes)

### 4.1 Open Workforce App

1. On Android phone, open: Workforce app
2. You should see: Login screen (unless already signed in as Admin)

### 4.2 Sign Out (If Needed)

- If you see a dashboard:
- Click: Account options (top right)
- Click: **Sign out**
- Verify: You're now on login screen

### 4.3 Sign In as Test Employee

1. On login screen:
2. Email field: Enter your test email
3. Password field: Enter the password you set in Step 3
4. Click: **Sign in**

### 4.4 Wait for Dashboard Load

- Expected: Dashboard loads after 1-2 seconds
- Shows: Company name ("Demo Company")
- Shows: Role indicator ("Employee workspace")

### 4.5 Verify Logged-In State

- [ ] Dashboard visible (not login screen)
- [ ] Tabs at bottom: Should show limited options
  - [ ] "Overview" tab visible
  - [ ] "My profile" tab visible
  - [ ] "Employees" tab: SHOULD NOT appear
  - [ ] "Access" tab: SHOULD NOT appear
  - [ ] "Branches" tab: SHOULD NOT appear

---

## Step 5: Employee Dashboard Verification (5 minutes)

### 5.1 Verify Overview Tab

1. Tap: **Overview** (if not already selected)
2. Should show:
   - [ ] Employee's name
   - [ ] Company name (Demo Company)
   - [ ] Employment details
   - [ ] Current manager (if assigned)
   - [ ] NOT: List of other employees
   - [ ] NOT: Access controls
   - [ ] NOT: Payroll or attendance data

### 5.2 Verify My Profile Tab

1. Tap: **My profile**
2. Should show:
   - [ ] Employee's full name
   - [ ] Employee code
   - [ ] Job title
   - [ ] Employment type (Regular/Contract/Temporary)
   - [ ] Hire date
   - [ ] Branch (if assigned)
   - [ ] Current manager (if assigned)
   - [ ] Email address (visible to employee)
   - [ ] Phone (if set, visible to employee)
   - [ ] NOT: Other employees' info
   - [ ] NOT: Salary information
   - [ ] NOT: Access management

### 5.3 Verify No Unauthorized Access

1. Try: Any other navigation options
2. Should see: Only Overview and My profile
3. Should NOT see: Employees tab, Access tab, Branches tab, or any admin functions

### 5.4 Check Account Options

1. Tap: Account options (top right, usually three dots)
2. Should see:
   - [ ] "Change password" option
   - [ ] "Sign out" option
   - [ ] NOT: "Change role" or admin options

---

## Step 6: Database Verification (Backend) (5 minutes)

### 6.1 Verify Employee Membership Created

**In Supabase Dashboard:**

1. Go to: SQL Editor
2. Run this query (read-only):
```sql
SELECT 
  m.id, m.user_id, m.company_id, m.role, m.status, 
  e.id, e.full_name, e.email
FROM company_memberships m
JOIN employees e ON e.membership_id = m.id
WHERE m.company_id = (SELECT id FROM companies WHERE name = 'Demo Company' LIMIT 1)
  AND m.role = 'employee'
ORDER BY m.created_at DESC
LIMIT 5;
```

3. Verify: Test employee appears in results
   - [ ] Role: `employee`
   - [ ] Status: `active`
   - [ ] Linked to employee record

### 6.2 Verify Invitation Record

```sql
SELECT 
  id, email, role, status, delivery_status, expires_at
FROM employee_invitations
WHERE company_id = (SELECT id FROM companies WHERE name = 'Demo Company' LIMIT 1)
ORDER BY created_at DESC
LIMIT 5;
```

3. Verify: Invitation status progressed:
   - [ ] Old status: `pending` → `sent` → `accepted`
   - [ ] Delivery status: `pending` → `sent` (or `existing_account`)
   - [ ] Email matches test email

### 6.3 Verify Auth Record

```sql
SELECT id, email, email_confirmed_at, created_at
FROM auth.users
WHERE email = 'your-test-email@gmail.com'
LIMIT 1;
```

3. Verify:
   - [ ] Email confirmed: NOT NULL (account verified)
   - [ ] Created recently (same day as test)

---

## Step 7: Error Handling Tests (5 minutes, optional)

### 7.1 Test Wrong Password

1. Sign out from app
2. Try sign in with:
   - [ ] Correct email
   - [ ] WRONG password
3. Expected: Error message "Invalid credentials" or similar
4. Should NOT sign in

### 7.2 Test Nonexistent Email

1. Try sign in with:
   - [ ] Email that was never invited
   - [ ] Any password
2. Expected: Error message (invalid credentials or account not found)
3. Should NOT sign in

### 7.3 Test Callback/Deep Link (If Failed Before)

1. If deep link didn't work in Step 3:
2. Go back to email
3. Try link again
4. Expected: Either works this time or browser opens (fallback)

---

## Step 8: Sign In Again to Verify Persistence (2 minutes)

### 8.1 Test Sign Out/Sign In Cycle

1. Tap: Account options → Sign out
2. Verify: Returned to login screen
3. Tap: Account options (shouldn't be visible now)
4. Sign in again with same credentials
5. Verify: Dashboard loads immediately

---

## Final Verification Checklist

### Email Delivery ✅
- [ ] Invitation email received
- [ ] Email arrived within 2 minutes
- [ ] Email has valid activation link
- [ ] Email not caught in spam

### Account Activation ✅
- [ ] Activation link works (either deep link or browser)
- [ ] Password can be set (12+ characters)
- [ ] Password confirmed successfully
- [ ] No errors during setup

### Mobile Login ✅
- [ ] Can sign in with email + new password
- [ ] Dashboard loads after login
- [ ] Employee workspace confirmed
- [ ] No unauthorized access errors

### Dashboard Access ✅
- [ ] Overview tab visible and working
- [ ] My profile tab visible with correct data
- [ ] No restricted tabs visible (Employees, Access, Branches)
- [ ] Profile shows only employee's own data

### Permissions ✅
- [ ] Cannot view other employees
- [ ] Cannot edit any employee records
- [ ] Cannot manage access or branches
- [ ] Cannot access admin functions

### Persistence ✅
- [ ] Sign out works
- [ ] Sign in again successful
- [ ] Session persists across app close/reopen

---

## Troubleshooting Quick Reference

| Issue | Likely Cause | Solution |
| --- | --- | --- |
| Email not arriving | SMTP not configured, Gmail rate limit, spam filter | Check SMTP settings, wait 2 min, check spam folder |
| Deep link doesn't open app | Callback not registered, app not installed | Verify callback in Auth settings, rebuild app |
| Password won't set | Password too short, typo, verification code needed | 12+ chars, check for typo, look for verification code email |
| Can't sign in | Wrong password, email not verified, membership disabled | Use "Forgot password", check Auth logs, verify membership active |
| Dashboard won't load | No membership, RLS denial, network issue | Check membership exists, verify internet, check Supabase logs |
| See other employees | RLS not working properly | Check RLS policies in database, verify Auth session valid |

---

## Document Your Results

### Success Path
If all steps succeed:
- [ ] Email delivered
- [ ] Account activated
- [ ] Mobile login works
- [ ] Dashboard restricted correctly
- [ ] Mark TASKS.md as complete

### Failure Path
If any step fails:
- [ ] Note which step failed
- [ ] Screenshot error message (if possible)
- [ ] Check relevant troubleshooting section
- [ ] Document blocker in TASKS.md

---

## Next Steps After Verification

### If All Steps Pass ✅
1. Update TASKS.md:
   - [ ] Mark "Configure custom SMTP" as complete
   - [ ] Mark "Complete staff invitation/recovery workflow" as in progress
   - [ ] Add notes about Gmail SMTP being used

2. Document for future reference:
   - [ ] Which SMTP provider was used (Gmail)
   - [ ] How to send invitations (link in instructions)
   - [ ] Any special configuration steps

3. Consider:
   - [ ] Testing Manager workflow (similar steps)
   - [ ] Testing password recovery flow
   - [ ] Testing with multiple employees

### If Steps Fail ❌
1. Identify: Which phase failed
2. Troubleshoot: Using quick reference table above
3. Document: Error in TASKS.md with dates and details
4. Escalate: If SMTP-related, check Gmail App Password settings

---

## Contact & Support

- **SMTP issues:** Check `/docs/email-delivery-configuration.md`
- **Supabase auth issues:** Check Supabase logs in dashboard
- **Flutter app issues:** Run `flutter test` and check output
- **Database issues:** Run verification queries in SQL Editor

