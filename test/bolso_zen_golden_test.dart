import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:meu_financeiro/main.dart';
import 'package:timezone/data/latest.dart' as tzdata;

class MemoryFinanceRepository implements FinanceRepository {
  @override
  Future<List<Tx>> loadTransactions() async => [
    Tx(id: 1, type: 'Entrada', date: '2026-12-10', category: 'Salário',
      description: 'Salário mensal', status: 'Recebido', amount: 4200,
      method: 'Transferência'),
    Tx(id: 2, type: 'Saída', date: '2026-12-12', category: 'Moradia',
      description: 'Aluguel', status: 'Pago', amount: 1450, method: 'Pix'),
    Tx(id: 3, type: 'Saída', date: '2026-12-18', category: 'Alimentação',
      description: 'Mercado', status: 'Pago', amount: 386.70, method: 'Débito'),
    Tx(id: 4, type: 'Saída', date: '2026-12-27', category: 'Transporte',
      description: 'Passagem', status: 'Pendente', amount: 90, method: 'Pix'),
  ];

  @override
  Future<List<Goal>> loadGoals() async => [
    Goal(id: 1, name: 'Reserva de emergência', deadline: '2027-06-30',
      target: 6000, saved: 2350),
    Goal(id: 2, name: 'Viagem', deadline: '2027-12-15',
      target: 3500, saved: 900),
  ];

  @override
  Future<double> loadOpeningBalance() async => 850.25;
}

Future<void> loadSdkFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null || root.isEmpty) {
    throw StateError('FLUTTER_ROOT não foi definido; fontes reais do SDK não podem ser carregadas.');
  }
  Future<ByteData> bytes(String path) async {
    final data = await File(path).readAsBytes();
    return ByteData.sublistView(Uint8List.fromList(data));
  }

  final fonts = '$root/bin/cache/artifacts/material_fonts';
  final roboto = FontLoader('Roboto')
    ..addFont(bytes('$fonts/Roboto-Regular.ttf'))
    ..addFont(bytes('$fonts/Roboto-Medium.ttf'))
    ..addFont(bytes('$fonts/Roboto-Bold.ttf'));
  await roboto.load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(bytes('$fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    tzdata.initializeTimeZones();
    await loadSdkFonts();
  });

  const screenSize = Size(390, 844);

  Future<void> capture(WidgetTester tester, int tab, String file) async {
    tester.view.physicalSize = screenSize;
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('pt', 'BR'),
      theme: bolsoZenTheme(),
      home: App(
        repository: MemoryFinanceRepository(),
        requirePin: false,
        initialDate: DateTime(2026, 12, 24),
      ),
    ));
    await tester.pumpAndSettle();
    const labels = ['Início', 'Lançamentos', 'Metas', 'Análises', 'Ajustes'];
    if (tab != 0) {
      await tester.tap(find.text(labels[tab]).last);
      await tester.pumpAndSettle();
    }
    await expectLater(
      find.byType(Scaffold).first,
      matchesGoldenFile('goldens/$file.png'),
    );
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  }

  group('Bolso Zen — cinco telas reais', () {
    testWidgets('01 início', (tester) async => capture(tester, 0, '01-inicio'));
    testWidgets('02 lançamentos', (tester) async => capture(tester, 1, '02-lancamentos'));
    testWidgets('03 metas', (tester) async => capture(tester, 2, '03-metas'));
    testWidgets('04 análises', (tester) async => capture(tester, 3, '04-analises'));
    testWidgets('05 ajustes', (tester) async => capture(tester, 4, '05-ajustes'));
  });
}
