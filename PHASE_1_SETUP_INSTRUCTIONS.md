# Phase 1: Setup & Local Testing

**Goal:** Get the auth callback server running locally and test the invitation flow.

**Time:** 15-20 minutes

**Status:** ✅ Server files created and ready

---

## What Was Just Created

```
scripts/
├── package.json                 # Node.js dependencies
├── auth-callback-server.js      # Main server (428 lines)
├── .env                         # Configuration (needs editing)
├── .env.example                 # Configuration template
├── README.md                    # Full documentation
├── setup.ps1                    # Windows setup script
├── setup.sh                     # Unix/Mac setup script
└── node_modules/                # Dependencies installed ✅
```

**Status:**
- ✅ Dependencies installed (80 packages, 8 seconds)
- ✅ Server code created and syntax validated
- ✅ Ready to configure and start

---

## Step 1: Configure Supabase Credentials

Edit `scripts/.env` and fill in your Supabase keys:

**File:** `d:\pagar_book_clone\scripts\.env`

```env
# Get these from: https://app.supabase.com
# Project: ejcfjqxjogcnuwygrmds

# Go to Settings → API
SUPABASE_URL=https://ejcfjqxjogcnuwygrmds.supabase.co
SUPABASE_ANON_KEY=YOUR_ANON_KEY_HERE

PORT=3000
HOST=localhost
APP_DEEP_LINK=com.example.workforce://auth/callback
NODE_ENV=development
```

**To get your keys:**
1. Open https://app.supabase.com
2. Select project: `ejcfjqxjogcnuwygrmds`
3. Go to: **Settings** → **API**
4. Copy:
   - **Project URL** → `SUPABASE_URL`
   - **public / anon public** key → `SUPABASE_ANON_KEY`
5. Paste into `.env` file

**⚠️ Important:** Never commit `.env` file with real keys to version control.

---

## Step 2: Start the Server

### On Windows:

```powershell
cd d:\pagar_book_clone\scripts
npm start
```

### On Mac/Linux:

```bash
cd pagar_book_clone/scripts
npm start
```

**Expected output:**

```
✓ Auth Callback Server running on http://localhost:3000
  Password setup form: http://localhost:3000/auth/callback
  Health check: http://localhost:3000/health
```

**If you see errors:**
1. Check `.env` file is in `scripts/` directory
2. Verify `SUPABASE_URL` and `SUPABASE_ANON_KEY` are filled in
3. Check that port 3000 is not already in use
4. See **Troubleshooting** section below

---

## Step 3: Update Supabase Local Configuration

Now tell the Supabase local stack to use this callback server.

Edit: `supabase/config.toml`

**Find this section:**

```toml
[auth]
enabled = true
site_url = "com.example.workforce://auth/callback"
```

**Change to:**

```toml
[auth]
enabled = true
site_url = "http://localhost:3000/auth/callback"
additional_redirect_urls = ["http://localhost:3000/auth/callback"]
```

**Save the file.**

---

## Step 4: Restart Supabase Local Stack

The Supabase local stack needs to restart with the new configuration.

```bash
# Stop the local Supabase
supabase stop

# Start it again
supabase start
```

**Expected output:**

```
Local development server is running...
```

---

## Step 5: Verify Everything is Running

Open your browser to: **http://localhost:3000**

You should see a welcome page with:
- ✓ Status: ok
- ✓ Health endpoint available

---

## Step 6: Test the Full Invitation Flow

Now test that the complete flow works: invite → email → password setup → sign in

### 6A. Send a Test Invitation

1. **Open Workforce app** on your Android device or emulator
2. **Sign in as Admin** (if not already signed in)
3. **Go to:** Employees tab
4. **Select:** Any employee with a valid email
5. **Click:** "Invite app access"
6. **Enter:** Your test email (e.g., your Gmail account)
7. **Select Role:** Employee
8. **Click:** "Send invitation"
9. **Expected:** "Invitation sent successfully" message appears ✅

**If you see an error:**
- "Invitation could not be delivered" → Check SMTP (see DIAGNOSIS_AND_FIX_REPORT.md)
- "Service not configured" → Callback server not running or SUPABASE_ANON_KEY is wrong

### 6B. Check Your Email

1. **Open your test email inbox** (Gmail, etc.)
2. **Wait 1-2 minutes** for email to arrive
3. **Look for** email from "noreply@" with subject about account confirmation
4. **If not in Inbox:** Check Spam/Promotions folder
5. **Expected:** Email arrives with invitation link ✅

**The link format should be:**
```
https://ejcfjqxjogcnuwygrmds.supabase.co/auth/v1/verify?token=...&redirect_to=http://localhost:3000/auth/callback?...
```

