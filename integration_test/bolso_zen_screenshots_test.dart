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
    app.Tx(type: 'Saída', date: _date(today), category: 'Compras pessoais', description: '[CI DEMO] Amazon', status: 'Pago', amount: 129.90),
    app.Tx(type: 'Saída', date: _date(today), category: 'Alimentação', description: '[CI DEMO] Walmart', status: 'Pago', amount: 278.45),
    app.Tx(type: 'Saída', date: _date(today), category: 'Compras pessoais', description: '[CI DEMO] Mercado Livre', status: 'Pago', amount: 199.90),
    app.Tx(type: 'Saída', date: _date(today), category: 'Alimentação', description: '[CI DEMO] iFood', status: 'Pendente', amount: 37.80),
    app.Tx(type: 'Saída', date: _date(today), category: 'Transporte', description: '[CI DEMO] Uber', status: 'Pago', amount: 28.50),
  ];

  // One SQLCipher transaction avoids repeatedly opening/locking the encrypted
  // database while the Flutter Driver is waiting for the test result.
  final openedDatabases = await Future.wait([
    app.Store.db,
    app.Store.db,
    app.Store.db,
  ]);
  expect(
    openedDatabases.every((database) => identical(database, openedDatabases.first)),
    isTrue,
    reason: 'Chamadas simultâneas abriram conexões SQLCipher diferentes.',
  );
  final database = openedDatabases.first;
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
    await txn.delete(
      'transactions',
      where: 'description LIKE ?',
      whereArgs: ['[CI FLOW] %'],
    );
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

Future<void> _validateRepositoryCrudAndBackup() async {
  final date = _date(tz.TZDateTime.now(tz.getLocation('America/Sao_Paulo')).day);
  final temporaryTransaction = app.Tx(
    type: 'Saída',
    date: date,
    category: 'Alimentação',
    description: '[CI CRUD] lançamento temporário',
    status: 'Pago',
    amount: 9.99,
  );
  await app.Store.saveTx(temporaryTransaction);
  final transactionId = temporaryTransaction.id;
  expect(transactionId, isNotNull);
  temporaryTransaction.description = '[CI CRUD] lançamento editado';
  await app.Store.saveTx(temporaryTransaction);
  expect(
    (await app.Store.txs()).any((item) =>
        item.id == transactionId && item.description == '[CI CRUD] lançamento editado'),
    isTrue,
  );
  await app.Store.deleteTx(transactionId!);
  expect((await app.Store.txs()).any((item) => item.id == transactionId), isFalse);

  final temporaryGoal = app.Goal(
    name: '[CI CRUD] meta temporária',
    deadline: date,
    target: 100,
    saved: 10,
  );
  await app.Store.saveGoal(temporaryGoal);
  final goalId = temporaryGoal.id;
  expect(goalId, isNotNull);
  temporaryGoal.saved = 20;
  await app.Store.saveGoal(temporaryGoal);
  expect(
    (await app.Store.goals()).singleWhere((item) => item.id == goalId).saved,
    20,
  );
  await app.Store.deleteGoal(goalId!);
  expect((await app.Store.goals()).any((item) => item.id == goalId), isFalse);

  final database = await app.Store.db;
  expect(await app.Store.addCategory('CI Categoria Temporária', 'Saída'), isTrue);
  expect(await app.Store.addCategory('  ci   categoria temporária  ', 'Saída'), isFalse);
  await database.delete(
    'categories',
    where: 'name = ? AND type = ?',
    whereArgs: ['CI Categoria Temporária', 'Saída'],
  );

  final beforeRestore = await app.Store.backup();
  await app.Store.restore(beforeRestore);
  final afterRestore = await app.Store.backup();
  expect(afterRestore['initialBalance'], beforeRestore['initialBalance']);
  expect(
    (afterRestore['transactions'] as List).length,
    (beforeRestore['transactions'] as List).length,
  );
  expect(
    (afterRestore['goals'] as List).length,
    (beforeRestore['goals'] as List).length,
  );
  expect(
    (afterRestore['categories'] as List).length,
    (beforeRestore['categories'] as List).length,
  );
}

