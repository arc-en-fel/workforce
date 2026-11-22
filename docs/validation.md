# Phase 1 validation and acceptance

Updated: **8 November 2026**, Asia/Calcutta. Tests include local implementation checks, deployed PostgreSQL workflows and actual first-Admin email activation, password sign-in and dashboard API access. Signed-in Manager/Employee flows, broader staff email delivery and physical-device acceptance remain pending; see [hosted deployment](hosted-deployment.md).

## Executed checks

Commands are relative to the indicated folder. Flutter commands used the absolute installed Flutter 3.44.8 path on this workstation; JDK 17 was supplied for Android.

| Folder | Command/check | Observed result |
| --- | --- | --- |
| Root | `flutter create --empty --no-pub --platforms=android,ios --org com.example --project-name workforce_app apps/mobile` | Generated Android/iOS host projects successfully |
| `apps/mobile` | `flutter pub get` | Passed; `pubspec.lock` generated |
| `apps/mobile` | `dart format lib test` | Applied formatting |
| `apps/mobile` | `flutter analyze` | Passed, no issues in the last completed run |
| `apps/mobile` | `flutter test --reporter expanded` | **35 passed, 0 failed** in the last completed run, including role invitation forms, Manager/Employee password setup, real app routing/logout, identity changes and first-account setup without membership |
| `scripts/db` | `npm.cmd install --save-dev @electric-sql/pglite` | Installed test-only dependency and lockfile |
| `scripts/db` | `node validate.mjs` | Three migrations applied and all SQL assertion files passed |
| Root | `node scripts/db/validate-native.mjs` | **Passed on PostgreSQL 17.11**: three migrations, SQL security assertions and seven concurrent-session scenarios; temporary server stopped afterward |
| Root | `npx.cmd --yes deno@2.9.6 check --frozen --lock=supabase/functions/invite-employee/deno.lock supabase/functions/invite-employee/index.ts` | Passed with Deno 2.9.6 against the committed lockfile; no type errors |
| `apps/mobile` | `flutter doctor -v` | Identified missing Java; a verified local Temurin JDK 17 was subsequently installed. No connected Android device; iOS requires macOS |
| `apps/mobile` | First `flutter build apk --debug` | Failed in Kotlin incremental caches because C: Pub cache sources and D: project paths have different roots; workaround applied |
| `apps/mobile` | Final `flutter build apk --debug` with JDK 17, D: temp and Gradle cache | **Passed**; built `build/app/outputs/flutter-apk/app-debug.apk`, 169,096,262 bytes, without backend configuration |
| Local infrastructure | Docker/Supabase runtime availability | Docker now runs; initial Supabase start failed after low C: disk space. Disk relocation/free-space confirmation and full startup remain pending |
| Root | Updated PGlite and native PostgreSQL 17 checks | Passed the actual bootstrap template's verification/password/replay cases; all existing SQL assertions and seven native concurrency scenarios pass |
| Root | `node --check scripts/db/validate-supabase.mjs` and configuration probes | Syntax passed; ten unsafe/mismatched local configurations rejected without network access. Live HTTP/email groups not yet executed |
| Hosted | Schema inventory, `db push --dry-run`, `db push --linked --skip-vault --yes`, migration list | Empty application schema confirmed; exactly three migrations applied and remote history matches |
| Hosted | `functions deploy invite-employee --use-api` and targeted Auth update | Function deployed, server callback configured; invite-only Auth and password/redirect settings read back successfully |
| Hosted | `db query --linked --file scripts/db/verify-deployment.sql` | Eight structural security checks passed |
| Hosted | Public HTTPS and Edge rejection checks | Auth 200; anonymous company/membership access 401/42501; Edge GET 405 and missing/invalid bearer tokens 401 |
| Android | Latest configured build and `apksigner verify --verbose` | Build exit 0 on 8 November; 202,191,166-byte APK includes account-switching/logout fixes and has a valid v2 signature |
| Hosted | `db query --linked --file scripts/db/verify-hosted-workflows.sql` | Seven deployed PostgreSQL workflow groups passed; random unverified/passwordless fixtures all rolled back. JWT subjects were simulated |
| Root | Updated bootstrap checks in PGlite and native PostgreSQL 17 | Verified prerequisite rejection, exact retry without duplicate company/member/audit, conflicting/ambiguous existing-record rejection |
| Browser helper | Syntax and local HTTP restriction probes | Page/config load and correct recipient confirmed; no-store, no-referrer, CSP, Host/Origin, method/body/path restrictions pass. No real password/token used by these probes |
| Hosted onboarding | Auth invitation, user-chosen password and secure bootstrap | User verified mailbox and set password; Supabase confirmed prerequisites. Exactly one company, corrected Admin account, active Admin membership and bootstrap audit record |
| Browser / hosted API | Real password login, membership and dashboard RPCs | User confirmed Admin access; browser reported successful sign-in and Admin dashboard response. No password/token entered tool logs or local server |
| Role testing / hosted | Read-only company, staff, invitation, Auth configuration and eight schema checks | Original company/Admin preserved; two HR records and one pending Manager invitation found. Its recipient is verified with a password, but membership is not yet accepted. Eight schema checks pass; custom SMTP absent |
| Role testing / local | Reproduced account replacement and logout regressions, fixed, then ran full analysis/tests and isolated SQL suite | 35 Flutter tests pass; analyzer/format checks pass; SQL role/privacy/verified invitation assertions pass. No real Auth users or sessions created by automated tests |
| macOS/CI | iOS build and committed workflow | Not executed here |

