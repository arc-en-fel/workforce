# Phase 5 hosted deployment report

Date: 24 November 2026 (Asia/Calcutta)  
Project: `ejcfjqxjogcnuwygrmds`  
Checkout: `ad013ea47d435b002b2ab8fe7b5bfa29398d77b6`  
Decision: **NO-GO — stopped at Step 2. No hosted migrations applied.**

The user authorized exactly eight Phase 5 migrations, conditional on the safety gate passing, and required work to stop if a prerequisite failed. Review found unresolved payroll and authorization defects. This report supersedes earlier Phase 5 deployment-readiness recommendations for this checkout. The existing deployment authorization was recognized; missing authorization was not the reason for stopping.

## Recovered state

- Read `PHASE5_FINAL_QUALITY_REPORT.md`, `PHASE5_COMPLETION_REPORT.md`, `.agents/tasks/PHASE5_PRE_DEPLOYMENT_VERIFICATION.md`, and `.agents/tasks/BACKUP_AND_RECOVERY_PLAN.md`, and inspected implementation, navigation, tests, and recent commits.
- All eight Phase 5 migration files, both models, both services, and six screen classes are present.
- Six routes are registered in `apps/mobile/lib/app/workforce_app.dart`. Employee entry points are incomplete; see the Android report.
- The linked project reference and the successful CLI inventory both identify `ejcfjqxjogcnuwygrmds`. `apps/mobile/config/local.json` contains the corresponding hosted URL. No key values were printed. This is configuration verification, not a new authenticated mobile connection test.
- The working tree was already dirty. Existing changes include three modified migrations (`009`, `011`, `014`), modified Supabase configuration and SQL tests, a deleted tracked Phase 5 Flutter test with a `.disabled` copy, deleted temporary queries, and numerous untracked reports/test artifacts. These were preserved; no reset, checkout, stash, cleanup, or commit was performed.
- Existing SQL edits remove unsupported subqueries from CHECK constraints and reorder a defaulted RPC argument. Their presence means historical reports alone cannot establish that the current bytes were previously tested.
- Current migration bytes were recorded in `.validation/phase5-20261124/migration-sha256.json`. The current local migration chain was confirmed by the native test run described below. No historical checksum manifest establishing equivalence to the earlier reported workflow tests was verified.

## Hosted migration inventory

Executed `supabase.cmd --version` and `supabase.cmd migration list --linked` successfully with the existing CLI profile. CLI version: **3.2.0**. The CLI identified project `payroll`, reference `ejcfjqxjogcnuwygrmds`, environment `production`. It warned that `--linked` is deprecated in favor of `--remote`.

All **15** prior versions were present remotely:

```text
202611050001  202611050002  202611050003
202611170001  202611170002  202611170003  202611170004
202611180001
202611200001  202611200002  202611200003  202611200004
202611200005  202611200006  202611200007
```

Exactly the authorized eight versions were local-only:

| Migration | Hosted inventory | This run |
| --- | --- | --- |
| `202611200008_advances_foundation.sql` | Pending | Not applied |
| `202611200009_advances_ledger.sql` | Pending | Not applied |
| `202611200010_loans_foundation.sql` | Pending | Not applied |
| `202611200011_loans_ledger.sql` | Pending | Not applied |
| `202611200012_payroll_advances_loans_integration.sql` | Pending | Not applied |
| `202611200013_advances_commands.sql` | Pending | Not applied |
| `202611200014_loans_commands.sql` | Pending | Not applied |
| `202611200015_phase5_fixes.sql` | Pending | Not applied |

No `db push`, remote migration repair, reset, restore, or Edge Function deployment was executed. There is no post-deployment claim of 23 hosted migrations.

## Blocking findings from source review

These are findings in the pending source, not exploit attempts or financial operations against the hosted project.

### B1 — Repayment RPCs do not match the existing payroll schema

Both `record_advance_repayment_in_payroll` and `record_loan_repayment_in_payroll` insert `amount` and `description` into `public.payroll_adjustments` (`202611200015_phase5_fixes.sql`, lines 163 and 271).

The actual table in `202611200004_payroll_foundation.sql`, lines 39–44, uses required `kind`, `quantity`, `unit_rate`, and `reason` columns. It has no `amount` or `description` columns. Migration `012` adds source links and changes the category constraint; it does not add the referenced columns. Creating these PL/pgSQL functions successfully does not demonstrate that their insert paths execute successfully.

Required correction: integrate deductions with the existing payroll model and validate the actual RPC paths in an isolated environment.

### B2 — Definer RPC authorization trusts a caller-supplied actor ID

The same two functions select an active Admin membership using `cm.id = p_actor_id` (migration `015`, lines 94 and 210). Neither binds that membership to `auth.uid()`. Both execute as `SECURITY DEFINER`.

Supplying an Admin membership ID is not proof that the caller is that Admin. Caller identity must be checked inside these privileged functions and function execution grants must be reviewed explicitly. Actual hosted exploitability was not tested; the functions remain undeployed. Company isolation and employee/Manager denial cannot be signed off from the current code.

