import 'package:flutter_test/flutter_test.dart';
import 'package:meu_financeiro/main.dart';
import 'package:timezone/data/latest.dart' as tzdata;

void main() {
  setUpAll(() {
    tzdata.initializeTimeZones();
  });

  group('validações financeiras', () {
    test('formata entrada monetária automaticamente', () {
      expect(moneyInputText(1200), '1.200,00');
      expect(parseMoney(moneyInputText(1200)), 1200);
    });

    test('formata moeda brasileira', () {
      expect(brl.format(1234.5), contains('1.234,50'));
    });

    test('converte valores digitados no padrão brasileiro', () {
      expect(parseMoney('1.234,56'), 1234.56);
      expect(parseMoney('75,90'), 75.90);
      expect(parseMoney('12.5'), 12.5);
      expect(parseMoney('1234.56'), 1234.56);
      expect(parseMoney('1.234'), 1234);
      expect(parseMoney('1.234,56'), 1234.56);
      expect(parseMoney('1e999'), isNull);
      expect(parseMoney('inválido'), isNull);
      expect(parseMoney('0,00'), 0);
    });

    test('valida datas ISO sem aceitar datas inexistentes', () {
      expect(isValidIsoDate('2026-12-22'), isTrue);
      expect(isValidIsoDate('2026-02-30'), isFalse);
      expect(isValidIsoDate('22/12/2026'), isFalse);
    });

    test('usa horário de Brasília para o relógio do aplicativo', () {
      expect(nowBrazil().timeZoneOffset, const Duration(hours: -3));
    });

    test('converte timestamp UTC para horário de Brasília', () {
      expect(formatBrazilTimestamp('2026-12-22T12:00:00Z'), '22/12/2026 09:00');
    });

    test('gera chave mensal no formato esperado', () {
      expect(monthKey(DateTime(2026, 12, 22)), '2026-12');
    });
  });
}
