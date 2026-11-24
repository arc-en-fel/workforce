# Phase 5 Android smoke test report

Date: 24 November 2026 (Asia/Calcutta)  
Status: **NOT EXECUTED — deployment safety gate failed.**

The user required successful hosted deployment verification before starting the emulator and instructed work to stop on a failed prerequisite. Phase 5 remains pending on Supabase. No emulator run, role login, screenshot capture, or financial submission was performed in this continuation. Historical screenshots and reports are not counted as new evidence.

See [the hosted deployment report](PHASE5_HOSTED_DEPLOYMENT_REPORT.md) for the blocking SQL/security findings and the successful isolated PostgreSQL regression run.

## Configuration and existing artifact

- Required config: `D:\pagar_book_clone\apps\mobile\config\local.json`.
- Its `SUPABASE_URL` matches `https://ejcfjqxjogcnuwygrmds.supabase.co`.
- Key values were not displayed. Authenticated app connectivity was not tested.
- The open `emulator-test.local.json` was not substituted for the requested hosted configuration.
- Existing APK found: `D:\pagar_book_clone\apps\mobile\build\app\outputs\flutter-apk\app-debug.apk`, **171,297,406 bytes**. This is an existing artifact, not a build produced or validated by this run.
- `adb devices`, `flutter devices`, `flutter emulators`, emulator startup, installation, and launch were deferred after the failed gate.

## Source inspection findings

All six screen classes and their route registrations exist in `apps/mobile/lib/app/workforce_app.dart` (starting at line 134). Route registration alone does not establish user navigation or successful rendering.

| Finding | Evidence | Effect |
| --- | --- | --- |
| Employee navigation incomplete | `apps/mobile/lib/app/settings_screen.dart:36` sends every role to `/advances`; Loans at line 75 is inside the Admin-only block. No UI navigation targets were found for `/my-advances`, `/my-loans`, `/advances/request`, or `/loans/apply`. | The four Employee screens cannot be considered connected through normal app navigation. |
| Employee lists cast typed models to maps | `my_advances_screen.dart:35` casts `AdvanceRequest` results from `advances_service.dart:210`; `my_loans_screen.dart:36` casts `LoanApplication` results from `loans_service.dart:216`. | A nonempty response reaches an invalid cast and the FutureBuilder error path. Empty lists would hide this defect. No emulator reproduction is claimed. |
| Request success contract differs | `request_advance_screen.dart:71` and `apply_loan_screen.dart:85` accept only `SUCCESS`. The create RPCs return `PENDING_MANAGER_REVIEW` or `PENDING_ADMIN_APPROVAL`, and the services preserve that status. | A successful backend submission would be presented as failure. |
| Approval controls use a nonexistent request status | `advances_list_screen.dart:202`/`:244` and `loans_list_screen.dart:203`/`:245` check `PENDING`; the request schema uses explicit pending-review/approval statuses. | Normal pending records do not expose the expected approval interaction. |
| Phase 5 tests disabled | Phase 5 files in `test/` and `integration_test/` have `.disabled` or `.disabled2` extensions; the tracked Phase 5 integration test is deleted. | Previous Phase 5 pass counts do not verify this checkout. |

These findings were documented, not repaired, because the user requested stopping at the failed gate. No UI-level success or crash-free claim is made.

## Requested smoke coverage

| Role / area | Result |
| --- | --- |
| Admin Advances List and Loan Management | NOT RUN |
| Admin approval navigation and disbursement forms | NOT RUN |
| Employee Request Advance and My Advances | NOT RUN |
| Employee Apply for Loan and My Loans | NOT RUN |
| Manager authorized review interfaces | NOT RUN; availability must be checked after local corrections |
| Supabase data retrieval, loading states, permission handling | NOT RUN |
| Runtime crash/logcat inspection | NOT RUN |
| Authentication, payroll, payslip, and navigation regression on Android | NOT RUN |
| New emulator screenshots | None |
| Fresh Flutter analysis and tests | NOT RUN after the stop condition |

The isolated SQL run passed existing payroll and security suites and 22 concurrency scenarios. It is not Flutter, Android, Auth HTTP, PostgREST, or PDF generation testing.

## Resume and UAT plan

1. Correct the documented local defects and run `flutter analyze`, `flutter test`, and executable Phase 5 role/RPC tests against isolated fixtures. Include populated employee lists and real backend status values.
2. Pass the backup/deployment gate and complete non-destructive hosted verification.
3. Check ADB/devices/emulators and launch the existing app from `apps/mobile` with `flutter run --dart-define-from-file=config/local.json` on the existing emulator.
4. Use existing authorized Admin/Manager/Employee accounts. Open lists and forms, inspect retrieved data, loading/error states and navigation, and capture screenshots/logs without submitting financial operations. Missing accounts or data must be reported as coverage limits.
5. Verify Phase 1–4 navigation, payroll and payslip access without altering compensation or finalized payroll. Record actual APK provenance and observed results.

If full financial UAT is required, prepare isolated staging fixtures first. A hosted test would need explicit approval for the target company, synthetic employee identities, amounts/terms, permitted request/review/approval/disbursement-metadata/deduction actions, and a non-destructive retention plan. Exercise retries, unauthorized roles, cross-company access, balance/schedule reconciliation, and finalized-period rejection. Do not use real salary records, initiate transfers, delete employee history, or assume permission to clean up financial ledgers. No such hosted test is authorized or executed by this report.