### B3 — Finalized-period and repayment-ledger safeguards are incomplete

- Both repayment RPCs fetch the period but do not reject `status = 'finalized'` or lock/revalidate the period and financial balance before recording a deduction.
- Existing payroll triggers protect UPDATE/DELETE; they do not substitute for a period-state check on these new INSERT paths.
- The loan repayment function returns after inserting a payroll adjustment without inserting a `loan_repayments` row or applying repayment to its schedule. Its comment claiming an atomic adjustment/ledger pair does not match its body.
- The modified ledger migrations say repayment-date validation is enforced by these RPCs, but the current functions contain no corresponding disbursement-date check.

The column errors in B1 currently obstruct these paths; fixing those alone would not fix B2 or B3. Finalized payroll immutability, balance correctness, schedule reconciliation, and safe retries require executable tests before deployment.

### B4 — Phase 5 workflow/security evidence is insufficient

`supabase/tests/phase5_rls_and_operations.sql` labels most security and workflow cases `DESIGNED`. RLS isolation, duplicate deduction operations, Manager scope, schedule generation, and audit immutability are largely comments/NOTICE output rather than assertions exercising those behaviors. The arithmetic assertions compute independent expressions rather than calling the financial RPCs.

The tracked `apps/mobile/test/phase5_integration_test.dart` is already deleted in this checkout, with a `.disabled` copy present. Other Phase 5 Flutter and emulator tests also have `.disabled`/`.disabled2` extensions. The earlier claims of 20/25 passing Phase 5 tests are not accepted as current execution evidence.

### B5 — Flutter data contracts and navigation need correction

See [the Android report](PHASE5_ANDROID_SMOKE_TEST_REPORT.md) for missing Employee entry points, typed-model-to-map casts in employee lists, and mismatched success/pending status handling. These findings also prevent a complete Step 1 navigation confirmation.

## Validation actually executed

Command: `npm.cmd --prefix scripts/db run test:native`.

The first sandboxed attempt could not launch PostgreSQL because of Windows restricted-token errors. The permitted retry completed with exit code **0**, using a newly created PostgreSQL **17.11** instance on `127.0.0.1:52071`, database `workforce_phase1_test`, with synthetic local fixtures and the repository Auth shim.

| Check | Result | Scope |
| --- | --- | --- |
| All 23 local migrations, in order | PASS | Empty isolated PostgreSQL instance |
| Attendance core, edge cases, GPS, manual suites | PASS | Local assertions |
| Leave management suite | PASS | Local assertions |
| Payroll management and policy guard suites | PASS | Local assertions |
| Phase 1 security suite and bootstrap checks | PASS | Local assertions/Auth shim |
| Phase 5 SQL file | Executed without SQL errors | Does not establish its placeholder scenarios passed |
| 22 deterministic concurrency scenarios | PASS | Existing Phase 1–4 scenarios; not new Phase 5 financial concurrency |
| Fresh `flutter analyze` / `flutter test` | NOT RUN | Stopped at failed safety gate |
| Hosted Phase 5 RLS/RPC/financial workflows | NOT RUN | Phase 5 remains pending |

Evidence: `.validation/phase5-20261124/native-gate.log`. The isolated test cluster is retained under `.tools/pg-tests/native-LfExuQ` and was shut down by the runner. No system service was installed. The test's successful DDL and existing regression coverage do not resolve B1–B5.

## Backup and data preservation gate

| Required item | Current result |
| --- | --- |
| Fresh pre-deployment PostgreSQL backup | Not attempted: migration safety review failed first |
| Backup file validity and checksums | Not established; migration file hashes are not backup verification |
| Isolated restore of a fresh hosted backup | Not performed; the native test used migrations and synthetic data |
| Hosted data fingerprints | Not recorded in this run |
| Older November 20 backup | Not used to satisfy the fresh-backup requirement |
| Hosted employee/company/attendance/leave/payroll preservation | No application writes issued by this run; independent before/after fingerprint verification remains pending |

The existing recovery documents contain destructive restore examples. None were executed; the user's prohibition on automatic production restoration governs this work. No credentials were added to reports or printed from configuration.

## Changes made and remaining work

Created this report and the Android report, added the current blocker status to `TASKS.md`, and retained ignored local validation evidence. No application or migration fixes were applied after the stop condition was identified.

To resume: correct the Phase 5 SQL and Flutter defects locally, replace placeholder cases with actual role/financial assertions, restore meaningful active Flutter coverage, and rerun the safety review. Then create and verify a fresh backup, rehearse restoration in isolation, record hosted fingerprints, recheck the exact pending migration set, and deploy only the reviewed authorized versions if all gates pass. Any changed migration bytes require renewed local validation.

After successful deployment, verify the 23-version hosted history, tables/functions/grants/RLS, isolation, schedule and deduction safeguards, and data fingerprints using non-destructive checks. Only then launch the configured Android application and perform the requested role smoke tests.

Financial end-to-end hosted UAT still needs separate explicit authorization for synthetic records. No bank transfer, real compensation change, company recreation, employee deletion, or Phase 6 work was performed.
