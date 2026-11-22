# Android attendance validation ? 19 November 2026

Project: `D:\pagar_book_clone\apps\mobile`. Existing Pixel 6 AVD, **emulator-5554**, Android 15/API 35. Flutter 3.44.8 / Dart 3.12.2. All business-write testing used the user-authorized **test-only Demo Company**. Credentials and tokens are excluded from this report and screenshots.

## Result

The application is running on the existing emulator and has been left in the test Employee's Attendance overview. GPS check-in/check-out and Admin correction approval/rejection are working. Final app-process Flutter/AndroidRuntime error inspection returned **zero error lines** in the retained log buffer ([status](../.tools/emulator-20261118/final-android-status.json)); this is a bounded log inspection, not a claim that every device log is error-free.

Manual Employee Check In/Out, Admin-only review and the company permission switch are implemented locally and tested. They remain disabled against the current hosted backend. Read-only migration history and catalogs confirm that `202611180001` is **not deployed** and its table, policy column and RPCs are absent. See [migration readiness/deployment review](MANUAL_ATTENDANCE_MIGRATION_REVIEW.md).

## Observed emulator and database outcomes

| Workflow | Observed result |
| --- | --- |
| Existing installation/config | `flutter run -d emulator-5554 --dart-define-from-file=config/local.json` launched successfully; final configured debug APK installed as an update. App data was retained. |
| Login and access | Authorized Admin, Manager and Employee logins and role navigation verified. Manager cold restart/session persistence passed earlier; final Admin -> Employee switch passed. |
| Admin manual day marking | Present marking with a required reason persisted for the test Employee's 17 November record. This is the existing Admin day-marking feature, distinct from the undeployed Employee manual-punch workflow. |
| Approved correction | Employee correction for 17 November was approved by Admin: Half day, 09:00?13:00, **240 minutes**, record version 3. Employee saw Approved and four hours. |
| Rejected correction | A separately labeled request proposed 09:00?17:00. Admin rejected it; the effective record stayed Half day / 240 minutes / version 3. Employee and Admin both show Rejected. |
| Audit | Each of those two corrections has its request and decision audit entries. Decision history and original evidence remain present. |
| Permission denial | Actual Android permission prompt was denied: Geo stayed mounted, displayed an actionable error, and created no punch. |
| Permission grant | Precise foreground location was granted on retry: Geo stayed mounted and the punch completed. Fine/coarse permissions are granted; Android Location is enabled. |
| Location disabled | Turning device Location off produced the expected message and no punch. Location was restored afterward. |
| GPS pair | 19 November check-in **10:36**, check-out **10:37**, Asia/Kolkata. Exactly two GPS events; both inside the configured geofence/policy, accuracy 5 m, session closed, record version 3. The prior 18 November GPS pair remains closed with its two events. |
| Working time | The short GPS test pair lasted less than one full minute, so the existing floor-to-whole-minutes calculation displays 0h 0m despite minute labels straddling 10:36/10:37. No hours were fabricated. |
| Manual gate on old backend | Employee manual submission is disabled with an explanation. Admin settings explain that manual requests are unavailable and do not offer a save action. No new RPC was invoked against the old backend. |
| Navigation | Home, Attendance, Geo, Settings, approvals, history/corrections, policy settings and account switch remained usable. |

Geofence rejection/exception handling and low-accuracy behavior passed SQL regression tests. The emulator used the explicitly configured test coordinates; an outside-geofence emulator submission was not added in this continuation. Physical-device GPS and iOS acceptance remain separate.

## Fixes and implementation carried forward

