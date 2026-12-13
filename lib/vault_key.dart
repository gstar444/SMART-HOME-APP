import 'dart:convert';
import 'dart:math';

import 'secure_storage.dart';

/// फ़ोन पर अकाउंट की vault कुंजी: पहली बार बनती है, फिर उसी फ़ोन की सुरक्षित storage में रहती है।
/// यह कुंजी Firestore में सादा नहीं जाती।
class VaultKey {
  VaultKey(this._kv);

  final KeyValueStore _kv;

  static String _key(String uid) => 'vault_key.$uid';

  /// इस uid की कुंजी (base64)। नहीं हो तो बनाकर सेव करता है।
  Future<String> getOrCreate(String uid) async {
    final existing = await _kv.read(_key(uid));
    if (existing != null && existing.isNotEmpty) return existing;
    final rnd = Random.secure();
    final bytes = List<int>.generate(32, (_) => rnd.nextInt(256));
    final fresh = base64Encode(bytes);
    await _kv.write(_key(uid), fresh);
    return fresh;
  }

  /// किसी फ़ोन पर इस uid की कुंजी है या नहीं।
  Future<bool> hasKey(String uid) async {
    final v = await _kv.read(_key(uid));
    return v != null && v.isNotEmpty;
  }
}