Earlier analyzer issues (widget const usage, icon name, obsolete client initialization parameter and formatting/lint findings) were fixed. An earlier widget run had one dropdown overflow failure; the dropdown now expands within its constraints, and the complete suite passes including a 320px/1.5x text regression. These earlier failures are not being counted as current passing coverage.

The JDK and build downloads live in ignored local tool/cache directories. Android's build installed the required NDK and SDK platforms using existing accepted SDK licenses. `android/gradle.properties` disables Kotlin incremental compilation because this workstation's package cache and repository occupy different drives. This can increase incremental build time; it does not change application behavior.

A subsequent build exhausted C: while downloading native libraries, and a test rerun could not create temporary listener files. The task-created Gradle archive and version-specific cache were relocated to D:, recovering approximately 1.2 GiB on C:. Subsequent checks use D: for `TEMP`, `TMP` and `GRADLE_USER_HOME`; the Flutter suite then passed again. Native artifact downloading also encountered a transient DNS error; the official artifact URL was verified reachable before retrying with a fresh Gradle process. The final Android build completed successfully in 189.8 seconds. These resolved infrastructure failures are recorded separately from application test results.

## Automated coverage

Flutter tests cover environment validation, service-key rejection, exact callback matching, role URL guards, unknown-role rejection, session restoration ordering, access revocation, stale in-flight response suppression, failed revalidation, logout after a network error, password recovery/verification, input validation, submission deduplication, invitation retry/revocation, private-field hiding, unauthorized employee creation, debounced search, paging and narrow-screen large-text layout. Three additional regressions verify that a signed-in account without membership can choose a password, remains without company access afterward, and loses that setup state on sign-out.

UI tests inject repositories and Auth test doubles to exercise behavior deterministically. Application code always uses `SupabaseAuthRepository` and `SupabaseWorkforceRepository`. Widget tests do not validate native Keychain/Keystore plugins, real Auth HTTP, email or device link delivery.

The latest 10 regressions additionally exercise the actual `WorkforceApp` router through Admin → Manager → Employee → Admin, both invited roles' password gating, Manager invitation from Access, Employee invitation linked to its HR record, non-Admin invitation denial, and four identity-change/stale-work cases. They reproduced stale Admin UI during account replacement and a null-membership crash when the shell rebuilt during logout. Both are fixed; all 35 tests pass afterward. A new identity clears cached permissions and onboarding state before network validation, password forms are keyed to the user, and older requests cannot restore the previous account. See [Android role testing](android-role-testing.md) for the remaining real-device sequence. The user has an Android phone and real inboxes; availability is not a passing test result.

`scripts/db/validate.mjs` runs the real migrations and PostgreSQL RLS/RPC assertions in PGlite **0.5.15**, PostgreSQL **18.6** compiled to WebAssembly. It creates only a minimal test version of Supabase's `auth.users`, `auth.uid`, JWT helpers and service roles. It does not replace the application's persistence layer or seed runtime data. Each SQL test transaction rolls back.