Notice the `redirect_to=http://localhost:3000/auth/callback` part — that's our new callback server!

### 6C. Click the Email Link

1. **Click the link** in the email
2. **Expected:** Browser opens to password setup form (from localhost:3000)
3. **Form should show:**
   - "Create Your Password" heading
   - Password field (minimum 12 characters)
   - Confirm password field
   - "Create Account & Sign In" button

**If you see different content:**
- Blank page → Server not running, check logs
- Supabase form → Old redirect URL still configured, restart Supabase
- Error message → Check browser console (F12) for errors

### 6D. Set Password

1. **Enter password** (must be 12+ characters, e.g., `TestPassword2026!`)
2. **Confirm password** (re-enter same password)
3. **Click:** "Create Account & Sign In" button
4. **Expected:** Success page appears with message "Account created successfully" ✅

**If password rejected:**
- "Passwords do not match" → Re-type both carefully
- "Password too short" → Use 12+ characters
- "Verification failed" → Link may have expired (request new invitation)

### 6E. Sign Into the App

1. **Close** the browser window (click "Close This Window" button if shown)
2. **Open Workforce app** on your phone/emulator
3. **Go to:** Login screen
4. **Enter:** Your test email
5. **Enter:** Password you just set
6. **Click:** "Sign in"
7. **Expected:** Employee dashboard loads ✅

**If authentication fails:**
- "Invalid credentials" → Check email/password spelling
- "No active company access" → Correct, you have no membership yet (invite was not accepted)
- App crashes → Check Flutter logs, rebuild APK

### 6F. Verify Employee Access

1. **Dashboard should show:**
   - Company name (Demo Company)
   - Employee profile information
   - 2 tabs at bottom: Overview, My profile
2. **Should NOT show:**
   - Admin/Manager tabs
   - Employee list
   - Branches/Access sections
3. **Expected:** Employee role is working correctly ✅

---

## Success Criteria: Phase 1 Complete

✅ **All of these must be YES:**

- [ ] Server starts without errors: `npm start` works
- [ ] Browser shows welcome page at http://localhost:3000
- [ ] Supabase config updated with callback URL
- [ ] Invitation email sent successfully from app
- [ ] Email received in test inbox
- [ ] Email link opens password form
- [ ] Password setup form displays and accepts password
- [ ] Success page shows after password setup
- [ ] Can sign in with new email/password on app
- [ ] Employee dashboard shows correct role and permissions

---

## Troubleshooting

### Problem: "npm: command not found" or similar

**Cause:** Node.js not installed

**Solution:**
1. Download Node.js from https://nodejs.org/
2. Install LTS version (v18+ required)
3. Restart terminal/PowerShell
4. Try `npm start` again

### Problem: "Cannot find module 'express'"

**Cause:** Dependencies not installed

**Solution:**
```bash
cd scripts
npm install
npm start
```

### Problem: Port 3000 already in use

**Cause:** Another service running on port 3000

**Solution:**
- Option A: Kill the other service
- Option B: Use different port: `PORT=3001 npm start`
- Option C: Change `PORT=3001` in `.env` file

### Problem: ".env file not found" error

**Cause:** `.env` file missing or in wrong location

**Solution:**
1. Make sure you're in `scripts/` directory
2. Check `.env` file exists: `ls -la .env` (Mac/Linux) or `dir .env` (Windows)
3. If missing: `cp .env.example .env`
4. Edit `.env` with Supabase keys
5. Try again: `npm start`

### Problem: "SUPABASE_URL or SUPABASE_ANON_KEY missing"

**Cause:** `.env` values empty or wrong

**Solution:**
1. Open `scripts/.env`
2. Verify `SUPABASE_URL` has a value starting with `https://`
3. Verify `SUPABASE_ANON_KEY` has a value (not just text "YOUR_ANON_KEY_HERE")
4. Check for accidental spaces or quotes
5. Save file
6. Restart server: `npm start`

### Problem: "Invitation could not be delivered" error

**Cause:** SMTP not configured (see DIAGNOSIS_AND_FIX_REPORT.md)

**Solution:**
- This is separate from the callback server
- Configure Gmail SMTP in Supabase Auth → Email Settings
- See `docs/email-delivery-configuration.md`

### Problem: Email never arrives

**Cause:** Multiple possible reasons

**Solution:**
1. Check email spam/promotions folder
2. Check SMTP is configured (see above)
3. Check that invitation sent successfully (no error in app)
4. Check Supabase function logs for delivery errors
5. Wait 2-3 minutes for email
6. Try sending again

### Problem: "Connection timed out" in browser

**Cause:** Old configuration still active

