# Workforce — Phase 1

Flutter Android/iOS application for a company's employee directory and controlled user access, backed by Supabase Auth and PostgreSQL. Phase 1 implements authentication, role-specific workspaces, employee management, branches, assignments and invitations. Attendance, leave and payroll remain later phases.

The runtime always uses Supabase. It contains no demonstration accounts or mock employee data. Without configuration it displays a setup message; without records it displays an empty state.

Verification through 8 November 2026: Flutter analysis clean, **35 Flutter tests passed**, PostgreSQL/WASM checks and Edge type checking passed. Native PostgreSQL **17.11** passed migrations, security assertions, duplicate-safe bootstrap checks and **seven concurrent-session scenarios**. The three migrations and invitation function are deployed; eight structural checks and seven earlier deployed SQL workflow groups pass. Those earlier workflow tests simulated JWT subjects and rolled back all fixtures. The latest Android APK includes hosted configuration plus account-switching/logout fixes and passes signature verification. Demo Company and its first verified Admin are initialized; real browser password sign-in and Admin dashboard API access pass. Staff invitation/recovery, signed-in Manager/Employee acceptance, custom SMTP and Android/iOS device acceptance remain pending. Follow [Android role testing](docs/android-role-testing.md) for exact invitation, activation and login steps; see [hosted deployment](docs/hosted-deployment.md) for evidence.

See [TASKS.md](TASKS.md) for delivery status, [validation results](docs/validation.md) for evidence and limitations, and [backend setup](docs/backend.md) for deployment and first-admin onboarding. [PLAN.md](PLAN.md) retains the full product design and unresolved later-phase business decisions.

## Implemented

- Email/password sign-in, local sign-out, session restoration, recovery links, invited-user password setup and email verification when secure password changes require it.
- Encrypted session and PKCE-verifier storage, fail-closed access refresh, role-aware routes and separate Admin, Manager and Employee navigation.
- Admin: actual dashboard counts, searchable/paginated employee directory, creation, editing, details, deactivation, branch and manager assignments, branch administration, role changes and access disablement.
- Manager: scoped dashboard and assigned employee work profiles; private contact details are withheld except for the manager's own linked employee record.
- Employee: own dashboard and employment/contact profile.
- Invitations: separate HR record and authentication lifecycle, verified-email acceptance, pending delivery status, retry and explicit revocation. Creating an employee alone never creates a login.
- Database RLS, company-aware foreign keys, transactional commands, optimistic versions, idempotent retry keys and audit events.
- Responsive navy/white/blue Material UI with loading, empty, error, validation and duplicate-submission states.

## Layout

```text
apps/mobile/
  android/                  Android application, callback and signing configuration
  ios/                      iOS application, URL scheme and keychain entitlement
  config/example.json       Public client configuration template
  lib/app/                  Bootstrap configuration, theme, router and role shell
  lib/core/                 Secure storage, validation, error mapping, shared widgets
  lib/features/auth/        Auth repository, session controller and login/recovery UI
  lib/features/workspace/   Models, Supabase repository and role-specific screens
  test/                     Auth/access and workspace widget tests
supabase/
  migrations/               Three ordered schema/command/invitation migrations
  functions/invite-employee/ Authenticated invitation email service
  tests/                    Transactional SQL security assertions
  bootstrap.example.sql     Trusted, one-time initial company/Admin setup
scripts/db/                 SQL, native concurrency and local Supabase HTTP tests
docs/                       Deployment and validation instructions
.github/workflows/         Repeatable analysis, tests and platform build checks
```

UI depends on repository interfaces. Supabase implementations perform all runtime reads/writes; test doubles exist only under `test/`. Session state uses Flutter `ChangeNotifier`; feature screens use local form state and typed repository futures. Riverpod in the original plan was a proposal and has not been added to this small first phase.

## Run on Android or iOS

Prerequisites: Flutter **3.44.8** / Dart **3.12.2** (the versions used here), Android SDK and JDK 17 for Android; macOS with Xcode for iOS. Flutter's platform checks should pass before attempting a device build. Install the Supabase backend using [docs/backend.md](docs/backend.md).

From the project root in PowerShell:

```powershell
Set-Location apps/mobile
if (-not (Test-Path config/local.json)) {
  Copy-Item config/example.json config/local.json
}
```

Edit `config/local.json` locally:

```json
{
  "SUPABASE_URL": "https://YOUR_PROJECT.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "YOUR_PUBLISHABLE_KEY",
  "AUTH_REDIRECT_URL": "com.example.workforce://auth/callback"
}
```

Use a Supabase **publishable** key or legacy **anon** key. Never supply a service-role/secret key to Flutter, `--dart-define`, or a mobile build system. Compile-time configuration is inspectable in an installed app. The client rejects recognized privileged credentials, but that does not make embedded secrets safe.

```powershell
flutter pub get
flutter devices
flutter run --dart-define-from-file=config/local.json
```

Sign in with the verified first Admin created during backend setup. Create a branch, invite a manager, create an employee, assign the employee to the branch/manager, and invite the employee from their detail screen. An employee cannot sign in until they have an Auth account and an active membership.

On this Windows workstation Flutter is at `D:\flutter_windows_3.44.8-stable\flutter\bin\flutter.bat`. A verified local Temurin JDK was installed in the ignored `.tools` folder for Android verification. If Java is not already available:

```powershell
$env:JAVA_HOME = 'D:\pagar_book_clone\.tools\jdk17\jdk-17.0.20.1+1'
$env:Path = "$env:JAVA_HOME\bin;D:\flutter_windows_3.44.8-stable\flutter\bin;$env:Path"
New-Item -ItemType Directory -Path 'D:\pagar_book_clone\.tools\temp' -Force | Out-Null
$env:TEMP = 'D:\pagar_book_clone\.tools\temp'
$env:TMP = $env:TEMP
$env:GRADLE_USER_HOME = 'D:\pagar_book_clone\.tools\gradle-home'
```

These are workstation-specific paths, not required project dependencies. Temporary files and Gradle caches use D: because C: filled during native dependency downloads. These environment changes affect only the current shell. Another developer should install Flutter and JDK normally and use a drive with adequate free space.

## Verify and build

From `apps/mobile`:

```powershell
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test --reporter expanded
flutter build apk --debug --dart-define-from-file=config/local.json
```

The debug APK is written to `apps/mobile/build/app/outputs/flutter-apk/app-debug.apk`. A build without configuration proves compilation but opens the setup screen. It does not prove authentication or database connectivity.

From the repository root:

```powershell
npm.cmd --prefix scripts/db ci
npm.cmd --prefix scripts/db test
npm.cmd --prefix scripts/db run test:native
npx.cmd --yes deno@2.9.6 check --frozen --lock=supabase/functions/invite-employee/deno.lock supabase/functions/invite-employee/index.ts
```

On macOS, from `apps/mobile`:

```sh
flutter pub get
flutter build ios --simulator --debug --dart-define-from-file=config/local.json
flutter run --dart-define-from-file=config/local.json
```

The CI workflow also declares an iOS simulator build. It has not been executed in this Windows workspace. Neither CI nor local tests connect to a production Supabase project.

## Before a client release

Supply company name, first verified administrator, country, currency, timezone, real branch data and intended access assignments. These are not inferred from the PagarBook reference. Configure staging Supabase, SMTP, callback allowlists and the Edge Function, then complete the acceptance checks in [docs/validation.md](docs/validation.md).

`Workforce`, `com.example.workforce_app` (Android), `com.example.workforceApp` (iOS) and the callback scheme are development identifiers. Replace them with client-owned identifiers consistently in Android Gradle/Kotlin paths, iOS Xcode settings, native URL handlers, Flutter config and Supabase redirect settings before distribution. Use client-owned verified HTTPS App Links/Universal Links for release when a domain is available; the current custom URL scheme is a development integration and needs device/security validation.

Release signing is intentionally not configured with a debug certificate. Android accepts a local ignored `android/key.properties` containing `storeFile`, `storePassword`, `keyAlias`, `keyPassword`; the keystore must remain outside version control. iOS requires the client's Apple team, signing certificates, provisioning and a Mac. Configure privacy disclosures, retention, monitoring and backup/restore procedures before real employee onboarding.

Database authorization and native PostgreSQL concurrency checks pass. The hosted backend is deployed and the configured Android artifact is verified. The [local Supabase integration runner](docs/local-integration.md) remains prepared separately. Signed-in flows, mail delivery, physical device behavior and release readiness still require the checks documented in TASKS.md. This is not a claim of completed production acceptance or store delivery.
