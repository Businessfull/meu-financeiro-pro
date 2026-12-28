import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:meu_financeiro/main.dart';
import 'package:meu_financeiro/security/backup_crypto.dart';
import 'package:meu_financeiro/security/pin_security.dart';
import 'package:timezone/data/latest.dart' as tzdata;

void main() {
  setUpAll(() {
    tzdata.initializeTimeZones();
  });

  group('segurança do PIN', () {
    test('gera hash PBKDF2 com salt aleatório e valida PIN correto', () async {
      final first = await PinSecurity.hash('123456');
      final second = await PinSecurity.hash('123456');
      expect(PinSecurity.isModern(first), isTrue);
      expect(first, isNot(second));
      expect(await PinSecurity.verify('123456', first), isTrue);
      expect(await PinSecurity.verify('654321', first), isFalse);
    });
    test('rejeita hash moderno malformado sem lançar exceção', () async {
      expect(await PinSecurity.verify('123456', r'pbkdf2-sha256$600000$not-base64$bad'), isFalse);
    });
    test('rejeita PIN com tamanho inválido', () async {
      expect(await PinSecurity.verify('12345', List<String>.filled(64, '0').join()), isFalse);
      await expectLater(PinSecurity.hash('12345'), throwsArgumentError);
    });
  });
  group('criptografia de backup', () {
    final payload = <String, dynamic>{
      'format': 'meu-financeiro-backup-v1',
      'transactions': <dynamic>[], 'goals': <dynamic>[], 'categories': <dynamic>[],
    };
    test('criptografa e restaura o conteúdo sem alterar os dados', () async {
      final envelope = await BackupCrypto.encrypt(payload, 'Senha-forte-2026!');
      expect(envelope['format'], BackupCrypto.format);
      expect(await BackupCrypto.decrypt(envelope, 'Senha-forte-2026!'), payload);
    });
    test('rejeita senha incorreta', () async {
      final envelope = await BackupCrypto.encrypt(payload, 'Senha-forte-2026!');
      await expectLater(BackupCrypto.decrypt(envelope, 'Outra-senha-2026!'), throwsA(anything));
    });
    test('rejeita conteúdo adulterado', () async {
      final envelope = await BackupCrypto.encrypt(payload, 'Senha-forte-2026!');
      final changed = Map<String, dynamic>.from(envelope);
      final ciphertext = changed['ciphertext'] as String;
      changed['ciphertext'] = ciphertext.substring(0, ciphertext.length - 4) + 'AAAA';
      await expectLater(BackupCrypto.decrypt(changed, 'Senha-forte-2026!'), throwsA(anything));
    });
    test('rejeita senha curta antes de criptografar', () async {
      await expectLater(BackupCrypto.encrypt(payload, 'curta'), throwsArgumentError);
    });
    test('não cria backup maior que o limite aceito na restauração', () async {
      final largePayload = <String, dynamic>{'data': List<String>.filled(BackupCrypto.maxPayloadBytes + 1, 'x').join()};
      await expectLater(BackupCrypto.encrypt(largePayload, 'Senha-forte-2026!'), throwsArgumentError);
    });
  });
  group('responsividade', () {
    test('usa margens compactas em celulares pequenos', () {
      expect(pageHorizontalPadding(320), 16);
      expect(pageHorizontalPadding(359), 16);
      expect(pageHorizontalPadding(360), 20);
      expect(pageHorizontalPadding(412), 20);
      expect(pageHorizontalPadding(600), 28);
    });

    test('limita largura dos formulários sem ultrapassar a tela', () {
      expect(dialogContentWidth(320), 272);
      expect(dialogContentWidth(360), 312);
      expect(dialogContentWidth(600), 520);
      expect(dialogContentWidth(900), 520);
    });
  });

  group('integridade do saldo inicial', () {
    test('aceita valores válidos e rejeita dados financeiros inválidos', () {
      expect(parseOpeningBalanceValue('2350.75'), 2350.75);
      expect(parseOpeningBalanceValue(0), 0);
      expect(() => parseOpeningBalanceValue('-1'), throwsFormatException);
      expect(() => parseOpeningBalanceValue('NaN'), throwsFormatException);
      expect(() => parseOpeningBalanceValue(double.infinity), throwsFormatException);
      expect(() => parseOpeningBalanceValue('inválido'), throwsFormatException);
    });
  });

  group('nome de arquivo de backup', () {
    test('gera nomes distintos para backups feitos no mesmo dia', () {
      final first = backupFileName(DateTime(2026, 12, 28, 12, 0, 0, 100));
      final second = backupFileName(DateTime(2026, 12, 28, 12, 0, 0, 101));
      expect(first, isNot(second));
      expect(first, startsWith('bolso-zen-backup-20261228-'));
      expect(first, endsWith('.bzen'));
    });
  });

  group('identidade visual de estabelecimentos', () {
    test('reconhece marcas populares e mantém identidade por categoria', () {
      expect(merchantIdentity('Netflix mensal', 'Assinaturas').mark, 'N');
      expect(merchantIdentity('Spotify Premium', 'Assinaturas').color, const Color(0xFF1DB954));
      expect(merchantIdentity('Uber Eats', 'Alimentação').mark, 'UE');
      expect(merchantIdentity('Compra no mercado', 'Supermercado').icon, Icons.shopping_cart_rounded);
      expect(merchantIdentity('Pagamento recebido', 'Salário').color, const Color(0xFF35D6A0));
      expect(green, const Color(0xFF35D6A0));
      expect(blue, const Color(0xFF9B5CFF));
    });
  });

  group('identidade de categorias', () {
    test('ignora espaços extras e diferenças de maiúsculas sem misturar tipos', () {
      expect(
        categoryIdentityKey('Saída', '  Academia  '),
        categoryIdentityKey('Saída', 'academia'),
      );
      expect(
        categoryIdentityKey('Saída', 'Academia'),
        isNot(categoryIdentityKey('Entrada', 'Academia')),
      );
      expect(categoryIdentityKey('Saída', '  Netflix   Premium  '),
          'Saída::netflix premium');
    });
  });

  group('validações financeiras', () {
    test('máscara monetária agrupa milhares e aceita centavos', () {
      const formatter = BrazilianMoneyInputFormatter();
      final grouped = formatter.formatEditUpdate(
        const TextEditingValue(text: ''),
        const TextEditingValue(text: '1000'),
      );
      expect(grouped.text, '1.000');
      final cents = formatter.formatEditUpdate(
        grouped,
        const TextEditingValue(text: '1000,50'),
      );
      expect(cents.text, '1.000,50');
      expect(parseMoney(cents.text), 1000.50);
      expect(formatter.formatEditUpdate(cents, const TextEditingValue(text: '')).text, '');
    });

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
      expect(parseMoney('R\$ 1.234,56'), 1234.56);
      expect(parseMoney('1.234.567,89'), 1234567.89);
      expect(parseMoney('1,2'), 1.2);
      expect(parseMoney('1,234'), isNull);
      expect(parseMoney('1.23.4'), isNull);
      expect(parseMoney('1,2,3'), isNull);
      expect(parseMoney('12..50'), isNull);
      expect(parseMoney('0,00'), 0);
    });

    test('exige exatamente seis números para o PIN', () {
      expect(isValidPin('123456'), isTrue);
      expect(isValidPin('12345'), isFalse);
      expect(isValidPin('1234567'), isFalse);
      expect(isValidPin('12a456'), isFalse);
      expect(isValidPin(''), isFalse);
    });

    test('aceita prazo brasileiro e converte para ISO sem aceitar data impossível', () {
      expect(parseDateInputToIso('13/04/2027'), '2027-04-13');
      expect(parseDateInputToIso('2027-04-13'), '2027-04-13');
      expect(dateInputText('2027-04-13'), '13/04/2027');
      expect(parseDateInputToIso('31/02/2027'), isNull);
      expect(parseDateInputToIso(''), '');
    });

    test('valida datas ISO sem aceitar datas inexistentes', () {
      expect(isValidIsoDate('2026-12-22'), isTrue);
      expect(isValidIsoDate('2026-02-30'), isFalse);
      expect(isValidIsoDate('22/12/2026'), isFalse);
    });

    test('não permite guardar além do valor restante da meta', () {
      expect(canAddToGoal(target: 1000, saved: 750, amount: 250), isTrue);
      expect(canAddToGoal(target: 1000, saved: 750, amount: 251), isFalse);
      expect(canAddToGoal(target: 1000, saved: 1000, amount: 1), isFalse);
      expect(canAddToGoal(target: 0, saved: 0, amount: 1), isFalse);
    });

    test('calcula saldo atual com saldo inicial e apenas movimentações efetivadas', () {
      final transactions = [
        Tx(type: 'Entrada', date: '2026-12-22', category: 'Salário', description: 'Salário', status: 'Recebido', amount: 200),
        Tx(type: 'Entrada', date: '2026-12-22', category: 'Outras entradas', description: 'Pendente', status: 'Pendente', amount: 500),
        Tx(type: 'Saída', date: '2026-12-22', category: 'Alimentação', description: 'Mercado', status: 'Pago', amount: 50),
        Tx(type: 'Saída', date: '2026-12-22', category: 'Transporte', description: 'Pendente', status: 'Pendente', amount: 30),
      ];

      expect(calculateCurrentBalance(1000, transactions), 1150);
      expect(calculateCurrentBalance(0, <Tx>[]), 0);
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

  group('validação de backups', () {
    test('rejeita formato de backup desconhecido antes de acessar o banco', () async {
      await expectLater(
        Store.restore({'format': 'formato-invalido'}),
        throwsA(isA<Exception>()),
      );
    });

    test('rejeita backup sem todas as tabelas obrigatórias', () async {
      await expectLater(
        Store.restore({
          'format': 'meu-financeiro-backup-v1',
          'transactions': <dynamic>[],
          'goals': <dynamic>[],
        }),
        throwsA(isA<Exception>()),
      );
    });

    test('rejeita lançamento com valor zero', () async {
      await expectLater(
        Store.restore({
          'format': 'meu-financeiro-backup-v1',
          'transactions': [
            {
              'id': 1,
              'type': 'Saída',
              'date': '2026-12-22',
              'category': 'Alimentação',
              'description': 'Compra',
              'status': 'Pago',
              'amount': 0,
            },
          ],
          'goals': <dynamic>[],
          'categories': [
            {'id': 1, 'name': 'Alimentação', 'type': 'Saída'},
          ],
        }),
        throwsA(isA<Exception>()),
      );
    });

    test('rejeita identificadores repetidos no backup', () async {
      Map<String, Object?> transaction(int id) => {
        'id': id,
        'type': 'Saída',
        'date': '2026-12-22',
        'category': 'Alimentação',
        'description': 'Compra',
        'status': 'Pago',
        'amount': 25.50,
      };

      await expectLater(
        Store.restore({
          'format': 'meu-financeiro-backup-v1',
          'transactions': [transaction(1), transaction(1)],
          'goals': <dynamic>[],
          'categories': [
            {'id': 1, 'name': 'Alimentação', 'type': 'Saída'},
          ],
        }),
        throwsA(isA<Exception>()),
      );
    });

    test('rejeita lançamento que referencia categoria inexistente', () async {
      await expectLater(
        Store.restore({
          'format': 'meu-financeiro-backup-v1',
          'transactions': [
            {
              'id': 1,
              'type': 'Saída',
              'date': '2026-12-22',
              'category': 'Categoria apagada',
              'description': 'Compra',
              'status': 'Pago',
              'amount': 25.50,
            },
          ],
          'goals': <dynamic>[],
          'categories': [
            {'id': 1, 'name': 'Alimentação', 'type': 'Saída'},
          ],
        }),
        throwsA(isA<Exception>()),
      );
    });
 
    test('rejeita categorias duplicadas sem diferenciar maiúsculas', () async {
      await expectLater(
        Store.restore({
          'format': 'meu-financeiro-backup-v1',
          'transactions': <dynamic>[],
          'goals': <dynamic>[],
          'categories': [
            {'id': 1, 'name': 'Alimentação', 'type': 'Saída'},
            {'id': 2, 'name': 'alimentação', 'type': 'Saída'},
          ],
        }),
        throwsA(isA<Exception>()),
      );
    });

    test('rejeita meta com valor guardado acima do objetivo', () async {
      await expectLater(
        Store.restore({
          'format': 'meu-financeiro-backup-v1',
          'transactions': <dynamic>[],
          'goals': [
            {
              'id': 1,
              'name': 'Reserva',
              'deadline': '',
              'target': 1000,
              'saved': 1001,
            },
          ],
          'categories': <dynamic>[],
        }),
        throwsA(isA<Exception>()),
      );
    });

    test('rejeita meta com valor guardado negativo', () async {
      await expectLater(
        Store.restore({
          'format': 'meu-financeiro-backup-v1',
          'transactions': <dynamic>[],
          'goals': [
            {
              'id': 1,
              'name': 'Reserva',
              'deadline': '',
              'target': 1000,
              'saved': -1,
            },
          ],
          'categories': <dynamic>[],
        }),
        throwsA(isA<Exception>()),
      );
    });

    test('rejeita prazo inexistente em meta', () async {
      await expectLater(
        Store.restore({
          'format': 'meu-financeiro-backup-v1',
          'transactions': <dynamic>[],
          'goals': [
            {
              'id': 1,
              'name': 'Reserva',
              'deadline': '2026-02-30',
              'target': 1000,
              'saved': 0,
            },
          ],
          'categories': <dynamic>[],
        }),
        throwsA(isA<Exception>()),
      );
    });

    test('rejeita situação incompatível com tipo de lançamento', () async {
      await expectLater(
        Store.restore({
          'format': 'meu-financeiro-backup-v1',
          'transactions': [
            {
              'id': 1,
              'type': 'Entrada',
              'date': '2026-12-22',
              'category': 'Salário',
              'description': 'Pagamento',
              'status': 'Pago',
              'amount': 100,
            },
          ],
          'goals': <dynamic>[],
          'categories': [
            {'id': 1, 'name': 'Salário', 'type': 'Entrada'},
          ],
        }),
        throwsA(isA<Exception>()),
      );
    });
  });

  group('formatação monetária brasileira', () {
    test('formata milhares sem exigir apagar o valor digitado', () {
      const formatter = BrazilianMoneyInputFormatter();
      final formatted = formatter.formatEditUpdate(
        const TextEditingValue(text: ''),
        const TextEditingValue(
          text: '2000',
          selection: TextSelection.collapsed(offset: 4),
        ),
      );
      expect(formatted.text, '2.000');
      expect(parseMoney(formatted.text), 2000);
    });

    test('mantém casas decimais digitadas e interpreta centavos', () {
      const formatter = BrazilianMoneyInputFormatter();
      final formatted = formatter.formatEditUpdate(
        const TextEditingValue(text: '2.000'),
        const TextEditingValue(
          text: '2000,50',
          selection: TextSelection.collapsed(offset: 7),
        ),
      );
      expect(formatted.text, '2.000,50');
      expect(parseMoney(formatted.text), 2000.50);
    });
  });

  group('tela de desbloqueio por PIN', () {
    testWidgets('campo aceita digitação e botão valida PIN incompleto', (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        'pin_hash_v2': sha256.convert(utf8.encode('123456')).toString(),
      });
      await tester.pumpWidget(MaterialApp(
        home: PinGate(onUnlock: () {}),
      ));

      final field = find.byType(TextField);
      await tester.enterText(field, '12345');
      expect(tester.widget<TextField>(field).controller!.text, '12345');
      await tester.tap(find.text('Desbloquear'));
      await tester.pump();

      expect(find.text('Digite os 6 números do PIN'), findsOneWidget);

      await tester.enterText(field, '123456');
      await tester.pump();
      expect(find.text('Digite os 6 números do PIN'), findsNothing);
    });

    testWidgets('PIN correto aciona o desbloqueio', (tester) async {
      SharedPreferences.setMockInitialValues({
        'pin_hash': sha256.convert(utf8.encode('123456')).toString(),
      });
      var unlocked = false;
      await tester.pumpWidget(MaterialApp(
        home: PinGate(onUnlock: () => unlocked = true),
      ));

      await tester.enterText(find.byType(TextField), '123456');
      await tester.tap(find.text('Desbloquear'));
      await tester.pumpAndSettle();

      expect(unlocked, isTrue);
    });
  });

}
