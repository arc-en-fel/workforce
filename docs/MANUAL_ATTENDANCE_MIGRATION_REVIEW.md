# Manual attendance migration readiness and deployment review

Updated **19 November 2026**, Asia/Calcutta.

**Verdict: locally validated and ready for human review. Deployment remains on hold.** The existing linked project still has only the seven earlier migrations. The manual migration, table, policy column, and new RPCs are absent from the hosted database. No shared schema was changed during this continuation.

Migration: [202611180001_attendance_manual_sessions.sql](../supabase/migrations/202611180001_attendance_manual_sessions.sql).
SHA-256: `1c958bb9ed3407ff6bd0b5bbdfd2f3f200db6ab152ae3f385ddb5d03ffce227d`.
Read-only evidence: [deployment status](../.tools/emulator-20261118/manual-deployment-status.json).

## Scope and Admin policy

The migration adds `attendance_policies.manual_enabled`, defaulting to **false**, and one `attendance_manual_sessions` table. Existing company policies acquire the disabled flag; their GPS configuration, shift, versions and other fields are retained. No company, account, HR, attendance, GPS or audit row is deleted or rewritten by migration logic.

Admins use **Settings > Attendance policy and workplaces > Manual attendance > Allow manual punch requests > Save manual policy**. The separate `save_manual_attendance_policy` RPC checks active Admin membership, tenant, expected policy version and retry key. A company must first have an attendance policy. GPS saves preserve manual permission; manual saves preserve GPS and shift settings. Turning manual permission off prevents new check-ins while allowing an already-open manual session to finish for review.

**Approval policy is fixed and mandatory:** a distinct Admin must approve a completed manual pair before its times become effective attendance. Manual-session corrections also require an Admin. No configurable auto-approval, bypass, Manager approval for manual sessions, or per-employee policy override is implemented. Assigned Managers retain their existing review authority for ordinary GPS exceptions and corrections without manual evidence. They may read manual evidence only within their existing employee scope.

## Security review

| Area | Implementation and verification |
| --- | --- |
| RLS and direct writes | New table has RLS; authenticated clients receive scoped SELECT only. Anonymous access and client INSERT/UPDATE/DELETE are denied. Writes go through checked RPCs. |
| Tenant isolation | Composite company foreign keys connect employees, records, submitters and requests. Reads reuse `can_read_employee`; RPCs resolve the current membership and linked employee in the supplied company. Foreign-company calls and out-of-scope reads are denied. |
| Definer functions | New mutation functions use an empty `search_path`, qualified object references, explicit EXECUTE revocation from PUBLIC/anon, and authenticated grants. Active membership is checked after the existing company lock is acquired. |
| Punch identity/time | Manual punches accept no employee ID, client timestamp or GPS coordinates. Only the active linked Employee may punch. Server time is captured after locking; hire/end dates, locks, pending requests and maximum duration are enforced. |
| Approval | Employees cannot approve; assigned Managers cannot approve manual pairs/corrections; cross-company reviewers and self-approval are denied. Reasons are required and decisions are immutable. |
| Duplicate/concurrent work | Company locking, unique day/open-session constraints, record versions and command receipts prevent duplicate punches/decisions and conflicting GPS/manual open sessions. Changed payloads under a retry key fail. |
| Evidence and audit | Original manual in-time, reason, identities and finalized out-time are immutable. Cancellation closes an attempt without marking attendance. Rejection leaves effective attendance unchanged. Reviewed corrections preserve original manual/GPS evidence and record decision reasons. |

No blocking authorization or tenant-isolation defect was found in this review. This is a source review plus the tests below, not an independent security certification.

## Existing-data compatibility

The migration retains existing function signatures and grants. Read responses add fields; all existing request kinds remain valid. New manual requests use `manual_session`. Old APKs should be updated before a company enables that new workflow.

A new isolated upgrade check starts with the **seven deployed migrations**, creates synthetic company/employee data, a previously approved correction and immutable decision, a pending ordinary correction, an open GPS session, audit events and retry receipts, then applies the candidate migration inside a rollback-only trial. It compares pre-existing contents in **19 tables**, ignoring only the newly added disabled policy column, and verifies existing function grants, security mode and search path. It completes the old GPS session, replays its original retry key, and approves the old correction as the assigned Manager. The trial rolls back; the normal suites then apply the exact migration file and run against it.

