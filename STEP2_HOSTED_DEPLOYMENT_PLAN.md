# STEP 2 - HOSTED SUPABASE DEPLOYMENT PLAN

**Status:** READY FOR EXECUTION  
**Authorization:** ✅ APPROVED by user  
**Blockers:** ✅ ALL RESOLVED (see STEP1_BLOCKERS_RESOLUTION.md)

---

## Deployment Details

### Target Environment
- **Project:** ejcfjqxjogcnuwygrmds
- **Region:** Oceania (Sydney)
- **URL:** https://ejcfjqxjogcnuwygrmds.supabase.co
- **Database:** PostgreSQL 17
- **Current State:** 15 migrations deployed (Phase 1-4 complete)

### Migrations to Deploy (17 total)

**Deployment Order** (must follow exactly):

#### Phase 5: Advances & Loans (8 migrations)
1. `202611200008_advances_foundation.sql`
2. `202611200009_advances_ledger.sql`
3. `202611200010_loans_foundation.sql`
4. `202611200011_loans_ledger.sql`
5. `202611200012_payroll_advances_loans_integration.sql`
6. `202611200013_advances_commands.sql`
7. `202611200014_loans_commands.sql`
8. `202611200015_phase5_fixes.sql`

#### Phase 6: Expenses & Allowances (4 migrations)
9. `202611260001_phase6_expenses_foundation.sql`
10. `202611260002_phase6_allowances_bonuses.sql`
11. `202611260003_phase6_commands.sql`
12. `202611260004_phase6_payroll_integration.sql`

#### Phase 7: Notifications (2 migrations)
13. `202611260006_phase7_notifications.sql`
14. `202611260008_phase7_notification_triggers.sql`

#### Phase 8: Reports (2 migrations)
15. `202611260005_phase8_reports_foundation.sql`
16. `202611260009_phase8_reports_complete.sql`

#### Phase 9: Offline Attendance (1 migration)
17. `202611260007_phase9_offline_attendance.sql`

---

## Pre-Deployment Verification Checklist

### Project Verification
- [ ] Confirm linked project: `ejcfjqxjogcnuwygrmds`
- [ ] Verify Supabase CLI version: 3.2.0 (or later)
- [ ] Run: `supabase projects list --linked`
- [ ] Verify authentication tokens are current

### Migration Verification
- [ ] List local migrations: `ls supabase/migrations/202611200008_* ... 202611260007_*`
- [ ] Verify all 17 migration files exist locally
- [ ] Verify all migrations contain SQL (not placeholders)
- [ ] Verify migration fixes are committed (commit 2d29878)

### Schema Verification
- [ ] Query hosted `supabase_migrations.schema_migrations` table
- [ ] Verify last deployed: `202611200007_payroll_payments_queries.sql`
- [ ] Confirm 15 migrations currently deployed
- [ ] Verify no gaps in migration sequence

### Data Verification
- [ ] Backup verified and fresh (`.deployment-verification/backup-artifacts/hosted-backup.sql`)
- [ ] SHA256 matches: EA1AB165B3495C49CE9405822A8BE33284275BFA20205FFBB8A1D1165DB0165F
- [ ] Existing data confirmed intact:
  - 1 company
  - 4 employees
  - 3 company_memberships
  - 2 manager_assignments
  - 4 attendance_records
  - 31 audit_events

---

## Deployment Steps

### Step 1: Pre-Deployment Verification
```bash
# Verify linked project
supabase projects list --linked

# Check current migrations
supabase db pull --remote

# List applied migrations
supabase db migrations list --remote
```

### Step 2: Migration Dry Run (Recommended)
```bash
# Plan migrations without applying
supabase db push --remote --dry-run
```

### Step 3: Apply Migrations
```bash
# Option A: Push all pending migrations
supabase db push --remote

# Option B: Apply manually in order (if needed)
psql $DATABASE_URL < supabase/migrations/202611200008_advances_foundation.sql
psql $DATABASE_URL < supabase/migrations/202611200009_advances_ledger.sql
# ... continue through 202611260007
```

### Step 4: Post-Deployment Verification
```bash
# Verify new migrations deployed
supabase db migrations list --remote

# Verify schema
supabase db pull --remote

# Check row counts
psql $DATABASE_URL -c "SELECT COUNT(*) FROM advance_requests;"
psql $DATABASE_URL -c "SELECT COUNT(*) FROM expense_claims;"
psql $DATABASE_URL -c "SELECT COUNT(*) FROM notifications;"

# Verify RLS policies
psql $DATABASE_URL -c "SELECT * FROM pg_policies WHERE schemaname='public' LIMIT 10;"
```

---

## Safety Precautions

### Mandatory Checks BEFORE Deployment
- ✅ Backup created and verified
- ✅ All migrations fixed and tested in isolated environment
- ✅ All 17 migrations are additive (no destructive operations)
- ✅ No breaking changes detected
- ✅ Foreign key constraints verified
- ✅ RLS policies verified
- ✅ Data preservation confirmed

### During Deployment
- **DO:** Monitor migration execution logs
- **DO:** Check for unexpected errors or warnings
- **DO:** Verify each phase completes successfully
- **DO NOT:** Reset the database
- **DO NOT:** Delete production records
- **DO NOT:** Modify employee financial data
- **DO NOT:** Execute migrations out of order
- **DO NOT:** Mix manual and CLI approaches

