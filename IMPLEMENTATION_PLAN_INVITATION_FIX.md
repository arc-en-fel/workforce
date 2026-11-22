# Implementation Plan: Employee Invitation Timeout Fix

**Goal:** Enable employees to click invitation email links and successfully set up their accounts.

**Root Cause:** Browser-based email clients cannot open custom URI schemes (`com.example.workforce://`). Supabase Auth must be configured with an HTTPS callback URL that email clients can actually reach.

**Solution Chosen:** Temporary local HTTPS endpoint for development/testing, with migration path to production domain later.

---

## Phase 1: Development/Testing (Local HTTPS Endpoint)

This phase allows testing the email → password setup flow locally without needing a purchased domain.

### Approach

1. Create a lightweight Node.js/Express server that handles the Supabase Auth callback
2. Serve it on a local HTTPS port (e.g., https://localhost:3000/auth/callback)
3. Update Supabase local config to use this endpoint
4. When employee clicks email link:
   - Browser navigates to callback endpoint
   - Endpoint extracts token from URL
   - Endpoint renders password setup form
   - Employee sets password
   - Endpoint completes the flow

### Implementation Steps

#### Step 1: Create Callback Server
- [ ] Create `scripts/auth-callback-server.js` (Express.js)
- [ ] Listen on `https://localhost:3000`
- [ ] Handle GET `/auth/callback`
- [ ] Extract `code`, `type` from query parameters
- [ ] Render HTML form for password setup
- [ ] Handle POST request to complete password setup
- [ ] Communicate with Supabase Auth to verify token and complete signup
- Files: `scripts/auth-callback-server.js`
- Verify: Server starts without errors, listens on 3000

#### Step 2: Update Local Supabase Config
- [ ] Modify `supabase/config.toml`
- [ ] Change `site_url` from `com.example.workforce://auth/callback` to `https://localhost:3000/auth/callback`
- [ ] Restart local Supabase stack
- Files: `supabase/config.toml`
- Verify: `supabase status` shows updated URL in Auth settings

#### Step 3: Update Flutter App Config (Local Testing)
- [ ] Create `apps/mobile/config/local-testing.json`
- [ ] Add alternate `authRedirectUrl = 'https://localhost:3000/auth/callback'` for browser-based testing
- [ ] OR: Keep app config as-is (tests don't change)
- [ ] Update Flutter environment to use testing URL if needed
- Files: `apps/mobile/config/local-testing.json` (new)
- Verify: Flutter builds with test config

#### Step 4: Test Manual Workflow
- [ ] Simulate: Admin sends invitation to test email
- [ ] Simulate: Click link in Gmail (will open browser to localhost)
- [ ] Verify: Callback server receives request
- [ ] Verify: Password setup form displays
- [ ] Verify: Password submission works
- [ ] Verify: Auth account created
- [ ] Verify: Can sign in with new account
- Files: None (manual test)
- Verify: Complete workflow succeeds

#### Step 5: Document Testing Procedure
- [ ] Create `TESTING_INVITATION_FLOW_LOCAL.md`
- [ ] Document how to start callback server
- [ ] Document how to test email invitation flow
- [ ] Document expected results
- Files: `TESTING_INVITATION_FLOW_LOCAL.md`
- Verify: Document is clear and complete

---

## Phase 2: Production Configuration (Custom Domain)

This phase prepares for production deployment with a real domain.

### Approach

1. User provides custom domain (e.g., `workforce.company.com`)
2. Configure HTTPS on that domain
3. Deploy callback handler to the domain
4. Update Supabase Auth to use production URL
5. Update app configuration
6. Test end-to-end on real mobile device

### Implementation Steps (User-Driven)

**Prerequisites (User Must Do):**
- [ ] Obtain custom domain registered and DNS-accessible
- [ ] Obtain SSL certificate (can use Let's Encrypt)
- [ ] Decide on hosting: Cloud provider (AWS, Vercel, etc.), own server, or Supabase Hosting

**What Development Team Provides:**
- [ ] Production-ready callback handler (Express.js)
- [ ] Deployment scripts (Docker, serverless, etc.)
- [ ] Environment configuration template
- [ ] Step-by-step deployment guide

**What Development Team Does:**
- [ ] Create `scripts/auth-callback-server-prod.js` (production version)
  - Hardened for security
  - Environment-based configuration
  - Error handling and logging
  - CORS and rate limiting
  - Files: `scripts/auth-callback-server-prod.js`

- [ ] Create deployment documentation
  - `docs/production-auth-callback-setup.md`
  - Instructions for each hosting option
  - Environment variable configuration
  - Security checklist
  - Files: `docs/production-auth-callback-setup.md`

- [ ] Create configuration migration guide
  - How to move from local testing to production
  - How to update Supabase Auth settings
  - How to update app configuration
  - How to test production flow
  - Files: `docs/migration-to-production-auth.md`

---

## Phase 3: Optional - Android App Links (Seamless Deep Linking)

This phase (for later) enables direct deep linking from email on Android without browser intermediary.

**Note:** This requires real app ID and signed APK. Skip for now, implement after domain is set up.

### What Needs to Happen (Future)
1. Get real app ID (e.g., `com.pagarbook.workforce`)
2. Build and sign production APK
3. Register app on Google Play
4. Create `assetlinks.json` on your domain
5. Enable Android App Links in app manifest
6. Supabase Auth will use deep link for Android users

---

## Summary of Changes

### New Files
- `scripts/auth-callback-server.js` — Local HTTPS callback handler (development)
- `scripts/auth-callback-server-prod.js` — Production HTTPS callback handler
- `TESTING_INVITATION_FLOW_LOCAL.md` — Testing instructions
- `docs/production-auth-callback-setup.md` — Production deployment guide
- `docs/migration-to-production-auth.md` — Migration instructions

### Modified Files
- `supabase/config.toml` — Update `site_url` to HTTPS endpoint
- `TASKS.md` — Update with completion of this fix

### No Changes Needed
- Flutter app code (already handles deep links and browser callbacks)
- Edge Function code (already correct)
- Database schema
- Auth flow logic
- RLS policies

---

## Testing Strategy

### Unit/Automated Tests
- [ ] Existing 35 Flutter tests remain passing
- [ ] Add test for callback URL validation
- [ ] Add test for password setup form rendering

### Manual Testing - Local
- [ ] Send invitation to test email
- [ ] Click link in browser/Gmail
- [ ] Complete password setup
- [ ] Sign in with new account
- [ ] Verify access to app

### Manual Testing - Production (After Setup)
- [ ] Send invitation to real employee email
- [ ] Click link in Gmail on real phone
- [ ] Complete password setup
- [ ] Sign in on Android app
- [ ] Verify Employee dashboard works

---

## Success Criteria

### Phase 1 Complete When:
- [ ] Local HTTPS callback server works
- [ ] Supabase local config uses HTTPS endpoint
- [ ] Manual test flow succeeds: invitation → email → password setup → sign in
- [ ] Documentation is complete
- [ ] All automated tests still pass

### Phase 2 Complete When:
- [ ] Production callback handler is ready
- [ ] Production deployment guide is written
- [ ] User has configured custom domain
- [ ] Supabase Auth uses production HTTPS URL
- [ ] Manual testing on real Android device succeeds

### Phase 3 Complete When (Optional, Future):
- [ ] App Links are configured
- [ ] Deep links work directly from email on Android
- [ ] Browser fallback still works if app not installed

---

## Risks and Mitigations

| Risk | Likelihood | Impact | Mitigation |
|------|-----------|--------|-----------|
| Callback server has security issues | Medium | High | Use established libraries (Express.js), follow OWASP, security review |
| HTTPS certificate issues | Low | Medium | Use Let's Encrypt, auto-renewal, clear error messages |
| Rate limiting needed | Medium | Low | Add rate limiting to callback handler |
| Callback URL changes | Low | Medium | Document all URLs, version control, clear migration path |
| Email clients cache old links | Low | Low | Old links still work if user retries, new links always work |

---

## Timeline

- **Phase 1 (Local Testing):** 2-3 days
  - Build callback server: 1 day
  - Test and document: 1 day
  - Integration testing: 0.5 day

- **Phase 2 (Production):** 1-2 days
  - Production handler + deployment guide: 1 day
  - Migration guide: 0.5 day

- **Phase 3 (App Links):** 1-2 days (later, not blocking)

---

## What Happens Next

1. **Review this plan** — Confirm approach is correct
2. **Implement Phase 1** — Local HTTPS callback server
3. **Test local flow** — Verify invitation → email → password setup → sign in works
4. **Deploy to production** — When user has domain ready
5. **Implement Phase 3** — Add Android App Links for seamless deep linking