This passed on native PostgreSQL 17.11 and PGlite PostgreSQL 18.6. Fixtures use a local Auth shim; they are not hosted account tests or a production-sized restore rehearsal.

## Validation results

| Check | Result |
| --- | --- |
| Flutter analysis | No issues |
| Flutter unit/widget suite | **74 passed**, including permission lifecycle, identity/revocation handling, manual retry/logout/availability, Admin policy and non-Admin access |
| PGlite | All eight migrations, five SQL suites, bootstrap and legacy-upgrade checks passed |
| Native PostgreSQL 17.11 | Same checks plus **15 deterministic concurrency scenarios** passed; disposable server stopped |
| Hosted Auth/PostgREST | **26 checks passed earlier on 19 November**, against the unchanged deployed backend; no extra business rows written by that suite |
| Android | Existing GPS check-in/out, permission grant/denial, location-off error, Admin approval/rejection, Employee status/history and current-backend manual gating verified |
| Hosted manual submission | **Not run**: migration remains undeployed as instructed |

Logs and screenshots: [emulator validation report](EMULATOR_VALIDATION_20261119.md).

## Deployment risks and controls

1. **Shared schema and DDL locks.** Adding the policy column and replacing the two request CHECK constraints takes table locks; validating constraints scans existing requests. Function replacement also affects every company using those RPCs. Schedule an appropriate window and use bounded lock/statement timeouts in the approved deployment procedure. The migration itself does not set those timeouts.
2. **Schema drift.** Named constraints and previous function definitions are assumed to match the seven deployed migrations. Recheck migration history and schema before approval; abort on unexpected drift. The tested dataset is small and does not establish production lock duration.
3. **Atomicity.** The file has BEGIN/COMMIT. A statement failure rolls back the transaction. Verify migration history/catalog state after any interrupted command before retrying.
4. **Policy activation is separate.** Deployment leaves manual attendance off for every existing policy. Enable it only for the authorized test company first; keep existing GPS settings and other companies untouched.
5. **Rollback after use is not a table drop.** Once manual evidence exists, removing the table, shrinking request-kind constraints, or restoring old approval functions could lose history or weaken review. Disable new manual check-ins, retain open sessions/evidence, and use a reviewed forward fix. Restoring a database also risks losing newer writes and requires a separate recovery decision.
6. **Operational limit.** One manual attempt per employee/day and one open manual session are supported. Canceled/rejected attempts remain evidence; changes use corrections. Company-wide mutation serialization is inherited and should be load-tested before a larger rollout.

## Backup and authorization status

Local source backups exist under `.tools/change-backups/emulator-20261118`, `emulator-20261119`, and `readiness-20261119`. **These are not database backups. A current hosted database backup and a verified restore have not been established by this task.**

Earlier automatic approval review rejected shared-schema deployment. The user then chose **Keep migration local for now**, and the latest request explicitly repeats that restriction. No deployment retry or schema-change workaround was used.

## Proposed deployment sequence ? not executed

1. Verify a current recoverable backup of the existing database, including application data, Auth-related state, audit history and migration metadata; document the backup identifier and successful restore validation in an isolated target.
2. Review this exact migration hash, environment, schema drift, maintenance window and recovery plan. Obtain the user's explicit authorization for this existing shared project.
3. Confirm only the intended migration is pending. Apply it once using the linked project's normal migration procedure, with approved timeout settings. Do not reset the database or recreate the project.
4. Verify the new RLS/grants, disabled policies and existing-data fingerprints; confirm the seven earlier versions remain unchanged. Exercise the unchanged GPS flow and real-token role boundaries.
5. As the test Admin, enable manual attendance only in Demo Company. Use an authorized test Employee with no attendance attempt that day (a second configured test Employee can keep the existing GPS record untouched).
6. Verify check-in, duplicate denial, check-out, pending status, Admin approval/rejection, corrections, immutable evidence, reason/audit records, permission revocation and outside-scope denial through Auth -> PostgREST -> database -> emulator.
7. Record results before considering wider enablement. Keep all non-test company policies disabled pending an explicit rollout decision.

The immediate next gate is **backup/restore verification and explicit deployment approval**. Live manual acceptance remains pending until those gates are satisfied.
