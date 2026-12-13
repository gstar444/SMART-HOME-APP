import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'verify_page.dart';

import 'package:provider/provider.dart';

import 'auth_gate.dart';
import 'home_controller.dart';
import 'secure_storage.dart';

import 'package:google_sign_in/google_sign_in.dart';

import 'settings.dart';
import 'session_vault.dart';

import 'forgot_page.dart';

const Color _bg = Color(0xFFFFFFFF);
const Color _fieldBg = Color(0xFFF3EDF7);
const Color _accent = Color(0xFF6750A4);
const Color _onAccent = Color(0xFFFFFFFF);
const Color _muted = Color(0xFF49454F);
const Color _text = Color(0xFF1C1B1F);
const Color _danger = Color(0xFFB3261E);
const Color _ok = Color(0xFF1B7F3B);

class Lx {
  const Lx(this.h);
  final bool h;
  String t(String hi, String en) => h ? hi : en;
}

final RegExp _usernameRe = RegExp(r'^[a-z0-9_]{3,20}$');

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.settings, this.initialTab = 0});

  final SettingsController settings;
  final int initialTab;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> with WidgetsBindingObserver {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _password2 = TextEditingController();
  final _loginId = TextEditingController();

  late int _tab = widget.initialTab; // 0 = लॉगिन, 1 = अकाउंट बनाएँ
  bool _busy = false;
  bool _obscure = true;
  bool _awaitingVerify = false;
  DateTime? _verifyStart;
  Timer? _verifyTimer;
  String _verifyState = 'waiting'; // waiting | verified | timeout
  static const Duration _verifyWindow = Duration(minutes: 5);

  void _startVerifyTimer() {
    _verifyStart = DateTime.now();
    _verifyState = 'waiting';
    _verifyTimer?.cancel();
    _verifyTimer = Timer.periodic(const Duration(seconds: 2), (t) {
      if (!mounted) return t.cancel();
      if (DateTime.now().difference(_verifyStart!) >= _verifyWindow) {
        t.cancel();
        _set(() => _verifyState = 'timeout');
      } else {
        // हर 2 सेकंड verify जाँचें: होते ही यूज़रनेम पक्का।
        _autoCheckVerified();
        _set(() {});
      }
    });
  }

  String? _error;
  String? _info;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _awaitingVerify &&
        _verifyState == 'waiting') {
      _autoCheckVerified();
    }
  }

  // verify हुआ है या नहीं, बिना बटन के जाँचें (ऐप वापस आने पर और हर 3 सेकंड)।
  Future<void> _autoCheckVerified() async {
    final u = FirebaseAuth.instance.currentUser;
    await u?.reload();
    final verified = FirebaseAuth.instance.currentUser?.emailVerified ?? false;
    if (verified && mounted && _verifyState == 'waiting') {
      _verifyTimer?.cancel();
      _set(() => _verifyState = 'verified');
      // सफलता बॉक्स कुछ सेकंड दिखे, फिर अपने आप लॉगिन पेज पर।
      Timer(const Duration(seconds: 2), () {
        if (!mounted) return;
        _set(() {
          _awaitingVerify = false;
          _verifyState = 'waiting';
          _tab = 0;
          _info = null;
        });
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _verifyTimer?.cancel();
    for (final c in [_name, _email, _username, _password, _loginId]) {
      c.dispose();
    }
    super.dispose();
  }

  void _set(VoidCallback f) {
    if (mounted) setState(f);
  }

  String _msg(Object e, Lx l) {
    if (e is StateError && e.message.startsWith('locked:')) {
      final secs = e.message.split(':').last;
      return l.t(
        'बहुत गलत कोशिशें। $secs सेकंड बाद फिर कोशिश करें।',
        'Too many wrong tries. Try again in $secs seconds.',
      );
    }
    if (e is FirebaseAuthException) {
      switch (e.code) {
        case 'invalid-credential':
        case 'wrong-password':
        case 'user-not-found':
          return l.t(
            'ईमेल/यूज़रनेम या पासवर्ड गलत है',
            'Wrong email/username or password',
          );
        case 'email-already-in-use':
          return l.t(
            'यह ईमेल पहले से बना है',
            'This email is already registered',
          );
        case 'invalid-email':
          return l.t('ईमेल सही नहीं है', 'Invalid email');
        case 'weak-password':
          return l.t(
            'पासवर्ड कम से कम 6 अक्षर का हो',
            'Password must be at least 6 characters',
          );
        case 'too-many-requests':
          return l.t(
            'बहुत कोशिशें हो गईं, थोड़ी देर बाद कोशिश करें',
            'Too many attempts, try again later',
          );
        case 'network-request-failed':
          return l.t('इंटरनेट जाँचें', 'Check your internet connection');
      }
      if (e.code == 'account-not-found') {
        return l.t(
          'इस ईमेल से अकाउंट नहीं मिला',
          'No account found with this email',
        );
      }
      return l.t(
        'कुछ गड़बड़ हुई (${e.code})',
        'Something went wrong (${e.code})',
      );
    }
    if (e is FirebaseException) {
      if (e.code == 'permission-denied') {
        return l.t(
          'डेटा सेव नहीं हुआ (अनुमति नहीं)। Firestore नियम जाँचें।',
          'Could not save (permission denied). Check Firestore rules.',
        );
      }
      return l.t('डेटा सेव नहीं हुआ (${e.code})', 'Could not save (${e.code})');
    }
    return l.t('कुछ गड़बड़ हुई', 'Something went wrong');
  }

  Future<void> _run(Lx l, Future<void> Function() action) async {
    _set(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await action();
    } catch (e) {
      _set(() => _error = _msg(e, l));
    } finally {
      _set(() => _busy = false);
    }
  }

  /// ईमेल है तो वही, वरना यूज़रनेम से ईमेल ढूँढें।
  Future<String?> _emailFor(String input) async {
    final v = input.trim();
    if (v.contains('@')) return v;
    final snap = await FirebaseFirestore.instance
        .collection('usernames')
        .doc(v.toLowerCase())
        .get();
    return snap.data()?['email'] as String?;
  }

  Future<void> _login(Lx l) async {
    if (_loginId.text.trim().isEmpty || _password.text.isEmpty) {
      _set(
        () => _error = l.t(
          'यूज़रनेम/ईमेल और पासवर्ड डालें',
          'Enter username/email and password',
        ),
      );
      return;
    }
    await _run(l, () async {
      final email = await _emailFor(_loginId.text);
      if (email == null) {
        throw FirebaseAuthException(code: 'user-not-found');
      }
      final loginKey = 'lock_${_loginId.text.trim().toLowerCase()}';
      final prefs = await SharedPreferences.getInstance();
      final lockedMs = prefs.getInt(loginKey) ?? 0;
      if (lockedMs > DateTime.now().millisecondsSinceEpoch) {
        final left =
            (lockedMs - DateTime.now().millisecondsSinceEpoch) ~/ 1000 + 1;
        throw StateError('locked:$left');
      }
      final UserCredential cred;
      try {
        cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: email,
          password: _password.text,
        );
      } on FirebaseAuthException catch (e) {
        if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
          final p2 = await SharedPreferences.getInstance();
          final key = 'lock_${_loginId.text.trim().toLowerCase()}';
          final cnt = (p2.getInt('$key.cnt') ?? 0) + 1;
          if (cnt >= 5) {
            await p2.setInt(
              key,
              DateTime.now()
                  .add(const Duration(seconds: 30))
                  .millisecondsSinceEpoch,
            );
            await p2.setInt('$key.cnt', 0);
          } else {
            await p2.setInt('$key.cnt', cnt);
          }
        }
        rethrow;
      }
      final okPrefs = await SharedPreferences.getInstance();
      final okKey = 'lock_${_loginId.text.trim().toLowerCase()}';
      await okPrefs.remove(okKey);
      await okPrefs.remove('$okKey.cnt');
      final user = cred.user;
      // verify नहीं: लिंक फिर भेजें, साइन-आउट करें, और साफ़ संदेश दें (भाषा सेटिंग से)।
      if (user != null && !user.emailVerified) {
        try {
          await user.sendEmailVerification();
        } catch (_) {
          // लिंक भेजना fail हो तो भी साइन-आउट ज़रूरी है
        }
        await FirebaseAuth.instance.signOut();
        _set(() {
          _awaitingVerify = true;
          _info = l.t(
            'ईमेल verify नहीं है। पहले लिंक से verify करें (लिंक फिर भेजा गया है)।',
            'Email not verified. Verify with the link first (we sent it again).',
          );
        });
        return;
      }
      if (user != null && user.emailVerified) {
        // vault खोलने के लिए पासवर्ड सिर्फ़ मेमोरी में, थोड़ी देर के लिए।
        SessionVault.hold(_password.text);
      }
      if (user != null && user.emailVerified && mounted) {
        Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
          MaterialPageRoute<void>(
            builder: (_) => AuthGate(
              settings: widget.settings,
              store: context.read<SecureStore>(),
              home: context.read<HomeController>(),
            ),
          ),
          (_) => false,
        );
      }
    });
  }

  Future<void> _signup(Lx l) async {
    final name = _name.text.trim();
    final email = _email.text.trim();
    final username = _username.text.trim().toLowerCase();
    if (_password.text != _password2.text) {
      _set(
        () => _error = l.t(
          'दोनों पासवर्ड एक जैसे डालें',
          'Both passwords must match',
        ),
      );
      return;
    }
    final pw = _password.text;
    final pwOk = pw.length >= 8 && RegExp(r'[0-9]').hasMatch(pw);
    if (name.isEmpty || !email.contains('@') || !pwOk) {
      _set(
        () => _error = l.t(
          'नाम, ईमेल और 6+ अक्षर का पासवर्ड डालें',
          'Enter name, email and a password of 6+ characters',
        ),
      );
      return;
    }
    if (!_usernameRe.hasMatch(username)) {
      _set(
        () => _error = l.t(
          'यूज़रनेम में 3-20 अक्षर: a-z, 0-9, _',
          'Username: 3-20 chars, a-z, 0-9, _ only',
        ),
      );
      return;
    }
    await _run(l, () async {
      final taken =
          (await FirebaseFirestore.instance
                  .collection('usernames')
                  .doc(username)
                  .get())
              .exists;
      if (taken) {
        throw StateError('username-taken');
      }
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: _password.text,
      );
      final user = cred.user;
      if (user != null) {
        await user.updateDisplayName(name);
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
          'username': username,
          'createdAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        // यूज़रनेम सीधे रिज़र्व: बाकी किसी को नहीं मिलेगा।
        await FirebaseFirestore.instance
            .collection('usernames')
            .doc(username)
            .set({'uid': user.uid, 'email': email});
        // users दस्तावेज़ verify के बाद (VerifyPage) लिखा जाता है।
        await user.sendEmailVerification();
      }
      // साइन-आउट नहीं: अकाउंट साइन-इन रहे, और सीधे VerifyPage पर जाएँ।
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
          MaterialPageRoute<void>(
            builder: (_) => VerifyPage(user: user!, settings: widget.settings),
          ),
          (_) => false,
        );
      }
      _set(() {
        _awaitingVerify = true;
        _tab = 1;
        _startVerifyTimer();
        _info = l.t(
          'ईमेल पर verification लिंक भेजा गया है। लिंक पर क्लिक करें, फिर "मैंने verify कर लिया" दबाएँ।',
          'A verification link was sent to your email. Click it, then press "I have verified".',
        );
      });
    }).catchError((e) {
      if (e is StateError && e.message == 'username-taken') {
        _set(
          () => _error = l.t(
            'यह यूज़रनेम पहले से लिया हुआ है',
            'This username is already taken',
          ),
        );
      }
    });
  }

  Future<void> _google(Lx l) async {
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      final gs = GoogleSignIn.instance;
      await gs.initialize();
      final account = await gs.authenticate();
      final email = account.email;
      final byEmail = await FirebaseFirestore.instance
          .collection('usernames')
          .where('email', isEqualTo: email)
          .limit(1)
          .get();
      if (byEmail.docs.isEmpty) {
        if (mounted) {
          setState(
            () => _error = l.t(
              'इस ईमेल से अकाउंट नहीं मिला',
              'No account found with this email',
            ),
          );
        }
        return;
      }
      final gcred = await FirebaseAuth.instance.signInWithCredential(
        GoogleAuthProvider.credential(idToken: account.authentication.idToken),
      );
      // सिर्फ़ साइन-अप वाला अकाउंट (जिसका username भरा हो) लॉगिन करे।
      final gdoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(gcred.user!.uid)
          .get();
      final gname = gdoc.data()?['username'] as String?;
      if (gname == null || gname.isEmpty) {
        await FirebaseAuth.instance.signOut();
        if (mounted) {
          setState(
            () => _error = l.t(
              'इस Gmail से साइन-अप नहीं है। पहले साइन-अप करें।',
              'This Gmail is not signed up. Sign up first.',
            ),
          );
        }
        return;
      }
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
          MaterialPageRoute<void>(
            builder: (_) => AuthGate(
              settings: widget.settings,
              store: context.read<SecureStore>(),
              home: context.read<HomeController>(),
            ),
          ),
          (_) => false,
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = _msg(e, l));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _tabs(List<String> labels, int selected, void Function(int) onPick) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _fieldBg,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onPick(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == selected ? _accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: i == selected
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: i == selected ? _onAccent : _muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // यूज़रनेम की स्थिति: null (कुछ नहीं), 'checking', 'ok', 'taken'.
  String? _usernameState;
  Timer? _usernameTimer;

  void _checkUsername(String raw) {
    _usernameTimer?.cancel();
    final u = raw.trim().toLowerCase();
    if (!_usernameRe.hasMatch(u)) {
      _set(() => _usernameState = null);
      return;
    }
    _set(() => _usernameState = 'checking');
    _usernameTimer = Timer(const Duration(milliseconds: 500), () async {
      final snap = await FirebaseFirestore.instance
          .collection('usernames')
          .doc(u)
          .get();
      if (!mounted) return;
      _set(() => _usernameState = snap.exists ? 'taken' : 'ok');
    });
  }

  // verify होने के बाद पेंडिंग यूज़रनेम रिज़र्व करें (अगर अभी खाली है, या इसी का है)।
  Widget? _usernameSuffix(Lx l) {
    switch (_usernameState) {
      case 'ok':
        return const Icon(Icons.check_circle, color: Color(0xFF1B7F3B));
      case 'taken':
        return const Icon(Icons.cancel, color: Color(0xFFB3261E));
      case 'checking':
        return const Padding(
          padding: EdgeInsets.all(12),
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      default:
        return null;
    }
  }

  // दोनों पासवर्ड मेल खाएँ तो हरा, न खाएँ तो लाल, खाली हो तो सामान्य।
  Color? _pwColor() {
    if (_password2.text.isEmpty) return null;
    return _password.text == _password2.text
        ? const Color(0xFF1B7F3B)
        : const Color(0xFFB3261E);
  }

  Widget _field({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    TextInputType? type,
    bool password = false,
    String? hint,
    Widget? suffix,
    ValueChanged<String>? onChanged,
    Color? borderColor,
  }) {
    OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: c, width: w),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: controller,
        enabled: !_busy,
        onChanged: onChanged,
        keyboardType: type,
        obscureText: password && _obscure,
        style: const TextStyle(color: _text, fontSize: 15),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          labelStyle: const TextStyle(color: _muted),
          floatingLabelStyle: const TextStyle(color: _accent),
          hintStyle: const TextStyle(color: Color(0xFF6F6A78)),
          prefixIcon: Icon(icon, color: _muted),
          suffixIcon: password
              ? IconButton(
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    color: _muted,
                  ),
                  onPressed: () => _set(() => _obscure = !_obscure),
                )
              : suffix,
          filled: true,
          fillColor: _fieldBg,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
          border: border(Colors.transparent, 0),
          enabledBorder: borderColor == null
              ? border(Colors.transparent, 0)
              : border(borderColor, 1.6),
          focusedBorder: border(borderColor ?? _accent, 1.6),
        ),
      ),
    );
  }

  Widget _primary(String text, VoidCallback onTap) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      onPressed: _busy ? null : onTap,
      style: FilledButton.styleFrom(
        backgroundColor: _accent,
        foregroundColor: _onAccent,
        padding: const EdgeInsets.symmetric(vertical: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
  );

  List<Widget> _loginFields(Lx l) => [
    _field(
      label: l.t('यूज़रनेम या ईमेल', 'Username or email'),
      controller: _loginId,
      icon: Icons.person_outline,
      type: TextInputType.emailAddress,
    ),
    _field(
      label: l.t('पासवर्ड', 'Password'),
      controller: _password,
      icon: Icons.lock_outline,
      password: true,
    ),
    Align(
      alignment: Alignment.centerRight,
      child: TextButton(
        onPressed: _busy
            ? null
            : () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ForgotPage(settings: widget.settings),
                ),
              ),
        child: Text(
          l.t('पासवर्ड भूल गए?', 'Forgot password?'),
          style: const TextStyle(color: _accent, fontSize: 13),
        ),
      ),
    ),
    const SizedBox(height: 6),
    _primary(l.t('लॉगिन करें', 'Sign in'), () => _login(l)),
  ];

  Widget _statusBox({
    required bool ok,
    required String title,
    required List<String> lines,
    required String button,
    required VoidCallback onButton,
  }) {
    final c = ok ? const Color(0xFF1B7F3B) : const Color(0xFFB3261E);
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: c, width: 1.5),
          ),
          child: Column(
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
              for (final line in lines)
                Text(
                  line,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _muted, fontSize: 13),
                ),
              const SizedBox(height: 16),
              _primary(button, onButton),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _signupFields(Lx l) {
    if (_awaitingVerify) {
      final left = _verifyStart == null
          ? _verifyWindow
          : _verifyWindow - DateTime.now().difference(_verifyStart!);
      final mins = left.inSeconds.clamp(0, 999999) ~/ 60;
      final secs = left.inSeconds.clamp(0, 999999) % 60;
      final timeStr =
          '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
      if (_verifyState == 'timeout') {
        return [
          _statusBox(
            ok: false,
            title: l.t('समय समाप्त', 'Time is up'),
            lines: [
              l.t('आपका अकाउंट नहीं बना।', 'Your account was not created.'),
              l.t('ईमेल verify नहीं हुआ।', 'Your email was not verified.'),
            ],
            button: l.t('फिर से कोशिश करें', 'Try again'),
            onButton: () => _set(() {
              _awaitingVerify = false;
              _verifyTimer?.cancel();
            }),
          ),
        ];
      }
      if (_verifyState == 'verified') {
        return [
          _statusBox(
            ok: true,
            title: l.t(
              'अकाउंट सफलतापूर्वक बन गया है',
              'Account created successfully',
            ),
            lines: [
              l.t(
                'आपका ईमेल verify हो गया है। अब लॉगिन करें।',
                'Your email is verified. Now sign in.',
              ),
            ],
            button: l.t('लॉगिन पेज पर जाएँ', 'Go to sign-in'),
            onButton: () => _set(() {
              _awaitingVerify = false;
              _tab = 0;
              _verifyTimer?.cancel();
            }),
          ),
        ];
      }
      return [
        Text(
          l.t(
            'verification लिंक आपके ईमेल पर भेजा गया है।',
            'A verification link was sent to your email.',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(color: _muted, fontSize: 13),
        ),
        const SizedBox(height: 8),
        Text(
          '${l.t('यूज़रनेम इस समय तक आपके लिए रखा गया है', 'Your username is held for')}: $timeStr ${l.t('मिनट बाकी', 'min left')}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: _accent, fontSize: 13),
        ),
      ];
    }
    return [
      _field(
        label: l.t('पूरा नाम', 'Full name'),
        controller: _name,
        icon: Icons.badge_outlined,
      ),
      _field(
        label: l.t('ईमेल', 'Email'),
        controller: _email,
        icon: Icons.mail_outline,
        type: TextInputType.emailAddress,
        hint: 'you@gmail.com',
      ),
      _field(
        label: l.t('यूज़रनेम', 'Username'),
        controller: _username,
        icon: Icons.alternate_email,
        hint: 'ashish_home',
        suffix: _usernameSuffix(l),
        onChanged: _checkUsername,
      ),
      _field(
        label: l.t('पासवर्ड बनाएँ', 'Create password'),
        controller: _password,
        icon: Icons.lock_outline,
        password: true,
        borderColor: _pwColor(),
      ),
      _field(
        label: l.t('पासवर्ड दोबारा डालें', 'Confirm password'),
        controller: _password2,
        icon: Icons.lock_outline,
        password: true,
        borderColor: _pwColor(),
        onChanged: (_) => _set(() {}),
      ),
      if (_password2.text.isNotEmpty && _password.text != _password2.text)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            l.t('पासवर्ड मेल नहीं खाता।', 'Passwords do not match.'),
            style: const TextStyle(color: Color(0xFFB3261E), fontSize: 12),
          ),
        ),
      const SizedBox(height: 6),
      _primary(l.t('अकाउंट बनाएँ', 'Create account'), () => _signup(l)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.settings,
      builder: (context, _) {
        final hindi = widget.settings.value.hindi;
        final l = Lx(hindi);
        return Scaffold(
          backgroundColor: _bg,
          appBar: AppBar(
            backgroundColor: _bg,
            elevation: 0,
            actions: [
              TextButton(
                onPressed: () => widget.settings.update(
                  widget.settings.value.copyWith(hindi: !hindi),
                ),
                child: Text(
                  hindi ? 'English' : 'हिंदी',
                  style: const TextStyle(color: _muted),
                ),
              ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
              children: [
                Center(
                  child: Container(
                    width: 96,
                    height: 96,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _fieldBg,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: _accent, width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.45),
                          blurRadius: 22,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.asset(
                        'assets/images/app_logo.png',
                        fit: BoxFit.contain,
                        cacheWidth: 300,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Center(
                  child: Text(
                    'GSTAR HOME',
                    style: TextStyle(
                      color: _text,
                      fontSize: 22,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Center(
                  child: Text(
                    l.t(
                      'अपने घर को कहीं से भी नियंत्रित करें',
                      'Control your home from anywhere',
                    ),
                    style: const TextStyle(color: _muted, fontSize: 13),
                  ),
                ),
                const SizedBox(height: 26),
                _tabs(
                  [
                    l.t('लॉगिन', 'Sign in'),
                    l.t('अकाउंट बनाएँ', 'Create account'),
                  ],
                  _tab,
                  (i) => _set(() {
                    _tab = i;
                    _error = null;
                    _info = null;
                    _awaitingVerify = false;
                  }),
                ),
                const SizedBox(height: 18),
                ...(_tab == 0 ? _loginFields(l) : _signupFields(l)),
                if (_busy) ...[
                  const SizedBox(height: 14),
                  const Center(
                    child: CircularProgressIndicator(color: _accent),
                  ),
                ],
                if (_info != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _info!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _ok, fontSize: 13),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _danger, fontSize: 13),
                  ),
                ],
                const SizedBox(height: 24),
                Row(
                  children: [
                    const Expanded(child: Divider(color: Color(0xFF49454F))),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        l.t('या', 'or'),
                        style: const TextStyle(color: _muted, fontSize: 12),
                      ),
                    ),
                    const Expanded(child: Divider(color: Color(0xFF49454F))),
                  ],
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: _busy ? null : () => _google(l),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _text,
                      side: const BorderSide(color: Color(0xFF938F99)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: Text(
                      l.t('Google से जारी रखें', 'Continue with Google'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
