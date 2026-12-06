import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'login_page.dart';
import 'settings.dart';

/// साइन-अप के बाद: ईमेल verify की प्रतीक्षा (5 मिनट), फिर सफलता या समय-समाप्त।
class VerifyPage extends StatefulWidget {
  const VerifyPage({super.key, required this.user, required this.settings});

  final User user;
  final SettingsController settings;

  @override
  State<VerifyPage> createState() => _VerifyPageState();
}

class _VerifyPageState extends State<VerifyPage> with WidgetsBindingObserver {
  static const Duration _window = Duration(minutes: 5);
  final DateTime _start = DateTime.now();
  Timer? _tick;
  String _state = 'waiting'; // waiting | verified | timeout

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tick = Timer.periodic(const Duration(seconds: 2), (_) => _check());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    if (_state != 'waiting' || !mounted) return;
    if (DateTime.now().difference(_start) >= _window) {
      _tick?.cancel();
      setState(() => _state = 'timeout');
      return;
    }
    await FirebaseAuth.instance.currentUser?.reload();
    final u = FirebaseAuth.instance.currentUser;
    if (u != null && u.emailVerified) {
      _tick?.cancel();
      setState(() => _state = 'verified');
      Timer(const Duration(seconds: 2), () {
        if (mounted) {
          Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
            MaterialPageRoute<void>(
              builder: (_) => LoginPage(settings: widget.settings),
            ),
            (_) => false,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = Lx(widget.settings.value.hindi);
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _state == 'verified'
              ? _box(
                  true,
                  l.t(
                    'अकाउंट सफलतापूर्वक बन गया है',
                    'Account created successfully',
                  ),
                  l.t(
                    'आपका ईमेल verify हो गया है। अब लॉगिन करें।',
                    'Your email is verified. Now sign in.',
                  ),
                  l.t('लॉगिन पेज पर जाएँ', 'Go to sign-in'),
                  () {
                    Navigator.of(
                      context,
                      rootNavigator: true,
                    ).pushAndRemoveUntil(
                      MaterialPageRoute<void>(
                        builder: (_) => LoginPage(settings: widget.settings),
                      ),
                      (_) => false,
                    );
                  },
                )
              : _state == 'timeout'
              ? _box(
                  false,
                  l.t('समय समाप्त', 'Time is up'),
                  '${l.t('आपका अकाउंट नहीं बना।', 'Your account was not created.')}\n${l.t('ईमेल verify नहीं हुआ।', 'Your email was not verified.')}',
                  l.t('फिर से कोशिश करें', 'Try again'),
                  () {
                    FirebaseAuth.instance.signOut();
                  },
                )
              : _waiting(l),
        ),
      ),
    );
  }

  Widget _waiting(Lx l) {
    final left = _window - DateTime.now().difference(_start);
    final m = left.inSeconds.clamp(0, 9999) ~/ 60;
    final s = left.inSeconds.clamp(0, 9999) % 60;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.mark_email_read_outlined, size: 56),
        const SizedBox(height: 14),
        Text(
          l.t(
            'verification लिंक आपके ईमेल पर भेजा गया है।',
            'A verification link was sent to your email.',
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          l.t(
            'प्राइमरी (Inbox) में न मिले तो स्पैम (Spam) फ़ोल्डर देखें।',
            'If not in Inbox, check your Spam folder.',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 14),
        Text(
          '${l.t('यूज़रनेम इस समय तक आपके लिए रखा गया है', 'Your username is held for')}: ${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')} ${l.t('मिनट बाकी', 'min left')}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13),
        ),
      ],
    );
  }

  Widget _box(
    bool ok,
    String title,
    String body,
    String button,
    VoidCallback onTap,
  ) {
    final c = ok ? const Color(0xFF1B7F3B) : const Color(0xFFB3261E);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: c, width: 1.5),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(shape: BoxShape.circle, color: c),
            child: Icon(
              ok ? Icons.check : Icons.close,
              color: Colors.white,
              size: 36,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: TextStyle(
              color: c,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(body, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(onPressed: onTap, child: Text(button)),
        ],
      ),
    );
  }
}