Future<void> _fillTransactionDialog(
  WidgetTester tester,
  String descriptionText,
) async {
  // Locate fields by type across the active widget tree. The dialog's
  // presentation wrapper can vary across Flutter versions, while this flow
  // has exactly four form fields and no other editable form on the screen.
  final fields = find.byType(TextFormField);
  // Amount and description are the first two fields in TxDialog.
  expect(fields, findsNWidgets(4),
      reason: 'O formulário ativo deve expor valor, descrição, data e observações.');
  await tester.enterText(fields.at(0), '2000');
  expect(
    tester.widget<TextFormField>(fields.at(0)).controller?.text,
    '2.000',
    reason: 'Digitar 2000 deve formatar automaticamente para 2.000 sem apagar o conteúdo.',
  );
  await tester.enterText(fields.at(0), '12,50');
  expect(
    tester.widget<TextFormField>(fields.at(0)).controller?.text,
    '12,50',
    reason: 'A máscara não pode corromper a digitação de centavos.',
  );
  await tester.enterText(fields.at(1), descriptionText);
}

Future<void> _waitForNewTransactionDialog(WidgetTester tester) async {
  // Store.saveTx + refresh are asynchronous. Wait for the next dialog to be
  // mounted instead of assuming pumpAndSettle waits for non-frame Futures.
  for (var attempt = 0; attempt < 50; attempt++) {
    await tester.pump(const Duration(milliseconds: 100));
    final activeDialogTitle = find.descendant(
      of: find.byType(Dialog),
      matching: find.text('Novo lançamento'),
    );
    if (activeDialogTitle.evaluate().isNotEmpty) {
      return;
    }
  }
  expect(
    find.descendant(
      of: find.byType(Dialog),
      matching: find.text('Novo lançamento'),
    ),
    findsOneWidget,
    reason: 'O formulário seguinte não abriu após aguardar a gravação e atualização.',
  );
}

