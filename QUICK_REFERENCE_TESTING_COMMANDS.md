# Quick Reference: Testing Commands

Ready-to-execute commands for end-to-end testing workflow.

## Flutter Test Suite

```powershell
# Navigate to mobile app
cd "d:\pagar_book_clone\apps\mobile"

# Run all 35 tests (expected: all pass)
flutter test

# Run only a specific test file
flutter test test/auth_and_access_test.dart

# Run tests with verbose output
flutter test -v

# Run tests with coverage
flutter test --coverage
```

**Expected Output (Success):**
```
✅ All tests passed!
```

## Flutter Analysis

```powershell
# Analyze code for issues
flutter analyze

# Expected: No issues found!
```

## Flutter Build Commands

```powershell
# Build Android debug APK (if needed)
flutter build apk --debug

# Build Android release APK (for production)
flutter build apk --release

# Get dependencies
flutter pub get

# Get dependencies with verbose output
flutter pub get -v
```

## Supabase CLI Commands

```powershell
# List linked projects
supabase projects list

# Check migration status
supabase migration list --linked

# View Edge Function logs (if needed for debugging)
supabase functions list --linked

# Pull current schema from hosted project
supabase db pull --linked
```

## Project Navigation

```powershell
# Go to mobile app root
cd "d:\pagar_book_clone\apps\mobile"

# Go to supabase directory
cd "d:\pagar_book_clone\supabase"

# Go to Flutter tests
cd "d:\pagar_book_clone\apps\mobile\test"

# Go to documentation
cd "d:\pagar_book_clone"
```

## Git Commands (when ready)

```powershell
# Initialize repository (one-time)
git init

# Check status
git status

# Stage specific files (preferred over 'git add .')
git add apps/mobile/lib/features/workspace/presentation/invitation_dialog.dart
git add TASKS.md
git add TEST_EXECUTION_LOG.md

# Commit changes
git commit -m "feat: improve invitation error messages and add SMTP configuration support"

# View commit log
git log --oneline

# Create new branch (if using branches)
git checkout -b feature/smtp-configuration
```

## Verification Steps (Manual)

### Step 1: Verify SMTP in Dashboard
```
1. Open: https://supabase.com/dashboard/project/ejcfjqxjogcnuwygrmds
2. Go to: Authentication → Email Templates → Email/SMTP
3. Check: All SMTP fields are filled
4. Verify: Gmail SMTP (or other provider) is configured
```

### Step 2: Send Test Invitation (Manual in App)
```
1. Open Workforce app on Android
2. Login as Admin
3. Go to: Employees (or Access → Invite user)
4. Click: "Invite app access" (or "Invite user")
5. Enter: Test email address
6. Select: Employee role
7. Click: Send invitation
8. Verify: Success message appears
```

### Step 3: Check Email Delivery (Manual)
```
1. Go to test email inbox
2. Wait: 1-2 minutes for delivery
3. Check: Spam/Junk folder if not in inbox
4. Verify: Email from noreply@* exists
5. Record: Email timestamp and subject
```

### Step 4: Test Account Activation (Manual on Device)
```
1. Click: Invitation link in email
2. Allow: App to open (confirm any prompts)
3. See: "Choose your password" screen
4. Enter: Password (12+ characters)
5. Confirm: Password
6. Click: Save password
7. Wait: Account confirmation (may take a moment)
```

### Step 5: Test Login (Manual on Device)
```
1. Tap: Account options (top right)
2. Select: Sign out
3. Confirm: Sign out
4. Go to: Login screen
5. Enter: Test email
6. Enter: Password from Step 4
7. Tap: Sign in
8. Verify: Employee dashboard loads
```

## Quick Test Matrix

| Command | Purpose | Expected Result |
| --- | --- | --- |
| `flutter test` | Run all unit/widget tests | 35 passed, 0 failed |
| `flutter analyze` | Static code analysis | No issues found |
| `flutter pub get` | Update dependencies | Got dependencies |
| `supabase migration list --linked` | Check deployed migrations | 3 migrations deployed |

## Troubleshooting Commands

```powershell
# Check Flutter installation
flutter doctor

# View Flutter version
flutter --version

# Clear Flutter cache (if needed)
flutter clean

# Rebuild all dependencies
flutter pub get
flutter pub upgrade

# Check Dart version
dart --version

# View app logs (if running on device)
flutter logs
```

## File Locations Reference

```
d:\pagar_book_clone\
├── apps\mobile\
│   ├── lib\features\workspace\presentation\invitation_dialog.dart  (MODIFIED)
│   ├── test\auth_and_access_test.dart
│   ├── test\workspace_ui_test.dart
│   └── build\app\outputs\flutter-apk\app-debug.apk
├── supabase\
│   ├── migrations\
│   │   ├── 202611050001_phase1_schema.sql
│   │   ├── 202611050002_phase1_commands.sql
│   │   └── 202611050003_phase1_invitations.sql
│   └── functions\invite-employee\index.ts
├── docs\
│   ├── android-role-testing.md
│   ├── email-delivery-configuration.md
│   └── smtp-configuration.md
├── TASKS.md                          (TO UPDATE)
├── TEST_EXECUTION_LOG.md             (IN PROGRESS)
└── WORKFLOW_TEST_EXECUTION.md        (REFERENCE)
```

## Test Output Interpretation

### Successful Flutter Test Run
```
✅ Expected:
00:03 +35: All tests passed!
Exit Code: 0
```

### Test Failures (would show as):
```
❌ Example (do NOT expect):
00:03 -1: Some test failed!
Exit Code: 1
```

## Notes

- **Do NOT use:** `git add .` (instead, add specific files)
- **Do NOT commit:** Config files, credentials, or build output
- **Do use:** Specific file staging and conventional commit messages
- **Always verify:** All tests pass before committing
- **Always check:** No credentials are exposed in logs/output