- Permission return caused `WorkforceApp` to call a loading session refresh, routing to `/session` and disposing the active GPS capture. Ready sessions now refresh without the temporary loading route. Remote session/membership validation remains active; invalid sessions, revoked access and changed identities still clear or redirect the workspace. Five regression cases cover these boundaries. Flutter documents that system UI can affect lifecycle state in [AppLifecycleState](https://api.flutter.dev/flutter/dart-ui/AppLifecycleState.html).
- `SessionScreen` now listens to session state so an account transition on the same route does not leave a stale loading screen.
- Employee Attendance now summarizes today, method, in/out times, hours, approval status, history/correction access and reasons for unavailable methods.
- Local manual punches capture server times, require reasons, wait for Admin approval, retain immutable evidence, and use versioned/idempotent commands. Admin configuration is default-off and preserves GPS settings.
- Text encoding artifacts in existing settings/navigation labels were corrected.
- The ADB test helper was corrected to verify cleared field text before entering replacement dates. The app correctly rejected the earlier malformed test input; it did not save invalid attendance.

No new blocking application bug was found in the final review. This continuation added upgrade/policy regressions and documentation; it did not change the already-built application source or candidate migration.

## Verification

| Suite | Latest result and evidence |
| --- | --- |
| Flutter analysis | No issues ? [log](../.tools/emulator-20261118/flutter-analysis-final.log) |
| Flutter unit/widgets | **74 passed** (71 prior + 3 policy permission/old-backend cases) ? [log](../.tools/emulator-20261118/flutter-tests-final.log) |
| PGlite PostgreSQL 18.6 | Eight migrations, five SQL suites, bootstrap and existing-data upgrade assertions passed ? [log](../.tools/emulator-20261118/pglite-readiness-final.log) |
| Native PostgreSQL 17.11 | Same suites plus **15 concurrency scenarios** passed; isolated server stopped ? [log](../.tools/emulator-20261118/native-readiness-final.log) |
| Existing-data upgrade | Snapshot comparison across **19 synthetic-fixture tables**, existing function ACL/security preservation, old GPS retry/check-out and Manager correction review passed on both engines |
| Real Auth/PostgREST | **26 passed** earlier on 19 November: real token issuance, tenant/role scope, direct-write denial, workplace configuration, own/scoped reads and self-approval denial ? [results](../.tools/emulator-20261118/real-auth-checks.json). Reused because hosted schema was unchanged. |
| APK/backend configuration | Exact existing Supabase URL, public key and Auth callback verified without printing keys; Auth health 200; anonymous attendance RPC/table access denied (42501). APK v2 signature verified. |
| Hosted deployment status | Migration/table/column/RPC absence confirmed read-only ? [results](../.tools/emulator-20261118/manual-deployment-status.json) |

These local database tests reproduce Supabase identity helpers only inside disposable databases. They do not establish live manual Auth/PostgREST acceptance before deployment.

Reproduce final local checks from the repository:

```powershell
& D:\flutter_windows_3.44.8-stable\flutter\bin\flutter.bat analyze
& D:\flutter_windows_3.44.8-stable\flutter\bin\flutter.bat test --reporter expanded
# Run Flutter commands from apps/mobile; database commands from repository root.
npm.cmd --prefix scripts/db test
npm.cmd --prefix scripts/db run test:native
```

## Screenshots

All are actual ADB captures; no generated mockups or screenshot edits.

- [GPS check-in and check-out](screenshots/attendance-20261119/gps-complete.png)
- [Employee Attendance overview](screenshots/attendance-20261119/employee-attendance.png)
- [Employee approved four-hour attendance](screenshots/attendance-20261119/employee-approved-correction.png)
- [Employee rejected correction](screenshots/attendance-20261119/employee-rejected-correction.png)
- [Admin rejected correction](screenshots/attendance-20261119/admin-rejected-correction.png)
- [Admin manual policy gated on existing backend](screenshots/attendance-20261119/admin-manual-policy-disabled.png)
- [Permission denial preserves Geo screen](screenshots/attendance-20261119/permission-denied-keeps-gps-screen.png)

## Build artifact

[Verified emulator debug APK](../artifacts/workforce-attendance-20261119-emulator-debug.apk).
Architecture: **x86_64**, for the connected Android emulator.
Size: **124,922,228 bytes**.
SHA-256: `b19b0a73f02b53d02b2cc02eba26b66411b7e589eefeebfc818caf44ac944345`.

The final local APK and the installed emulator APK have the same SHA-256. The existing Supabase URL/public key and Auth callback were verified again without exposing their values; the v2 signature verifies. A stable copy is retained in `artifacts/` because Flutter run/build can replace the conventional `app-debug.apk` path.

The earlier universal debug build completed successfully using `flutter build apk --debug --dart-define-from-file=config/local.json`. At final review the build output had been replaced with the x86_64 APK already installed on the emulator; this report records the current verified artifact. The final readiness additions were tests/docs only, with application sources unchanged. An ARM phone needs an ARM-compatible or universal build; this download is specifically the emulator build.

D: hosts the Android SDK, Gradle cache and build output. Existing Gradle memory/worker/Kotlin settings were retained.

## Files changed across this attendance continuation

| Purpose | Files |
| --- | --- |
| Lifecycle and routes | `apps/mobile/lib/app/workforce_app.dart`, `route_guard.dart`, `settings_screen.dart`; `lib/features/auth/presentation/session_screen.dart` |
| Repository/model/error mapping | `lib/features/attendance/domain/attendance_repository.dart`, `attendance_models.dart`; `lib/core/errors/app_error.dart` (all under apps/mobile) |
| Attendance UI | `lib/features/attendance/presentation/attendance_screen.dart`, `attendance_settings_screen.dart`, `attendance_approvals_screen.dart`, `attendance_detail_screen.dart`, `geo_screen.dart`, `workforce_home_tools.dart`; new `manual_attendance_screen.dart` and `employee_attendance_summary.dart` |
| Flutter regressions | New `test/attendance_lifecycle_test.dart`, `manual_attendance_test.dart`, `employee_attendance_summary_test.dart`, `support/attendance_fakes.dart` under apps/mobile; existing tests adjusted to use attendance fakes |
| Local backend | New `supabase/migrations/202611180001_attendance_manual_sessions.sql`, `supabase/tests/attendance_manual.sql`; `scripts/db/concurrency.mjs` |
| Upgrade validation added in final review | New `scripts/db/manual-upgrade-check.mjs`, `scripts/db/fixtures/manual-upgrade.sql`; updated `scripts/db/validate.mjs`, `validate-server.mjs`, manual SQL tests and Employee summary/policy widget tests |
| Live checks and test setup | `scripts/verify-emulator-attendance.py`, `scripts/verify-attendance-connection.py`, test configuration template; private config/helper/logs remain local |
| Documentation | `TASKS.md`, this report, `MANUAL_ATTENDANCE_MIGRATION_REVIEW.md`, `ATTENDANCE_ANDROID_TESTING.md`, `ATTENDANCE_DESIGN.md`, screenshot artifacts |

The directory has no Git metadata, so this is a file/backup-based inventory, not a Git diff. Original files were preserved in `.tools/change-backups`; the project was not recreated.

## Data preservation and remaining work

Demo Company was explicitly classified by the user as test-only. Earlier authorized setup created its test branch/workplace/GPS policy and assigned the configured Employee to that branch. Attendance writes were limited to that test Employee and reviewed test requests. Existing employee/account rows were retained. Sign-ins naturally update Auth metadata; the existing employee-save command also synchronizes display-name/version metadata. Do not interpret those expected changes as an unchanged whole-database fingerprint. No payroll feature/data was created or modified.

The final readiness pass made no business-data or shared-schema changes. The local upgrade comparison is separate from hosted preservation and uses synthetic rows only.

Outstanding: a verified hosted backup/restore and explicit approval before manual deployment; then real-token/emulator manual workflow acceptance. Physical Android/iOS, a production-size migration rehearsal and release signing remain unverified. Leave, roster, payroll and other future workforce modules remain unavailable as documented; this attendance task did not implement them.
