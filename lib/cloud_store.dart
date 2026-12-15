import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'secure_storage.dart';

/// लॉगिन यूज़र की सेटिंग (MQTT, IP) Firestore में users/{uid} पर रहती है।
class CloudStore {
  static DocumentReference<Map<String, dynamic>>? _doc() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    return FirebaseFirestore.instance.collection('users').doc(uid);
  }

  static Future<Map<String, dynamic>?> loadConfig() async {
    final doc = _doc();
    if (doc == null) return null;
    final snap = await doc.get();
    return snap.data();
  }

  static Future<void> saveConfig(Map<String, dynamic> data) async {
    final doc = _doc();
    if (doc == null) throw StateError('लॉगिन नहीं है');
    await doc.set(data, SetOptions(merge: true));
  }

  /// Firestore से MQTT और ESP32 IP की सेटिंग लेता है। न मिले तो null।
  static Future<CloudSetup?> loadSetup() async {
    final data = await loadConfig();
    if (data == null || data['host'] == null) return null;
    return CloudSetup.fromMap(data);
  }

  /// Cloud पेज के Save पर: पासवर्ड vault में और पासवर्ड-रहित सेटिंग Firestore में।
  /// (पहले यह सिर्फ़ फ़ोन में जाता था, इसलिए दूसरे फ़ोन पर कुछ नहीं आता था।)
  static Future<void> syncPublic(CloudConfig cfg, SecureStore store) async {
    final w = store.vaultWriter;
    if (w != null && cfg.password.isNotEmpty) {
      try {
        await w('mqttPassword', cfg.password);
      } catch (_) {
        // vault न लिखा जा सके तो फ़ोन में सेव है
      }
    }
    final ref = _doc();
    if (ref != null) {
      await ref.set({'mqtt': cfg.toPublicJson()}, SetOptions(merge: true));
    }
  }

  /// सेटअप को Firestore और फ़ोन की secure storage, दोनों में सेव करता है।
  static Future<void> saveSetup({
    required String host,
    required int port,
    required String homeId,
    required String username,
    required String password,
    required String espUrl,
    required SecureStore store,
  }) async {
    final cfg = CloudConfig(
      host: host,
      port: port,
      homeId: homeId,
      username: username,
      password: password,
    );
    await saveConfig({
      'host': host,
      'port': port,
      'homeId': homeId,
      'username': username,
      'espUrl': espUrl,
    });
    await store.saveCloud(cfg);
    // MQTT पासवर्ड सिर्फ़ एन्क्रिप्टेड vault में (Firestore में सादा नहीं)।
    final w = store.vaultWriter;
    if (w != null && password.isNotEmpty) {
      try {
        await w('mqttPassword', password);
      } catch (_) {
        // vault न लिखा जा सके तो फ़ोन में सेव है
      }
    }
    // Firestore में सिर्फ़ पासवर्ड-रहित सेटिंग (लॉगिन पर वापस आए)।
    final ref = _doc();
    if (ref != null) {
      await ref.set({'mqtt': cfg.toPublicJson()}, SetOptions(merge: true));
    }
  }
}

class CloudSetup {
  const CloudSetup({
    required this.host,
    required this.port,
    required this.espUrl,
  });

  final String host;
  final int port;
  final String espUrl;

  factory CloudSetup.fromMap(Map<String, dynamic> m) => CloudSetup(
    host: (m['host'] as String?) ?? '',
    port: (m['port'] as num?)?.toInt() ?? 8883,
    espUrl: (m['espUrl'] as String?) ?? '',
  );
}
