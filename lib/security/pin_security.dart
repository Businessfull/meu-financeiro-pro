import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as legacy_crypto;
import 'package:cryptography/cryptography.dart';

/// Salted PIN verifier with a compatibility path for existing SHA-256 hashes.
class PinSecurity {
  static const _prefix = 'pbkdf2-sha256';
  static const _iterations = 310000;
  static final _kdf = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: _iterations,
    bits: 256,
  );

  static bool isModern(String value) =>
      value.startsWith('$_prefix\$$_iterations\$');

  static Future<String> hash(String pin) async {
    _validate(pin);
    final salt = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    final key = await _kdf.deriveKeyFromPassword(password: pin, nonce: salt);
    final derived = await key.extractBytes();
    return '$_prefix\$$_iterations\$' + base64Encode(salt) + r'$' + base64Encode(derived);
  }

  static Future<bool> verify(String pin, String stored) async {
    if (!RegExp(r'^\d{6}$').hasMatch(pin)) return false;
    if (isModern(stored)) {
      final fields = stored.split(r'$');
      if (fields.length != 4 || fields[0] != _prefix ||
          fields[1] != '$_iterations') return false;
      try {
        final salt = base64Decode(fields[2]);
        final expected = base64Decode(fields[3]);
        if (salt.length != 16 || expected.length != 32) return false;
        final actual = await (await _kdf.deriveKeyFromPassword(
          password: pin,
          nonce: salt,
        )).extractBytes();
        return _constantTimeEquals(actual, expected);
      } on FormatException {
        return false;
      }
    }

    // One-time compatibility for installations storing SHA-256(pin).
    if (!RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(stored)) return false;
    final expected = <int>[
      for (var i = 0; i < stored.length; i += 2)
        int.parse(stored.substring(i, i + 2), radix: 16),
    ];
    final actual = legacy_crypto.sha256.convert(utf8.encode(pin)).bytes;
    return _constantTimeEquals(actual, expected);
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }

  static void _validate(String pin) {
    if (!RegExp(r'^\d{6}$').hasMatch(pin)) {
      throw ArgumentError('O PIN precisa ter exatamente 6 números.');
    }
  }
}
