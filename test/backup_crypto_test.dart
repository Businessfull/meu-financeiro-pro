import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:meu_financeiro/security/backup_crypto.dart';

void main() {
  const password = 'Senha-forte-do-backup-2026!';

  test('encrypted backup round-trips and does not expose financial fields', () async {
    final source = <String, dynamic>{
      'format': 'meu-financeiro-backup-v1',
      'initialBalance': 1250.50,
      'transactions': [
        {'description': 'Consulta médica confidencial', 'amount': 250.0},
      ],
      'goals': <dynamic>[],
      'categories': <dynamic>[],
    };

    final envelope = await BackupCrypto.encrypt(source, password);
    final serialized = jsonEncode(envelope);
    expect(serialized, contains('AES-256-GCM'));
    expect(serialized, isNot(contains('Consulta médica confidencial')));
    expect(serialized, isNot(contains('1250.5')));

    final restored = await BackupCrypto.decrypt(envelope, password);
    expect(restored, source);
  });

  test('rejects a wrong password and modified ciphertext', () async {
    final envelope = await BackupCrypto.encrypt({'value': 'private'}, password);

    await expectLater(
      BackupCrypto.decrypt(envelope, 'Outra-senha-incorreta-2026'),
      throwsA(anything),
    );

    final modified = Map<String, dynamic>.from(envelope);
    final ciphertext = modified['ciphertext'] as String;
    final bytes = base64Decode(ciphertext);
    bytes[0] ^= 1;
    modified['ciphertext'] = base64Encode(bytes);
    await expectLater(
      BackupCrypto.decrypt(modified, password),
      throwsA(anything),
    );
  });

  test('rejects malformed envelope metadata and encoded fields', () async {
    final valid = await BackupCrypto.encrypt({'value': 'private'}, password);

    final wrongFormat = Map<String, dynamic>.from(valid)
      ..['format'] = 'unknown-format';
    await expectLater(
      BackupCrypto.decrypt(wrongFormat, password),
      throwsA(isA<FormatException>()),
    );

    final invalidSalt = Map<String, dynamic>.from(valid)..['salt'] = '%%%';
    await expectLater(
      BackupCrypto.decrypt(invalidSalt, password),
      throwsA(anything),
    );

    final shortNonce = Map<String, dynamic>.from(valid)
      ..['nonce'] = base64Encode(List<int>.filled(11, 0));
    await expectLater(
      BackupCrypto.decrypt(shortNonce, password),
      throwsA(isA<FormatException>()),
    );

    final shortMac = Map<String, dynamic>.from(valid)
      ..['mac'] = base64Encode(List<int>.filled(15, 0));
    await expectLater(
      BackupCrypto.decrypt(shortMac, password),
      throwsA(isA<FormatException>()),
    );

    final emptyCiphertext = Map<String, dynamic>.from(valid)
      ..['ciphertext'] = '';
    await expectLater(
      BackupCrypto.decrypt(emptyCiphertext, password),
      throwsA(isA<FormatException>()),
    );
  });

  test('requires a long password', () async {
    await expectLater(
      BackupCrypto.encrypt({'value': 1}, 'curta'),
      throwsArgumentError,
    );
  });
}
