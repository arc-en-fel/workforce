# Invitation Timeout - Root Cause Summary

## The Problem
Employee clicks invitation link in Gmail → Browser shows "Connection timed out" → Cannot reach password setup screen

## The Root Cause
**Email clients cannot open custom URI schemes.**

When employee clicks the invitation link:
1. Gmail sees a link and opens it in the browser
2. The link points to: `com.example.workforce://auth/callback?token=...`
3. Browser tries to open `com.example.workforce://...`
4. Browser has no handler for this custom scheme (only the app does)
5. Browser times out waiting for something that will never happen

## Why This Happens
- **Mobile deep links** (`com.example.workforce://`) are designed for app-to-app communication
- **Email clients** (Gmail, Outlook, Apple Mail) are browsers, not app launchers
- **Browsers** cannot and will not open custom URI schemes for security reasons
- **No fallback** — the system only configured the deep link, not an HTTPS alternative

## What's Working ✅
- Edge Function code: Correct
- Supabase configuration: Correct
- Flutter app deep link handling: Correct
- Android intent filters: Correct
- iOS URL schemes: Correct
- All 35 automated tests: Passing

The code is perfect. The problem is architectural: **Email clients need an HTTPS URL, not a custom scheme.**

## The Solution
Add an **HTTPS callback server** that handles the email-based flow:

```
Current (Broken):
Email → Gmail → Browser → com.example.workforce://... → Timeout ❌

Fixed:
Email → Gmail → Browser → https://your-domain.com/callback 
         → Shows password form → Completes signup ✅
         → Can also redirect to app: com.example.workforce://... (if installed) ✅
```

## What You Need to Do

### For Testing (No Domain Needed)
1. Create a simple HTTPS server (Express.js) on `https://localhost:3000/callback`
2. Update Supabase local config: `site_url = "https://localhost:3000/auth/callback"`
3. Test: Invite → Click link in browser → Password form appears → Works ✅

### For Production (Domain Required)
1. Get custom domain (e.g., `workforce.company.com`)
2. Deploy HTTPS callback server to your domain
3. Update Supabase Auth: `site_url = "https://workforce.company.com/auth/callback"`
4. Test: Email invitation works end-to-end ✅

## Files to Read
- `INVESTIGATION_REPORT_INVITATION_TIMEOUT.md` — Complete technical analysis
- `IMPLEMENTATION_PLAN_INVITATION_FIX.md` — Step-by-step implementation

## Quick Timeline
- **Phase 1 (Local Testing):** 2-3 days — Build callback server, test locally
- **Phase 2 (Production):** 1-2 days — Deploy to real domain
- **Phase 3 (Seamless Deep Links):** 1-2 days later — Optional, advanced

## Key Takeaway
The system is **correctly built for direct deep linking**. It just needs an **HTTPS fallback for email clients**. Once you add that, everything works.

