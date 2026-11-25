# Workforce Application - Deployment Guide
**Version**: 1.0.0  
**Date**: November 26, 2026

---

## 📋 Table of Contents

1. [Prerequisites](#prerequisites)
2. [Pre-Deployment Checklist](#pre-deployment-checklist)
3. [Database Migration Steps](#database-migration-steps)
4. [Environment Configuration](#environment-configuration)
5. [Build & Signing Process](#build--signing-process)
6. [Google Play Store Submission](#google-play-store-submission)
7. [Rollback Procedures](#rollback-procedures)
8. [Monitoring & Troubleshooting](#monitoring--troubleshooting)

---

## 🔧 Prerequisites

### Supabase Project Setup
- [ ] Supabase project created (project ID: `ejcfjqxjogcnuwygrmds`)
- [ ] PostgreSQL database initialized
- [ ] Authentication configured (email/password)
- [ ] Storage bucket created for receipts
- [ ] Edge Functions enabled
- [ ] Database backups configured

### Android/Google Play Setup
- [ ] Google Play Developer account created
- [ ] Developer signing certificate prepared
- [ ] Keystore file backed up securely
- [ ] Google Play Console project configured

### Development Environment
- [ ] Flutter 3.44.8+ installed
- [ ] Android SDK 34+ installed
- [ ] Git repository cloned and configured
- [ ] All dependencies installed (`flutter pub get`)

### Team Access
- [ ] Supabase project admin access
- [ ] Google Play Console access
- [ ] GitHub repository access
- [ ] Environment variables configured securely

---

## ✅ Pre-Deployment Checklist

### Code Quality
- [ ] All 210 tests passing (`flutter test test/`)
- [ ] No critical lint warnings (`flutter analyze`)
- [ ] Code review completed
- [ ] Security audit passed

### Database Readiness
- [ ] 15 migrations created and tested locally
- [ ] RLS policies reviewed and enabled
- [ ] Foreign key constraints verified
- [ ] Backup plan documented
- [ ] Rollback script prepared

### Application Readiness
- [ ] Release APK built and tested (55.5 MB)
- [ ] ARM64 and ARMv7 architecture verified
- [ ] Min SDK version: 29 (Android 10)
- [ ] Target SDK version: 34 (Android 14)
- [ ] No hardcoded secrets in code

### Documentation
- [ ] Release Notes completed
- [ ] User Guides completed
- [ ] Deployment Guide completed
- [ ] Troubleshooting guide included

### Backup & Recovery
- [ ] Database backup created
- [ ] Configuration backups saved
- [ ] Rollback procedures tested
- [ ] Recovery time objective (RTO) documented

---

## 🗄️ Database Migration Steps

### Step 1: Pre-Migration Verification

```bash
# 1. Connect to Supabase hosted database
# Use Supabase dashboard: SQL Editor

# 2. Verify current migration status
SELECT name, executed_at FROM supabase_migrations 
ORDER BY executed_at DESC LIMIT 5;

# 3. Backup database (via Supabase dashboard)
# Settings → Backups → Create manual backup
```

### Step 2: Apply Phase 5 Migrations (8 total)

```sql
-- Migration 202611200008: Advance requests and policies
-- Location: supabase/migrations/202611200008_advance_requests.sql
-- Status: Ready to apply
-- Risk: LOW

-- Migration 202611200009: Advance repayments ledger
-- Location: supabase/migrations/202611200009_advance_repayments.sql
-- Status: Ready to apply
-- Risk: LOW

-- ... (continue for all 8 Phase 5 migrations)
```

**Deployment Command**:
```bash
cd supabase
supabase db push --dry-run  # Test run first
supabase db push             # Apply to hosted database
```

**Verification**:
```bash
# 1. Verify all migrations applied
supabase db push --status

# 2. Test RPC functions
SELECT * FROM pf_request_advance(
  p_company_id => 'company_1',
  p_employee_id => 'emp_1',
  p_amount => 5000.00,
  p_reason => 'Test'
);

# 3. Check RLS policies
SELECT * FROM pg_policies 
WHERE schemaname = 'public' 
AND tablename LIKE 'advance%';
```

### Step 3: Apply Phase 6 Migrations (4 total)

```bash
# Same process as Phase 5
# 4 migrations for expenses, allowances, bonuses
supabase db push --dry-run
supabase db push
```

### Step 4: Apply Phase 7-9 Migrations (3 total)

```bash
# Notifications, announcements, and offline queue
supabase db push --dry-run
supabase db push
```

### Step 5: Post-Migration Validation

```sql
-- Verify all tables created
SELECT tablename FROM pg_tables 
WHERE schemaname = 'public' 
ORDER BY tablename;

-- Expected tables (15+):
-- advance_requests, advance_repayments, loan_applications
-- loan_repayments, expense_claims, allowances, bonuses
-- notifications, announcements, offline_queue, etc.

-- Verify RLS enabled on all tables
SELECT tablename, row_security 
FROM pg_tables 
WHERE schemaname = 'public' 
AND row_security = true;

-- Should show all financial/personal tables with RLS enabled
```

---

## ⚙️ Environment Configuration

### Flutter Configuration File

**Location**: `apps/mobile/config/production.json`

```json
{
  "supabaseUrl": "https://ejcfjqxjogcnuwygrmds.supabase.co",
  "supabaseAnonKey": "YOUR_ANON_KEY",
  "appName": "Workforce",
  "minSdkVersion": 29,
  "targetSdkVersion": 34,
  "logLevel": "warning",
  "analyticsEnabled": true,
  "crashReportingEnabled": true
}
```

### Environment Variables

**For Build Machine**:
```bash
# .env.production
SUPABASE_URL=https://ejcfjqxjogcnuwygrmds.supabase.co
SUPABASE_ANON_KEY=your_public_key_here
PLAY_STORE_JSON_KEY=path/to/service_account.json
KEYSTORE_PATH=/secure/path/to/keystore.jks
KEYSTORE_PASSWORD=your_secure_password
KEYSTORE_ALIAS=your_key_alias
KEYSTORE_ALIAS_PASSWORD=your_key_password
```

### Supabase Configuration

**Enable Row-Level Security**:
```bash
# Via Supabase Dashboard:
# 1. Navigate to: Database → Authentication → Policies
# 2. Enable RLS for all tables (should be pre-configured)
# 3. Verify policies in place for each table
```

**Configure Storage**:
```bash
# 1. Create bucket for receipts
# Bucket name: expense_receipts
# Public: false (private)
# File size limit: 50 MB

# 2. Configure retention policy
# Auto-delete after: 90 days
```

### Secrets Management

**Generate Supabase Secrets**:
1. Go to Supabase Dashboard → Settings → API
2. Copy Anon Key (public, safe for client)
3. Copy Service Role Key (server-only, never expose)
4. Store securely in secrets manager (AWS Secrets Manager, etc.)

**Never commit secrets to repository**:
```bash
# .gitignore
config/production.json
.env.production
*.jks
*.keystore
```

---

## 🔨 Build & Signing Process

### Step 1: Create Signing Certificate

```bash
# Generate keystore (one-time)
keytool -genkey -v -keystore ~/app-signing.jks \
  -keyalg RSA -keysize 2048 -validity 10950 \
  -alias app_key

# Save securely:
# - Keystore file: Encrypted backup
# - Password: Secure password manager
# - Alias password: Secure password manager
```

### Step 2: Build Release APK

```bash
cd apps/mobile

# Clean build directory
flutter clean

# Get dependencies
flutter pub get

# Build release APK
flutter build apk --release

# Output: build/app/outputs/flutter-apk/app-release.apk
# Size: ~55.5 MB
```

### Step 3: Build Release AAB (for Play Store)

```bash
# Build Android App Bundle
flutter build appbundle --release

# Output: build/app/outputs/bundle/release/app-release.aab
```

### Step 4: Verify Build Artifacts

```bash
# Check APK signature
jarsigner -verify -verbose build/app/outputs/flutter-apk/app-release.apk

# Check architectures in APK
# Should include: arm64-v8a, armeabi-v7a, x86_64
```

---

## 📱 Google Play Store Submission

### Step 1: Create Play Store Listing

1. Log in to Google Play Console
2. Create new app: "Workforce"
3. Configure:
   - Default language: English
   - App type: Business
   - Category: Business
   - Target audience: 18+

### Step 2: Prepare Store Listing

- **App Title**: Workforce
- **Short Description**: "Complete HR and attendance management system"
- **Full Description**: (See Release Notes)
- **Screenshots**: 5-8 screenshots (1080x1920)
- **Feature Graphic**: 1024x500 (banner image)
- **Icon**: 512x512 (high-res)
- **Privacy Policy**: Link to privacy policy
- **Contact Email**: support@workforce.app

### Step 3: Configure Release

1. Navigate to: Release Management → Production
2. Upload AAB file (app-release.aab)
3. Add Release Notes:
   ```
   Version 1.0.0 - Initial Release
   
   Features:
   - Employee attendance tracking with GPS
   - Leave management system
   - Salary advances and employee loans
   - Expense claim management
   - Payroll management
   - Real-time notifications
   - Comprehensive reports and analytics
   ```

### Step 4: Configure App Signing

1. Settings → App signing
2. Use Google Play App Signing (recommended):
   - Upload signing certificate
   - Google manages production signing
3. Keep backup certificate secure

### Step 5: Content Rating

1. Complete content rating questionnaire
2. Typical categories:
   - Financial Information: Yes (payroll)
   - Personal Information: Yes (employee data)
   - Sensitive Information: Yes (salary data)

### Step 6: Pricing & Distribution

1. Pricing: Free
2. Available countries: Select all relevant markets
3. Content rating: Mature 12+

### Step 7: Review & Submit

1. Review all details
2. Run final checks:
   - [ ] APK/AAB uploaded
   - [ ] Screenshots uploaded
   - [ ] Privacy policy linked
   - [ ] Contact info provided
   - [ ] Content rating submitted
3. Submit for review

**Review Timeline**: 2-24 hours typically

---

## 🔄 Rollback Procedures

### Emergency Rollback (< 15 minutes)

**If Critical Issue Found**:

1. **Immediate Actions**:
   ```bash
   # 1. Remove from Play Store immediately
   # Play Console → Release management → Production → Manage rollout
   # Set rollout to 0%
   
   # 2. Notify all users
   # Send notification: "Service update underway, please update soon"
   
   # 3. Revert to previous version
   # Play Console → Release management → Previous release → Promote
   ```

2. **Database Rollback**:
   ```bash
   # Connect to Supabase
   supabase db pull  # Restore from backup
   
   # Or via dashboard:
   # Settings → Backups → Restore from manual backup
   ```

3. **Communication**:
   - Notify stakeholders immediately
   - Post status update on company portal
   - Follow incident protocol

### Standard Rollback (Planned)

1. **Analyze Issue**:
   - Review error logs
   - Identify root cause
   - Plan fix

2. **Fix & Test**:
   - Apply fix locally
   - Run full test suite
   - Test on staging
   - Code review

3. **Re-deploy**:
   - Build new version
   - Deploy to Play Store
   - Monitor for 24 hours

---

## 📊 Monitoring & Troubleshooting

### Application Monitoring

**Key Metrics to Track**:
- Crash rate: < 0.1%
- Average session duration
- DAU (Daily Active Users)
- Feature usage
- Error rates by endpoint

**Supabase Monitoring**:
1. Dashboard → Logs
2. Check for:
   - Database errors
   - RPC execution failures
   - Auth failures
   - Storage errors

### Common Issues & Solutions

#### Issue: APK Won't Install
```
Error: "app not installed"
Solution:
1. Check min SDK version (29+)
2. Verify device has enough storage
3. Clear cache: Settings → Apps → Clear Cache
4. Reinstall APK
```

#### Issue: Login Fails
```
Error: "Authentication failed"
Solution:
1. Verify Supabase URL in config
2. Check network connectivity
3. Verify auth credentials
4. Check RLS policies on auth table
```

#### Issue: Offline Sync Not Working
```
Error: "Sync failed permanently"
Solution:
1. Check connectivity
2. Verify pending queue size
3. Clear failed operations
4. Restart app
```

#### Issue: Slow Reports
```
Error: "Report generation timeout"
Solution:
1. Add database indexes
2. Optimize query performance
3. Reduce date range
4. Run during off-peak hours
```

### Recovery Procedures

**Complete System Recovery**:

1. **Stop all operations**:
   ```bash
   # Disable app in Play Console
   # Notify all users
   ```

2. **Restore database**:
   ```bash
   # Supabase Dashboard → Settings → Backups
   # Select latest backup
   # Click "Restore"
   # Wait for confirmation
   ```

3. **Verify data**:
   ```sql
   -- Check data integrity
   SELECT COUNT(*) FROM employees;
   SELECT COUNT(*) FROM advance_requests;
   SELECT COUNT(*) FROM notifications;
   -- Verify counts match expectations
   ```

4. **Restart services**:
   ```bash
   # Restart Edge Functions
   # Restart authentication
   # Verify API connectivity
   ```

5. **Re-enable application**:
   ```bash
   # Play Console → Settings → App availability
   # Set back to "Available to users"
   ```

---

## 🔐 Security Checklist

- [ ] Database encryption enabled
- [ ] RLS policies enabled on all tables
- [ ] API keys rotated (if compromised)
- [ ] Secrets stored in secure vault
- [ ] HTTPS only (all connections)
- [ ] Audit logs enabled
- [ ] Backup encryption verified
- [ ] Admin access restricted
- [ ] API rate limiting configured
- [ ] CORS properly configured

---

## 📞 Support Contacts

- **Tech Lead**: [Contact Info]
- **DBA**: [Contact Info]
- **Google Play Liaison**: [Contact Info]
- **On-call Support**: [Phone/Slack]

---

## 📝 Deployment Sign-Off

**Deployment Completed By**: ________________  
**Date**: ________________  
**Time**: ________________  
**All Tests Passing**: [ ] Yes [ ] No  
**Database Migration Verified**: [ ] Yes [ ] No  
**Production Configuration Verified**: [ ] Yes [ ] No  
**Rollback Plan Reviewed**: [ ] Yes [ ] No  
**Monitoring Set Up**: [ ] Yes [ ] No  

**Approval**: ________________  
**Approver Name**: ________________  
**Date**: ________________  

---

**Last Updated**: November 26, 2026  
**Status**: Ready for Deployment
