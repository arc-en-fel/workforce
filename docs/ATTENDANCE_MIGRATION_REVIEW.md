# Attendance migration review â€” 17 November 2026

Target: existing hosted project ejcfjqxjogcnuwygrmds. This project directory is not a Git checkout; the numbered SQL files are preserved for source control, and modified existing files have local backups under .tools/change-backups/attendance-20261117.

## Reviewed scope

The dry run listed only 202611170001 through 202611170004. They create eight attendance tables, policies, indexes, evidence/decision guards, private helpers and thirteen public RPCs. They do not change existing HR/Auth rows, existing RLS policies, invitation functions, Auth configuration, company settings or payroll. No seeds or resets were included.

- Company-scoped foreign keys, unique employee/day records and one open session per employee.
- Authenticated SELECT only, with existing membership/employee visibility helpers. No anonymous table reads or direct client writes.
- Privileged commands have an empty search_path, validate Auth-derived active membership, serialize on the company row, and use existing payload-bound idempotency receipts.
- Manual and corrected days use optimistic versions. Pending requests prevent conflicting operations. Locked attendance cannot be modified.
- GPS identity comes from the signed-in membership's active employee record. The server supplies capture time after obtaining the lock; no timestamp or target employee ID is accepted from the client.
- Geofence and accuracy exceptions require review. Self-approval is denied. Current Manager assignment is checked again when deciding.
- GPS evidence and approvals have immutable triggers. Effective corrections retain original session/event evidence and audit before/after values.
- Company-local day anchoring, UTC elapsed durations, overnight sessions and ambiguous/nonexistent daylight-saving times were exercised.
- No payroll calculations or finalized payroll changes are introduced.

## Validation and application

Before deployment, the attendance core passed in PGlite and native PostgreSQL 17, then GPS was implemented. All migrations/security suites subsequently passed, including 11 deterministic concurrent-session scenarios (7 existing + 4 attendance scenarios).

Applied the four reviewed migrations after the dry run. The remote history now matches all seven local migrations. Ten new attendance structural checks and eight existing security checks pass. Three hosted attendance suites passed with random passwordless identities and rollback-only transactions. No Auth emails were sent.

Read-only fingerprints of all eight original business tables plus Auth account identity/timestamp state match before/after deployment and hosted testing. Fingerprints do not expose records or credentials. Artifacts are retained under .tools/attendance-hosted*.

Hosted tests exercise PostgreSQL roles and simulated request subjects through the linked database connection. They do not constitute a real Manager/Employee password sign-in, PostgREST authenticated user session, or physical GPS test. Existing authentication code was preserved and its Flutter regressions pass.
