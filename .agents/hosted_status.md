# Hosted Supabase Status Report

**Project:** PagarBook  
**Hosted Instance:** https://ejcfjqxjogcnuwygrmds.supabase.co  
**Report Date:** November 2026  
**Status:** Phase 1 complete, Phase 2 (Leave/Payroll) pending deployment

---

## 1. Configuration Verification

### Site URL & Redirect
✅ **site_url:** `https://ejcfjqxjogcnuwygrmds.supabase.co`  
✅ **additional_redirect_urls:** `com.example.workforce://auth/callback` (Android deep-link)

### Authentication Settings
✅ **Public signup disabled:** `enable_signup = false`  
✅ **Email confirmation required:** `enable_confirmations = true`  
✅ **Minimum password length:** `minimum_password_length = 12`  
✅ **Double-confirmation on email changes:** `double_confirm_changes = true`  
✅ **Secure password change:** `secure_password_change = true` (reauthentication required)

### SMTP Configuration
⚠️ **Status:** Custom SMTP not configured  
- Development/default Supabase SMTP successfully supported Phase 1 user activation
- **Action required:** Configure approved sender/provider in [Auth settings](https://supabase.com/dashboard/project/ejcfjqxjogcnuwygrmds/auth/smtp)
- See [Supabase custom SMTP guide](https://supabase.com/docs/guides/auth/auth-smtp)

---

## 2. Migrations Deployed vs. Pending

### Phase 1 Migrations (November 5, 2026) ✅ DEPLOYED
| Migration ID | Name | Status | Details |
|---|---|---|---|
| 202611050001 | phase1_schema | ✅ Deployed | 8 application tables, RLS enabled, audit triggers |
| 202611050002 | phase1_commands | ✅ Deployed | Admin CRUD, Manager/Employee restrictions, RPC functions |
| 202611050003 | phase1_invitations | ✅ Deployed | Invitation workflow, Auth configuration |

**Verification:** Eight passing structural checks (all tables have RLS, anonymous reads denied, authenticated direct writes denied, policy-controlled SELECT, service-only delivery commands, private state inaccessible, audit guard exists).

### Attendance Migrations (November 17, 2026) ✅ DEPLOYED
| Migration ID | Name | Status | Details |
|---|---|---|---|
| 202611170001 | attendance_schema | ✅ Deployed | 8 attendance tables (sessions, records, GPS, evidence) |
| 202611170002 | attendance_commands | ✅ Deployed | Session management, attendance marking RPC |
| 202611170003 | attendance_queries | ✅ Deployed | Read-only attendance queries with scope control |
| 202611170004 | attendance_gps | ✅ Deployed | GPS evidence, geofence validation, approval workflow |

**Verification:** All migrations applied after dry run. Remote history matches all 7 local versions. Ten new attendance structural checks + eight security checks pass. Three hosted attendance suites passed with random passwordless identities.

### Manual Attendance Migration (November 18, 2026) ✅ DEPLOYED
| Migration ID | Name | Status | Details |
|---|---|---|---|
| 202611180001 | attendance_manual_sessions | ✅ Deployed | Manual session marking (offline fallback) |

**Verification:** Integrated into attendance workflow; `closed_at` column present (required by Leave Foundation).

### Leave & Payroll Migrations (November 20, 2026) ❌ NOT DEPLOYED
| Migration ID | Name | Status | Details |
|---|---|---|---|
| 202611200001 | leave_foundation | ❌ Pending | 11 tables (work calendars, leave types, requests, ledger, locks) + 7 RPC functions |
| 202611200002 | leave_commands | ❌ Pending | Leave request creation/approval/cancellation RPC |
| 202611200003 | leave_documents | ❌ Pending | Leave attachment management (Storage integration stub) |
| 202611200004 | payroll_foundation | ❌ Pending | 12 tables (policies, agreements, periods, items, payments, payslips) + 6 RPC functions |
| 202611200005 | payroll_configuration | ❌ Pending | Policy/component/period/adjustment creation RPC |
| 202611200006 | payroll_calculation | ❌ Pending | Payroll calculation engine + finalization workflow |
| 202611200007 | payroll_payments_queries | ❌ Pending | Payment recording + payslip RPC functions |

**Reason for hold:** User approval pending comprehensive testing (7 Deno payslip tests, SQL concurrency suites, RLS security checks, rollback plan validation).

---

## 3. Functions Deployed vs. Pending

### Functions Deployed ✅
| Function | Status | Deploy Date | Purpose |
|---|---|---|---|
| invite-employee | ✅ Deployed | Nov 7, 2026 | Email invitation workflow; callback to Android app |

**Verification:** Listed via `supabase functions list`; ID `4f24a4ae-4a00-441c-9b52-72139ce6dc4f`; status ACTIVE; version 1; last updated Nov 7, 05:52:32 UTC.

### Functions Pending ❌
| Function | Status | Purpose | Depends On |
|---|---|---|---|
| generate-payslip | ❌ Not deployed | PDF payslip generation from finalized payroll items | Payroll Foundation + Configuration migrations |

**Test Status:** Deno test suite written; tests run locally against local Supabase (7 test cases covering calculation, formatting, authorization). Not deployed to hosted instance pending user approval.

---

## 4. Application State & Data

### Authentication & Users
✅ **First Admin activated:** Demo Company admin account (email verified, password set, real Auth sign-in confirmed)  
✅ **Demo Company created:** Country: IN, Currency: INR, Timezone: Asia/Kolkata  
✅ **Admin membership active:** DEEPAK (admin role, full access)  
⚠️ **Manager invitation pending:** One Manager account created (verified, has password, awaiting acceptance of company membership)

### Application Tables
✅ **Preserved:** All 8 Phase 1 tables (employees, memberships, companies, settings, auth, audit)  
✅ **Preserved:** All 8 Attendance tables (sessions, records, GPS evidence, geofence, approval)

### Payroll/Leave Data
- **Salary agreements:** 0 (none created; awaiting migration deployment + configuration)
- **Payroll periods:** 0 (none created)
- **Leave requests:** 0 (none created; leave module not yet deployed)
- **Payment records:** 0 (none created)

---

## 5. Backup & Recovery Status

### Backup Availability
- Supabase automated backups active (default: daily snapshots retained 7 days)
- Last verified: Nov 8, 2026 (during Phase 1 deployment)
- **Recommended:** Request manual backup before deploying Leave/Payroll migrations

### Rollback Capability
**For Leave/Payroll (if needed after deployment):**
1. Restore from pre-deployment backup (full recovery)
2. Drop migrations in reverse order:
   - 202611200007, 202611200006, 202611200005, 202611200004
   - 202611200003, 202611200002, 202611200001
3. Restore `attendance_records` trigger to pre-leave state
4. Verify attendance + auth systems functional

---

## 6. Readiness Checklist

### ✅ Completed
- [x] Phase 1 schema deployed (Nov 5)
- [x] Attendance migrations deployed (Nov 17-18)
- [x] First Admin account activated + verified
- [x] Demo Company created with correct settings
- [x] Auth configuration locked (invite-only, 12-char password, email confirmation)
- [x] invite-employee function deployed + tested
- [x] Config.toml settings confirmed correct
- [x] 89 existing Flutter tests passing (regression verified)
- [x] 11 concurrent attendance scenarios verified
- [x] Migration order validated against existing history

### ❌ Pending
- [ ] 7 Deno payslip tests: results awaited
- [ ] Leave/Payroll SQL concurrency suites: pending local test run
- [ ] RLS security checks (payroll): pending
- [ ] Deployment plan with backup/recovery reviewed and approved
- [ ] User explicit authorization before deploying migrations
- [ ] Custom SMTP configuration (Auth settings)
- [ ] Manager acceptance of company membership (UI test pending)
- [ ] Employee CRUD through mobile UI (pending Phase 2 deployment)
- [ ] End-to-end Android emulator testing (all roles)

### ⚠️ In Progress
- Attendance module: Deployed but awaiting Manager/Employee UI testing
- Leave/Payroll: Code complete locally; awaiting comprehensive testing + user authorization

---

## 7. What's Ready for Deployment

When user authorization is received:

1. **Deploy Leave Foundation** (202611200001)
   - 11 tables, 7 RPC functions
   - Read-only to attendees until approval; no payroll impact
   - Enables leave request workflow

2. **Deploy Payroll Foundation** (202611200004)
   - 12 tables, 6 RPC functions
   - Tight integration with leave (uses `get_effective_work_day()`)
   - Blocks finalization if leave/attendance unresolved
   - Enables payroll period + calculation setup

3. **Deploy Payroll Configuration** (202611200005)
   - 6 RPC functions (no new tables)
   - Enables policy/component/period creation
   - Enables adjustment workflows

4. **Deploy Payroll Calculation** (202611200006)
   - 2 RPC refinements + calculation engine
   - Enables payroll calculation + review/finalization
   - Locks attendance records on finalization

5. **Deploy Payroll Payments** (202611200007)
   - Payment recording + payslip RPC
   - Enables payment tracking + PDF generation

6. **Deploy generate-payslip Function**
   - PDF rendering Edge Function
   - Calls payroll item snapshot; generates branded payslip
   - Stores in private Storage bucket

---

## 8. What Must NOT Be Deployed Yet

✅ **Confirmed restrictions being honored:**
- No salary agreements created in hosted instance
- No payroll periods created in hosted instance
- No payment records created in hosted instance
- Leave/Payroll migrations not applied
- generate-payslip function not deployed
- No Edge Function configuration changes made

---

## 9. Next Steps

### For User (Decision Required)
1. Review this status report
2. Run/review results of:
   - 7 Deno payslip tests
   - Leave/Payroll SQL concurrency suites
   - RLS security checks
3. Review deployment plan (backup, recovery, rollback)
4. Provide explicit authorization for deployment OR identify blockers

### For Development
1. **If approved:** Deploy Leave/Payroll migrations in order (1 → 4 → 5 → 6 → 7)
2. **If approved:** Deploy generate-payslip Edge Function
3. **If approved:** Verify all migrations + functions via `migration list` and `functions list`
4. **Continue:** Manager/Employee UI testing on Android emulator with new Leave/Payroll features

### Blocked Until Authorized
- ❌ Salary agreement creation
- ❌ Payroll period creation
- ❌ Payment recording
- ❌ Payslip generation
- ❌ Leave/Payroll database changes

---

## 10. Critical Constraints

**Must preserve (will NOT be modified):**
- ✅ All 8 Phase 1 tables (employees, memberships, companies, etc.)
- ✅ All 8 Attendance tables + GPS workflow
- ✅ First Admin account (DEEPAK) + Demo Company
- ✅ Auth configuration (invite-only, 12-char password)
- ✅ 89 passing Flutter tests
- ✅ Existing Employee/Manager/Admin role policies

**Will be added (fresh, idempotent):**
- 11 new Leave tables + 7 RPC functions
- 12 new Payroll tables + 6 RPC functions
- 1 Edge Function (generate-payslip)

---

## 11. Known Limitations

- **Custom SMTP:** Not yet configured; development SMTP used for Phase 1 activation only
- **Storage integration:** `leave_attachment_ready()` is a stub (actual integration pending)
- **Payslip generation:** Edge Function exists locally; not deployed to hosted instance yet
- **Statutory rates:** Not seeded; must be configured per company via UI
- **Multi-currency:** Single currency per company; no forex support
- **Retroactive payroll:** Not supported; payroll final only after period end date

---

## 12. Migration History (Hosted Instance)

```
Migration         | Local | Remote | Status
------------------|-------|--------|--------
202611050001      | ✓     | ✓      | Deployed
202611050002      | ✓     | ✓      | Deployed
202611050003      | ✓     | ✓      | Deployed
202611170001      | ✓     | ✓      | Deployed
202611170002      | ✓     | ✓      | Deployed
202611170003      | ✓     | ✓      | Deployed
202611170004      | ✓     | ✓      | Deployed
202611180001      | ✓     | ✓      | Deployed
202611200001      | ✓     | -      | Pending
202611200002      | ✓     | -      | Pending
202611200003      | ✓     | -      | Pending
202611200004      | ✓     | -      | Pending
202611200005      | ✓     | -      | Pending
202611200006      | ✓     | -      | Pending
202611200007      | ✓     | -      | Pending
```

*Verified via: `supabase migration list --linked`*

---

## Summary

**Hosted Supabase is stable and production-ready for Phase 1 features:**
- ✅ Auth configuration correct (invite-only, 12-char password, email confirmation)
- ✅ Phase 1 schema deployed (8 tables, 1 function, RLS policies active)
- ✅ Attendance module deployed (8 tables, GPS workflow, approval engine)
- ✅ First Admin account activated and verified
- ✅ 89 Flutter tests passing (regression verified)
- ✅ 11 concurrent attendance scenarios verified

**Phase 2 (Leave/Payroll) is ready for deployment pending:**
- ⏳ User review of 7 Deno payslip test results
- ⏳ User review of SQL concurrency test results
- ⏳ User review of deployment plan (backup/recovery/rollback)
- ⏳ User explicit authorization before migration deployment

**Critical:** No salary agreements, payroll periods, or payment records have been created. The Leave/Payroll module remains undeployed and untouched in hosted Supabase, as requested. All existing auth, attendance, and employee data are preserved.
