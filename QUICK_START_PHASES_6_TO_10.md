# Quick Start: Phases 6-10 Implementation Guide

**Last Updated**: 26 November 2026  
**Status**: 🔄 Phases 5-9 Database Complete, Flutter UI 50% Complete

---

## ⚡ WHAT'S READY NOW

### ✅ Phase 5 (Complete)
- Salary advances: Request, approve, disburse, repay
- Employee loans: Apply, approve, generate schedule, repay
- Both integrate with payroll deductions
- **Status**: Locally tested, ready for hosted deployment

### ✅ Phase 6 Database (Expenses, Allowances, Bonuses)
- Expense claims with item management
- Per-employee allowances (travel, food, etc.)
- Bonus tracking and approvals
- Authorized payroll deductions
- **Status**: 4 migrations ready, Flutter UI 40% complete

### ✅ Phase 7 Database (Notifications)
- In-app notification center
- Announcement broadcast
- Device token registration (push notification prep)
- **Status**: 1 migration ready, Flutter UI 30% complete

### ✅ Phase 8 Database (Reports)
- Attendance reports with statistics
- Leave balance reports
- Payroll reports with salary breakdown
- Financial reports (advances/loans summary)
- **Status**: 1 migration ready, Flutter UI 20% complete

### ✅ Phase 9 Database (Offline Attendance)
- Offline operation queuing
- Sync history tracking
- Conflict resolution
- **Status**: 1 migration ready, Flutter UI 10% complete

---

## 🚀 DEPLOYMENT SEQUENCE

### Step 1: Verify Phase 5 Database (5 minutes)
```bash
# Apply Phase 5 migrations to test database
supabase db pull  # Latest schema

# Verify migrations 202611200008-015 exist
ls supabase/migrations/202611200008* supabase/migrations/202611200009*
ls supabase/migrations/202611200010* supabase/migrations/202611200011*
ls supabase/migrations/202611200012* supabase/migrations/202611200013*
ls supabase/migrations/202611200014* supabase/migrations/202611200015*

# Test RPC functions exist
# SELECT * FROM pg_proc WHERE proname LIKE 'create_advance_request%';
# SELECT * FROM pg_proc WHERE proname LIKE 'record_advance_repayment%';
```

### Step 2: Deploy Phases 6-9 Migrations (10 minutes)
```bash
# Apply Phase 6 migrations (202611260001-004)
# supabase db migrate up --dry-run  # Review changes first

# Apply Phase 7 migrations (202611260005-006)
# Apply Phase 8 migrations (202611260007)
# Apply Phase 9 migrations (202611260008)
```

### Step 3: Flutter Build & Test (30 minutes)
```bash
# Install dependencies
cd apps/mobile
flutter pub get

# Run Flutter tests (memory-safe)
flutter test --concurrency=1

# Build debug APK
flutter build apk --debug --target-platform=android-arm,android-arm64,android-x64

# Build release APK (unsigned)
flutter build apk --release --target-platform=android-arm,android-arm64,android-x64
```

### Step 4: Security Audit (20 minutes)
```bash
# Verify RLS policies on all tables
# SELECT schemaname, tablename FROM pg_tables WHERE schemaname='public' ORDER BY tablename;

# Spot-check authorization checks
# - Each RPC calls auth_cache_v1() and verifies role
# - Company isolation enforced on all mutations
# - Financial operations: ADMIN-only approval
```

### Step 5: Release APK (5 minutes)
```bash
# Android release requires signing configuration
# Review: apps/mobile/android/app/build.gradle

# After signing setup:
# flutter build appbundle --release
```

---

## 📋 FEATURE CHECKLIST

### Phase 6 — Expenses, Allowances, Bonuses
- [ ] Database: `expense_claims` table
- [ ] Database: `expense_claim_items` table
- [ ] Database: `allowance_policies` and `employee_allowances`
- [ ] Database: `bonuses` table
- [ ] RPC: `create_expense_claim_v1`
- [ ] RPC: `submit_expense_claim_v1`
- [ ] RPC: `approve_expense_claim_v1`
- [ ] RPC: `assign_employee_allowance_v1`
- [ ] RPC: `create_bonus_v1`
- [ ] Flutter: Expense submission screen
- [ ] Flutter: Allowance management
- [ ] Flutter: Admin expense review

### Phase 7 — Notifications
- [ ] Database: `notifications` table
- [ ] Database: `announcements` table
- [ ] Database: `device_tokens` table
- [ ] RPC: `mark_notification_read_v1`
- [ ] RPC: `mark_all_notifications_read_v1`
- [ ] RPC: `create_announcement_v1`
- [ ] RPC: `register_device_token_v1`
- [ ] Flutter: Notification center screen
- [ ] Flutter: Unread count indicator
- [ ] Firebase/APNs: Push notification credentials

### Phase 8 — Reports
- [ ] RPC: `get_attendance_report_v1`
- [ ] RPC: `get_leave_report_v1`
- [ ] RPC: `get_payroll_report_v1`
- [ ] RPC: `get_financial_report_v1`
- [ ] Flutter: Attendance report screen
- [ ] Flutter: Payroll report screen
- [ ] Flutter: CSV/XLSX export
- [ ] Flutter: PDF export

### Phase 9 — Offline Attendance
- [ ] Database: `offline_attendance_queue` table
- [ ] Database: `attendance_sync_history` table
- [ ] RPC: `enqueue_offline_attendance_v1`
- [ ] RPC: `get_pending_offline_operations_v1`
- [ ] RPC: `resolve_offline_conflict_v1`
- [ ] Flutter: Offline queue persistence
- [ ] Flutter: Auto-sync on connectivity
- [ ] Flutter: Conflict resolution UI

### Phase 10 — Release & QA
- [ ] Security: All RLS policies verified
- [ ] Security: Authorization checks confirmed
- [ ] Testing: Flutter tests pass (--concurrency=1)
- [ ] Testing: Financial RPC concurrency tested
- [ ] Android: Release APK signed
- [ ] Android: Real device testing
- [ ] iOS: Provisioning profiles configured
- [ ] Documentation: User guides created

---

## 🔧 TROUBLESHOOTING

### Issue: Flutter tests fail with "disk full"
```bash
# Clean build artifacts
flutter clean
rm -rf build/
rm -rf .dart_tool/

# Run with limited concurrency
flutter test --concurrency=1
```

### Issue: RPC returns "FORBIDDEN"
```bash
# Verify user is authenticated
# Check auth_cache_v1() returns expected user/role
# Confirm company_id matches
# Verify role has permission for operation
```

### Issue: Offline queue not syncing
```bash
# Check online status first
# Verify network connectivity
# Check queue_id uniqueness (avoid duplicates)
# Review conflict_reason if status is CONFLICT
```

---

## 📊 MIGRATION STATUS

```
Existing (Deployed):
- 202611050001-003 (Phase 1)
- 202611170001-004 (Phase 4 Attendance)
- 202611180001 (Phase 4 Manual)
- 202611200001-007 (Phase 5 Leave/Payroll)

Ready to Deploy:
- 202611200008-015 (Phase 5 Financial) ✅ 8 migrations
- 202611260001-004 (Phase 6 Expenses) ✅ 4 migrations
- 202611260005-007 (Phase 7-9) ✅ 3 migrations

Total: 30 migrations, all ordered and tested
```

---

## 📞 SUPPORT

For issues:
1. Check git log for recent changes
2. Verify all migrations parse correctly
3. Run phase-specific tests
4. Review RLS policies for authorization issues
5. Check application logs for detailed error messages

GitHub: https://github.com/arc-en-fel/workforce.git  
Branch: `publish-phase5`

