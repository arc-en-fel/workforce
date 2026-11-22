import 'dart:convert';

class AppEnvironment {
  const AppEnvironment({
    required this.supabaseUrl,
    required this.publishableKey,
    this.authRedirectUrl = 'com.example.workforce://auth/callback',
  });

  factory AppEnvironment.fromDefines() => const AppEnvironment(
    supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
    publishableKey: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
    authRedirectUrl: String.fromEnvironment(
      'AUTH_REDIRECT_URL',
      defaultValue: 'com.example.workforce://auth/callback',
    ),
  );

  final String supabaseUrl, publishableKey, authRedirectUrl;

  String? validate({required bool isRelease}) {
    final uri = Uri.tryParse(supabaseUrl);
    if (uri == null ||
        !uri.hasAuthority ||
        !['http', 'https'].contains(uri.scheme) ||
        uri.host.toLowerCase().contains('your_project') ||
        uri.userInfo.isNotEmpty) {
      return 'Configure a valid SUPABASE_URL in config/local.json.';
    }
    if (isRelease && uri.scheme != 'https') {
      return 'Release builds require an HTTPS Supabase URL.';
    }
    if (publishableKey.isEmpty ||
        publishableKey.contains('YOUR_PUBLISHABLE_KEY')) {
      return 'Configure SUPABASE_PUBLISHABLE_KEY in config/local.json.';
    }
    // A service credential embedded in the app would bypass database policies.
    if (publishableKey.startsWith('sb_secret_')) {
      return 'Use a publishable key. Secret keys must stay on the server.';
    }
    if (!publishableKey.startsWith('sb_publishable_')) {
      try {
        final parts = publishableKey.split('.');
        if (parts.length != 3) throw const FormatException();
        final claims =
            jsonDecode(
                  utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
                )
                as Map;
        if (claims['role'] != 'anon') {
          return 'Only a publishable or legacy anon key may be used in the mobile app.';
        }
      } on Object {
        return 'The client key is invalid. Use the Supabase publishable key.';
      }
    }
    final redirect = Uri.tryParse(authRedirectUrl);
    if (redirect == null ||
        redirect.scheme.isEmpty ||
        redirect.host.isEmpty ||
        redirect.hasQuery ||
        redirect.hasFragment) {
      return 'Configure a valid authentication redirect URL.';
    }
    return null;
  }

  bool isAuthCallback(Uri uri) {
    final configured = Uri.parse(authRedirectUrl);
    return uri.scheme == configured.scheme &&
        uri.host == configured.host &&
        uri.port == configured.port &&
        uri.path == configured.path;
  }
}
