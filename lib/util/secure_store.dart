import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Key value storage that is kept on disk, encrypted by the operating system.
///
/// Throws a PlatformException if the system's secure storage isn't available,
/// like on a Linux machine without a keyring.
class SecureStore {
  const SecureStore();

  static const _storage = FlutterSecureStorage(
    // The data protection keychain needs a provisioning profile on macOS
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );

  /// The value of [key], or null if it isn't set
  Future<String?> get(String key) => _storage.read(key: key);

  Future<void> set(String key, String value) =>
      _storage.write(key: key, value: value);

  Future<void> remove(String key) => _storage.delete(key: key);
}
