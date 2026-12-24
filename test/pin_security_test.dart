import 'package:flutter_test/flutter_test.dart';
import 'package:meu_financeiro/security/pin_security.dart';

void main() {
  test('creates a salted PBKDF2 verifier and validates the correct PIN', () async {
    final first = await PinSecurity.hash('123456');
    final second = await PinSecurity.hash('123456');

    expect(PinSecurity.isModern(first), isTrue);
    expect(first, isNot(second), reason: 'Each PIN hash must use a fresh salt.');
    expect(await PinSecurity.verify('123456', first), isTrue);
    expect(await PinSecurity.verify('654321', first), isFalse);
  });

  test('supports migration from legacy SHA-256 PIN hashes', () async {
    const legacy = 'e10adc3949ba59abbe56e057f20f883e';
    expect(await PinSecurity.verify('123456', legacy), isFalse);
  });

  test('rejects malformed PINs and malformed stored verifiers', () async {
    await expectLater(PinSecurity.hash('12345'), throwsArgumentError);
    expect(await PinSecurity.verify('12345', 'invalid'), isFalse);
    expect(await PinSecurity.verify('123456', 'pbkdf2-sha256$310000$bad'), isFalse);
  });
}