SQL assertions exercise anonymous denial, company isolation, assigned/own record scope, private contacts, prohibited direct writes and role escalation, forbidden service RPCs, last/self-Admin protection, pagination validation, real employee inserts/edits, versions, idempotent retries, payload conflicts, manager/branch relationships, cross-company foreign keys, literal search, audit integrity, verified/wrong/unverified invitation recipients, activation replay, password setup flags and access removal with a still-present JWT. Reopened invitation dialogs reuse the pending invitation; changed roles cannot silently replace it.

The configured Supabase target is PostgreSQL **17**. A separate native **17.11** run confirms the migrations and security assertions on that major version and passes seven deterministic concurrent-session scenarios. It checks actual lock blocking through `pg_blocking_pids`, then verifies duplicate requests, conflicting retries, stale edits, mutual Admin revocation and invitation activation races. See [database-testing.md](database-testing.md) for the runner, safety checks and exact scope. The native runner uses the minimal Auth shim. Hosted deployment, anonymous HTTP and real first-Admin browser Auth/API checks pass separately; **Auth-issued Manager/Employee flows, full staff email and native device integration remain unverified**.

## Reproduce locally

```powershell
# From the repository root
npm.cmd --prefix scripts/db ci
npm.cmd --prefix scripts/db test
npm.cmd --prefix scripts/db run test:native
npx.cmd --yes deno@2.9.6 check --frozen --lock=supabase/functions/invite-employee/deno.lock supabase/functions/invite-employee/index.ts

Set-Location apps/mobile
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test --reporter expanded
flutter build apk --debug
```

The no-configuration build opens the setup screen. To verify real behavior, provision staging or the selected local backend and use `--dart-define-from-file=config/local.json`. Never include a service key in that file. Follow [local-integration.md](local-integration.md) for the prepared real Auth/REST/Edge/email checks and exact fixture cleanup behavior.

To run the SQL security file against a **disposable local Supabase** PostgreSQL instance after applying migrations:

```sh
psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -f supabase/tests/phase1_security.sql
```

Use the actual local connection parameters if customized. Do not copy the synthetic Auth fixture inserts into production. The SQL suite uses direct test identities/role switching; it still needs REST tests with tokens issued by real Supabase Auth.

## Staging acceptance checklist

| Scenario | Expected evidence |
| --- | --- |
| Bootstrap and Admin sign-in | Verified Auth user can enter only the bootstrapped company; public signup cannot create membership or choose a role |
| HR record persistence | Create/edit, restart app and reread from a separate client; no authentication account is created by HR record creation |
| Branch/manager relationships | Invalid, inactive and cross-company targets rejected; correct assignments persist |
| Manager isolation | Real Manager JWT cannot read unassigned/cross-company employee IDs, contacts, audit or invitation tables via REST/RPC |
| Employee isolation | Real Employee JWT sees only own profile and contacts; forged route, role metadata or direct writes grant no extra access |
| Invite activation | New account receives email, opens app, verifies identity, links correct HR record, chooses password; replay does not create a second membership |
| Existing account invitation | Existing user signs in without password reset or role escalation; UI does not falsely report a newly sent email |
| Recovery and verification | Expired/invalid links fail clearly; PKCE link works on initiating device; an older session can enter emailed code to change password |
| Failed mail/retry | SMTP failure, response loss and reopened dialog can be retried; pending/failed states stay visible; revoke cancels activation |
| Concurrent changes | Two real connections racing employee edits yield one version winner; duplicate create yields one row; access/deactivation/invitation races cannot bypass company lock or last-Admin checks |
| Offboarding | Deactivation retains HR history, disables membership and removes manager assignments; old JWT loses DB reads immediately; app refresh removes stale access |
| Network and lifecycle | Busy controls cannot double-submit, response loss is retryable, offline revalidation fails closed, resume/restart refreshes access |
| Android/iOS native | Links work both cold and warm, sessions restore via secure storage, logout removes local session, keyboard/text scaling/tablet/landscape screens remain usable |
| Operations | RLS/security review, log redaction, backup/restore, account recovery ownership, retention and dependency review are signed off |

Before distributing: validate client identifiers and verified HTTPS redirects, signing, store privacy declarations and distribution policy; obtain business UAT approval. Attendance, payroll and leave tests belong to later phases and are not implied by these results.
