# PostgreSQL 17 and concurrency verification

Phase 1 has two complementary database runners. Both execute the real application migrations and `supabase/tests/phase1_security.sql`. Neither replaces runtime Supabase integration.

| Runner | Purpose | Command from project root |
| --- | --- | --- |
| PGlite PostgreSQL/WASM | Fast SQL/RLS regression checks without a server | `npm.cmd --prefix scripts/db test` |
| Native PostgreSQL 17 | Target-major-version compatibility and concurrent TCP sessions | `npm.cmd --prefix scripts/db run test:native` |
| Disposable PostgreSQL 17 CI container | The same native checks against the job's dedicated server | `npm --prefix scripts/db run test:server` |

Install test dependencies with `npm.cmd --prefix scripts/db ci`. On macOS/Linux use `npm` instead of `npm.cmd`.

## Native runtime

Obtain PostgreSQL 17 binaries from the [official PostgreSQL Windows download page](https://www.postgresql.org/download/windows/) / [EDB binary distribution](https://productsdl.enterprisedb.com/download-postgresql-binaries). The Windows runner defaults to `.tools/postgres17/pgsql/bin`; set `PG_BIN` to another PostgreSQL 17 binary directory if needed. It checks the major version before creating any data.

This workstation downloaded the published **17.11-5** Windows archive from EDB over HTTPS. Its locally recorded SHA-256 is `80379b2c04d51c30225532e0ae04509899141e9957ed096fe749d7fd9df8f82f`. This is a reproducibility record, not a claim that EDB published a matching checksum. The binaries and archive are ignored tooling files, not application dependencies committed to the project.

```powershell
# Optional if using a different installed PostgreSQL 17 directory:
$env:PG_BIN = 'D:\pagar_book_clone\.tools\postgres17\pgsql\bin'
npm.cmd --prefix scripts/db run test:native
```

`validate-native.mjs` creates a new data directory under `.tools/pg-tests/native-*`, initializes SCRAM password authentication with a random test-only credential, starts PostgreSQL on an available **127.0.0.1** port, creates `workforce_phase1_test`, runs the checks and stops the server in `finally`. It uses hidden process windows and does not install a Windows service, modify PATH globally, or alter any existing database. It deletes its initial plaintext password file immediately after initialization and never prints the password.

Data and server logs remain in the ignored per-run directory for diagnosis. If the process is forcibly terminated, inspect the printed directory and stop only that test cluster with `pg_ctl -D <that-run-directory>/data -m fast -w stop`. Do not point this command at an unrelated database cluster.

The server runner accepts `TEST_PG_HOST`, `TEST_PG_PORT`, `TEST_PG_USER` and `TEST_PG_PASSWORD` for the disposable CI service. It requires a loopback host, PostgreSQL 17, the fixed database name `workforce_phase1_test`, an empty public application schema, and no existing `auth` / `app_private` schema. It refuses a populated application database and never drops or resets one. Use a fresh dedicated PostgreSQL instance: test roles are cluster-level, so this is not intended for a shared production server.

## What is exercised

The SQL security assertions cover company isolation, RLS, work/private-field scope, prohibited direct writes and role escalation, transaction/version/idempotency checks, invitation recipient checks, onboarding flags, offboarding and audit integrity. Both runners execute the actual bootstrap template using isolated Auth-shim fixtures: missing verification/password rejects without creating a company; an eligible account creates one Admin; exact retries create no duplicate company, membership or audit; changed company/Admin data, inactive membership, other-workspace membership and ambiguous names reject. The opaque password-presence marker in the shim is not a usable password/hash or a real Auth identity.

`verify-hosted-workflows.sql` separately exercises seven groups against an already deployed schema inside one `BEGIN`/`ROLLBACK` request. It uses random unverified, passwordless Auth rows and simulated JWT subjects; no email/session is created. It passed on the hosted project and left no fixture records. This is deployed PostgreSQL/RLS evidence, not proof of Auth-issued-token sign-in or mobile behavior. Never run only selected fragments of this transaction.

`concurrency.mjs` then opens independent PostgreSQL client connections. One transaction performs its operation while holding the company lock; a competing transaction issues its request. A separate observer waits until `pg_blocking_pids` confirms the second backend is blocked by the first. The first commits, and the second result plus persisted database state are checked. A timeout fails the test; a timing delay alone is never treated as evidence that the requests overlapped.

| Race | Expected result |
| --- | --- |
| Two identical employee creates with the same retry key | One employee ID, one employee-created audit event |
| Different payloads under the same retry key | Second request gets `IDEMPOTENCY_CONFLICT`; original values persist |
| Two employee edits with the same expected version | First committed edit persists; second gets `STALE_VERSION` |
| Two Admins trying to disable one another | After one is disabled, its waiting command loses authority; one active Admin remains |
| Two simultaneous acceptances by the invited recipient | Exactly one membership/profile link; second acceptance count is zero |
| Admin revocation versus recipient acceptance | A revocation that commits first prevents waiting activation |
| Employee deactivation versus recipient acceptance | An inactive HR record cannot gain access through the waiting invitation |

Fixtures are synthetic and exist only in the isolated test database. `auth-shim.sql` supplies the minimal identity table, Supabase roles and request-JWT helpers needed to execute policies on plain PostgreSQL. The application tables, constraints, policies and commands are the actual migrations. The shim does **not** issue or verify JWT signatures or implement Supabase Auth HTTP, PostgREST, SMTP or Edge Functions.

The GitHub workflow has a separate `postgres17-concurrency` job with a disposable PostgreSQL 17.11 service. Its documented CI password is only for that temporary local service; it is not a business account or an application fallback credential. Hosted workflow execution remains a separate check.

Full staging acceptance still requires actual Supabase Auth-issued tokens, direct REST/RPC isolation tests, deployed invitation delivery, native callbacks, secure-storage behavior and client UAT. See [validation.md](validation.md) for recorded execution results and [backend.md](backend.md) for the real backend setup.
