import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

/// Password-based, authenticated backup envelope.
/// The salt and nonce are public; the password is never stored in the file.
class BackupCrypto {
  static const format = 'bolso-zen-encrypted-backup-v1';
  static const _iterations = 600000;
  // Keep creation and restoration limits symmetric while this flow is memory-based.
  static const maxPayloadBytes = 50 * 1024 * 1024;
  static final _cipher = AesGcm.with256bits();

  static Future<Map<String, Object?>> encrypt(
    Map<String, dynamic> payload,
    String password,
  ) async {
    _validatePassword(password);
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final nonce = List<int>.generate(12, (_) => random.nextInt(256));
    final kdf = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: _iterations,
      bits: 256,
    );
    final key = await kdf.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
    final cleartext = utf8.encode(jsonEncode(payload));
    if (cleartext.isEmpty || cleartext.length > maxPayloadBytes) {
      throw ArgumentError('Backup excede o limite seguro de 50 MB. Exporte dados menores ou divida o histórico antes de continuar.');
    }
    final box = await _cipher.encrypt(
      cleartext,
      secretKey: key,
      nonce: nonce,
      aad: utf8.encode(format),
    );
    return {
      'format': format,
      'kdf': 'PBKDF2-HMAC-SHA256',
      'iterations': _iterations,
      'cipher': 'AES-256-GCM',
      'salt': base64Encode(salt),
      'nonce': base64Encode(box.nonce),
      'ciphertext': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    };
  }

  static Future<Map<String, dynamic>> decrypt(
    Map<String, dynamic> envelope,
    String password,
  ) async {
    _validatePassword(password);
    if (envelope['format'] != format ||
        envelope['kdf'] != 'PBKDF2-HMAC-SHA256' ||
        envelope['cipher'] != 'AES-256-GCM' ||
        envelope['iterations'] != _iterations) {
      throw const FormatException('Formato de backup criptografado inválido.');
    }

    List<int> decodeField(String key, {required int length}) {
      final value = envelope[key];
      if (value is! String) throw FormatException('Campo $key inválido.');
      final bytes = base64Decode(value);
      if (bytes.length != length) throw FormatException('Campo $key inválido.');
      return bytes;
    }

    final salt = decodeField('salt', length: 16);
    final nonce = decodeField('nonce', length: 12);
    final ciphertextValue = envelope['ciphertext'];
    final macBytes = decodeField('mac', length: 16);
    if (ciphertextValue is! String) {
      throw const FormatException('Conteúdo do backup inválido.');
    }
    final ciphertext = base64Decode(ciphertextValue);
    if (ciphertext.isEmpty || ciphertext.length > maxPayloadBytes) {
      throw const FormatException('Tamanho do backup inválido.');
    }

    final key = await Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: _iterations,
      bits: 256,
    ).deriveKeyFromPassword(password: password, nonce: salt);
    final cleartext = await _cipher.decrypt(
      SecretBox(ciphertext, nonce: nonce, mac: Mac(macBytes)),
      secretKey: key,
      aad: utf8.encode(format),
    );
    final decoded = jsonDecode(utf8.decode(cleartext));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Dados do backup inválidos.');
    }
    return decoded;
  }

  static void _validatePassword(String password) {
    if (password.length < 12) {
      throw ArgumentError('A senha do backup precisa ter pelo menos 12 caracteres.');
    }
  }
}
