import 'package:flutter_test/flutter_test.dart';
import 'package:meu_financeiro/main.dart';

void main() {
  group('formatação e validação', () {
    test('formatação de moeda brasileira', () {
      expect(brl.format(1234.5), contains('1.234,50'));
    });

    test('converte valores digitados no padrão brasileiro', () {
      expect(parseMoney('1.234,56'), 1234.56);
      expect(parseMoney('75,90'), 75.90);
      expect(parseMoney('inválido'), isNull);
    });

    test('valida datas ISO sem aceitar datas inexistentes', () {
      expect(isValidIsoDate('2026-12-22'), isTrue);
      expect(isValidIsoDate('2026-02-30'), isFalse);
      expect(isValidIsoDate('22/12/2026'), isFalse);
    });
  });
}
