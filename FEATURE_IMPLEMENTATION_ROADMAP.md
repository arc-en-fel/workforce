# Workforce implementation roadmap

17 November 2026. Continue the existing Flutter/Supabase application.

## Milestone A: dashboard and attendance (implemented; device acceptance pending)

Delivered on 17 November 2026: four additive migrations deployed, real Flutter workflows integrated, 51 Flutter tests and 11 concurrency scenarios passing, three hosted rollback suites and 18 security checks passing. The configured APK is built and backend connectivity verified. Physical Android acceptance is documented in docs/ATTENDANCE_ANDROID_TESTING.md. The sequence below records the completed implementation order.

1. Record reference-access limits and inspect existing architecture/schema.
2. Add attendance day records, sessions, policies, duration-based shift templates,
   immutable GPS events, correction requests and approval decisions.
3. Implement company/employee scope in PostgreSQL, including anonymous denial,
   direct-write denial, manager assignment checks and self-approval prevention.
4. Test manual marking, versions, retries, evidence preservation, overnight
   sessions, timezones and locked records before adding GPS behavior.
5. Add foreground location permission/capture, server timestamps, geofences and
   an exception review path; never collect background location.
6. Implement attendance lists, detail/history, manual marking, corrections,
   approval queues and policy administration using Supabase RPCs.
7. Integrate real attendance statistics with the role-specific home and existing
   staff/branch/access/profile navigation. Show future tools as unavailable.
8. Run Flutter analysis/tests, PostgreSQL/RLS/concurrency checks and hosted
   integration; review additive migrations before deployment.
9. Build a configured Android debug APK and document physical-device acceptance.

Implementation policies will be documented in docs/ATTENDANCE_DESIGN.md.
Defaults must be visible/configurable, not inferred payroll rules. No automated
absence, wage deduction or finalized-payroll update is introduced.

## Subsequent dependency order

| Milestone | Scope | Prerequisites / decisions |
| --- | --- | --- |
| B | Shift scheduling, rosters, holidays and leave | Tested attendance; workweek, leave entitlements, accrual and approval rules |
| C | Attendance exports and operational notifications | Stable authorization, event recipients, retention/export policy |
| D | Payroll calculations and payslips | Approved attendance/leave, jurisdiction, pay basis, overtime rates, rounding, finalization and correction rules |
| E | Advances, loans, claims and fines | Approval model, financial ledger, repayment/settlement rules; applicable law |
| F | Tasks, field operations and broadcasts | Recipient/assignment scope, delivery/read states, location privacy |
| G | Reviews and goals | Reviewer access, review cycles, scoring and visibility |
| H | Statutory payroll and filings | Verified current jurisdictional requirements and specialist review |

Do not enable a tile until its data, authorization, validation, error states and
navigation work. Do not equate public PagarBook advertising with a verified
requirement or supported internal workflow.

## Verification gates

Each milestone needs automated domain and authorization tests, Supabase
integration evidence, preservation checks for existing records, Flutter analysis,
navigation/error-state tests and a configured APK. Report device-only limitations
explicitly. No database reset, replacement Auth project, copied proprietary
assets or mock runtime statistics are part of this roadmap.
