import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'session_vault.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'dashboard_page.dart';
import 'home_controller.dart';
import 'login_page.dart';
import 'secure_storage.dart';
import 'settings.dart';
import 'username_page.dart';
import 'verify_page.dart';
import 'signup_flow.dart';

/// लॉगिन जाँचता है। लॉगिन नहीं तो LoginPage।
/// लॉगिन है और इसी अकाउंट का यूज़रनेम नहीं तो UsernamePage, वरना होम।
class AuthGate extends StatelessWidget {
  const AuthGate({
    super.key,
    required this.settings,
    required this.store,
    required this.home,
  });

  final SettingsController settings;
  final SecureStore store;
  final HomeController home;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final user = snap.data;
        if (user == null) return LoginPage(settings: settings);
        return _Gate(user: user, settings: settings, home: home, store: store);
      },
    );
  }
}

class _Gate extends StatefulWidget {
  const _Gate({
    required this.user,
    required this.settings,
    required this.home,
    required this.store,
  });

  final User user;
  final SettingsController settings;
  final HomeController home;
  final SecureStore store;

  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  late Future<String?> _usernameFuture;

  @override
  void initState() {
    super.initState();
    _usernameFuture = _claimCache().then((_) => _load());
  }

  @override
  void didUpdateWidget(covariant _Gate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user.uid != widget.user.uid) {
      _usernameFuture = _load();
    }
  }

  /// इसी uid के अकाउंट का यूज़रनेम, और MQTT जानकारी फ़ोन में लोड।
  Future<String?> _load() async {
    final snap = await FirebaseFirestore.instance
        .collection('users')
        .doc(widget.user.uid)
        .get();
    final data = snap.data();
    final name = data?['username'] as String?;
    if (data != null && data['host'] != null) {
      await widget.store.saveCloud(
        CloudConfig(
          host: (data['host'] as String?) ?? '',
          port: (data['port'] as num?)?.toInt() ?? 8883,
          homeId: (data['homeId'] as String?) ?? 'home',
          username: (data['username'] as String?) ?? '',
          password: (data['password'] as String?) ?? '',
        ),
      );
    }
    // ईमेल verify नहीं है, या यूज़रनेम पेंडिंग है: यूज़रनेम पेज न खोलें।
    // साइन-अप का सफलता चरण चल रहा हो तो रूट न बदले (VerifyPage खुद लॉगिन पर ले जाएगा)।
    if (SignupFlow.active) return 'pending';
    if (!widget.user.emailVerified) return 'pending';
    return (name == null || name.isEmpty) ? null : name;
  }

  // अलग अकाउंट लॉगिन हो तो पिछले अकाउंट का डेटा हटे।
  Future<void> _claimCache() async {
    // इस अकाउंट के लिए अपना token और cloud config (uid से अलग keys)।
    widget.store.owner = widget.user.uid;
    // token और MQTT का एन्क्रिप्टेड vault: लॉगिन पासवर्ड से (Firestore में सिर्फ़ ciphertext)।
    // पासवर्ड न हो (जैसे Google लॉगिन) तो vault नहीं छुआ जाता; फ़ोन का सेव चलता है।
    final uid = widget.user.uid;
    final pass = SessionVault.take();
    if (pass != null) {
      widget.store.vaultReader = (key) async {
        final snap = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .get();
        final vault = snap.data()?['vault'];
        if (vault is! Map) return null;
        final enc = vault[key];
        if (enc is! Map) return null;
        return SessionVault.decrypt({
          'salt': enc['salt'] as String,
          'nonce': enc['nonce'] as String,
          'ct': enc['ct'] as String,
        }, pass);
      };
      widget.store.vaultWriter = (key, value) async {
        final enc = await SessionVault.encrypt(value, pass);
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'vault': {key: enc},
        }, SetOptions(merge: true));
      };
    }
    await widget.home.reloadAccountConfig(widget.store);
    final p = await SharedPreferences.getInstance();
    if (p.getString('cache_owner') != widget.user.uid) {
      await widget.home.resetForAccount();
      await p.setString('cache_owner', widget.user.uid);
    }
  }

  void _reload() => setState(() => _usernameFuture = _load());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _usernameFuture,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snap.hasError) {
          return const Scaffold(
            body: Center(child: Text('डेटा नहीं मिला, ऐप फिर से खोलें')),
          );
        }
        if (snap.data == 'pending') {
          // verify नहीं या यूज़रनेम पेंडिंग: टाइमर वाला verify पेज।
          return VerifyPage(user: widget.user, settings: widget.settings);
        }
        if (snap.data == null) {
          return UsernamePage(
            user: widget.user,
            onDone: _reload,
            settings: widget.settings,
          );
        }
        return DashboardPage(settings: widget.settings, esp: widget.home);
      },
    );
  }
}
