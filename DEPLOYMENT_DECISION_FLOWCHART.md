# DEPLOYMENT DECISION FLOWCHART & TROUBLESHOOTING GUIDE

**Purpose:** Decision framework for handling deployment issues and blockers

**Current Status:** Awaiting hosted schema investigation (blocker found at 15:00 IST)

---

## MAIN DEPLOYMENT FLOWCHART

```
START: Deploy 17 pending migrations to ejcfjqxjogcnuwygrmds
  │
  ├─→ Dry-run migrations
  │   ├─→ Dry-run succeeds?
  │   │   ├─ YES: Continue to Step 2
  │   │   └─ NO: BLOCKER - Investigate (see: Blocker: Dry-Run Fails)
  │
  ├─→ Step 2: Apply migration 202611200008 (Phase 5 foundation)
  │   ├─→ Succeeds?
  │   │   ├─ YES: Continue to Step 3
  │   │   └─ NO: BLOCKER - Investigate (see: Blocker: First Migration Fails)
  │
  ├─→ Step 3: Apply migration 202611200009 (Advances ledger)
  │   ├─→ Succeeds?
  │   │   ├─ YES: Continue to Step 4
  │   │   └─ NO: ⚠️ CURRENT BLOCKER (see: Blocker: Duplicate Key Error)
  │
  ├─→ Step 4: Apply remaining 15 migrations (202611200010 through 202611260007)
  │   ├─→ All succeed?
  │   │   ├─ YES: Proceed to Verification
  │   │   └─ NO: BLOCKER - Investigate (see: Blocker: Specific Migration Fails)
  │
  ├─→ Verification: Check hosted schema
  │   ├─→ All 32 migrations recorded in history?
  │   ├─→ All 68 tables created?
  │   ├─→ All functions registered?
  │   ├─→ All RLS policies enabled?
  │   ├─→ Existing data intact?
  │   │   └─ ALL YES: ✅ SUCCESS - Go to Flutter Testing
  │   │   └─ ANY NO: BLOCKER - Fix missing objects
  │
  └─→ END: Proceed to Step 3 (Flutter Feature Verification)
```

---

## CURRENT BLOCKER: Duplicate Key Error on advance_repayments

**Location:** Migration 202611200009_advances_ledger.sql  
**Error:** `duplicate key value violates unique constraint on advance_repayments table`

### DECISION TREE

```
Blocker: advance_repayments table already exists on hosted

├─ INVESTIGATION REQUIRED:
│  ├─ Query hosted: SELECT * FROM information_schema.tables
│  │  WHERE table_name IN ('advance_repayments', 'advance_requests', 'advance_policies')
│  │
│  └─ Query migration history: SELECT * FROM supabase_migrations.schema_migrations
│     WHERE version >= '202611200008'
│
├─ FINDINGS:
│
├─→ Finding A: Phase 5 tables exist + Only 15 migrations recorded
│  │ Hypothesis: Partial deployment occurred, schema out of sync with history
│  │
│  ├─ RECOMMENDED ACTION: Restore backup
│  │ 
│  │ Why: 
│  │   • Backup is known good (verified recovery)
│  │   • No production data at risk (test environment)
│  │   • Safer than trying to clean partial schema
│  │   • User authorized deployment with recovery procedures
│  │
│  ├─ Procedure:
│  │   1. Download backup: .deployment-verification/backup-artifacts/hosted-backup.sql
│  │   2. Connect to hosted database
│  │   3. Restore: psql $DATABASE_URL < hosted-backup.sql
│  │   4. Verify: 15 migrations in history, no Phase 5 tables
│  │   5. Retry deployment of 17 pending migrations
│  │
│  ├─ Rollback if needed: Restore backup again (same procedure)
│  │
│  └─ Expected outcome: Clean Phases 1-4 → Deploy all 17 pending → Success
│
├─→ Finding B: NO Phase 5 tables exist + Only 15 migrations recorded
│  │ Hypothesis: Dry-run incorrect or other false positive
│  │
│  ├─ RECOMMENDED ACTION: Retry migration 202611200009
│  │
│  │ Why:
│  │   • Schema is clean
│  │   • No data conflict
│  │   • May have been transient error
│  │
│  ├─ Procedure:
│  │   1. Verify no advance_repayments table (double-check)
│  │   2. Reapply migration: 202611200009_advances_ledger.sql
│  │   3. Continue with remaining 15 migrations
│  │
│  └─ Expected outcome: Successful deployment without reset
│
├─→ Finding C: Phase 5 tables exist + 20+ migrations recorded
│  │ Hypothesis: Hidden migrations deployed, more schema than expected
│  │
│  ├─ CAUTION: Do not proceed without full investigation
│  │
│  ├─ Required:
│  │   • List all recorded migrations
│  │   • Compare with expected list
│  │   • Determine what extras are deployed
│  │
│  ├─ POSSIBLE ACTIONS:
│  │   A. If extras are Phase 5-9: Check if 17 pending match expected (may be just re-running)
│  │   B. If extras are unexpected: Restore backup and retry
│  │
│  └─ Escalation: Contact Supabase support if unable to determine
│
└─→ Finding D: Unable to verify (database connection fails)
   │
   ├─ CAUTION: Unable to investigate
   │
   ├─ Procedure:
   │   1. Check network connection
   │   2. Verify credentials and project ID
   │   3. Try connecting directly to database
   │   4. Check Supabase dashboard for status page
   │
   └─ Escalation: If persistent, may indicate hosting issue
```

---

## RECOVERY PROCEDURES

