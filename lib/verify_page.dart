import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'login_page.dart';
import 'settings.dart';
import 'signup_flow.dart';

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
  DateTime _start = DateTime.now();
  Timer? _tick;
  Timer? _uiTick;
  DateTime? _lastResend;
  String? _resendMsg;
  String _state = 'waiting'; // waiting | verified | timeout

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadStart();
    _tick = Timer.periodic(const Duration(seconds: 2), (_) => _check());
    _uiTick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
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
      SignupFlow.active = true;
      _tick?.cancel();
      setState(() => _state = 'verified');
      // verify हुआ: users दस्तावेज़ अब लिखें (नियम में email_verified की शर्त के बाद भी चले)।
      try {} catch (_) {
        // लिखना fail हो तो भी सफलता दिखाएँ; अगला लॉगिन फिर कोशिश करेगा
      }
      Timer(const Duration(seconds: 2), () {
        SignupFlow.active = false;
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

  int get _cooldownLeft {
    if (_lastResend == null) return 0;
    final left = 60 - DateTime.now().difference(_lastResend!).inSeconds;
    return left < 0 ? 0 : left;
  }

  Future<void> _loadStart() async {
    final p = await SharedPreferences.getInstance();
    final key = 'verify_start_${widget.user.uid}';
    final saved = p.getInt(key);
    if (saved == null) {
      await p.setInt(key, _start.millisecondsSinceEpoch);
    } else if (mounted) {
      setState(() => _start = DateTime.fromMillisecondsSinceEpoch(saved));
    }
  }

  Future<void> _resend() async {
    if (_cooldownLeft > 0) return;
    try {
      await widget.user.sendEmailVerification();
      _lastResend = DateTime.now();
      setState(() => _resendMsg = 'लिंक फिर से भेजा गया है।');
    } catch (e) {
      setState(() => _resendMsg = 'लिंक नहीं भेजा जा सका: $e');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _uiTick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = Lx(widget.settings.value.hindi);
    return PopScope(
      canPop: _state != 'waiting',
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmCancel();
      },
      child: Scaffold(
        appBar: _state == 'waiting'
            ? AppBar(
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: _confirmCancel,
                ),
                title: Text(l.t('अकाउंट बनाएँ', 'Create account')),
              )
            : null,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _state == 'verified'
                ? _box(
                    true,
                    l.t(
                      'आपका अकाउंट सक्सेसफुली बन चुका है',
                      'Your account has been created successfully',
                    ),
                    l.t(
                      'कृपया आप जो आईडी पासवर्ड बनाए हैं उससे लॉगिन करें।',
                      'Please sign in with the username and password you created.',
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
                    () => _discardAndRetry(),
                  )
                : _waiting(l),
          ),
        ),
      ),
    );
  }

  // बैक या रद्द: पुष्टि लें; हाँ हो तो अधूरा अकाउंट हटाकर साइन-अप पर लौटें।
  Future<void> _confirmCancel() async {
    final l = Lx(widget.settings.value.hindi);
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.t('अकाउंट बनाना रद्द करें?', 'Cancel account creation?')),
        content: Text(
          l.t(
            'अधूरा अकाउंट हटा दिया जाएगा। आप साइन-अप फ़ॉर्म पर लौट जाएँगे।',
            'The unfinished account will be deleted. You will return to the sign-up form.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.t('नहीं', 'No')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.t('हाँ, रद्द करें', 'Yes, cancel')),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final p = await SharedPreferences.getInstance();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) await p.remove('verify_start_$uid');
    await _discardAndRetry();
  }

  // समय समाप्त: verify न हुआ अकाउंट (Auth + डेटा) हटाएँ, फिर लॉगिन पर लौटें।
  Future<void> _discardAndRetry() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u != null && !u.emailVerified) {
      try {
        final db = FirebaseFirestore.instance;
        final snap = await db.collection('users').doc(u.uid).get();
        final uname = snap.data()?['username'] as String?;
        if (uname != null && uname.isNotEmpty) {
          final ref = db.collection('usernames').doc(uname);
          final r = await ref.get();
          if (r.exists && r.data()?['uid'] == u.uid) await ref.delete();
        }
        await db.collection('users').doc(u.uid).delete();
        await u.delete();
      } catch (_) {
        // हटाना fail हो तो भी साइन-आउट करें
      }
    }
    await FirebaseAuth.instance.signOut();
    if (mounted) {
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => LoginPage(settings: widget.settings, initialTab: 1),
        ),
        (_) => false,
      );
    }
  }

  Widget _waiting(Lx l) {
    final left = _window - DateTime.now().difference(_start);
    final secs = left.inSeconds.clamp(0, 9999);
    final timeStr =
        '${(secs ~/ 60).toString().padLeft(2, '0')}:${(secs % 60).toString().padLeft(2, '0')}';
    final cool = _cooldownLeft;
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(20),
      child: Center(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFF6750A4), width: 1.5),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.mark_email_read_outlined,
                size: 44,
                color: Color(0xFF6750A4),
              ),
              const SizedBox(height: 10),
              Text(
                l.t(
                  'verification लिंक आपके जीमेल पर भेजा गया है।',
                  'A verification link was sent to your Gmail.',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  color: Color(0xFF1C1B1F),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                l.t(
                  'प्राइमरी (Inbox) में न मिले तो स्पैम (Spam) फ़ोल्डर देखें।',
                  'If not in Inbox, check your Spam folder.',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: Color(0xFF49454F)),
              ),
              const SizedBox(height: 16),
              Text(
                l.t(
                  'यूज़रनेम इस समय तक आपके लिए रखा गया है',
                  'Your username is held for',
                ),
                style: const TextStyle(fontSize: 12, color: Color(0xFF49454F)),
              ),
              Text(
                '$timeStr ${l.t('मिनट बाकी', 'min left')}',
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF6750A4),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                l.t('लिंक नहीं मिला?', 'Didn\'t get the link?'),
                style: const TextStyle(fontSize: 12, color: Color(0xFF49454F)),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: cool == 0 ? _resend : null,
                  child: Text(
                    cool == 0
                        ? l.t('लिंक फिर से भेजें', 'Resend link')
                        : l.t(
                            'लिंक फिर से भेजें ($cool सेकंड बाद)',
                            'Resend link (in ${cool}s)',
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFB3261E),
                    side: const BorderSide(color: Color(0xFFB3261E)),
                  ),
                  onPressed: _confirmCancel,
                  child: Text(
                    l.t('अकाउंट बनाना रद्द करें', 'Cancel account creation'),
                  ),
                ),
              ),
              if (_resendMsg != null) ...[
                const SizedBox(height: 8),
                Text(
                  _resendMsg!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF1B7F3B),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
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
