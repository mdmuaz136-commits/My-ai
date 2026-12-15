import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/constants.dart';

/// Android Keystore-নিরাপদ স্টোরেজ র‍্যাপার।
/// শুধু গোপন জিনিস (API key, PAT) এখানে রাখা হবে।
/// ডিফল্ট নিয়ম: এই ক্লাসের বাইরে কোনো কী-কে লগ বা ডেটাবেজে লেখা যাবে না।
class SecureStore {
  SecureStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;

  String _prefixed(String key) => '${AppConstants.secureKeyPrefix}$key';

  Future<void> writeSecret(String key, String value) =>
      _storage.write(key: _prefixed(key), value: value);

  Future<String?> readSecret(String key) =>
      _storage.read(key: _prefixed(key));

  Future<void> deleteSecret(String key) =>
      _storage.delete(key: _prefixed(key));

  /// কোনো কী সেভ আছে কি না (মান নয়, শুধু সত্য/মিথ্যা)।
  Future<bool> hasSecret(String key) =>
      _storage.containsKey(key: _prefixed(key));
}

final secureStoreProvider = Provider<SecureStore>((ref) => SecureStore());
