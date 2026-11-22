import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Keychain / Android encrypted storage; sessions never use preferences.
class SecureSessionStorage extends LocalStorage {
  const SecureSessionStorage(
    this.namespace, {
    this.storage = const FlutterSecureStorage(),
  });
  final String namespace;
  final FlutterSecureStorage storage;
  String get _key => 'workforce.$namespace.session';
  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() => storage.containsKey(key: _key);
  @override
  Future<String?> accessToken() => storage.read(key: _key);
  @override
  Future<void> persistSession(String persistSessionString) =>
      storage.write(key: _key, value: persistSessionString);
  @override
  Future<void> removePersistedSession() => storage.delete(key: _key);
}

class SecurePkceStorage extends GotrueAsyncStorage {
  SecurePkceStorage(
    this.namespace, {
    this.storage = const FlutterSecureStorage(),
  });
  final String namespace;
  final FlutterSecureStorage storage;
  String _key(String key) => 'workforce.$namespace.pkce.$key';
  @override
  Future<String?> getItem({required String key}) =>
      storage.read(key: _key(key));
  @override
  Future<void> setItem({required String key, required String value}) =>
      storage.write(key: _key(key), value: value);
  @override
  Future<void> removeItem({required String key}) =>
      storage.delete(key: _key(key));
}