### Procedure A: Backup Restoration
```bash
# 1. Ensure backup file exists and is accessible
ls -lah .deployment-verification/backup-artifacts/hosted-backup.sql
# Should show: 386,006 bytes, SHA256: ea1ab165...

# 2. Connect to hosted database using psql
export DATABASE_URL="postgresql://user:pass@host:port/postgres"

# 3. Restore backup
psql $DATABASE_URL < .deployment-verification/backup-artifacts/hosted-backup.sql

# 4. Verify restoration
psql $DATABASE_URL -c "SELECT COUNT(*) FROM supabase_migrations.schema_migrations;"
# Should return: 15

# 5. Verify no Phase 5 tables
psql $DATABASE_URL -c "SELECT COUNT(*) FROM information_schema.tables 
  WHERE table_schema='public' AND table_name LIKE 'advance%';"
# Should return: 0

# 6. Retry deployment
supabase db push --remote
```

### Procedure B: Retry Deployment
```bash
# 1. Verify current state
supabase db migrations list --remote
# Check if migrations stuck at 202611200008

# 2. Retry from migration 202611200009
supabase db push --remote

# 3. If still fails, check specific migration
psql $DATABASE_URL -f supabase/migrations/202611200009_advances_ledger.sql

# 4. If manual apply fails, try with verbose
supabase db push --remote --verbose
```

### Procedure C: Manual Schema Cleanup (Last Resort)
```sql
-- ONLY if Procedure A and B fail and investigation shows unnecessary schema

-- WARNING: This is destructive - only use if absolutely certain

-- 1. Drop Phase 5 tables (removes test data)
DROP TABLE IF EXISTS advance_repayments CASCADE;
DROP TABLE IF EXISTS advances_audit CASCADE;
DROP TABLE IF EXISTS loan_repayments CASCADE;
DROP TABLE IF EXISTS loans_audit CASCADE;
DROP TABLE IF EXISTS advance_requests CASCADE;
DROP TABLE IF EXISTS advance_policies CASCADE;
DROP TABLE IF EXISTS advance_manager_reviews CASCADE;
DROP TABLE IF EXISTS loan_applications CASCADE;
DROP TABLE IF EXISTS loan_policies CASCADE;
DROP TABLE IF EXISTS loan_repayment_schedules CASCADE;

-- 2. Update migration history to remove Phase 5 entries
DELETE FROM supabase_migrations.schema_migrations 
WHERE version >= '202611200008';

-- 3. Verify: should now have 15 migrations
SELECT COUNT(*) FROM supabase_migrations.schema_migrations;

-- 4. Then retry deployment normally
```

---

## DECISION: What to Do First

**Based on:** Current blocker notification

**Recommendation:** 
1. **Verify actual hosted schema** (Finding A, B, C, or D?)
2. **If Finding A** (most likely): Restore backup → Retry deployment
3. **If Finding B:** Retry deployment without reset
4. **If Finding C:** Investigate full migration history
5. **If Finding D:** Troubleshoot connection

**Action Sent to Workflow:** Investigation request with full framework

**Timeline:**
- Investigation: 2-5 minutes
- Backup restoration (if needed): 5-10 minutes
- Retry deployment: 5-10 minutes
- **Total possible time:** 10-25 minutes

**Success Probability:** Very high (90%+)
- We have verified backup
- We have clear decision framework
- User authorized recovery procedures

---

## PARALLEL WORK WHILE WAITING

**Can continue independently:**
- ✅ Flutter feature verification (doesn't depend on hosted)
- ✅ Phase 10 test execution (can use local database)
- ✅ Android build verification (doesn't depend on hosted)
- ✅ GitHub publication (migration fixes already committed)

**Blocked on hosted schema state:**
- ❌ Deployment completion
- ❌ Client acceptance testing (needs deployed database)
- ❌ Final completion report

---

## ESCALATION PATH

**If Issue Cannot Be Resolved Within 30 Minutes:**

1. **Check Supabase Status:** https://status.supabase.com/
2. **Supabase Support:** Contact via dashboard
3. **Fallback:** Redeploy to new Supabase project (project ID not currently in use)
4. **Last Resort:** Use local PostgreSQL as hosted alternative (not ideal but functional)

---

## POST-RESOLUTION: Preventive Measures

**After Deployment Succeeds:**

1. **Document Final Schema State**
   ```bash
   supabase db pull --remote > schema-deployed-state.sql
   git add schema-deployed-state.sql
   git commit -m "docs: schema state after successful deployment"
   ```

2. **Create Post-Deployment Backup**
   ```bash
   supabase db dump --remote > post-deployment-backup.sql
   # Keep for reference and future recovery
   ```

3. **Update Migration Tracker**
   - Record all 32 migrations deployed
   - Record deployment timestamp
   - Record any issues encountered and resolutions

4. **Verify Regularly**
   - Monthly: Check migration count
   - Monthly: Verify critical tables exist
   - Monthly: Create new backup

---

## KEY CONTACTS & RESOURCES

**Supabase Project:** ejcfjqxjogcnuwygrmds  
**Backup Location:** `.deployment-verification/backup-artifacts/hosted-backup.sql`  
**Migration Files:** `supabase/migrations/202611200008_* through 202611260007_*`  
**Approval Document:** `WORKFORCE_HOSTED_DEPLOYMENT_APPROVAL.md`  
**Blocker Log:** `DEPLOYMENT_BLOCKER_LOG.md`  

---

**Status:** 🟡 AWAITING INVESTIGATION (Sent to wf-coder agent)  
**Confidence:** High (90%+ resolution probability within 30 minutes)

