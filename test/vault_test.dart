import 'package:esp32_controller/vault.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('सही पासवर्ड से डेटा खुलता है', () async {
    final enc = await Vault.encrypt('board-token-123', 'my-pass-1');
    final dec = await Vault.decrypt(enc, 'my-pass-1');
    expect(dec, 'board-token-123');
  });

  test('गलत पासवर्ड से null आता है', () async {
    final enc = await Vault.encrypt('secret', 'right-pass');
    final dec = await Vault.decrypt(enc, 'wrong-pass');
    expect(dec, isNull);
  });

  test('हर बार नया nonce: एक ही डेटा का ciphertext अलग आता है', () async {
    final a = await Vault.encrypt('same', 'pw');
    final b = await Vault.encrypt('same', 'pw');
    expect(a['ct'] == b['ct'], isFalse);
    expect(a['nonce'] == b['nonce'], isFalse);
  });
}