**Solution:**
1. Check `supabase/config.toml` has correct `site_url`
2. Restart Supabase: `supabase stop && supabase start`
3. Clear browser cache
4. Try again

### Problem: Password form displays but submission fails

**Cause:** Server connection issue or Supabase error

**Solution:**
1. Check server is running: see console output
2. Open browser console: F12 → Console tab
3. Look for error messages
4. Check `.env` has correct Supabase credentials
5. Verify Supabase project is accessible
6. Check server logs for error details
7. Restart server and try again

### Problem: App crashes after sign in

**Cause:** App configuration mismatch

**Solution:**
1. Rebuild Android APK: `flutter build apk --debug`
2. Ensure Flutter has correct Supabase URL configured
3. Check `apps/mobile/config/local.json`
4. Verify deep link callback matches config
5. See `INSTALLATION_PLAN_INVITATION_FIX.md` Phase 2 for full rebuild

---

## Next Steps

### If Everything Worked ✅

1. **Document your success:**
   - Note the exact steps you followed
   - Note any customizations made
   - Record timing (how long each step took)

2. **Move to Phase 2:**
   - `IMPLEMENTATION_PLAN_INVITATION_FIX.md` Phase 2
   - Set up production domain
   - Deploy to real HTTPS endpoint

### If Something Failed ❌

1. **Check troubleshooting** section above
2. **Review logs carefully:**
   - Server console output
   - Browser console (F12)
   - Supabase project logs
3. **Verify configuration:**
   - `.env` file in correct location with correct values
   - `supabase/config.toml` has correct callback URL
4. **Try again:**
   - Restart server: `Ctrl+C` then `npm start`
   - Restart Supabase: `supabase stop && supabase start`
   - Clear browser cache

---

## Key Files in This Phase

| File | Purpose | Status |
|------|---------|--------|
| `scripts/auth-callback-server.js` | Main server (428 lines, all functionality) | ✅ Created |
| `scripts/package.json` | Dependencies (express, supabase-js, etc.) | ✅ Created |
| `scripts/.env` | Configuration with your keys | ⏳ Needs editing |
| `scripts/.env.example` | Template for .env | ✅ Created |
| `scripts/README.md` | Full documentation | ✅ Created |
| `supabase/config.toml` | Supabase auth config | ⏳ Needs editing |
| `apps/mobile/config/local.json` | Flutter config | ✅ Already correct |

---

## Commands Reference

```bash
# Navigate to scripts directory
cd scripts

# Install dependencies (one-time)
npm install

# Start server
npm start

# Start with auto-reload (development)
npm run dev

# Check health
curl http://localhost:3000/health

# View logs
# See console output from npm start

# Stop server
Ctrl+C
```

---

## Testing Checklist

Use this checklist to track your progress:

- [ ] Node.js installed and working
- [ ] Dependencies installed (`npm install` succeeded)
- [ ] `.env` file created with Supabase keys
- [ ] Server starts without errors (`npm start` works)
- [ ] Server responds on http://localhost:3000
- [ ] Health check works: http://localhost:3000/health
- [ ] `supabase/config.toml` updated with callback URL
- [ ] Supabase restarted (`supabase stop && supabase start`)
- [ ] Invitation sent successfully from app
- [ ] Email received in test inbox
- [ ] Email link opens password form (not error)
- [ ] Password form accepts and validates input
- [ ] Successful password creation shows success page
- [ ] Can sign in to app with new credentials
- [ ] App shows correct role and permissions

---

## Summary

**What You've Done:**
1. ✅ Created callback server (428-line Express.js application)
2. ✅ Installed all dependencies (80 packages)
3. ✅ Set up configuration system (`.env` files)
4. ✅ Validated server syntax

**What You're About to Do:**
1. ⏳ Configure with your Supabase keys
2. ⏳ Start the server locally
3. ⏳ Update Supabase configuration
4. ⏳ Test the complete invitation flow

**Time Estimate:** 15-20 minutes to complete all steps

**Next Document:** See step-by-step instructions above, then `IMPLEMENTATION_PLAN_INVITATION_FIX.md` Phase 2 for production deployment

---

## Support

**Getting Help:**
1. Check the **Troubleshooting** section above for your specific error
2. Review **Diagnostic Files:**
   - Server logs: See console output from `npm start`
   - Browser logs: F12 → Console in browser
   - Supabase logs: Dashboard → Logs
3. Review **Related Documentation:**
   - `scripts/README.md` — Full server documentation
   - `INVESTIGATION_REPORT_INVITATION_TIMEOUT.md` — Why this is needed
   - `IMPLEMENTATION_PLAN_INVITATION_FIX.md` — Full 3-phase plan

**Next Action:** Edit `.env` with your Supabase keys and run `npm start`

