import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'account_panel.dart';
import 'login_page.dart';

/// नाम और यूज़रनेम दोनों एडिट करें। यूज़रनेम पर टिक (उपलब्ध) या क्रॉस (किसी और का)।
Future<void> openProfileEdit(
  BuildContext context,
  User user,
  bool hindi,
) async {
  final l = Lx(hindi);
  final nameCtl = TextEditingController(text: user.displayName ?? '');
  final snap = await FirebaseFirestore.instance
      .collection('users')
      .doc(user.uid)
      .get();
  final oldName = (snap.data()?['username'] as String?) ?? '';
  final userCtl = TextEditingController(text: oldName);
  String? taken; // null: जाँच नहीं, 'ok': उपलब्ध, 'taken': किसी और का
  String? err;
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) {
        Future<void> check(String raw) async {
          final u = raw.trim().toLowerCase();
          if (u == oldName || !RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(u)) {
            setD(() => taken = null);
            return;
          }
          final doc = await FirebaseFirestore.instance
              .collection('usernames')
              .doc(u)
              .get();
          setD(() => taken = doc.exists ? 'taken' : 'ok');
        }

        Color? c = taken == 'ok'
            ? const Color(0xFF1B7F3B)
            : taken == 'taken'
            ? const Color(0xFFB3261E)
            : null;
        return AlertDialog(
          title: Text(l.t('प्रोफ़ाइल बदलें', 'Edit profile')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtl,
                decoration: InputDecoration(labelText: l.t('नाम', 'Name')),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: userCtl,
                onChanged: check,
                decoration: InputDecoration(
                  labelText: l.t('यूज़रनेम', 'Username'),
                  enabledBorder: c == null
                      ? null
                      : OutlineInputBorder(
                          borderSide: BorderSide(color: c, width: 1.5),
                        ),
                  focusedBorder: c == null
                      ? null
                      : OutlineInputBorder(
                          borderSide: BorderSide(color: c, width: 1.5),
                        ),
                  suffixIcon: taken == null
                      ? null
                      : Icon(
                          taken == 'ok' ? Icons.check_circle : Icons.cancel,
                          color: c,
                        ),
                ),
              ),
              if (taken == 'ok')
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l.t(
                      'यह यूज़रनेम उपलब्ध है।',
                      'This username is available.',
                    ),
                    style: const TextStyle(
                      color: Color(0xFF1B7F3B),
                      fontSize: 12,
                    ),
                  ),
                ),
              if (taken == 'taken')
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l.t(
                      'यह यूज़रनेम किसी और के पास है।',
                      'This username is taken by someone else.',
                    ),
                    style: const TextStyle(
                      color: Color(0xFFB3261E),
                      fontSize: 12,
                    ),
                  ),
                ),
              if (err != null)
                Text(
                  err!,
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l.t('रद्द करें', 'Cancel')),
            ),
            FilledButton(
              onPressed: taken == 'taken'
                  ? null
                  : () async {
                      try {
                        final newName = nameCtl.text.trim();
                        if (newName.isNotEmpty &&
                            newName != (user.displayName ?? '')) {
                          await user.updateDisplayName(newName);
                        }
                        final newU = userCtl.text.trim().toLowerCase();
                        if (newU.isNotEmpty && newU != oldName) {
                          await applyUsername(user, oldName, newU);
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                      } catch (e) {
                        setD(() => err = '$e');
                      }
                    },
              child: Text(l.t('सेव करें', 'Save')),
            ),
          ],
        );
      },
    ),
  );
}