Future<void> _validateMultiAddFlow(WidgetTester tester) async {
  final addButton = find.byType(FloatingActionButton);
  expect(addButton, findsOneWidget,
      reason: 'O botão de adicionar deve permanecer disponível em Lançamentos.');

  // Exercise the actual transaction dialog in a compact phone viewport with
  // the software keyboard consuming most of the vertical space.
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  tester.view.viewInsets = const FakeViewPadding(bottom: 240);
  await tester.pump();
  await tester.tap(addButton);
  await tester.pumpAndSettle();
  expect(find.byType(Dialog), findsOneWidget,
      reason: 'O formulário precisa abrir em tela pequena com teclado visível.');
  expect(find.byType(SingleChildScrollView), findsWidgets,
      reason: 'O conteúdo do formulário deve continuar rolável no celular.');
  expect(tester.takeException(), isNull,
      reason: 'O formulário não pode gerar overflow em tela pequena.');
  tester.view.viewInsets = FakeViewPadding.zero;
  await tester.pumpAndSettle();
  // The Lançamentos page title remains mounted behind the modal, so the
  // same text can legitimately appear twice. Verify the active form by its
  // fields instead of requiring a globally unique title.
  expect(find.byType(TextFormField), findsNWidgets(4),
      reason: 'O primeiro formulário de lançamento não abriu corretamente.');

  await _fillTransactionDialog(tester, '[CI FLOW] Primeiro lançamento');
  await tester.tap(find.text('Salvar lançamento'));
  await tester.pumpAndSettle();
  expect(
    (await app.Store.txs()).any((item) => item.description == '[CI FLOW] Primeiro lançamento'),
    isTrue,
    reason: 'O primeiro lançamento não foi salvo.',
  );

  for (final description in [
    '[CI FLOW] Segundo lançamento',
    '[CI FLOW] Terceiro lançamento',
  ]) {
    await tester.tap(addButton);
    await tester.pumpAndSettle();
    await _fillTransactionDialog(tester, description);
    await tester.tap(find.text('Salvar lançamento'));
    await tester.pumpAndSettle();
    expect(
      (await app.Store.txs()).any((item) => item.description == description),
      isTrue,
      reason: '$description não foi salvo ao repetir o fluxo pelo botão único.',
    );
  }
  final saved = await app.Store.txs();
  final flowEntries = saved.where((item) =>
      item.description.startsWith('[CI FLOW]')).toList();
  expect(flowEntries, hasLength(3),
      reason: 'A sequência deve criar exatamente três lançamentos, sem duplicatas.');
  expect(
    flowEntries.map((item) => item.description).toSet(),
    containsAll([
      '[CI FLOW] Primeiro lançamento',
      '[CI FLOW] Segundo lançamento',
      '[CI FLOW] Terceiro lançamento',
    ]),
  );
  expect(flowEntries.every((item) => item.amount == 12.50), isTrue,
      reason: 'Os valores digitados precisam ser preservados nos três registros.');
  expect(find.byType(FloatingActionButton), findsOneWidget,
      reason: 'O botão de adicionar sumiu após salvar os lançamentos.');
  tester.view.resetPhysicalSize();
  tester.view.resetDevicePixelRatio();

  // Filter the list to CI fixtures so the target card is mounted even
  // when the production list is longer than the emulator viewport.
  final searchField = find.byType(TextField).first;
  await tester.enterText(searchField, '[CI FLOW]');
  await tester.pumpAndSettle();
  final thirdTitle = find.text('[CI FLOW] Terceiro lançamento');
  expect(thirdTitle, findsOneWidget,
      reason: 'O terceiro lançamento salvo não aparece na lista filtrada.');
  final thirdCard = find.ancestor(
    of: thirdTitle,
    matching: find.byType(Card),
  );
  expect(thirdCard, findsOneWidget,
      reason: 'O cartão do terceiro lançamento não foi encontrado.');
  final thirdMenu = find.descendant(
    of: thirdCard,
    matching: find.byType(PopupMenuButton<String>),
  );
  expect(thirdMenu, findsOneWidget,
      reason: 'O menu de opções não está visível no cartão do lançamento.');
  await tester.tap(thirdMenu);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('transaction-action-edit')));
  await tester.pumpAndSettle();
  expect(find.byType(TextFormField), findsNWidgets(4),
      reason: 'A opção Editar não abriu o formulário do lançamento.');
  expect(
    (tester.widget<TextFormField>(find.byType(TextFormField).at(1)).controller?.text ?? ''),
    '[CI FLOW] Terceiro lançamento',
    reason: 'O formulário de edição não carregou os dados do lançamento selecionado.',
  );
  await tester.tap(find.text('Cancelar').last);
  await tester.pumpAndSettle();

  final cardAfterEditCancel = find.ancestor(
    of: find.text('[CI FLOW] Terceiro lançamento'),
    matching: find.byType(Card),
  );
  final menuAfterEditCancel = find.descendant(
    of: cardAfterEditCancel,
    matching: find.byType(PopupMenuButton<String>),
  );
  await tester.tap(menuAfterEditCancel);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('transaction-action-delete')));
  await tester.pumpAndSettle();
  expect(find.text('Excluir lançamento?'), findsOneWidget,
      reason: 'A exclusão deve pedir confirmação antes de apagar.');
  await tester.tap(find.widgetWithText(FilledButton, 'Excluir'));
  await tester.pumpAndSettle();
  expect(
    (await app.Store.txs()).any(
      (item) => item.description == '[CI FLOW] Terceiro lançamento',
    ),
    isFalse,
    reason: 'A opção Excluir não removeu o lançamento confirmado.',
  );
  expect(
    (await app.Store.txs()).where(
      (item) => item.description.startsWith('[CI FLOW]'),
    ),
    hasLength(2),
    reason: 'A exclusão deve preservar os outros lançamentos da sequência.',
  );
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('captura visual das cinco telas com dados de demonstração', (tester) async {
    // Seed the isolated CI database before runApp so the app's own startup
    // load sees a consistent snapshot. This avoids racing SQLCipher writes
    // against _AppState.initState/_load on the emulator.
    debugPrint('[CI] Início do teste de integração.');
    await _seedVisualDemoData();
    await _validateRepositoryCrudAndBackup();
    debugPrint('[CI] Inicializando aplicativo pelo binding de integração.');
    await app.initializeBolsoZen();
    await tester.pumpWidget(app.buildBolsoZenApp(requirePin: false));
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
      if (find.text('Seu financeiro').evaluate().isNotEmpty) {
        dashboardReady = true;
        break;
      }
    }
    expect(dashboardReady, isTrue,
        reason: 'O dashboard não carregou no emulador Android.');

    await _settleUi(tester, 'dashboard');
    expect(find.text('SALDO DISPONÍVEL'), findsOneWidget,
        reason: 'O saldo principal deve estar destacado na tela inicial.');
    expect(find.textContaining('R\$'), findsWidgets,
        reason: 'O valor do saldo precisa estar visível na tela inicial.');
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
      if (entry.key == 'Lançamentos') {
        await _validateMultiAddFlow(tester);
        await _settleUi(tester, 'lançamentos após múltiplos registros');
      }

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
), findsOneWidget,
        reason: 'O valor do saldo precisa estar visível na tela inicial.');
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
      if (entry.key == 'Lançamentos') {
        await _validateMultiAddFlow(tester);
        await _settleUi(tester, 'lançamentos após múltiplos registros');
      }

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
