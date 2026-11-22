# Workforce dashboard and attendance delivery

17 November 2026. Project: D:\pagar_book_clone. Existing hosted project: ejcfjqxjogcnuwygrmds.

## Delivered

- Expanded the existing Admin/Manager/Employee dashboard with live employee/attendance counts, module navigation and quick actions. Home / Attendance / Geo / Settings preserves staff, branches, access, profile, company switching and account options.
- Real attendance date/search/branch/status filtering and pagination; employee details and browsable history; Present/Half day/Absent marking with reasons; company-local dates, recorded hours and duration-based overtime.
- Corrections with paired optional company-local times, pending/approved/rejected/cancelled states, decision reasons, current Manager assignment checks and self-approval prevention.
- Foreground GPS check-in/out with explicit permission, accuracy, server timestamps, branch geofences, safe retries and location-exception review.
- Admin policy/workplace settings, immutable location evidence and decisions, audit history, optimistic versions and locked-day protection.
- Four additive migrations deployed. Existing company/HR/Auth records, invitation behavior and Auth settings preserved. No emails/invitations sent during this work.

Manual status marks do not fabricate hours. Missing attendance remains unmarked, not automatic absence. Leave is shown as not enabled. Overtime means elapsed minutes above the saved attendance target; it does not calculate pay. Future modules are disabled and labelled unavailable.

## Reference findings

A fresh visible browser context redirected PagarBook's dashboard to login. No connected authenticated session was available. Exploration stopped without submitting a phone number, requesting OTPs, extracting tokens or calling hidden APIs. Public product demonstrations and existing documentation are labelled separately from direct observation. The accessible attachment contained the request text, not authenticated module screenshots.

REFERENCE_FEATURE_INVENTORY.md identifies the Admin/Manager/Employee screenshots and workflow demonstrations needed for a more exact comparison. Styling/assets and application code are original. Authenticated PagarBook equivalence remains unverified.

## Flutter files

New feature directory: apps/mobile/lib/features/attendance/

| Layer | Files under that directory |
| --- | --- |
| Domain | domain/attendance_models.dart, attendance_repository.dart, location_service.dart |
| Data | data/supabase_attendance_repository.dart, device_location_service.dart |
| State | application/punch_controller.dart |
| Screens | presentation/attendance_screen.dart, attendance_detail_screen.dart, attendance_approvals_screen.dart, attendance_settings_screen.dart, geo_screen.dart |
| Shared UI | presentation/attendance_widgets.dart, attendance_edit_dialog.dart, workforce_home_tools.dart |

Existing integration files updated:
- apps/mobile/lib/main.dart
- apps/mobile/lib/app/workforce_app.dart
- apps/mobile/lib/app/route_guard.dart
- apps/mobile/lib/app/workspace_shell.dart
- apps/mobile/lib/features/workspace/presentation/dashboard_screen.dart
- apps/mobile/lib/core/errors/app_error.dart

Added apps/mobile/lib/app/settings_screen.dart. Added Geolocator 14.1.2 to pubspec.yaml/pubspec.lock with Flutter-generated platform registration. AndroidManifest.xml declares coarse/fine location; the built APK has no background-location permission. iOS Info.plist has a foreground usage explanation; iOS compilation/device validation was not performed.

Tests: apps/mobile/test/attendance_test.dart, test/support/attendance_fakes.dart; auth_and_access_test.dart now injects an attendance test repository. Test doubles are confined to tests. Production calls Supabase.

## Database changes

| Migration | Scope |
| --- | --- |
| 202611170001_attendance_schema.sql | Eight tables, company-scoped constraints, RLS, evidence/approval guards and helpers |
| 202611170002_attendance_commands.sql | Policy/workplace settings, marking, corrections, decisions and cancellation |
| 202611170003_attendance_queries.sql | Scoped settings, daily summary/list, history, details and requests |
| 202611170004_attendance_gps.sql | Server-timed GPS punches, location exceptions and personal state |

