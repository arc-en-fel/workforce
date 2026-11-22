# Workforce mobile

Flutter Android/iOS application. See the [root README](../../README.md) for setup, feature scope, configuration and platform builds, [backend setup](../../docs/backend.md) for Supabase deployment, and [validation](../../docs/validation.md) for verified results and pending integration checks.

From this directory, after configuring `config/local.json`:

```sh
flutter pub get
flutter run --dart-define-from-file=config/local.json
```

No mock accounts or employee records are loaded by the application.
