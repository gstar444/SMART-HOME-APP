import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// अकाउंट पासवर्ड से कुंजी (PBKDF2), और AES-GCM से एन्क्रिप्शन।
/// कुंजी कहीं सेव नहीं होती; सर्वर पर सिर्फ़ salt, nonce और ciphertext जाते हैं।
class Vault {
  static const int _iterations = 100000;

  static Future<SecretKey> _deriveKey(String password, List<int> salt) {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: _iterations,
      bits: 256,
    );
    return pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
  }

  /// फ़ोन की कुंजी (base64, 32 bytes) से एन्क्रिप्ट: पासवर्ड की ज़रूरत नहीं।
  static Future<Map<String, String>> encryptWithKey(
    String plain,
    String keyB64,
  ) async {
    final key = SecretKey(base64Decode(keyB64));
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode(plain),
      secretKey: key,
    );
    return {
      'nonce': base64Encode(box.nonce),
      'ct': base64Encode(box.concatenation(nonce: false, mac: true)),
    };
  }

  /// फ़ोन की कुंजी से खोलें। गलत कुंजी या छेड़छाड़ पर null।
  static Future<String?> decryptWithKey(
    Map<String, String> data,
    String keyB64,
  ) async {
    try {
      final nonce = base64Decode(data['nonce']!);
      final ct = base64Decode(data['ct']!);
      final key = SecretKey(base64Decode(keyB64));
      final box = SecretBox(
        ct.sublist(0, ct.length - 16),
        nonce: nonce,
        mac: Mac(ct.sublist(ct.length - 16)),
      );
      final clear = await AesGcm.with256bits().decrypt(box, secretKey: key);
      return utf8.decode(clear);
    } catch (_) {
      return null;
    }
  }

  /// सादा टेक्स्ट एन्क्रिप्ट करें। लौटाता है: {salt, nonce, ct} (सभी base64)।
  static Future<Map<String, String>> encrypt(
    String plain,
    String password,
  ) async {
    final rnd = SecretKeyData.random(length: 16);
    final salt = await rnd.extractBytes();
    final key = await _deriveKey(password, salt);
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode(plain),
      secretKey: key,
    );
    return {
      'salt': base64Encode(salt),
      'nonce': base64Encode(box.nonce),
      'ct': base64Encode(box.concatenation(nonce: false, mac: true)),
    };
  }

  /// एन्क्रिप्टेड डेटा खोलें। गलत पासवर्ड या छेड़छाड़ पर null।
  static Future<String?> decrypt(
    Map<String, String> data,
    String password,
  ) async {
    try {
      final salt = base64Decode(data['salt']!);
      final nonce = base64Decode(data['nonce']!);
      final ct = base64Decode(data['ct']!);
      final key = await _deriveKey(password, salt);
      final mac = ct.sublist(ct.length - 16);
      final cipher = ct.sublist(0, ct.length - 16);
      final box = SecretBox(cipher, nonce: nonce, mac: Mac(mac));
      final clear = await AesGcm.with256bits().decrypt(box, secretKey: key);
      return utf8.decode(clear);
    } catch (_) {
      return null;
    }
  }
}