Reads: get_attendance_settings, list_attendance_day, get_attendance_history, list_attendance_requests, get_attendance_detail, get_my_attendance.

Writes: save_attendance_policy, save_attendance_workplace, mark_attendance, request_attendance_correction, decide_attendance_request, cancel_attendance_request, punch_attendance.

All mutations require active membership and operation-specific authority. Employees cannot choose another employee as their GPS identity. Managers cannot mark attendance or configure policy. Direct client writes are denied. GPS exception approval retains the original capture time and evidence. See ATTENDANCE_MIGRATION_REVIEW.md for the review and deployment record.

## Verification

| Check | Result |
| --- | --- |
| Baseline | Flutter analysis clean; all 35 original tests passed |
| Final Flutter analysis | No issues |
| Final unit/widget suite | 51 passed, 0 failed |
| SQL suites | All four passed in PGlite 18.6 and native PostgreSQL 17.11 |
| Explicit SQL assertions/error expectations | 64 attendance + 50 existing; additional inline and bootstrap checks also pass |
| Native concurrent-session scenarios | 11 passed: 7 existing + 4 attendance/GPS/approval races |
| Hosted integration | 3 attendance suites passed using random passwordless identities, simulated subjects and rolled-back transactions |
| Hosted security checks | 10 attendance + 8 existing checks passed |
| Migration history | All 7 local versions match remote |
| Preservation | All 8 original business-table fingerprints plus Auth identity/timestamp fingerprint unchanged |
| Public HTTP boundary | Auth health 200; anonymous attendance RPC/table access denied with 42501 |
| Configured Android build | Passed; Gradle 70.1 seconds |
| APK configuration and signature | Original URL/public key/callback present; valid v2 signature |
| Physical Android acceptance | Not run: no attached device |

Tests found and resolved a narrow-screen dropdown overflow, DST interval arithmetic error and decimal minute input handling, device-timezone calendar arithmetic and future-hire date selection. No failing automated check remains.

Hosted integration exercises PostgreSQL roles and simulated request subjects through the linked connection. It does not claim authenticated PostgREST calls with newly issued user JWTs, real Manager/Employee password sign-in, real email delivery or physical GPS acceptance. Existing Auth/password/invitation UI regressions pass.

## APK

Path: apps/mobile/build/app/outputs/flutter-apk/app-debug.apk

- Debug APK: 203,472,399 bytes.
- SHA-256: d8a6241738685e3679278cfb54cf5f54ef802864b6e40fd7d620a27c50bd441a
- Built with --dart-define-from-file=config/local.json.
- Backend reachability and access restrictions checked before/after building.
- Exact installation and role/GPS/error testing steps: ATTENDANCE_ANDROID_TESTING.md.

GPS is not automatically enabled and no workplace coordinates were invented. An Admin must save the policy and actual branch geofence. Use a designated test employee for physical-device acceptance.

## Remaining scope and limits

- One GPS session per employee/company work date; no break tracking or roster scheduler.
- Daily list pages contain 50 records. History shows 30 days ending at the selected date; choose earlier dates to browse older periods.
- The approval queue shows the oldest 200 matching requests; employee history retains earlier decisions.
- Manual local times in daylight-saving gaps/folds are rejected. Original GPS instants remain unambiguous.
- GPS accuracy, native permission/account behavior and iOS execution remain unobserved on devices. GPS is review evidence, not identity proof.
- No continuous/background tracking or offline queue.
- Leave, scheduling, payroll, payslips, loans, claims, fines, exports, notifications, broadcasts, tasks, goals and reviews remain planned/unavailable.
- The folder is not a Git checkout. Numbered migrations/source files and local change backups are present; no project was recreated.

The inventory, gap analysis, implementation roadmap, DEVELOPMENT_ROADMAP.md, ATTENDANCE_DESIGN.md and TASKS.md document the current milestone and future dependencies.
