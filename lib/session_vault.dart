import 'vault.dart';

/// लॉगिन पासवर्ड से vault खोलने के लिए सीमित-समय मेमोरी स्लॉट।
/// पासवर्ड कभी डिस्क पर नहीं जाता; एक बार उपयोग के बाद मिट जाता है।
class SessionVault {
  static String? _password;
  static DateTime? _setAt;
  static const Duration _ttl = Duration(minutes: 2);

  /// लॉगिन सफल होने पर पासवर्ड अस्थायी रूप से रखें।
  static void hold(String password) {
    _password = password;
    _setAt = DateTime.now();
  }

  /// एक बार लेकर मिटा दें; समय-सीमा निकलने पर null।
  static String? take() {
    final p = _password;
    final at = _setAt;
    _password = null;
    _setAt = null;
    if (p == null || at == null) return null;
    if (DateTime.now().difference(at) > _ttl) return null;
    return p;
  }

  /// पासवर्ड से vault का एन्क्रिप्ट (salt के साथ)।
  static Future<Map<String, String>> encrypt(String plain, String password) =>
      Vault.encrypt(plain, password);

  /// पासवर्ड से vault खोलें।
  static Future<String?> decrypt(Map<String, String> data, String password) =>
      Vault.decrypt(data, password);
}