### If Deployment Fails
1. **Stop immediately** - Do not continue applying migrations
2. **Check logs** - Review Supabase dashboard and CLI output
3. **Identify issue** - Document error message and affected migration
4. **Restore backup** - If critical failure:
   ```bash
   supabase db reset --remote
   psql $DATABASE_URL < .deployment-verification/backup-artifacts/hosted-backup.sql
   ```
5. **Report** - Document failure details for investigation
6. **Reapply** - After fix is applied to migration file

---

## Success Criteria

### Deployment Success Indicators
- ✅ All 17 migrations applied without errors
- ✅ Hosted migration count increases from 15 to 32
- ✅ All new tables created (68 total tables in hosted)
- ✅ All RLS policies enabled
- ✅ All triggers created
- ✅ All functions registered
- ✅ No data loss in existing tables
- ✅ Foreign key constraints intact

### Schema Verification After Deployment
```sql
-- Verify new tables
SELECT COUNT(*) FROM information_schema.tables 
WHERE table_schema = 'public';
-- Expected: 68 total

-- Verify Phase 5 tables
SELECT table_name FROM information_schema.tables 
WHERE table_schema = 'public' 
AND table_name IN ('advance_requests', 'loan_applications', 'advance_repayments', 'loan_repayments');

-- Verify Phase 6 tables
SELECT table_name FROM information_schema.tables 
WHERE table_schema = 'public' 
AND table_name IN ('expense_claims', 'allowance_policies', 'bonuses', 'authorized_deductions');

-- Verify Phase 7 tables
SELECT table_name FROM information_schema.tables 
WHERE table_schema = 'public' 
AND table_name IN ('notifications', 'announcements', 'device_tokens');

-- Verify existing data intact
SELECT COUNT(*) FROM companies;  -- Expected: 1
SELECT COUNT(*) FROM employees;  -- Expected: 4
SELECT COUNT(*) FROM audit_events;  -- Expected: 31
```

---

## Rollback Plan

### If Critical Issue Discovered
1. **Identify problem** - Check deployment logs
2. **Assess impact** - Determine scope of issue
3. **Execute rollback** - Restore from backup
   ```bash
   # Option 1: Full reset
   supabase db reset --remote
   
   # Option 2: Restore backup
   psql $DATABASE_URL < .deployment-verification/backup-artifacts/hosted-backup.sql
   ```
4. **Verify restoration** - Check data integrity
5. **Reapply migrations** - After issue is fixed

### Estimated Rollback Time
- **Identification:** 5-10 minutes
- **Restoration:** 5-10 minutes
- **Verification:** 5 minutes
- **Total:** 15-25 minutes

### Partial Rollback
If only some migrations fail:
1. Identify which migrations succeeded
2. Drop objects created by failed migration
3. Fix migration file
4. Reapply corrected migration

---

## Deployment Monitoring Checklist

During deployment, monitor:

- [ ] CLI output - Watch for errors or warnings
- [ ] Supabase dashboard - Check for running queries
- [ ] Database logs - Monitor for unexpected issues
- [ ] Network - Ensure stable connection
- [ ] Timing - Each migration should complete in seconds

After each phase:
- [ ] Phase 5: 8 migrations complete, advance/loan tables created
- [ ] Phase 6: 4 migrations complete, expense/allowance tables created
- [ ] Phase 7: 2 migrations complete, notification tables created
- [ ] Phase 8: 2 migrations complete, report functions created
- [ ] Phase 9: 1 migration complete, offline tables created

---

## Expected Deployment Timeline

| Phase | Migrations | Expected Time |
|-------|-----------|----------------|
| Phase 5 | 8 | 2-3 minutes |
| Phase 6 | 4 | 1-2 minutes |
| Phase 7 | 2 | 30 seconds |
| Phase 8 | 2 | 1-2 minutes |
| Phase 9 | 1 | 10 seconds |
| **Total** | **17** | **5-8 minutes** |

---

## Post-Deployment Tasks

After successful deployment:

1. **Verify schema** - Run all verification SQLs above
2. **Test critical RPCs** - Execute:
   - `submit_advance_request()`
   - `submit_loan_application()`
   - `submit_expense_claim()`
   - `create_announcement_v1()`
3. **Test notifications** - Verify notification triggers fire
4. **Test reports** - Execute report generation functions
5. **Document** - Update TASKS.md with deployment completion
6. **Proceed** - Move to STEP 3 (Flutter feature testing)

---

## Connection Details (If Manual Deployment Needed)

Environment variables required:
```bash
DATABASE_URL="postgres://user:password@db.ejcfjqxjogcnuwygrmds.supabase.co:5432/postgres"
SUPABASE_URL="https://ejcfjqxjogcnuwygrmds.supabase.co"
SUPABASE_KEY="your_anon_key"
```

---

## Next Steps

1. ✅ All blockers resolved (STEP 1 complete)
2. ⏳ Execute deployment (STEP 2 - this document)
3. ⏳ Complete Flutter features (STEP 3)
4. ⏳ Run all tests (STEP 4)
5. ⏳ Build Android artifacts (STEP 5)
6. ⏳ Prepare iOS (STEP 6)
7. ⏳ Push to GitHub (STEP 7)
8. ⏳ Create deliverables (STEP 8)

**Ready to proceed: YES** ✅

