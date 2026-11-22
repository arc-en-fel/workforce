# Hosted Phase 1 deployment

Updated through **8 November 2026**, Asia/Calcutta.

The user supplied `https://ejcfjqxjogcnuwygrmds.supabase.co` and its publishable key. The mobile configuration is stored in ignored `apps/mobile/config/local.json`. The existing authenticated Supabase CLI profile could access this project; no privileged credential was placed in Flutter.

Project reference: `ejcfjqxjogcnuwygrmds`. Existing region: `ap-southeast-2`. This records the project's region, not client approval of data residency. [Project dashboard](https://supabase.com/dashboard/project/ejcfjqxjogcnuwygrmds).

## Deployed and verified

- Read-only inventory found no existing application tables. The dry run listed only the three Phase 1 migrations.
- Applied `202611050001_phase1_schema.sql`, `202611050002_phase1_commands.sql`, and `202611050003_phase1_invitations.sql`. Remote migration history matches all three local versions.
- Deployed `invite-employee` through the API bundler, without Docker. Set its server callback to `com.example.workforce://auth/callback`.
- Disabled public signup, required confirmed email, blocked unverified email sign-in, set minimum password length to 12, enabled password-change reauthentication and retained double-confirmation of email changes.
- Configured the exact native callback as the site URL and an allowed redirect. Other providers, rate limits, SMTP and unrelated project settings were preserved.
- `scripts/db/verify-deployment.sql` returned **eight passing structural checks**: all eight application tables have RLS, anonymous reads are denied, authenticated direct writes are denied, authenticated SELECT is policy controlled, delivery commands are service-only, private state is inaccessible, the audit guard exists, and all eight tables have authenticated SELECT policies.
- Live HTTP checks: Auth health/settings return 200; anonymous company and membership RPC access return 401 with SQL code `42501`; the invitation function rejects GET with 405 and missing/invalid user sessions with 401.

These structural checks establish deployment and basic access restrictions. The first-Admin activation/sign-in checks below additionally use a real Auth session. Signed-in Manager/Employee acceptance, staff email flows and native device behavior remain separate.

## Android artifact

`apps/mobile/build/app/outputs/flutter-apk/app-debug.apk` contains the supplied hosted URL, publishable key, native callback, first-account password setup and account-switching/logout fixes. Size: **202,191,166 bytes**. Android `apksigner verify --verbose` passed with a valid v2 signature. SHA-256:

```text
a208f8c0817cd7026586b3980d6842aa1c6dce0ce1d4f3b8f6187959b700799a
```

The latest configured build completed successfully with exit code 0 on 8 November 2026 (Gradle 67.8 seconds). Flutter analyzer is clean and all 35 tests pass, including full app routing/logout through all three roles, invitation forms, password setup, and immediate isolation during account replacement. This is a development APK, not a signed client release. No Android device/emulator was attached; device execution remains pending.

Run from source:

```powershell
Set-Location apps/mobile
flutter run --dart-define-from-file=config/local.json
```

## First company and Admin activation

The latest audit found no remaining account or membership for either superseded email. No account deletion was performed by the assistant. The final corrected recipient received the supported Auth invitation, verified email ownership and chose a password in the browser. Supabase independently confirmed `email_confirmed_at`, password presence and successful sign-in. No password or session token was captured by the assistant or local activation server.

The trusted bootstrap completed after those prerequisites were met. Confirmed resulting state: **one Demo Company**, country **IN**, currency **INR**, timezone **Asia/Kolkata**; **one corrected Admin account**, **one active Admin membership** named **DEEPAK**, and **one `company.bootstrapped` audit event**. There are no employee records yet. The final email and filled bootstrap remain in ignored local files. Exact retries reuse this workspace and conflicting/ambiguous records abort.

The user then signed in through the browser helper and confirmed **Admin access verified**. The helper recorded successful real Auth password sign-in, `get_my_memberships` and `get_dashboard` responses. These are browser Auth/API checks, not observation of the Flutter Android dashboard. The temporary browser activation callback was removed and the helper stopped after completion; the activation tab can be closed. Use the configured Android APK with the verified account for mobile acceptance.

## Remaining acceptance

A later read-only staff audit on 8 November found two HR records (one active, one inactive) and a pending Manager invitation. Its recipient is now a verified Auth account with a password, but has not yet accepted company membership. This is a subsequent change from the bootstrap-time snapshot above. It uses an address previously superseded for the first Admin, so the intended Manager recipient is being confirmed; no verified account/invitation was altered or deleted. Demo Company and the original active Admin remain unique. The current eight structural checks and Auth settings still pass. No hosted records were mutated in this role-testing work.

Follow [Android role testing](android-role-testing.md) to reuse existing records, accept the Manager invitation by real sign-in, invite Employee access from an HR profile, assign employees and switch accounts. Automated checks are distinguished from the pending user-assisted phone checks there.

Custom SMTP is not configured. The default development service successfully supported this recipient's activation; that does not establish delivery to all employees. Configure an approved sender/provider in [Auth settings](https://supabase.com/dashboard/project/ejcfjqxjogcnuwygrmds/auth/smtp), then test invitation/recovery delivery to intended recipients. See [Supabase custom SMTP](https://supabase.com/docs/guides/auth/auth-smtp).

Complete real-token Manager/Employee isolation, employee CRUD through the mobile UI, session refresh/revocation, staff invitation/recovery and native callback checks. Database CRUD, assignment, offboarding and role-policy tests already pass with rolled-back fixtures. iOS still requires macOS/Xcode and device acceptance. The `test:supabase` fixture runner remains local-only; it was not pointed at this hosted database. Docker is not a prerequisite for the hosted app.

## Repeat deployment verification

```powershell
supabase.cmd migration list --linked
supabase.cmd db query --linked --file scripts/db/verify-deployment.sql
```

Review every `passed` result; the read-only SQL reports failures as booleans rather than failing the CLI process. Future schema changes must use new migrations because the baseline is now deployed. Do not reset the hosted database or edit already-applied migration history.

Seven deployed PostgreSQL workflow groups also pass: Admin CRUD/dashboard, Manager/Employee restrictions, editing/reassignment, immediate scope changes, deactivation/audit and anonymous denial. Test identities were unverified/passwordless, subjects were simulated, and all fixture changes rolled back. First-Admin email activation and browser sign-in were subsequently tested separately with the actual user. Phase 2 remains on hold until all Phase 1 end-to-end acceptance is complete.
