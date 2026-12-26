import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:meu_financeiro/main.dart' as app;

String _date(int day) {
  final now = tz.TZDateTime.now(tz.getLocation('America/Sao_Paulo'));
  final value = tz.TZDateTime(now.location, now.year, now.month, day);
  return '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
}

Future<void> _seedVisualDemoData() async {
  debugPrint('[CI] Iniciando preparação dos dados SQLCipher.');
  tzdata.initializeTimeZones();
  final today = tz.TZDateTime.now(tz.getLocation('America/Sao_Paulo')).day;
  final fixtures = <app.Tx>[
    app.Tx(type: 'Entrada', date: _date(today), category: 'Salário', description: '[CI DEMO] Salário', status: 'Recebido', amount: 4200),
    app.Tx(type: 'Saída', date: _date(today), category: 'Assinaturas', description: '[CI DEMO] Netflix', status: 'Pago', amount: 43.90),
    app.Tx(type: 'Saída', date: _date(today), category: 'Assinaturas', description: '[CI DEMO] Spotify', status: 'Pago', amount: 21.90),
    app.Tx(type: 'Saída', date: _date(today), category: 'Alimentação', description: '[CI DEMO] Starbucks', status: 'Pago', amount: 27.90),
    app.Tx(type: 'Saída', date: _date(today), category: 'Compras', description: '[CI DEMO] Amazon', status: 'Pago', amount: 129.90),
    app.Tx(type: 'Saída', date: _date(today), category: 'Supermercado', description: '[CI DEMO] Walmart', status: 'Pago', amount: 278.45),
    app.Tx(type: 'Saída', date: _date(today), category: 'Compras', description: '[CI DEMO] Mercado Livre', status: 'Pago', amount: 199.90),
    app.Tx(type: 'Saída', date: _date(today), category: 'Alimentação', description: '[CI DEMO] iFood', status: 'Pendente', amount: 37.80),
    app.Tx(type: 'Saída', date: _date(today), category: 'Transporte', description: '[CI DEMO] Uber', status: 'Pago', amount: 28.50),
  ];

  // One SQLCipher transaction avoids repeatedly opening/locking the encrypted
  // database while the Flutter Driver is waiting for the test result.
  final database = await app.Store.db;
  await database.transaction((txn) async {
    final oldTransactions = await txn.query(
      'transactions',
      columns: ['id'],
      where: "description LIKE ?",
      whereArgs: ['[CI DEMO] %'],
    );
    for (final row in oldTransactions) {
      await txn.delete('transactions', where: 'id = ?', whereArgs: [row['id']]);
    }
    final oldGoals = await txn.query(
      'goals',
      columns: ['id'],
      where: "name LIKE ?",
      whereArgs: ['[CI DEMO] %'],
    );
    for (final row in oldGoals) {
      await txn.delete('goals', where: 'id = ?', whereArgs: [row['id']]);
    }
    final batch = txn.batch();
    for (final transaction in fixtures) {
      transaction.createdAt = DateTime.now().toIso8601String();
      batch.insert('transactions', transaction.toMap());
    }
    batch.insert('goals', app.Goal(
      name: '[CI DEMO] Reserva de emergência',
      deadline: _date(today),
      target: 10000,
      saved: 3500,
    ).toMap());
    batch.insert('goals', app.Goal(
      name: '[CI DEMO] Viagem',
      deadline: _date(today),
      target: 5000,
      saved: 1800,
    ).toMap());
    await batch.commit(noResult: true);
  });
  debugPrint('[CI] Dados SQLCipher preparados.');
}

Future<void> _settleUi(WidgetTester tester, String stage) async {
  debugPrint('[CI] Aguardando interface: $stage');
  // A tela inicial contém componentes com animações contínuas. Um settle
  // ilimitado pode manter o teste preso e derrubar a sessão do driver.
  await tester.pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 15),
  );
  debugPrint('[CI] Interface estabilizada: $stage');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('captura visual das cinco telas com dados de demonstração', (tester) async {
    // Seed the isolated CI database before runApp so the app's own startup
    // load sees a consistent snapshot. This avoids racing SQLCipher writes
    // against _AppState.initState/_load on the emulator.
    debugPrint('[CI] Início do teste de integração.');
    await _seedVisualDemoData();
    debugPrint('[CI] Inicializando aplicativo.');
    await app.main();
    await binding.convertFlutterSurfaceToImage();
    await tester.pump(const Duration(seconds: 2));
    debugPrint('[CI] Aplicativo inicializado; verificando persistência.');
    final persistedTransactions = await app.Store.txs();
    final persistedGoals = await app.Store.goals();
    expect(
      persistedTransactions.map((transaction) => transaction.description).toSet(),
      containsAll(['[CI DEMO] Starbucks', '[CI DEMO] Netflix']),
      reason: 'Os lançamentos de demonstração não foram persistidos no SQLCipher.',
    );
    expect(
      persistedGoals.map((goal) => goal.name),
      contains('[CI DEMO] Reserva de emergência'),
      reason: 'A meta de demonstração não foi persistida no SQLCipher.',
    );

    final appFinder = find.byType(app.App);
    expect(appFinder, findsOneWidget,
        reason: 'A tela principal não foi montada após a inicialização.');
    var dashboardReady = false;
    for (var attempt = 0; attempt < 40; attempt++) {
      await tester.pump(const Duration(milliseconds: 250));
      if (find.text('BEM-VINDO AO BOLSO ZEN').evaluate().isNotEmpty) {
        dashboardReady = true;
        break;
      }
    }
    expect(dashboardReady, isTrue,
        reason: 'O dashboard não carregou no emulador Android.');

    await _settleUi(tester, 'dashboard');
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
      reason: 'A tela inicial não está selecionada ao abrir o app.',
    );
    await binding.takeScreenshot('01-inicio-com-dados');

    const tabs = <String, int>{
      'Lançamentos': 1,
      'Metas': 2,
      'Análises': 3,
      'Ajustes': 4,
    };
    const screenshots = <String, String>{
      'Lançamentos': '02-lancamentos-com-dados',
      'Metas': '03-metas-com-dados',
      'Análises': '04-analises-com-dados',
      'Ajustes': '05-ajustes-com-dados',
    };

    for (final entry in tabs.entries) {
      final destination = find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(entry.key),
      );
      expect(destination, findsOneWidget,
          reason: 'A aba ${entry.key} não está disponível na navegação.');
      await tester.tap(destination);
      await _settleUi(tester, 'aba ${entry.key}');

      final navigation = tester.widget<NavigationBar>(
        find.byType(NavigationBar),
      );
      expect(navigation.selectedIndex, entry.value,
          reason: 'A navegação não selecionou a aba ${entry.key}.');

      final stack = tester.widget<IndexedStack>(find.byType(IndexedStack));
      expect(stack.index, entry.value,
          reason: 'O conteúdo da tela ${entry.key} não foi ativado.');

      await binding.takeScreenshot(screenshots[entry.key]!);
      debugPrint('[CI] Captura concluída: ${screenshots[entry.key]}');
    }
  });
}
